import 'package:material_ui/material_ui.dart';

import '../../core/asset_matcher.dart';
import '../../models/catalog_entry.dart';
import '../../services/store_controller.dart';
import '../widgets/app_widgets.dart';
import 'app_detail_screen.dart';

class ExploreScreen extends StatelessWidget {
  final StoreController controller;

  const ExploreScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = controller.filteredExploreEntries;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore'),
        actions: [
          if (controller.isRefreshing)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Refresh catalog',
            onPressed: controller.isRefreshing ? null : () => controller.refreshAll(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => controller.refreshAll(),
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      decoration: InputDecoration(
                        hintText: 'Search repositories...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: controller.searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () => controller.setSearchQuery(''),
                              )
                            : null,
                      ),
                      onChanged: controller.setSearchQuery,
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          FilterChip(
                            label: const Text('Show all repos'),
                            selected: controller.showAllRepos,
                            onSelected: (v) => controller.setShowAllRepos(v),
                          ),
                          if (controller.servers.length > 1) ...[
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: const Text('All servers'),
                              selected: controller.selectedServerId == null,
                              onSelected: (_) => controller.setSelectedServer(null),
                            ),
                            for (final s in controller.servers) ...[
                              const SizedBox(width: 8),
                              ChoiceChip(
                                label: Text(s.label),
                                selected: controller.selectedServerId == s.id,
                                onSelected: (_) => controller.setSelectedServer(s.id),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                    for (final warn in controller.serverWarnings.entries) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: scheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.cloud_off_rounded, size: 18, color: scheme.onErrorContainer),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Showing cached data (${warn.value})',
                                style: TextStyle(color: scheme.onErrorContainer, fontSize: 12),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (entries.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.inventory_2_outlined, size: 48, color: scheme.outline),
                        const SizedBox(height: 12),
                        Text(
                          controller.showAllRepos
                              ? 'No matching repositories found.'
                              : 'No compatible releases found for ${controller.platformInfo.displayLabel}.',
                          textAlign: TextAlign.center,
                        ),
                        if (!controller.showAllRepos) ...[
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () => controller.setShowAllRepos(true),
                            child: const Text('Show all repos'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                sliver: SliverList.separated(
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) => _CatalogCard(
                    entry: entries[index],
                    controller: controller,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CatalogCard extends StatelessWidget {
  final CatalogEntry entry;
  final StoreController controller;

  const _CatalogCard({required this.entry, required this.controller});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final preferred = entry.preferredAsset;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AppDetailScreen(
                controller: controller,
                appKey: entry.appKey,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppAvatar(entry: entry, size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.displayName,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusChip(
                          status: entry.status,
                          versionLabel: entry.latestCompatibleRelease?.tagName,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entry.summary,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (entry.server.isInsecureHttp) ...[
                              Icon(Icons.no_encryption_outlined, size: 13, color: scheme.tertiary),
                              const SizedBox(width: 3),
                            ],
                            Text(
                              '${entry.server.provider.shortLabel} · ${entry.server.label}',
                              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                        if (preferred != null)
                          Text(
                            '• ${preferred.format.shortLabel}',
                            style: TextStyle(fontSize: 11, color: scheme.primary),
                          ),
                        if (entry.repo.isArchived)
                          Text(
                            '• Archived',
                            style: TextStyle(fontSize: 11, color: scheme.error),
                          ),
                        if (entry.suggestedAndroidApp != null)
                          Text(
                            '• Possibly installed',
                            style: TextStyle(fontSize: 11, color: scheme.tertiary),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
