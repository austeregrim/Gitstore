import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../core/http_client_factory.dart';
import '../models/gitea_repo.dart';
import '../models/gitstore_manifest.dart';
import '../models/server_config.dart';

class ConnectionCheckResult {
  final bool ok;
  final String? version;
  final String? username;
  final String? error;

  const ConnectionCheckResult({
    required this.ok,
    this.version,
    this.username,
    this.error,
  });
}

class ForgeFetchResult<T> {
  final T? data;
  final String? etag;
  final bool notModified;

  const ForgeFetchResult({
    this.data,
    this.etag,
    this.notModified = false,
  });
}

class GiteaApiClient {
  static const int _maxReposCap = 500;
  static final RegExp _knownPackageExt = RegExp(
    r'\.(apk|appimage|deb|rpm|flatpak|tar\.gz|tgz|tar\.xz|zip|x86_64|amd64|arm64|aarch64|bin|sha256|sha256sum|txt)$',
    caseSensitive: false,
  );

  Map<String, String> _headers(
    ServerConfig server,
    String? token, {
    String? etag,
  }) {
    final headers = <String, String>{
      'User-Agent': 'Gitstore/0.2.0',
    };
    switch (server.provider) {
      case ForgeProvider.github:
        headers['Accept'] = 'application/vnd.github+json';
        headers['X-GitHub-Api-Version'] = '2022-11-28';
        if (token != null && token.trim().isNotEmpty) {
          headers['Authorization'] = 'Bearer ${token.trim()}';
        }
        break;
      case ForgeProvider.gitlab:
        headers['Accept'] = 'application/json';
        if (token != null && token.trim().isNotEmpty) {
          headers['PRIVATE-TOKEN'] = token.trim();
        }
        break;
      case ForgeProvider.gitea:
        headers['Accept'] = 'application/json';
        if (token != null && token.trim().isNotEmpty) {
          headers['Authorization'] = 'token ${token.trim()}';
        }
        break;
    }
    if (etag != null && etag.isNotEmpty) {
      headers['If-None-Match'] = etag;
    }
    return headers;
  }

  Future<ConnectionCheckResult> testConnection(
    ServerConfig server, {
    String? token,
  }) async {
    final client = createHttpClient(allowSelfSignedTls: server.allowSelfSignedTls);
    try {
      switch (server.provider) {
        case ForgeProvider.github:
          return await _testGitHub(client, server, token);
        case ForgeProvider.gitlab:
          return await _testGitLab(client, server, token);
        case ForgeProvider.gitea:
          return await _testGitea(client, server, token);
      }
    } catch (e) {
      return ConnectionCheckResult(ok: false, error: e.toString());
    } finally {
      client.close();
    }
  }

  Future<ConnectionCheckResult> _testGitea(
    http.Client client,
    ServerConfig server,
    String? token,
  ) async {
    final versionRes = await client
        .get(
          Uri.parse('${server.apiBaseUrl}/version'),
          headers: _headers(server, token),
        )
        .timeout(const Duration(seconds: 12));
    if (versionRes.statusCode != 200) {
      return ConnectionCheckResult(
        ok: false,
        error: 'HTTP ${versionRes.statusCode} from /api/v1/version',
      );
    }
    final vJson = jsonDecode(versionRes.body) as Map<String, dynamic>;
    final version = vJson['version']?.toString();

    String? username;
    if (token != null && token.trim().isNotEmpty) {
      final userRes = await client
          .get(
            Uri.parse('${server.apiBaseUrl}/user'),
            headers: _headers(server, token),
          )
          .timeout(const Duration(seconds: 12));
      if (userRes.statusCode == 401 || userRes.statusCode == 403) {
        return const ConnectionCheckResult(
          ok: false,
          error: 'API token rejected (401/403)',
        );
      }
      if (userRes.statusCode == 200) {
        final uJson = jsonDecode(userRes.body) as Map<String, dynamic>;
        username = uJson['login']?.toString();
      }
    }
    return ConnectionCheckResult(ok: true, version: version, username: username);
  }

