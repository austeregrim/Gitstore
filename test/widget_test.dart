import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitstore/main.dart';
import 'package:gitstore/services/store_controller.dart';
import 'package:gitstore/ui/screens/onboarding_screen.dart';
import 'package:gitstore/ui/theme/app_theme.dart';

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
    expect(find.text('Add your first Gitea server'), findsOneWidget);
    expect(find.text('Add Server'), findsOneWidget);
  });

  testWidgets('GitstoreApp shows loading indicator before initialization', (tester) async {
    final controller = StoreController();
    await tester.pumpWidget(
      GitstoreApp(controller: controller, autoInitialize: false),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
