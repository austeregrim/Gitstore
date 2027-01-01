import 'package:material_ui/material_ui.dart';

import '../../services/store_controller.dart';
import '../widgets/app_widgets.dart';
import 'app_detail_screen.dart';

class UpdatesScreen extends StatelessWidget {
  final StoreController controller;

  const UpdatesScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final updates = controller.updateEntries;
    final selfUpdate = controller.selfUpdateEntry;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Updates'),
        actions: [
          if (updates.length > 1)
            TextButton.icon(
              onPressed: () async {
                for (final entry in updates) {
                  if (entry.latestCompatibleRelease != null && entry.preferredAsset != null) {
                    await controller.installOrUpdate(
                      entry: entry,
                      release: entry.latestCompatibleRelease!,
                      matchedAsset: entry.preferredAsset!,
                    );
                  }
                }
              },
              icon: const Icon(Icons.download_for_offline_outlined),
              label: const Text('Update All'),
            ),
          IconButton(
            tooltip: 'Check for updates',
            onPressed: controller.isRefreshing ? null : () => controller.refreshAll(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => controller.refreshAll(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (selfUpdate != null) ...[
              Card(
                color: scheme.tertiaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.upgrade_rounded, color: scheme.onTertiaryContainer),
                          const SizedBox(width: 8),
                          Text(
                            'Gitstore Update Available',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: scheme.onTertiaryContainer,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${controller.currentVersionName} → ${selfUpdate.latestCompatibleRelease!.tagName}',
                        style: TextStyle(color: scheme.onTertiaryContainer),
                      ),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: selfUpdate.preferredAsset == null
                            ? null
                            : () => controller.installOrUpdate(
                                  entry: selfUpdate,
                                  release: selfUpdate.latestCompatibleRelease!,
                                  matchedAsset: selfUpdate.preferredAsset!,
                                ),
                        child: const Text('Update Gitstore'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (updates.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 72),
                child: Column(
                  children: [
                    Icon(Icons.check_circle_outline_rounded, size: 52, color: scheme.primary),
                    const SizedBox(height: 12),
                    Text(
                      'Everything is up to date',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Pull to refresh to check your Gitea servers.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              )
            else
              for (final entry in updates)
                if (selfUpdate == null || entry.appKey != selfUpdate.appKey) ...[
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
                                    '${entry.currentVersionLabel ?? '?'} → ${entry.latestCompatibleRelease?.tagName ?? '?'}',
                                    style: TextStyle(fontSize: 12, color: scheme.primary),
                                  ),
                                ],
                              ),
                            ),
                            FilledButton(
                              onPressed: (entry.latestCompatibleRelease == null || entry.preferredAsset == null)
                                  ? null
                                  : () => controller.installOrUpdate(
                                        entry: entry,
                                        release: entry.latestCompatibleRelease!,
                                        matchedAsset: entry.preferredAsset!,
                                      ),
                              child: const Text('Update'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
          ],
        ),
      ),
    );
  }
}