  Future<ConnectionCheckResult> _testGitHub(
    http.Client client,
    ServerConfig server,
    String? token,
  ) async {
    final hasToken = token != null && token.trim().isNotEmpty;
    final owner = server.ownerFilter.trim();
    final repo = server.repoFilter.trim();

    if (server.isPublicGitHub && owner.isEmpty && !hasToken) {
      return const ConnectionCheckResult(
        ok: false,
        error: 'Enter a GitHub username, org, or owner/repo to watch.',
      );
    }

    final url = hasToken
        ? '${server.apiBaseUrl}/user'
        : (owner.isNotEmpty && repo.isNotEmpty
            ? '${server.apiBaseUrl}/repos/${Uri.encodeComponent(owner)}/${Uri.encodeComponent(repo)}'
            : '${server.apiBaseUrl}/users/${Uri.encodeComponent(owner)}');

    final res = await client
        .get(Uri.parse(url), headers: _headers(server, token))
        .timeout(const Duration(seconds: 12));

    if (res.statusCode == 401) {
      return const ConnectionCheckResult(ok: false, error: 'GitHub token rejected (401)');
    }
    if (res.statusCode == 403 || res.statusCode == 429) {
      final rem = res.headers['x-ratelimit-remaining'];
      return ConnectionCheckResult(
        ok: false,
        error: 'GitHub rate limit reached (remaining: ${rem ?? '0'}). Add a Personal Access Token.',
      );
    }
    if (res.statusCode != 200) {
      return ConnectionCheckResult(ok: false, error: 'HTTP ${res.statusCode} from GitHub API');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final rem = res.headers['x-ratelimit-remaining'];
    final note = rem != null ? 'quota: $rem' : null;
    return ConnectionCheckResult(
      ok: true,
      version: note,
      username: (json['login'] ?? json['full_name'])?.toString(),
    );
  }

  Future<ConnectionCheckResult> _testGitLab(
    http.Client client,
    ServerConfig server,
    String? token,
  ) async {
    final hasToken = token != null && token.trim().isNotEmpty;
    final owner = server.ownerFilter.trim();
    final repo = server.repoFilter.trim();

    if (server.isPublicGitLab && owner.isEmpty) {
      return const ConnectionCheckResult(
        ok: false,
        error: 'Enter a GitLab user or group to watch on gitlab.com.',
      );
    }

    String? username;
    if (hasToken) {
      final userRes = await client
          .get(
            Uri.parse('${server.apiBaseUrl}/user'),
            headers: _headers(server, token),
          )
          .timeout(const Duration(seconds: 12));
      if (userRes.statusCode == 401 || userRes.statusCode == 403) {
        return const ConnectionCheckResult(
          ok: false,
          error: 'GitLab token rejected (401/403)',
        );
      }
      if (userRes.statusCode == 200) {
        final uJson = jsonDecode(userRes.body) as Map<String, dynamic>;
        username = uJson['username']?.toString();
      }
    }

    final checkUrl = owner.isNotEmpty && repo.isNotEmpty
        ? '${server.apiBaseUrl}/projects/${Uri.encodeComponent('$owner/$repo')}'
        : (owner.isNotEmpty
            ? '${server.apiBaseUrl}/groups/${Uri.encodeComponent(owner)}'
            : '${server.apiBaseUrl}/version');

    var res = await client
        .get(Uri.parse(checkUrl), headers: _headers(server, token))
        .timeout(const Duration(seconds: 12));
    if (res.statusCode == 404 && owner.isNotEmpty && repo.isEmpty) {
      res = await client
          .get(
            Uri.parse('${server.apiBaseUrl}/users?username=${Uri.encodeQueryComponent(owner)}'),
            headers: _headers(server, token),
          )
          .timeout(const Duration(seconds: 12));
    }
    if (res.statusCode != 200) {
      return ConnectionCheckResult(
        ok: false,
        error: 'HTTP ${res.statusCode} from GitLab API',
      );
    }
    String? version;
    final decoded = jsonDecode(res.body);
    if (decoded is Map<String, dynamic> && decoded['version'] != null) {
      version = decoded['version'].toString();
    }
    return ConnectionCheckResult(ok: true, version: version, username: username);
  }

  Future<ForgeFetchResult<List<GiteaRepo>>> fetchRepositoriesWithEtag(
    ServerConfig server, {
    String? token,
    String? etag,
  }) async {
    final client = createHttpClient(allowSelfSignedTls: server.allowSelfSignedTls);
    try {
      switch (server.provider) {
        case ForgeProvider.github:
          return await _fetchGitHubRepos(client, server, token: token, etag: etag);
        case ForgeProvider.gitlab:
          return await _fetchGitLabRepos(client, server, token: token, etag: etag);
        case ForgeProvider.gitea:
          return await _fetchGiteaRepos(client, server, token: token, etag: etag);
      }
    } finally {
      client.close();
    }
  }

  Future<List<GiteaRepo>> fetchRepositories(
    ServerConfig server, {
    String? token,
  }) async {
    final res = await fetchRepositoriesWithEtag(server, token: token);
    return res.data ?? const [];
  }

  Future<ForgeFetchResult<List<GiteaRepo>>> _fetchGiteaRepos(
    http.Client client,
    ServerConfig server, {
    String? token,
    String? etag,
  }) async {
    final owner = server.ownerFilter.trim();
    final repoFilter = server.repoFilter.trim();
    final topic = server.topicFilter.trim().toLowerCase();

    if (owner.isNotEmpty && repoFilter.isNotEmpty) {
      final uri = Uri.parse(
        '${server.apiBaseUrl}/repos/${Uri.encodeComponent(owner)}/${Uri.encodeComponent(repoFilter)}',
      );
      final res = await client
          .get(uri, headers: _headers(server, token, etag: etag))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode == 304) return const ForgeFetchResult(notModified: true);
      if (res.statusCode != 200) {
        throw HttpException('HTTP ${res.statusCode} fetching $owner/$repoFilter');
      }
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      return ForgeFetchResult(
        data: [GiteaRepo.fromJson(json)],
        etag: res.headers['etag'],
      );
    }

    final repos = <GiteaRepo>[];
    final seen = <String>{};
    String? firstEtag;

    if (owner.isNotEmpty) {
      var page = 1;
      while (repos.length < _maxReposCap) {
        final endpoint = '${server.apiBaseUrl}/users/${Uri.encodeComponent(owner)}/repos?limit=50&page=$page';
        var res = await client
            .get(Uri.parse(endpoint), headers: _headers(server, token, etag: page == 1 ? etag : null))
            .timeout(const Duration(seconds: 20));
        if (page == 1 && res.statusCode == 304) {
          return const ForgeFetchResult(notModified: true);
        }
        if (res.statusCode == 404 && page == 1) {
          final orgEndpoint = '${server.apiBaseUrl}/orgs/${Uri.encodeComponent(owner)}/repos?limit=50&page=$page';
          res = await client
              .get(Uri.parse(orgEndpoint), headers: _headers(server, token))
              .timeout(const Duration(seconds: 20));
        }
        if (res.statusCode != 200) {
          throw HttpException('HTTP ${res.statusCode} fetching repos for $owner');
        }
        if (page == 1) firstEtag = res.headers['etag'];
        final decoded = jsonDecode(res.body);
        if (decoded is! List || decoded.isEmpty) break;
        for (final item in decoded.whereType<Map<String, dynamic>>()) {
          final repo = GiteaRepo.fromJson(item);
          if (seen.add(repo.fullName)) repos.add(repo);
        }
        if (decoded.length < 50) break;
        page++;
      }
    } else {
      var page = 1;
      while (repos.length < _maxReposCap) {
        final params = <String, String>{
          'limit': '50',
          'page': '$page',
          'sort': 'updated',
          'order': 'desc',
        };
        if (topic.isNotEmpty) {
          params['q'] = topic;
          params['topic'] = 'true';
        }
        final uri = Uri.parse('${server.apiBaseUrl}/repos/search').replace(queryParameters: params);
        final res = await client
            .get(uri, headers: _headers(server, token, etag: page == 1 ? etag : null))
            .timeout(const Duration(seconds: 20));
        if (page == 1 && res.statusCode == 304) {
          return const ForgeFetchResult(notModified: true);
        }
        if (res.statusCode != 200) {
          throw HttpException('HTTP ${res.statusCode} fetching repositories');
        }
        if (page == 1) firstEtag = res.headers['etag'];
        final decoded = jsonDecode(res.body);
        final data = decoded is Map<String, dynamic> ? decoded['data'] : null;
        if (data is! List || data.isEmpty) break;
        for (final item in data.whereType<Map<String, dynamic>>()) {
          final repo = GiteaRepo.fromJson(item);
          if (seen.add(repo.fullName)) repos.add(repo);
        }
        if (data.length < 50) break;
        page++;
      }
    }

    final filtered = (topic.isNotEmpty && owner.isNotEmpty)
        ? repos.where((r) => r.topics.contains(topic)).toList()
        : repos;
    return ForgeFetchResult(data: filtered, etag: firstEtag);
  }

