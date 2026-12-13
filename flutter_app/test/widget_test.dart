import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rilievo_nikon_c100/models/survey_models.dart';
import 'package:rilievo_nikon_c100/theme/app_theme.dart';
import 'package:rilievo_nikon_c100/widgets/account_settings_view.dart';

void main() {
  testWidgets('AccountSettingsView renders native Material 3 controls', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.system,
        home: Scaffold(
          body: AccountSettingsView(
            userId: null,
            userEmail: null,
            userDisplayName: null,
            userPhotoUrl: null,
            isAuthBusy: false,
            cloudProjectId: null,
            themePreference: ThemePreference.system,
            savedProjectsCount: 1,
            onSignInGoogle: () {},
            onSignOut: () {},
            onThemePreferenceChanged: (_) {},
            onOpenProjectsManager: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('Aspetto & Tema'), findsOneWidget);
    expect(find.text('Sistema'), findsOneWidget);
  });
}
