import 'package:material_ui/material_ui.dart';

import '../../services/store_controller.dart';
import 'explore_screen.dart';
import 'installed_screen.dart';
import 'settings_screen.dart';
import 'updates_screen.dart';

class HomeShell extends StatefulWidget {
  final StoreController controller;

  const HomeShell({super.key, required this.controller});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Android external PackageInstaller doesn't return install success directly;
      // re-poll live installed packages when user returns to Gitstore.
      widget.controller.refreshInstalledStateOnly();
    }
  }

  @override
  Widget build(BuildContext context) {
    final updateCount = widget.controller.updateEntries.length;
    final pages = [
      ExploreScreen(controller: widget.controller),
      InstalledScreen(controller: widget.controller),
      UpdatesScreen(controller: widget.controller),
      SettingsScreen(controller: widget.controller),
    ];

    Widget updatesIcon(IconData icon) {
      if (updateCount == 0) return Icon(icon);
      return Badge.count(count: updateCount, child: Icon(icon));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        if (wide) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: (i) => setState(() => _selectedIndex = i),
                  labelType: NavigationRailLabelType.all,
                  leading: Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset(
                        'assets/icons/gitstore_icon.png',
                        width: 36,
                        height: 36,
                      ),
                    ),
                  ),
                  destinations: [
                    const NavigationRailDestination(
                      icon: Icon(Icons.explore_outlined),
                      selectedIcon: Icon(Icons.explore),
                      label: Text('Explore'),
                    ),
                    const NavigationRailDestination(
                      icon: Icon(Icons.apps_outlined),
                      selectedIcon: Icon(Icons.apps),
                      label: Text('Installed'),
                    ),
                    NavigationRailDestination(
                      icon: updatesIcon(Icons.system_update_alt_outlined),
                      selectedIcon: updatesIcon(Icons.system_update_alt),
                      label: const Text('Updates'),
                    ),
                    const NavigationRailDestination(
                      icon: Icon(Icons.settings_outlined),
                      selectedIcon: Icon(Icons.settings),
                      label: Text('Settings'),
                    ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: pages[_selectedIndex]),
              ],
            ),
          );
        }

        return Scaffold(
          body: pages[_selectedIndex],
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (i) => setState(() => _selectedIndex = i),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.explore_outlined),
                selectedIcon: Icon(Icons.explore),
                label: 'Explore',
              ),
              const NavigationDestination(
                icon: Icon(Icons.apps_outlined),
                selectedIcon: Icon(Icons.apps),
                label: 'Installed',
              ),
              NavigationDestination(
                icon: updatesIcon(Icons.system_update_alt_outlined),
                selectedIcon: updatesIcon(Icons.system_update_alt),
                label: 'Updates',
              ),
              const NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: 'Settings',
              ),
            ],
          ),
        );
      },
    );
  }
}
