import 'server_config.dart';

class AndroidManifestConfig {
  final String? packageId;
  final String? assetPattern;

  const AndroidManifestConfig({
    this.packageId,
    this.assetPattern,
  });

  factory AndroidManifestConfig.fromJson(Map<String, dynamic> json) =>
      AndroidManifestConfig(
        packageId: _nonEmpty(json['packageId']),
        assetPattern: _nonEmpty(json['assetPattern']),
      );

  Map<String, dynamic> toJson() => {
        if (packageId != null) 'packageId': packageId,
        if (assetPattern != null) 'assetPattern': assetPattern,
      };
}

class LinuxManifestConfig {
  final String? executable;
  final String? desktopName;
  final List<String> categories;
  final String? assetPattern;

  const LinuxManifestConfig({
    this.executable,
    this.desktopName,
    this.categories = const [],
    this.assetPattern,
  });

  factory LinuxManifestConfig.fromJson(Map<String, dynamic> json) =>
      LinuxManifestConfig(
        executable: _nonEmpty(json['executable']),
        desktopName: _nonEmpty(json['desktopName']),
        categories: json['categories'] is List
            ? (json['categories'] as List).map((e) => e.toString()).toList()
            : const [],
        assetPattern: _nonEmpty(json['assetPattern']),
      );

  Map<String, dynamic> toJson() => {
        if (executable != null) 'executable': executable,
        if (desktopName != null) 'desktopName': desktopName,
        if (categories.isNotEmpty) 'categories': categories,
        if (assetPattern != null) 'assetPattern': assetPattern,
      };
}

class GitstoreManifest {
  final String? name;
  final String? summary;
  final String? icon;
  final List<String> screenshots;
  final List<String> categories;
  final AndroidManifestConfig? android;
  final LinuxManifestConfig? linux;

  const GitstoreManifest({
    this.name,
    this.summary,
    this.icon,
    this.screenshots = const [],
    this.categories = const [],
    this.android,
    this.linux,
  });

  factory GitstoreManifest.fromJson(Map<String, dynamic> json) =>
      GitstoreManifest(
        name: _nonEmpty(json['name']),
        summary: _nonEmpty(json['summary']),
        icon: _nonEmpty(json['icon']),
        screenshots: json['screenshots'] is List
            ? (json['screenshots'] as List)
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList()
            : const [],
        categories: json['categories'] is List
            ? (json['categories'] as List)
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList()
            : const [],
        android: json['android'] is Map<String, dynamic>
            ? AndroidManifestConfig.fromJson(
                json['android'] as Map<String, dynamic>)
            : null,
        linux: json['linux'] is Map<String, dynamic>
            ? LinuxManifestConfig.fromJson(
                json['linux'] as Map<String, dynamic>)
            : null,
      );

  Map<String, dynamic> toJson() => {
        if (name != null) 'name': name,
        if (summary != null) 'summary': summary,
        if (icon != null) 'icon': icon,
        if (screenshots.isNotEmpty) 'screenshots': screenshots,
        if (categories.isNotEmpty) 'categories': categories,
        if (android != null) 'android': android!.toJson(),
        if (linux != null) 'linux': linux!.toJson(),
      };

  static String? resolveAssetUrl({
    required String? pathOrUrl,
    required String apiBaseUrl,
    required String repoFullName,
    required String defaultBranch,
    ForgeProvider provider = ForgeProvider.gitea,
    String? baseUrl,
  }) {
    final value = pathOrUrl?.trim();
    if (value == null || value.isEmpty) return null;
    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }
    var cleaned = value;
    while (cleaned.startsWith('/')) {
      cleaned = cleaned.substring(1);
    }
    final encodedPath = cleaned.split('/').map(Uri.encodeComponent).join('/');
    switch (provider) {
      case ForgeProvider.github:
        final host = Uri.tryParse(baseUrl ?? '')?.host.toLowerCase() ?? 'github.com';
        if (host == 'github.com' || host == 'api.github.com' || host == 'www.github.com') {
          return 'https://raw.githubusercontent.com/$repoFullName/${Uri.encodeComponent(defaultBranch)}/$encodedPath';
        }
        final trimmedBase = (baseUrl ?? '').replaceAll(RegExp(r'/+$'), '');
        return '$trimmedBase/$repoFullName/raw/${Uri.encodeComponent(defaultBranch)}/$encodedPath';
      case ForgeProvider.gitlab:
        final projectId = Uri.encodeComponent(repoFullName);
        final filePath = Uri.encodeComponent(cleaned);
        return '$apiBaseUrl/projects/$projectId/repository/files/$filePath/raw?ref=${Uri.encodeQueryComponent(defaultBranch)}';
      case ForgeProvider.gitea:
        return '$apiBaseUrl/repos/$repoFullName/raw/$encodedPath?ref=${Uri.encodeQueryComponent(defaultBranch)}';
    }
  }
}

String? _nonEmpty(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}
