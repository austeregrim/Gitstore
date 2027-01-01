import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/markdown_preprocessor.dart';
import '../../models/catalog_entry.dart';
import '../../models/gitstore_manifest.dart';

/// Renders Gitea/GitHub/GitLab Markdown with explicit theming derived from
/// `package:material_ui/material_ui.dart` (since `flutter_markdown_plus` reads
/// `package:flutter/material.dart`'s Theme), relative image resolution, and HTML
/// `<img>` preprocessing.
class GitstoreMarkdown extends StatelessWidget {
  final String data;
  final CatalogEntry entry;

  const GitstoreMarkdown({
    super.key,
    required this.data,
    required this.entry,
  });

  String? _resolveRelativeUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return GitstoreManifest.resolveAssetUrl(
      pathOrUrl: trimmed,
      apiBaseUrl: entry.server.apiBaseUrl,
      repoFullName: entry.repo.fullName,
      defaultBranch: entry.repo.defaultBranch,
      provider: entry.server.provider,
      baseUrl: entry.server.normalizedBaseUrl,
    );
  }

  Future<void> _openLink(String? href) async {
    if (href == null || href.trim().isEmpty) return;
    final trimmed = href.trim();
    Uri? uri;
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('mailto:')) {
      uri = Uri.tryParse(trimmed);
    } else if (entry.repo.htmlUrl.isNotEmpty) {
      final base = entry.repo.htmlUrl.replaceAll(RegExp(r'/+$'), '');
      final rel = trimmed.replaceFirst(RegExp(r'^/+'), '');
      uri = Uri.tryParse('$base/src/branch/${entry.repo.defaultBranch}/$rel');
    }
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final baseColor = scheme.onSurface;
    final mutedColor = scheme.onSurfaceVariant;
    final borderColor = scheme.outlineVariant;

    final styleSheet = MarkdownStyleSheet(
      p: (textTheme.bodyMedium ?? const TextStyle()).copyWith(
        color: baseColor,
        height: 1.45,
      ),
      h1: (textTheme.headlineSmall ?? const TextStyle()).copyWith(
        color: baseColor,
        fontWeight: FontWeight.bold,
      ),
      h2: (textTheme.titleLarge ?? const TextStyle()).copyWith(
        color: baseColor,
        fontWeight: FontWeight.bold,
      ),
      h3: (textTheme.titleMedium ?? const TextStyle()).copyWith(
        color: baseColor,
        fontWeight: FontWeight.w600,
      ),
      h4: (textTheme.titleSmall ?? const TextStyle()).copyWith(
        color: baseColor,
        fontWeight: FontWeight.w600,
      ),
      h5: (textTheme.bodyLarge ?? const TextStyle()).copyWith(
        color: baseColor,
        fontWeight: FontWeight.w600,
      ),
      h6: (textTheme.bodyMedium ?? const TextStyle()).copyWith(
        color: mutedColor,
        fontWeight: FontWeight.w600,
      ),
      strong: TextStyle(color: baseColor, fontWeight: FontWeight.bold),
      em: TextStyle(color: baseColor, fontStyle: FontStyle.italic),
      del: TextStyle(color: mutedColor, decoration: TextDecoration.lineThrough),
      a: TextStyle(
        color: scheme.primary,
        decoration: TextDecoration.underline,
        decorationColor: scheme.primary,
      ),
      listBullet: (textTheme.bodyMedium ?? const TextStyle()).copyWith(
        color: baseColor,
      ),
      code: TextStyle(
        color: scheme.onSurface,
        backgroundColor: scheme.surfaceContainerHighest,
        fontFamily: 'monospace',
        fontSize: 13,
      ),
      codeblockPadding: const EdgeInsets.all(12),
      codeblockDecoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor.withValues(alpha: 0.6)),
      ),
      blockquote: (textTheme.bodyMedium ?? const TextStyle()).copyWith(
        color: mutedColor,
        fontStyle: FontStyle.italic,
      ),
      blockquotePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      blockquoteDecoration: BoxDecoration(
        border: Border(left: BorderSide(color: scheme.primary, width: 3)),
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      ),
      tableHead: (textTheme.bodyMedium ?? const TextStyle()).copyWith(
        color: baseColor,
        fontWeight: FontWeight.bold,
      ),
      tableBody: (textTheme.bodyMedium ?? const TextStyle()).copyWith(
        color: baseColor,
      ),
      tableBorder: TableBorder.all(color: borderColor, width: 1),
      tableCellsPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: borderColor, width: 1)),
      ),
    );

    final processed = preprocessMarkdown(data);

    return MarkdownBody(
      data: processed,
      selectable: true,
      styleSheet: styleSheet,
      onTapLink: (_, href, _) => _openLink(href),
      imageBuilder: (uri, title, alt) {
        final resolved = _resolveRelativeUrl(uri.toString());
        if (resolved == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.network(
              resolved,
              fit: BoxFit.contain,
              loadingBuilder: (_, child, progress) {
                if (progress == null) return child;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      value: progress.expectedTotalBytes != null
                          ? progress.cumulativeBytesLoaded /
                              progress.expectedTotalBytes!
                          : null,
                    ),
                  ),
                );
              },
              errorBuilder: (_, _, _) => Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.broken_image_outlined, size: 16, color: mutedColor),
                    if (alt != null && alt.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          alt,
                          style: TextStyle(color: mutedColor, fontSize: 12),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
