import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';

import 'services/store_controller.dart';
import 'ui/screens/home_shell.dart';
import 'ui/screens/onboarding_screen.dart';
import 'ui/theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(GitstoreApp(controller: StoreController()));
}

class GitstoreApp extends StatefulWidget {
  final StoreController controller;
  final bool autoInitialize;

  const GitstoreApp({
    super.key,
    required this.controller,
    this.autoInitialize = true,
  });

  @override
  State<GitstoreApp> createState() => _GitstoreAppState();
}

class _GitstoreAppState extends State<GitstoreApp> {
  @override
  void initState() {
    super.initState();
    if (widget.autoInitialize) {
      widget.controller.initialize();
    }
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        return ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final lightScheme = lightDynamic != null
                ? ColorScheme.fromSeed(
                    seedColor: lightDynamic.primary,
                    brightness: Brightness.light,
                  )
                : null;
            final darkScheme = darkDynamic != null
                ? ColorScheme.fromSeed(
                    seedColor: darkDynamic.primary,
                    brightness: Brightness.dark,
                  )
                : null;
            return MaterialApp(
              title: 'Gitstore',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(lightScheme),
              darkTheme: AppTheme.dark(darkScheme),
              themeMode: widget.controller.themeMode,
              home: !widget.controller.initialized
                  ? const Scaffold(
                      body: Center(child: CircularProgressIndicator()),
                    )
                  : widget.controller.servers.isEmpty
                      ? OnboardingScreen(controller: widget.controller)
                      : HomeShell(controller: widget.controller),
            );
          },
        );
      },
    );
  }
}
