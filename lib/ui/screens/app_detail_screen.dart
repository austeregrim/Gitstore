import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/asset_matcher.dart';
import '../../models/catalog_entry.dart';
import '../../models/gitea_repo.dart';
import '../../services/android_installer.dart';
import '../../services/store_controller.dart';
import '../widgets/app_widgets.dart';
import '../widgets/gitstore_markdown.dart';

class AppDetailScreen extends StatefulWidget {
  final StoreController controller;
  final String appKey;

  const AppDetailScreen({
    super.key,
    required this.controller,
    required this.appKey,
  });

  @override
  State<AppDetailScreen> createState() => _AppDetailScreenState();
}

class _AppDetailScreenState extends State<AppDetailScreen> {
  String? _readme;
  bool _loadingReadme = false;
  bool _readmeExpanded = false;
  String? _selectedAssetName;

  CatalogEntry? _currentEntry() {
    for (final e in widget.controller.catalog) {
      if (e.appKey == widget.appKey) return e;
    }
    return null;
  }

  Future<void> _toggleReadme(CatalogEntry entry) async {
    setState(() => _readmeExpanded = !_readmeExpanded);
    if (_readmeExpanded && _readme == null && !_loadingReadme) {
      setState(() => _loadingReadme = true);
      final text = await widget.controller.loadReadme(entry);
      if (!mounted) return;
      setState(() {
        _readme = text ?? 'No README found.';
        _loadingReadme = false;
      });
    }
  }

