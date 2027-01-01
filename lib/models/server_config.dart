enum ForgeProvider {
  gitea,
  github,
  gitlab;

  String get displayName => switch (this) {
        ForgeProvider.gitea => 'Gitea / Forgejo',
        ForgeProvider.github => 'GitHub',
        ForgeProvider.gitlab => 'GitLab',
      };

  String get shortLabel => switch (this) {
        ForgeProvider.gitea => 'Gitea',
        ForgeProvider.github => 'GitHub',
        ForgeProvider.gitlab => 'GitLab',
      };

  static ForgeProvider fromStorage(String? raw) {
    return switch ((raw ?? '').trim().toLowerCase()) {
      'github' => ForgeProvider.github,
      'gitlab' => ForgeProvider.gitlab,
      _ => ForgeProvider.gitea,
    };
  }
}

class ParsedSourceUrl {
  final ForgeProvider provider;
  final String baseUrl;
  final String ownerFilter;
  final String repoFilter;
  final String label;

  const ParsedSourceUrl({
    required this.provider,
    required this.baseUrl,
    this.ownerFilter = '',
    this.repoFilter = '',
    required this.label,
  });
}

class ServerConfig {
  final String id;
  final String label;
  final String baseUrl;
  final ForgeProvider provider;
  final bool allowSelfSignedTls;
  final String ownerFilter;
  final String repoFilter;
  final String topicFilter;
  final bool hasToken;
  final DateTime createdAt;

  const ServerConfig({
    required this.id,
    required this.label,
    required this.baseUrl,
    this.provider = ForgeProvider.gitea,
    this.allowSelfSignedTls = false,
    this.ownerFilter = '',
    this.repoFilter = '',
    this.topicFilter = '',
    this.hasToken = false,
    required this.createdAt,
  });

  String get normalizedBaseUrl {
    var url = baseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (provider == ForgeProvider.gitea && url.endsWith('/api/v1')) {
      url = url.substring(0, url.length - 7);
    } else if (provider == ForgeProvider.gitlab && url.endsWith('/api/v4')) {
      url = url.substring(0, url.length - 7);
    } else if (provider == ForgeProvider.github && url.endsWith('/api/v3')) {
      url = url.substring(0, url.length - 7);
    }
    return url;
  }

  String get apiBaseUrl {
    final base = normalizedBaseUrl;
    return switch (provider) {
      ForgeProvider.gitea => '$base/api/v1',
      ForgeProvider.gitlab => '$base/api/v4',
      ForgeProvider.github => isPublicGitHub ? 'https://api.github.com' : '$base/api/v3',
    };
  }

  bool get isPublicGitHub {
    final host = Uri.tryParse(normalizedBaseUrl)?.host.toLowerCase() ?? '';
    return host == 'github.com' || host == 'api.github.com' || host == 'www.github.com';
  }

  bool get isPublicGitLab {
    final host = Uri.tryParse(normalizedBaseUrl)?.host.toLowerCase() ?? '';
    return host == 'gitlab.com' || host == 'www.gitlab.com';
  }

  bool get isInsecureHttp => normalizedBaseUrl.toLowerCase().startsWith('http://');

  String get hostDisplay {
    final uri = Uri.tryParse(normalizedBaseUrl);
    if (uri == null || uri.host.isEmpty) return normalizedBaseUrl;
    if (uri.hasPort) return '${uri.host}:${uri.port}';
    return uri.host;
  }

  String get scopeDisplay {
    if (ownerFilter.isNotEmpty && repoFilter.isNotEmpty) {
      return '$ownerFilter/$repoFilter';
    }
    if (ownerFilter.isNotEmpty) return ownerFilter;
    return hostDisplay;
  }

  static ParsedSourceUrl? parseSmartUrl(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;
    final withScheme = trimmed.contains('://') ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(withScheme);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;

    final hostLower = uri.host.toLowerCase();
    final portPart = uri.hasPort ? ':${uri.port}' : '';
    final origin = '${uri.scheme}://${uri.host}$portPart';

    final segments = uri.pathSegments
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    ForgeProvider provider = ForgeProvider.gitea;
    if (hostLower == 'github.com' ||
        hostLower == 'www.github.com' ||
        hostLower == 'api.github.com') {
      provider = ForgeProvider.github;
    } else if (hostLower == 'gitlab.com' ||
        hostLower == 'www.gitlab.com' ||
        hostLower.contains('gitlab')) {
      provider = ForgeProvider.gitlab;
    }

    var owner = '';
    var repo = '';
    if (segments.isNotEmpty) {
      // Ignore API/settings paths.
      final first = segments[0];
      if (first != 'api' && first != 'explore' && first != 'users' && first != 'orgs') {
        owner = first;
        if (segments.length >= 2) {
          final second = segments[1].replaceAll(RegExp(r'\.git$'), '');
          if (second != '-' && second != 'releases' && second != 'repositories') {
            repo = second;
          }
        }
      }
    }

    final baseUrl = provider == ForgeProvider.github && hostLower.contains('github.com')
        ? 'https://github.com'
        : (provider == ForgeProvider.gitlab && hostLower.contains('gitlab.com')
            ? 'https://gitlab.com'
            : origin);

    final label = switch ((owner.isNotEmpty, repo.isNotEmpty)) {
      (true, true) => '$owner/$repo',
      (true, false) => '${provider.shortLabel}: $owner',
      _ => uri.host,
    };

    return ParsedSourceUrl(
      provider: provider,
      baseUrl: baseUrl,
      ownerFilter: owner,
      repoFilter: repo,
      label: label,
    );
  }

  ServerConfig copyWith({
    String? id,
    String? label,
    String? baseUrl,
    ForgeProvider? provider,
    bool? allowSelfSignedTls,
    String? ownerFilter,
    String? repoFilter,
    String? topicFilter,
    bool? hasToken,
    DateTime? createdAt,
  }) {
    return ServerConfig(
      id: id ?? this.id,
      label: label ?? this.label,
      baseUrl: baseUrl ?? this.baseUrl,
      provider: provider ?? this.provider,
      allowSelfSignedTls: allowSelfSignedTls ?? this.allowSelfSignedTls,
      ownerFilter: ownerFilter ?? this.ownerFilter,
      repoFilter: repoFilter ?? this.repoFilter,
      topicFilter: topicFilter ?? this.topicFilter,
      hasToken: hasToken ?? this.hasToken,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'label': label,
        'base_url': normalizedBaseUrl,
        'provider': provider.name,
        'allow_self_signed': allowSelfSignedTls ? 1 : 0,
        'owner_filter': ownerFilter.trim(),
        'repo_filter': repoFilter.trim(),
        'topic_filter': topicFilter.trim(),
        'has_token': hasToken ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
      };

  factory ServerConfig.fromMap(Map<String, Object?> map) => ServerConfig(
        id: map['id']! as String,
        label: map['label']! as String,
        baseUrl: map['base_url']! as String,
        provider: ForgeProvider.fromStorage(map['provider'] as String?),
        allowSelfSignedTls: (map['allow_self_signed'] as int? ?? 0) == 1,
        ownerFilter: (map['owner_filter'] as String? ?? '').trim(),
        repoFilter: (map['repo_filter'] as String? ?? '').trim(),
        topicFilter: (map['topic_filter'] as String? ?? '').trim(),
        hasToken: (map['has_token'] as int? ?? 0) == 1,
        createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}
