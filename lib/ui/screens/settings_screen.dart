import 'package:material_ui/material_ui.dart';

import '../../models/server_config.dart';
import '../../services/store_controller.dart';
import '../widgets/server_form_card.dart';

class SettingsScreen extends StatelessWidget {
  final StoreController controller;

  const SettingsScreen({super.key, required this.controller});

  Future<void> _openServerSheet(BuildContext context, {ServerConfig? existing}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                existing == null ? 'Add Git Source' : 'Edit Source',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              ServerFormCard(
                controller: controller,
                existing: existing,
                onSaved: () => Navigator.pop(ctx),
                onCancel: () => Navigator.pop(ctx),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Servers')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Text('Git Sources', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              FilledButton.tonalIcon(
                onPressed: () => _openServerSheet(context),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final server in controller.servers) ...[
            Card(
              child: ListTile(
                leading: Icon(
                  server.isInsecureHttp ? Icons.no_encryption_outlined : Icons.lock_outline_rounded,
                  color: server.isInsecureHttp ? scheme.tertiary : scheme.primary,
                ),
                title: Text(server.label),
                subtitle: Text(
                  '${server.provider.shortLabel} • ${server.scopeDisplay}${server.hasToken ? ' • Token saved' : ''}${server.isInsecureHttp ? ' • HTTP' : ''}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Edit server',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _openServerSheet(context, existing: server),
                    ),
                    IconButton(
                      tooltip: 'Remove server',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text('Remove ${server.label}?'),
                            content: const Text('Cached catalog entries for this server will be deleted.'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
                            ],
                          ),
                        );
                        if (confirm == true) {
                          await controller.deleteServer(server.id);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 16),
          Text('Appearance & Catalog', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.brightness_6_outlined),
                  title: const Text('Theme'),
                  trailing: SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(value: ThemeMode.system, label: Text('Auto')),
                      ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                      ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                    ],
                    selected: {controller.themeMode},
                    onSelectionChanged: (s) => controller.setThemeMode(s.first),
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.filter_alt_off_outlined),
                  title: const Text('Show all repos by default'),
                  subtitle: const Text('Include archived, empty, and other-OS repositories'),
                  value: controller.showAllRepos,
                  onChanged: controller.setShowAllRepos,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.cleaning_services_outlined),
                  title: const Text('Clear catalog cache'),
                  subtitle: const Text('Re-fetch repositories and releases from servers'),
                  onTap: () => controller.clearCache(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('About', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset('assets/icons/gitstore_icon.png', width: 32, height: 32),
                  ),
                  title: Text('Gitstore v${controller.currentVersionName}'),
                  subtitle: Text(controller.platformInfo.displayLabel),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.update_rounded),
                  title: const Text('Check for updates'),
                  onTap: () async {
                    await controller.refreshAll();
                    if (!context.mounted) return;
                    final self = controller.selfUpdateEntry;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          self != null
                              ? 'Update available: ${self.latestCompatibleRelease!.tagName}'
                              : 'Gitstore is up to date.',
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
