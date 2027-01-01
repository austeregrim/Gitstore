class GiteaRepo {
  final int id;
  final String owner;
  final String name;
  final String fullName;
  final String description;
  final bool isPrivate;
  final bool isFork;
  final bool isArchived;
  final bool isEmpty;
  final String avatarUrl;
  final String htmlUrl;
  final String defaultBranch;
  final int starsCount;
  final List<String> topics;
  final DateTime? updatedAt;

  const GiteaRepo({
    required this.id,
    required this.owner,
    required this.name,
    required this.fullName,
    required this.description,
    required this.isPrivate,
    required this.isFork,
    required this.isArchived,
    required this.isEmpty,
    required this.avatarUrl,
    required this.htmlUrl,
    required this.defaultBranch,
    this.starsCount = 0,
    this.topics = const [],
    this.updatedAt,
  });

  factory GiteaRepo.fromJson(Map<String, dynamic> json) {
    final ownerMap = json['owner'] is Map<String, dynamic>
        ? json['owner'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final ownerLogin = (ownerMap['login'] ?? ownerMap['username'] ?? '').toString();
    final repoName = (json['name'] ?? '').toString();
    final full = (json['full_name'] ?? '$ownerLogin/$repoName').toString();
    final rawTopics = json['topics'];
    final topics = rawTopics is List
        ? rawTopics.map((e) => e.toString().toLowerCase()).toList()
        : const <String>[];
    return GiteaRepo(
      id: (json['id'] as num?)?.toInt() ?? 0,
      owner: ownerLogin,
      name: repoName,
      fullName: full,
      description: (json['description'] ?? '').toString(),
      isPrivate: json['private'] == true,
      isFork: json['fork'] == true,
      isArchived: json['archived'] == true,
      isEmpty: json['empty'] == true,
      avatarUrl: (json['avatar_url'] ?? '').toString(),
      htmlUrl: (json['html_url'] ?? '').toString(),
      defaultBranch: ((json['default_branch'] ?? 'main').toString()).isEmpty
          ? 'main'
          : json['default_branch'].toString(),
      starsCount: (json['stars_count'] as num?)?.toInt() ?? 0,
      topics: topics,
      updatedAt: DateTime.tryParse((json['updated_at'] ?? '').toString()),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'owner': {'login': owner},
        'name': name,
        'full_name': fullName,
        'description': description,
        'private': isPrivate,
        'fork': isFork,
        'archived': isArchived,
        'empty': isEmpty,
        'avatar_url': avatarUrl,
        'html_url': htmlUrl,
        'default_branch': defaultBranch,
        'stars_count': starsCount,
        'topics': topics,
        'updated_at': updatedAt?.toIso8601String(),
      };
}

class GiteaAsset {
  final int id;
  final String name;
  final int size;
  final int downloadCount;
  final String downloadUrl;

  const GiteaAsset({
    required this.id,
    required this.name,
    required this.size,
    required this.downloadCount,
    required this.downloadUrl,
  });

  factory GiteaAsset.fromJson(Map<String, dynamic> json) => GiteaAsset(
        id: (json['id'] as num?)?.toInt() ?? 0,
        name: (json['name'] ?? '').toString(),
        size: (json['size'] as num?)?.toInt() ?? 0,
        downloadCount: (json['download_count'] as num?)?.toInt() ?? 0,
        downloadUrl: (json['browser_download_url'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'size': size,
        'download_count': downloadCount,
        'browser_download_url': downloadUrl,
      };
}

class GiteaRelease {
  final int id;
  final String tagName;
  final String name;
  final String body;
  final bool isPrerelease;
  final bool isDraft;
  final DateTime? publishedAt;
  final String htmlUrl;
  final List<GiteaAsset> assets;

  const GiteaRelease({
    required this.id,
    required this.tagName,
    required this.name,
    required this.body,
    required this.isPrerelease,
    required this.isDraft,
    required this.publishedAt,
    required this.htmlUrl,
    required this.assets,
  });

  String get displayTitle => name.trim().isNotEmpty ? name.trim() : tagName;

  factory GiteaRelease.fromJson(Map<String, dynamic> json) {
    final rawAssets = json['assets'];
    final assets = rawAssets is List
        ? rawAssets
            .whereType<Map<String, dynamic>>()
            .map(GiteaAsset.fromJson)
            .toList()
        : const <GiteaAsset>[];
    return GiteaRelease(
      id: (json['id'] as num?)?.toInt() ?? 0,
      tagName: (json['tag_name'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      isPrerelease: json['prerelease'] == true,
      isDraft: json['draft'] == true,
      publishedAt: DateTime.tryParse((json['published_at'] ?? '').toString()),
      htmlUrl: (json['html_url'] ?? '').toString(),
      assets: assets,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'tag_name': tagName,
        'name': name,
        'body': body,
        'prerelease': isPrerelease,
        'draft': isDraft,
        'published_at': publishedAt?.toIso8601String(),
        'html_url': htmlUrl,
        'assets': assets.map((a) => a.toJson()).toList(),
      };
}