  Future<ForgeFetchResult<List<GiteaRepo>>> _fetchGitHubRepos(
    http.Client client,
    ServerConfig server, {
    String? token,
    String? etag,
  }) async {
    final owner = server.ownerFilter.trim();
    final repoFilter = server.repoFilter.trim();
    final topic = server.topicFilter.trim().toLowerCase();

    if (owner.isEmpty) {
      throw const HttpException('GitHub source requires an owner, org, or owner/repo.');
    }

    if (repoFilter.isNotEmpty) {
      final uri = Uri.parse(
        '${server.apiBaseUrl}/repos/${Uri.encodeComponent(owner)}/${Uri.encodeComponent(repoFilter)}',
      );
      final res = await client
          .get(uri, headers: _headers(server, token, etag: etag))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode == 304) return const ForgeFetchResult(notModified: true);
      if (res.statusCode == 403 || res.statusCode == 429) {
        throw const HttpException('GitHub API rate limit reached (403/429). Add a token in Settings.');
      }
      if (res.statusCode != 200) {
        throw HttpException('HTTP ${res.statusCode} fetching GitHub repo $owner/$repoFilter');
      }
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      return ForgeFetchResult(data: [_parseGitHubRepo(json)], etag: res.headers['etag']);
    }

    final repos = <GiteaRepo>[];
    final seen = <String>{};
    String? firstEtag;
    var page = 1;
    while (repos.length < _maxReposCap) {
      final endpoint =
          '${server.apiBaseUrl}/users/${Uri.encodeComponent(owner)}/repos?per_page=100&sort=updated&type=owner&page=$page';
      var res = await client
          .get(Uri.parse(endpoint), headers: _headers(server, token, etag: page == 1 ? etag : null))
          .timeout(const Duration(seconds: 20));
      if (page == 1 && res.statusCode == 304) {
        return const ForgeFetchResult(notModified: true);
      }
      if (res.statusCode == 404 && page == 1) {
        final orgEndpoint =
            '${server.apiBaseUrl}/orgs/${Uri.encodeComponent(owner)}/repos?per_page=100&sort=updated&page=$page';
        res = await client
            .get(Uri.parse(orgEndpoint), headers: _headers(server, token))
            .timeout(const Duration(seconds: 20));
      }
      if (res.statusCode == 403 || res.statusCode == 429) {
        throw const HttpException('GitHub API rate limit reached (403/429). Add a token in Settings.');
      }
      if (res.statusCode != 200) {
        throw HttpException('HTTP ${res.statusCode} fetching GitHub repos for $owner');
      }
      if (page == 1) firstEtag = res.headers['etag'];
      final decoded = jsonDecode(res.body);
      if (decoded is! List || decoded.isEmpty) break;
      for (final item in decoded.whereType<Map<String, dynamic>>()) {
        final repo = _parseGitHubRepo(item);
        if (seen.add(repo.fullName)) repos.add(repo);
      }
      if (decoded.length < 100) break;
      page++;
    }

