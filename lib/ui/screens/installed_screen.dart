import 'package:material_ui/material_ui.dart';

import '../../services/store_controller.dart';
import '../widgets/app_widgets.dart';
import 'app_detail_screen.dart';

class InstalledScreen extends StatelessWidget {
  final StoreController controller;

  const InstalledScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final installed = controller.installedEntries;
    final suggested = controller.platformInfo.isAndroid
        ? controller.catalog.where((e) => !e.isInstalled && e.suggestedAndroidApp != null).toList()
        : const [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Installed'),
        actions: [
          IconButton(
            tooltip: 'Sync installed state',
            onPressed: () => controller.refreshInstalledStateOnly(),
            icon: const Icon(Icons.sync_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (suggested.isNotEmpty) ...[
            Text(
              'Detected sideloaded apps',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(color: scheme.primary),
            ),
            const SizedBox(height: 8),
            for (final entry in suggested)
              Card(
                child: ListTile(
                  leading: AppAvatar(entry: entry, size: 40),
                  title: Text(entry.displayName),
                  subtitle: Text(
                    'Found ${entry.suggestedAndroidApp!.packageName} (${entry.suggestedAndroidApp!.versionName})',
                  ),
                  trailing: TextButton(
                    onPressed: () => controller.linkAndroidPackage(entry, entry.suggestedAndroidApp!),
                    child: const Text('Link'),
                  ),
                ),
              ),
            const SizedBox(height: 16),
          ],
          if (installed.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 64),
              child: Column(
                children: [
                  Icon(Icons.apps_outlined, size: 48, color: scheme.outline),
                  const SizedBox(height: 12),
                  const Text('No installed apps tracked yet.'),
                ],
              ),
            )
          else
            for (final entry in installed) ...[
              Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AppDetailScreen(
                        controller: controller,
                        appKey: entry.appKey,
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        AppAvatar(entry: entry, size: 46),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.displayName,
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                              Text(
                                entry.currentVersionLabel ?? 'Installed',
                                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        if (entry.hasUpdate && entry.latestCompatibleRelease != null && entry.preferredAsset != null)
                          FilledButton.tonal(
                            onPressed: () => controller.installOrUpdate(
                              entry: entry,
                              release: entry.latestCompatibleRelease!,
                              matchedAsset: entry.preferredAsset!,
                            ),
                            child: const Text('Update'),
                          )
                        else if (!entry.isSelfApp)
                          OutlinedButton(
                            onPressed: () => controller.launch(entry),
                            child: const Text('Open'),
                          ),
                        if (!entry.isSelfApp) ...[
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: 'Uninstall',
                            icon: const Icon(Icons.delete_outline_rounded),
                            onPressed: () => controller.uninstall(entry),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}