  Future<void> _runInstall(
    CatalogEntry entry,
    GiteaRelease release,
    MatchedAsset asset,
  ) async {
    if (asset.requiresReboot && mounted) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reboot Required'),
          content: const Text(
            'This system uses an immutable OSTree base. Installing this .rpm via rpm-ostree requires a reboot before the app becomes available.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Continue')),
          ],
        ),
      );
      if (proceed != true) return;
    }

    final result = await widget.controller.installOrUpdate(
      entry: entry,
      release: release,
      matchedAsset: asset,
    );
    if (!mounted) return;

    final conflict = result.androidConflict;
    if (conflict != null) {
      if (conflict.outcome == AndroidInstallOutcome.needsUnknownSourcesPermission) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Install Permission Needed'),
            content: Text(result.message),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Later')),
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  widget.controller.androidInstaller.openUnknownSourcesSettings();
                },
                child: const Text('Open Settings'),
              ),
            ],
          ),
        );
        return;
      }
      if (conflict.outcome == AndroidInstallOutcome.signatureMismatch ||
          conflict.outcome == AndroidInstallOutcome.downgradeBlocked) {
        final existingPkg = conflict.existingInfo?.packageName;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              conflict.outcome == AndroidInstallOutcome.signatureMismatch
                  ? 'Signature Mismatch'
                  : 'Downgrade Blocked',
            ),
            content: Text(result.message),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              if (existingPkg != null)
                FilledButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.controller.androidInstaller.uninstallPackage(existingPkg);
                  },
                  child: const Text('Uninstall Existing'),
                ),
            ],
          ),
        );
        return;
      }
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result.message)),
    );
  }

  Future<void> _showLinkPicker(CatalogEntry entry) async {
    final apps = widget.controller.androidInstalledApps
        .where((a) => !a.isSystemApp)
        .toList()
      ..sort((a, b) => a.appName.toLowerCase().compareTo(b.appName.toLowerCase()));
    final chosen = await showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (_, scrollCtrl) => Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Link installed Android app', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            Expanded(
              child: ListView.builder(
                controller: scrollCtrl,
                itemCount: apps.length,
                itemBuilder: (_, i) {
                  final a = apps[i];
                  return ListTile(
                    title: Text(a.appName),
                    subtitle: Text('${a.packageName} • ${a.versionName}'),
                    onTap: () => Navigator.pop(ctx, a),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (chosen != null) {
      await widget.controller.linkAndroidPackage(entry, chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final entry = _currentEntry();
        if (entry == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('App not found')),
          );
        }

        final scheme = Theme.of(context).colorScheme;
        final release = entry.latestCompatibleRelease;
        final assets = entry.matchedAssets;
        MatchedAsset? selectedAsset;
        if (assets.isNotEmpty) {
          selectedAsset = assets.firstWhere(
            (a) => a.asset.name == _selectedAssetName,
            orElse: () => assets.first,
          );
        }
        final transfer = widget.controller.transfers[entry.appKey];
        final isBusy = transfer != null &&
            (transfer.phase == TransferPhase.downloading ||
                transfer.phase == TransferPhase.verifying ||
                transfer.phase == TransferPhase.installing);

        return Scaffold(
          appBar: AppBar(
            title: Text(entry.displayName),
            actions: [
              if (entry.repo.htmlUrl.isNotEmpty)
                IconButton(
                  tooltip: 'Open in browser',
                  icon: const Icon(Icons.open_in_new_rounded),
                  onPressed: () => launchUrl(
                    Uri.parse(entry.repo.htmlUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Header
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppAvatar(entry: entry, size: 68),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.displayName,
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${entry.repo.fullName} • ${entry.server.label}',
                          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            StatusChip(
                              status: entry.status,
                              versionLabel: release?.tagName,
                            ),
                            if (entry.currentVersionLabel != null)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text('Installed: ${entry.currentVersionLabel}'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(entry.summary),
              const SizedBox(height: 16),

              // Primary actions
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (release != null && selectedAsset != null)
                    FilledButton.icon(
                      onPressed: isBusy ? null : () => _runInstall(entry, release, selectedAsset!),
                      icon: Icon(entry.hasUpdate
                          ? Icons.system_update_alt_rounded
                          : (entry.isInstalled ? Icons.refresh_rounded : Icons.download_rounded)),
                      label: Text(
                        entry.hasUpdate
                            ? 'Update to ${release.tagName}'
                            : (entry.isInstalled
                                ? 'Reinstall ${release.tagName}'
                                : 'Install ${release.tagName}'),
                      ),
                    ),
                  if (entry.isInstalled && !entry.isSelfApp)
                    OutlinedButton.icon(
                      onPressed: () => widget.controller.launch(entry),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Open'),
                    ),
                  if (entry.isInstalled && !entry.isSelfApp)
                    OutlinedButton.icon(
                      onPressed: () => widget.controller.uninstall(entry),
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Uninstall'),
                    ),
                  if (widget.controller.platformInfo.isAndroid && !entry.isInstalled)
                    TextButton.icon(
                      onPressed: () => _showLinkPicker(entry),
                      icon: const Icon(Icons.link_rounded),
                      label: const Text('Link installed app'),
                    ),
                ],
              ),

              if (entry.suggestedAndroidApp != null && !entry.isInstalled) ...[
                const SizedBox(height: 12),
                Card(
                  color: scheme.secondaryContainer,
                  child: ListTile(
                    leading: Icon(Icons.lightbulb_outline_rounded, color: scheme.onSecondaryContainer),
                    title: Text(
                      'Detected ${entry.suggestedAndroidApp!.appName}',
                      style: TextStyle(color: scheme.onSecondaryContainer),
                    ),
                    subtitle: Text(
                      entry.suggestedAndroidApp!.packageName,
                      style: TextStyle(color: scheme.onSecondaryContainer),
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: () => widget.controller
                          .linkAndroidPackage(entry, entry.suggestedAndroidApp!),
                      child: const Text('Link'),
                    ),
                  ),
                ),
              ],

              // Active transfer progress & checksum badge
              if (transfer != null) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(transfer.message, style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (isBusy) ...[
                          const SizedBox(height: 8),
                          LinearProgressIndicator(value: transfer.progress),
                        ],
                        if (transfer.checksumNote != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                transfer.checksumVerified == true
                                    ? Icons.verified_user_rounded
                                    : (transfer.checksumVerified == false
                                        ? Icons.gpp_bad_rounded
                                        : Icons.shield_outlined),
                                size: 16,
                                color: transfer.checksumVerified == true
                                    ? scheme.primary
                                    : (transfer.checksumVerified == false
                                        ? scheme.error
                                        : scheme.onSurfaceVariant),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  transfer.checksumNote!,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],

              // Asset selector
              if (assets.isNotEmpty) ...[
                const SizedBox(height: 12),
                Card(
                  child: ExpansionTile(
                    title: Text('Package: ${selectedAsset!.asset.name}'),
                    subtitle: Text(
                      '${selectedAsset.format.shortLabel} • ${formatBytes(selectedAsset.asset.size)} • ${selectedAsset.reason}',
                    ),
                    children: [
                      for (final a in assets)
                        ListTile(
                          leading: Icon(
                            a.asset.name == selectedAsset.asset.name
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                          ),
                          title: Text(a.asset.name),
                          subtitle: Text('${a.format.shortLabel} • ${formatBytes(a.asset.size)} • ${a.reason}'),
                          onTap: () => setState(() => _selectedAssetName = a.asset.name),
                        ),
                    ],
                  ),
                ),
              ],

              // Pre-release toggle
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Include pre-releases'),
                subtitle: const Text('Show beta, alpha, and RC builds for this app'),
                value: entry.includePrereleases,
                onChanged: (_) => widget.controller.togglePrereleases(entry),
              ),

              // Screenshots from gitstore.json
              if (entry.screenshotUrls.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('Screenshots', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                SizedBox(
                  height: 200,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: entry.screenshotUrls.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (_, i) => ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        entry.screenshotUrls[i],
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox(width: 120),
                      ),
                    ),
                  ),
                ),
              ],

              // Release Notes
              if (release != null && release.body.trim().isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'What\'s new in ${release.tagName}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: GitstoreMarkdown(data: release.body, entry: entry),
                  ),
                ),
              ],

              // Expandable README
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: const Text('README'),
                      trailing: Icon(_readmeExpanded ? Icons.expand_less : Icons.expand_more),
                      onTap: () => _toggleReadme(entry),
                    ),
                    if (_readmeExpanded)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: _loadingReadme
                            ? const CircularProgressIndicator()
                            : GitstoreMarkdown(data: _readme ?? '', entry: entry),
                      ),
                  ],
                ),
              ),

              // Versions history (for older releases / rollback)
              if (entry.releases.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('Versions', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                for (final rel in entry.releases)
                  Builder(
                    builder: (_) {
                      final relMatched = matchAssets(
                        rel.assets,
                        widget.controller.platformInfo,
                        manifest: entry.manifest,
                      );
                      return Card(
                        child: ListTile(
                          title: Row(
                            children: [
                              Text(rel.tagName, style: const TextStyle(fontWeight: FontWeight.w600)),
                              if (rel.isPrerelease) ...[
                                const SizedBox(width: 6),
                                const Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text('Pre-release', style: TextStyle(fontSize: 10)),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Text(
                            relMatched.isNotEmpty
                                ? '${relMatched.first.asset.name} (${formatBytes(relMatched.first.asset.size)})'
                                : 'No compatible asset for this device',
                          ),
                          trailing: relMatched.isNotEmpty
                              ? TextButton(
                                  onPressed: isBusy
                                      ? null
                                      : () => _runInstall(entry, rel, relMatched.first),
                                  child: const Text('Install'),
                                )
                              : null,
                        ),
                      );
                    },
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}
