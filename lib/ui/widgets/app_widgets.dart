import 'package:material_ui/material_ui.dart';

import '../../models/catalog_entry.dart';

String formatBytes(int bytes) {
  if (bytes <= 0) return '—';
  const units = ['B', 'KB', 'MB', 'GB'];
  var val = bytes.toDouble();
  var idx = 0;
  while (val >= 1024 && idx < units.length - 1) {
    val /= 1024;
    idx++;
  }
  return '${val >= 10 || idx == 0 ? val.toStringAsFixed(0) : val.toStringAsFixed(1)} ${units[idx]}';
}

class AppAvatar extends StatelessWidget {
  final CatalogEntry entry;
  final double size;

  const AppAvatar({super.key, required this.entry, this.size = 48});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final url = entry.iconUrl;
    final initials = entry.displayName.isNotEmpty
        ? entry.displayName.substring(0, entry.displayName.length >= 2 ? 2 : 1).toUpperCase()
        : '?';
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(size * 0.25),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.36,
        ),
      ),
    );
    if (url == null || url.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.25),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  final InstallStatus status;
  final String? versionLabel;

  const StatusChip({super.key, required this.status, this.versionLabel});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, bg, fg, icon) = switch (status) {
      InstallStatus.updateAvailable => (
          'Update',
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
          Icons.system_update_alt_rounded,
        ),
      InstallStatus.installed => (
          'Installed',
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
          Icons.check_circle_outline_rounded,
        ),
      InstallStatus.notInstalled => (
          versionLabel ?? 'Install',
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
          Icons.download_rounded,
        ),
      InstallStatus.incompatible => (
          'Other OS',
          scheme.surfaceContainerHighest,
          scheme.onSurfaceVariant,
          Icons.block_rounded,
        ),
      InstallStatus.noReleases => (
          'No release',
          scheme.surfaceContainerHighest,
          scheme.onSurfaceVariant,
          Icons.hourglass_empty_rounded,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
