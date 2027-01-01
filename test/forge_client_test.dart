import 'package:flutter_test/flutter_test.dart';
import 'package:gitstore/models/gitstore_manifest.dart';
import 'package:gitstore/models/server_config.dart';
import 'package:gitstore/services/gitea_api_client.dart';

void main() {
  group('ServerConfig.parseSmartUrl', () {
    test('parses GitHub user page and single repo URL', () {
      final user = ServerConfig.parseSmartUrl('https://github.com/austeregrim')!;
      expect(user.provider, ForgeProvider.github);
      expect(user.baseUrl, 'https://github.com');
      expect(user.ownerFilter, 'austeregrim');
      expect(user.repoFilter, isEmpty);

      final repo = ServerConfig.parseSmartUrl('https://github.com/austeregrim/Gitstore')!;
      expect(repo.provider, ForgeProvider.github);
      expect(repo.ownerFilter, 'austeregrim');
      expect(repo.repoFilter, 'Gitstore');
      expect(repo.label, 'austeregrim/Gitstore');
    });

    test('parses GitLab group/project and self-hosted GitLab URLs', () {
      final group = ServerConfig.parseSmartUrl('https://gitlab.com/mygroup')!;
      expect(group.provider, ForgeProvider.gitlab);
      expect(group.baseUrl, 'https://gitlab.com');
      expect(group.ownerFilter, 'mygroup');
      expect(group.repoFilter, isEmpty);

      final selfHosted = ServerConfig.parseSmartUrl('https://gitlab.example.com/team/app.git')!;
      expect(selfHosted.provider, ForgeProvider.gitlab);
      expect(selfHosted.baseUrl, 'https://gitlab.example.com');
      expect(selfHosted.ownerFilter, 'team');
      expect(selfHosted.repoFilter, 'app');
    });

    test('parses Codeberg and self-hosted Gitea URLs', () {
      final cb = ServerConfig.parseSmartUrl('https://codeberg.org/alice')!;
      expect(cb.provider, ForgeProvider.gitea);
      expect(cb.baseUrl, 'https://codeberg.org');
      expect(cb.ownerFilter, 'alice');

      final local = ServerConfig.parseSmartUrl('http://wheatland:30008')!;
      expect(local.provider, ForgeProvider.gitea);
      expect(local.baseUrl, 'http://wheatland:30008');
      expect(local.ownerFilter, isEmpty);
    });
  });

  group('Multi-forge manifest raw URL resolution', () {
    test('resolves GitHub and GitLab raw asset URLs', () {
      expect(
        GitstoreManifest.resolveAssetUrl(
          pathOrUrl: 'assets/icons/gitstore_icon.png',
          apiBaseUrl: 'https://api.github.com',
          repoFullName: 'austeregrim/Gitstore',
          defaultBranch: 'main',
          provider: ForgeProvider.github,
          baseUrl: 'https://github.com',
        ),
        'https://raw.githubusercontent.com/austeregrim/Gitstore/main/assets/icons/gitstore_icon.png',
      );
      expect(
        GitstoreManifest.resolveAssetUrl(
          pathOrUrl: 'gitstore.json',
          apiBaseUrl: 'https://gitlab.com/api/v4',
          repoFullName: 'team/app',
          defaultBranch: 'main',
          provider: ForgeProvider.gitlab,
          baseUrl: 'https://gitlab.com',
        ),
        'https://gitlab.com/api/v4/projects/team%2Fapp/repository/files/gitstore.json/raw?ref=main',
      );
    });
  });

  group('GitHub and GitLab JSON parsing', () {
    test('parses GitHub repository payload', () {
      final repo = GiteaApiClient.parseGitHubRepoJson({
        'id': 123,
        'name': 'CanvasUI',
        'full_name': 'austeregrim/CanvasUI',
        'owner': {'login': 'austeregrim', 'avatar_url': 'https://avatars.example.com/a'},
        'description': 'AI painting app',
        'private': false,
        'fork': false,
        'archived': false,
        'size': 500,
        'html_url': 'https://github.com/austeregrim/CanvasUI',
        'default_branch': 'main',
        'stargazers_count': 7,
        'topics': ['Android', 'AI'],
      });
      expect(repo.fullName, 'austeregrim/CanvasUI');
      expect(repo.starsCount, 7);
      expect(repo.topics, ['android', 'ai']);
      expect(repo.isEmpty, isFalse);
    });

    test('parses GitLab project and release assets.links with URL basename fallback', () {
      final repo = GiteaApiClient.parseGitLabRepoJson({
        'id': 99,
        'name': 'DemoApp',
        'path': 'demoapp',
        'path_with_namespace': 'team/demoapp',
        'namespace': {'full_path': 'team'},
        'description': 'Demo',
        'visibility': 'public',
        'archived': false,
        'empty_repo': false,
        'web_url': 'https://gitlab.com/team/demoapp',
        'default_branch': 'main',
        'star_count': 3,
      });
      expect(repo.fullName, 'team/demoapp');
      expect(repo.isPrivate, isFalse);

      final rel = GiteaApiClient.parseGitLabReleaseJson({
        'tag_name': 'v1.2.0',
        'name': 'Release 1.2.0',
        'description': 'Notes',
        'upcoming_release': false,
        'released_at': '2026-12-30T10:00:00Z',
        'assets': {
          'links': [
            {
              'id': 1,
              'name': 'Linux AppImage Download',
              'direct_asset_url': 'https://gitlab.com/team/demoapp/-/releases/v1.2.0/downloads/DemoApp-1.2.0-x86_64.AppImage',
            },
          ],
        },
      });
      expect(rel.tagName, 'v1.2.0');
      expect(rel.assets.single.name, 'DemoApp-1.2.0-x86_64.AppImage');
    });
  });
}
