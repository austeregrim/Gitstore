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

class GiteaApiClient {
  static const int _maxReposCap = 500;

  Map<String, String> _headers(String? token) {
    final headers = <String, String>{
      'Accept': 'application/json',
      'User-Agent': 'Gitstore/0.1.0',
    };
    if (token != null && token.trim().isNotEmpty) {
      headers['Authorization'] = 'token ${token.trim()}';
    }
    return headers;
  }

  Future<ConnectionCheckResult> testConnection(
    ServerConfig server, {
    String? token,
  }) async {
    final client = createHttpClient(allowSelfSignedTls: server.allowSelfSignedTls);
    try {
      final versionRes = await client
          .get(
            Uri.parse('${server.apiBaseUrl}/version'),
            headers: _headers(token),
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
              headers: _headers(token),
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
    } catch (e) {
      return ConnectionCheckResult(ok: false, error: e.toString());
    } finally {
      client.close();
    }
  }

  Future<List<GiteaRepo>> fetchRepositories(
    ServerConfig server, {
    String? token,
  }) async {
    final client = createHttpClient(allowSelfSignedTls: server.allowSelfSignedTls);
    final repos = <GiteaRepo>[];
    final seen = <String>{};
    try {
      final owner = server.ownerFilter.trim();
      final topic = server.topicFilter.trim().toLowerCase();

      if (owner.isNotEmpty) {
        var page = 1;
        while (repos.length < _maxReposCap) {
          final endpoint = '${server.apiBaseUrl}/users/${Uri.encodeComponent(owner)}/repos?limit=50&page=$page';
          var res = await client
              .get(Uri.parse(endpoint), headers: _headers(token))
              .timeout(const Duration(seconds: 20));
          if (res.statusCode == 404 && page == 1) {
            final orgEndpoint = '${server.apiBaseUrl}/orgs/${Uri.encodeComponent(owner)}/repos?limit=50&page=$page';
            res = await client
                .get(Uri.parse(orgEndpoint), headers: _headers(token))
                .timeout(const Duration(seconds: 20));
          }
          if (res.statusCode != 200) {
            throw HttpException('HTTP ${res.statusCode} fetching repos for $owner');
          }
          final decoded = jsonDecode(res.body);
          if (decoded is! List || decoded.isEmpty) break;
          for (final item in decoded.whereType<Map<String, dynamic>>()) {
            final repo = GiteaRepo.fromJson(item);
            if (seen.add(repo.fullName)) {
              repos.add(repo);
            }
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
          final uri = Uri.parse('${server.apiBaseUrl}/repos/search')
              .replace(queryParameters: params);
          final res = await client
              .get(uri, headers: _headers(token))
              .timeout(const Duration(seconds: 20));
          if (res.statusCode != 200) {
            throw HttpException('HTTP ${res.statusCode} fetching repositories');
          }
          final decoded = jsonDecode(res.body);
          final data = decoded is Map<String, dynamic> ? decoded['data'] : null;
          if (data is! List || data.isEmpty) break;
          for (final item in data.whereType<Map<String, dynamic>>()) {
            final repo = GiteaRepo.fromJson(item);
            if (seen.add(repo.fullName)) {
              repos.add(repo);
            }
          }
          if (data.length < 50) break;
          page++;
        }
      }

      if (topic.isNotEmpty && owner.isNotEmpty) {
        return repos
            .where((r) => r.topics.contains(topic))
            .toList();
      }
      return repos;
    } finally {
      client.close();
    }
  }

  Future<List<GiteaRelease>> fetchReleases(
    ServerConfig server,
    String repoFullName, {
    String? token,
  }) async {
    final client = createHttpClient(allowSelfSignedTls: server.allowSelfSignedTls);
    try {
      final uri = Uri.parse('${server.apiBaseUrl}/repos/$repoFullName/releases?limit=20');
      final res = await client
          .get(uri, headers: _headers(token))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode == 404) return const [];
      if (res.statusCode != 200) {
        throw HttpException('HTTP ${res.statusCode} fetching releases for $repoFullName');
      }
      final decoded = jsonDecode(res.body);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(GiteaRelease.fromJson)
          .where((r) => !r.isDraft)
          .toList();
    } finally {
      client.close();
    }
  }

  Future<GitstoreManifest?> fetchManifest(
    ServerConfig server,
    String repoFullName,
    String defaultBranch, {
    String? token,
  }) async {
    final client = createHttpClient(allowSelfSignedTls: server.allowSelfSignedTls);
    try {
      final uri = Uri.parse(
        '${server.apiBaseUrl}/repos/$repoFullName/raw/gitstore.json?ref=${Uri.encodeQueryComponent(defaultBranch)}',
      );
      final res = await client
          .get(uri, headers: _headers(token))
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
      final uri = Uri.parse(
        '${server.apiBaseUrl}/repos/$repoFullName/contents/README.md?ref=${Uri.encodeQueryComponent(defaultBranch)}',
      );
      final res = await client
          .get(uri, headers: _headers(token))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic> && decoded['content'] is String) {
          final cleaned = (decoded['content'] as String).replaceAll(RegExp(r'\s+'), '');
          return utf8.decode(base64Decode(cleaned), allowMalformed: true);
        }
      }
      final rawUri = Uri.parse(
        '${server.apiBaseUrl}/repos/$repoFullName/raw/README.md?ref=${Uri.encodeQueryComponent(defaultBranch)}',
      );
      final rawRes = await client
          .get(rawUri, headers: _headers(token))
          .timeout(const Duration(seconds: 15));
      if (rawRes.statusCode == 200) {
        return rawRes.body;
      }
      return null;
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
          .get(Uri.parse(downloadUrl), headers: _headers(token))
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
        ..headers.addAll(_headers(token));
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
}
