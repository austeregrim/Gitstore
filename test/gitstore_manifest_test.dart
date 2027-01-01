import 'package:flutter_test/flutter_test.dart';
import 'package:gitstore/models/gitstore_manifest.dart';

void main() {
  test('parses gitstore.json and resolves relative raw URLs', () {
    final manifest = GitstoreManifest.fromJson({
      'name': 'Gitstore',
      'summary': 'App store for Gitea',
      'icon': 'assets/icons/gitstore_icon.png',
      'screenshots': ['docs/screen1.png', 'https://example.com/screen2.png'],
      'categories': ['Utilities'],
      'android': {'packageId': 'com.austeregrim.gitstore'},
      'linux': {'desktopName': 'Gitstore', 'executable': 'gitstore'},
    });

    expect(manifest.name, 'Gitstore');
    expect(manifest.android?.packageId, 'com.austeregrim.gitstore');
    expect(manifest.linux?.executable, 'gitstore');
    expect(
      GitstoreManifest.resolveAssetUrl(
        pathOrUrl: manifest.icon,
        apiBaseUrl: 'https://git.example.com/api/v1',
        repoFullName: 'alice/Gitstore',
        defaultBranch: 'main',
      ),
      'https://git.example.com/api/v1/repos/alice/Gitstore/raw/assets/icons/gitstore_icon.png?ref=main',
    );
    expect(
      GitstoreManifest.resolveAssetUrl(
        pathOrUrl: manifest.screenshots[1],
        apiBaseUrl: 'https://git.example.com/api/v1',
        repoFullName: 'alice/Gitstore',
        defaultBranch: 'main',
      ),
      'https://example.com/screen2.png',
    );
  });
}
