import 'package:flutter_test/flutter_test.dart';
import 'package:gitstore/main.dart';
import 'package:gitstore/models/catalog_entry.dart';
import 'package:gitstore/models/gitea_repo.dart';
import 'package:gitstore/models/server_config.dart';
import 'package:gitstore/services/store_controller.dart';
import 'package:gitstore/ui/screens/app_detail_screen.dart';
import 'package:gitstore/ui/screens/onboarding_screen.dart';
import 'package:gitstore/ui/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('renders onboarding screen when no servers configured', (tester) async {
    final controller = StoreController();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OnboardingScreen(controller: controller),
      ),
    );
    expect(find.text('Welcome to Gitstore'), findsOneWidget);
    expect(find.text('Add your first Git source'), findsOneWidget);
    expect(find.text('Add Source'), findsOneWidget);
  });

  testWidgets('GitstoreApp shows loading indicator before initialization', (tester) async {
    final controller = StoreController();
    await tester.pumpWidget(
      GitstoreApp(controller: controller, autoInitialize: false),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('AppDetailScreen renders release notes card and empty fallback', (tester) async {
    final server = ServerConfig(
      id: 's1',
      label: 'Test',
      baseUrl: 'https://git.example.com',
      createdAt: DateTime(2026, 12, 1),
    );
    const repo = GiteaRepo(
      id: 1,
      owner: 'alice',
      name: 'Demo',
      fullName: 'alice/Demo',
      description: 'Demo app',
      isPrivate: false,
      isFork: false,
      isArchived: false,
      isEmpty: false,
      avatarUrl: '',
      htmlUrl: 'https://git.example.com/alice/Demo',
      defaultBranch: 'main',
    );
    final longNotes = List.generate(
      12,
      (i) => '- Improvement item number ${i + 1} with extra detail for expansion',
    ).join('\n');
    final relWithNotes = GiteaRelease(
      id: 10,
      tagName: 'v2.0.0',
      name: 'v2.0.0',
      body: longNotes,
      isPrerelease: false,
      isDraft: false,
      publishedAt: DateTime(2026, 12, 31),
      htmlUrl: 'https://git.example.com/alice/Demo/releases/tag/v2.0.0',
      assets: const [],
    );
    final relOlder = GiteaRelease(
      id: 9,
      tagName: 'v1.0.0',
      name: 'v1.0.0',
      body: '- Initial release notes',
      isPrerelease: false,
      isDraft: false,
      publishedAt: DateTime(2026, 12, 1),
      htmlUrl: 'https://git.example.com/alice/Demo/releases/tag/v1.0.0',
      assets: const [],
    );

    final controller = StoreController()
      ..initialized = true
      ..catalog = [
        CatalogEntry(
          server: server,
          repo: repo,
          releases: [relWithNotes, relOlder],
          latestCompatibleRelease: relWithNotes,
        ),
      ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: AppDetailScreen(controller: controller, appKey: 's1::alice/Demo'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("What's new in v2.0.0"), findsOneWidget);
    expect(find.text('Dec 31, 2026'), findsOneWidget);
    expect(find.text('Show full release notes'), findsOneWidget);
    await tester.ensureVisible(find.text('Show full release notes'));
    await tester.tap(find.text('Show full release notes'));
    await tester.pumpAndSettle();
    expect(find.text('Show less'), findsOneWidget);

    // Fallback when latest release has no notes.
    final relEmpty = GiteaRelease(
      id: 11,
      tagName: 'v2.0.1',
      name: 'v2.0.1',
      body: '',
      isPrerelease: false,
      isDraft: false,
      publishedAt: DateTime(2026, 12, 31),
      htmlUrl: 'https://git.example.com/alice/Demo/releases/tag/v2.0.1',
      assets: const [],
    );
    controller.catalog = [
      CatalogEntry(
        server: server,
        repo: repo,
        releases: [relEmpty],
        latestCompatibleRelease: relEmpty,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: AppDetailScreen(controller: controller, appKey: 's1::alice/Demo'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No release notes were published for this version.'), findsOneWidget);
  });
}