    final filtered = topic.isNotEmpty
        ? repos.where((r) => r.topics.contains(topic)).toList()
        : repos;
    return ForgeFetchResult(data: filtered, etag: firstEtag);
  }

  Future<ForgeFetchResult<List<GiteaRepo>>> _fetchGitLabRepos(
    http.Client client,
    ServerConfig server, {
    String? token,
    String? etag,
  }) async {
    final owner = server.ownerFilter.trim();
    final repoFilter = server.repoFilter.trim();
    final topic = server.topicFilter.trim().toLowerCase();

    if (server.isPublicGitLab && owner.isEmpty) {
      throw const HttpException('gitlab.com source requires a user or group.');
    }

    if (owner.isNotEmpty && repoFilter.isNotEmpty) {
      final projectId = Uri.encodeComponent('$owner/$repoFilter');
      final uri = Uri.parse('${server.apiBaseUrl}/projects/$projectId');
      final res = await client
          .get(uri, headers: _headers(server, token, etag: etag))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode == 304) return const ForgeFetchResult(notModified: true);
      if (res.statusCode != 200) {
        throw HttpException('HTTP ${res.statusCode} fetching GitLab project $owner/$repoFilter');
      }
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      return ForgeFetchResult(data: [_parseGitLabRepo(json)], etag: res.headers['etag']);
    }

    final repos = <GiteaRepo>[];
    final seen = <String>{};
    String? firstEtag;
    var page = 1;
    while (repos.length < _maxReposCap) {
      final String endpoint;
      if (owner.isNotEmpty) {
        endpoint =
            '${server.apiBaseUrl}/groups/${Uri.encodeComponent(owner)}/projects?per_page=50&include_subgroups=true&order_by=updated_at&page=$page';
      } else {
        endpoint = '${server.apiBaseUrl}/projects?per_page=50&order_by=updated_at&page=$page';
      }
      var res = await client
          .get(Uri.parse(endpoint), headers: _headers(server, token, etag: page == 1 ? etag : null))
          .timeout(const Duration(seconds: 20));
      if (page == 1 && res.statusCode == 304) {
        return const ForgeFetchResult(notModified: true);
      }
      if (res.statusCode == 404 && owner.isNotEmpty && page == 1) {
        final userEndpoint =
            '${server.apiBaseUrl}/users/${Uri.encodeComponent(owner)}/projects?per_page=50&order_by=updated_at&page=$page';
        res = await client
            .get(Uri.parse(userEndpoint), headers: _headers(server, token))
            .timeout(const Duration(seconds: 20));
      }
      if (res.statusCode != 200) {
        throw HttpException('HTTP ${res.statusCode} fetching GitLab projects');
      }
      if (page == 1) firstEtag = res.headers['etag'];
      final decoded = jsonDecode(res.body);
      if (decoded is! List || decoded.isEmpty) break;
      for (final item in decoded.whereType<Map<String, dynamic>>()) {
        final repo = _parseGitLabRepo(item);
        if (seen.add(repo.fullName)) repos.add(repo);
      }
      if (decoded.length < 50) break;
      page++;
    }

    final filtered = topic.isNotEmpty
        ? repos.where((r) => r.topics.contains(topic)).toList()
        : repos;
    return ForgeFetchResult(data: filtered, etag: firstEtag);
  }

  Future<ForgeFetchResult<List<GiteaRelease>>> fetchReleasesWithEtag(
    ServerConfig server,
    String repoFullName, {
    String? token,
    String? etag,
  }) async {
    final client = createHttpClient(allowSelfSignedTls: server.allowSelfSignedTls);
    try {
      final Uri uri;
      switch (server.provider) {
        case ForgeProvider.github:
          uri = Uri.parse('${server.apiBaseUrl}/repos/$repoFullName/releases?per_page=20');
          break;
        case ForgeProvider.gitlab:
          final projectId = Uri.encodeComponent(repoFullName);
          uri = Uri.parse('${server.apiBaseUrl}/projects/$projectId/releases?per_page=20');
          break;
        case ForgeProvider.gitea:
          uri = Uri.parse('${server.apiBaseUrl}/repos/$repoFullName/releases?limit=20');
          break;
      }

      final res = await client
          .get(uri, headers: _headers(server, token, etag: etag))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode == 304) return const ForgeFetchResult(notModified: true);
      if (res.statusCode == 404) return const ForgeFetchResult(data: []);
      if (res.statusCode == 403 || res.statusCode == 429) {
        throw HttpException('Rate limit reached (HTTP ${res.statusCode}) fetching releases for $repoFullName');
      }
      if (res.statusCode != 200) {
        throw HttpException('HTTP ${res.statusCode} fetching releases for $repoFullName');
      }
      final decoded = jsonDecode(res.body);
      if (decoded is! List) return const ForgeFetchResult(data: []);
      final releases = decoded
          .whereType<Map<String, dynamic>>()
          .map(server.provider == ForgeProvider.gitlab ? _parseGitLabRelease : GiteaRelease.fromJson)
          .where((r) => !r.isDraft)
          .toList();
      return ForgeFetchResult(data: releases, etag: res.headers['etag']);
    } finally {
      client.close();
    }
  }

  Future<List<GiteaRelease>> fetchReleases(
    ServerConfig server,
    String repoFullName, {
    String? token,
  }) async {
    final res = await fetchReleasesWithEtag(server, repoFullName, token: token);
    return res.data ?? const [];
  }

  Future<GitstoreManifest?> fetchManifest(
    ServerConfig server,
    String repoFullName,
    String defaultBranch, {
    String? token,
  }) async {
    final url = GitstoreManifest.resolveAssetUrl(
      pathOrUrl: 'gitstore.json',
      apiBaseUrl: server.apiBaseUrl,
      repoFullName: repoFullName,
      defaultBranch: defaultBranch,
      provider: server.provider,
      baseUrl: server.normalizedBaseUrl,
    );
    if (url == null) return null;
    final client = createHttpClient(allowSelfSignedTls: server.allowSelfSignedTls);
    try {
      final res = await client
          .get(Uri.parse(url), headers: _headers(server, token))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) return null;
      return GitstoreManifest.fromJson(decoded);
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  Future<String?> fetchReadme(
    ServerConfig server,
    String repoFullName,
    String defaultBranch, {
    String? token,
  }) async {
    final client = createHttpClient(allowSelfSignedTls: server.allowSelfSignedTls);
    try {
      if (server.provider == ForgeProvider.github) {
        final uri = Uri.parse('${server.apiBaseUrl}/repos/$repoFullName/readme');
        final res = await client
            .get(uri, headers: _headers(server, token))
            .timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          if (decoded is Map<String, dynamic> && decoded['content'] is String) {
            final cleaned = (decoded['content'] as String).replaceAll(RegExp(r'\s+'), '');
            return utf8.decode(base64Decode(cleaned), allowMalformed: true);
          }
        }
      } else if (server.provider == ForgeProvider.gitea) {
        final uri = Uri.parse(
          '${server.apiBaseUrl}/repos/$repoFullName/contents/README.md?ref=${Uri.encodeQueryComponent(defaultBranch)}',
        );
        final res = await client
            .get(uri, headers: _headers(server, token))
            .timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          if (decoded is Map<String, dynamic> && decoded['content'] is String) {
            final cleaned = (decoded['content'] as String).replaceAll(RegExp(r'\s+'), '');
            return utf8.decode(base64Decode(cleaned), allowMalformed: true);
          }
        }
      }

      final rawUrl = GitstoreManifest.resolveAssetUrl(
        pathOrUrl: 'README.md',
        apiBaseUrl: server.apiBaseUrl,
        repoFullName: repoFullName,
        defaultBranch: defaultBranch,
        provider: server.provider,
        baseUrl: server.normalizedBaseUrl,
      );
      if (rawUrl == null) return null;
      final rawRes = await client
          .get(Uri.parse(rawUrl), headers: _headers(server, token))
          .timeout(const Duration(seconds: 15));
      return rawRes.statusCode == 200 ? rawRes.body : null;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  Future<String?> fetchTextAsset(
    ServerConfig server,
    String downloadUrl, {
    String? token,
  }) async {
    final client = createHttpClient(allowSelfSignedTls: server.allowSelfSignedTls);
    try {
      final res = await client
          .get(Uri.parse(downloadUrl), headers: _headers(server, token))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      return res.body;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  Future<File> downloadAsset(
    ServerConfig server,
    String downloadUrl,
    String destPath, {
    String? token,
    void Function(int received, int total)? onProgress,
  }) async {
    final client = createHttpClient(
      allowSelfSignedTls: server.allowSelfSignedTls,
      timeout: const Duration(seconds: 30),
    );
    final file = File(destPath);
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }
    final sink = file.openWrite();
    try {
      final req = http.Request('GET', Uri.parse(downloadUrl))
        ..headers.addAll(_headers(server, token))
        ..headers['Accept'] = 'application/octet-stream,*/*';
      final streamed = await client.send(req);
      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        throw HttpException('Download failed with HTTP ${streamed.statusCode}');
      }
      final total = streamed.contentLength ?? -1;
      var received = 0;
      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
      await sink.flush();
      await sink.close();
      return file;
    } catch (e) {
      await sink.close();
      if (await file.exists()) {
        await file.delete();
      }
      rethrow;
    } finally {
      client.close();
    }
  }

  static GiteaRepo parseGitHubRepoJson(Map<String, dynamic> json) =>
      _parseGitHubRepo(json);

  static GiteaRepo _parseGitHubRepo(Map<String, dynamic> json) {
    final ownerMap = json['owner'] is Map<String, dynamic>
        ? json['owner'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final ownerLogin = (ownerMap['login'] ?? '').toString();
    final repoName = (json['name'] ?? '').toString();
    final topics = json['topics'] is List
        ? (json['topics'] as List).map((e) => e.toString().toLowerCase()).toList()
        : const <String>[];
    return GiteaRepo(
      id: (json['id'] as num?)?.toInt() ?? 0,
      owner: ownerLogin,
      name: repoName,
      fullName: (json['full_name'] ?? '$ownerLogin/$repoName').toString(),
      description: (json['description'] ?? '').toString(),
      isPrivate: json['private'] == true,
      isFork: json['fork'] == true,
      isArchived: json['archived'] == true,
      isEmpty: ((json['size'] as num?)?.toInt() ?? 1) == 0 && (json['pushed_at'] == null),
      avatarUrl: (ownerMap['avatar_url'] ?? '').toString(),
      htmlUrl: (json['html_url'] ?? '').toString(),
      defaultBranch: ((json['default_branch'] ?? 'main').toString()).isEmpty
          ? 'main'
          : json['default_branch'].toString(),
      starsCount: (json['stargazers_count'] as num?)?.toInt() ?? 0,
      topics: topics,
      updatedAt: DateTime.tryParse((json['updated_at'] ?? '').toString()),
    );
  }

  static GiteaRepo parseGitLabRepoJson(Map<String, dynamic> json) =>
      _parseGitLabRepo(json);

  static GiteaRepo _parseGitLabRepo(Map<String, dynamic> json) {
    final nsMap = json['namespace'] is Map<String, dynamic>
        ? json['namespace'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final fullName = (json['path_with_namespace'] ?? '').toString();
    final owner = (nsMap['full_path'] ?? nsMap['path'] ?? '').toString();
    final name = (json['name'] ?? json['path'] ?? '').toString();
    final topics = json['topics'] is List
        ? (json['topics'] as List).map((e) => e.toString().toLowerCase()).toList()
        : const <String>[];
    return GiteaRepo(
      id: (json['id'] as num?)?.toInt() ?? 0,
      owner: owner,
      name: name,
      fullName: fullName.isNotEmpty ? fullName : '$owner/$name',
      description: (json['description'] ?? '').toString(),
      isPrivate: (json['visibility'] ?? 'public').toString() != 'public',
      isFork: json['forked_from_project'] != null,
      isArchived: json['archived'] == true,
      isEmpty: json['empty_repo'] == true,
      avatarUrl: (json['avatar_url'] ?? '').toString(),
      htmlUrl: (json['web_url'] ?? '').toString(),
      defaultBranch: ((json['default_branch'] ?? 'main').toString()).isEmpty
          ? 'main'
          : json['default_branch'].toString(),
      starsCount: (json['star_count'] as num?)?.toInt() ?? 0,
      topics: topics,
      updatedAt: DateTime.tryParse((json['last_activity_at'] ?? '').toString()),
    );
  }

  static GiteaRelease parseGitLabReleaseJson(Map<String, dynamic> json) =>
      _parseGitLabRelease(json);

  static GiteaRelease _parseGitLabRelease(Map<String, dynamic> json) {
    final tagName = (json['tag_name'] ?? '').toString();
    final assetsMap = json['assets'] is Map<String, dynamic>
        ? json['assets'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawLinks = assetsMap['links'];
    final assets = <GiteaAsset>[];
    if (rawLinks is List) {
      for (final item in rawLinks.whereType<Map<String, dynamic>>()) {
        final rawUrl = (item['direct_asset_url'] ?? item['url'] ?? '').toString();
        if (rawUrl.isEmpty) continue;
        var name = (item['name'] ?? '').toString().trim();
        if (name.isEmpty || !_knownPackageExt.hasMatch(name)) {
          final uri = Uri.tryParse(rawUrl);
          if (uri != null && uri.pathSegments.isNotEmpty) {
            final base = Uri.decodeComponent(uri.pathSegments.last);
            if (_knownPackageExt.hasMatch(base) || name.isEmpty) {
              name = base;
            }
          }
        }
        assets.add(
          GiteaAsset(
            id: (item['id'] as num?)?.toInt() ?? name.hashCode.abs(),
            name: name,
            size: 0,
            downloadCount: 0,
            downloadUrl: rawUrl,
          ),
        );
      }
    }
    final linksMap = json['_links'] is Map<String, dynamic>
        ? json['_links'] as Map<String, dynamic>
        : const <String, dynamic>{};
    return GiteaRelease(
      id: tagName.hashCode.abs(),
      tagName: tagName,
      name: (json['name'] ?? tagName).toString(),
      body: (json['description'] ?? '').toString(),
      isPrerelease: json['upcoming_release'] == true,
      isDraft: false,
      publishedAt: DateTime.tryParse((json['released_at'] ?? json['created_at'] ?? '').toString()),
      htmlUrl: (linksMap['self'] ?? '').toString(),
      assets: assets,
    );
  }
}
