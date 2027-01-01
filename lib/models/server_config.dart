class ServerConfig {
  final String id;
  final String label;
  final String baseUrl;
  final bool allowSelfSignedTls;
  final String ownerFilter;
  final String topicFilter;
  final bool hasToken;
  final DateTime createdAt;

  const ServerConfig({
    required this.id,
    required this.label,
    required this.baseUrl,
    this.allowSelfSignedTls = false,
    this.ownerFilter = '',
    this.topicFilter = '',
    this.hasToken = false,
    required this.createdAt,
  });

  String get normalizedBaseUrl {
    var url = baseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (url.endsWith('/api/v1')) {
      url = url.substring(0, url.length - 7);
    }
    return url;
  }

  String get apiBaseUrl => '$normalizedBaseUrl/api/v1';

  bool get isInsecureHttp => normalizedBaseUrl.toLowerCase().startsWith('http://');

  String get hostDisplay {
    final uri = Uri.tryParse(normalizedBaseUrl);
    if (uri == null || uri.host.isEmpty) return normalizedBaseUrl;
    if (uri.hasPort) return '${uri.host}:${uri.port}';
    return uri.host;
  }

  ServerConfig copyWith({
    String? id,
    String? label,
    String? baseUrl,
    bool? allowSelfSignedTls,
    String? ownerFilter,
    String? topicFilter,
    bool? hasToken,
    DateTime? createdAt,
  }) {
    return ServerConfig(
      id: id ?? this.id,
      label: label ?? this.label,
      baseUrl: baseUrl ?? this.baseUrl,
      allowSelfSignedTls: allowSelfSignedTls ?? this.allowSelfSignedTls,
      ownerFilter: ownerFilter ?? this.ownerFilter,
      topicFilter: topicFilter ?? this.topicFilter,
      hasToken: hasToken ?? this.hasToken,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'label': label,
        'base_url': normalizedBaseUrl,
        'allow_self_signed': allowSelfSignedTls ? 1 : 0,
        'owner_filter': ownerFilter.trim(),
        'topic_filter': topicFilter.trim(),
        'has_token': hasToken ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
      };

  factory ServerConfig.fromMap(Map<String, Object?> map) => ServerConfig(
        id: map['id']! as String,
        label: map['label']! as String,
        baseUrl: map['base_url']! as String,
        allowSelfSignedTls: (map['allow_self_signed'] as int? ?? 0) == 1,
        ownerFilter: (map['owner_filter'] as String? ?? '').trim(),
        topicFilter: (map['topic_filter'] as String? ?? '').trim(),
        hasToken: (map['has_token'] as int? ?? 0) == 1,
        createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}
