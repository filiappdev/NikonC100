import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rilievo_nikon_c100/models/survey_models.dart';
import 'package:rilievo_nikon_c100/services/survey_geometry.dart';
import 'package:rilievo_nikon_c100/theme/app_theme.dart';
import 'package:rilievo_nikon_c100/widgets/account_settings_view.dart';
import 'package:rilievo_nikon_c100/widgets/survey_preview_pane.dart';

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

  group('SurveyGeometry & Quota terra rel. ST1', () {
    test('computes relative ground elevation and backsight station elevation', () {
      const stations = [
        SurveyStation(name: 'ST1', height: '1.50'),
        SurveyStation(name: 'ST2', height: '1.40'),
      ];
      const points = [
        SurveyPoint(
          id: 1,
          timestampMillis: 1000,
          fromPoint: 'ST1',
          toPoint: 'A',
          vd: '0.50',
          hd: '10.0',
          ha: '0',
          prismHeight: '1.30',
        ),
        // Backsight from ST2 -> ST1
        SurveyPoint(
          id: 2,
          timestampMillis: 2000,
          fromPoint: 'ST2',
          toPoint: 'ST1',
          vd: '-0.20',
          hd: '15.0',
          ha: '100 G',
          prismHeight: '1.30',
        ),
      ];

      final geom = computeSurveyGeometry(points, stations);
      expect(geom.stations.length, 2);
      expect(geom.stations[0].z, closeTo(0.0, 1e-6));
      // dz = 1.40 + (-0.20) - 1.30 = -0.10 => Q_ST2 = 0 - (-0.10) = +0.10
      expect(geom.stations[1].z, closeTo(0.10, 1e-6));
      // Point A relGround = 0.0 + 1.50 + 0.50 - 1.30 = 0.70
      expect(geom.points[0].relGroundElevation, closeTo(0.70, 1e-6));
      expect(
        formatRelGroundQuotaLabel(geom.points[0].relGroundElevation),
        'q=+0.70',
      );
      expect(formatStationGroundQuotaLabel(stations[0], 0.0), 'q=0.00');
    });

    test('normalizes plan indices up to 20 and preserves planImgPaths', () {
      expect(normalizePlanIndex(null), 1);
      expect(normalizePlanIndex(0), 1);
      expect(normalizePlanIndex(5), 5);
      expect(normalizePlanIndex(25), 20);

      const proj = SurveyProject(
        id: 'p1',
        createdAtMillis: 1,
        updatedAtMillis: 1,
        planImgPaths: ['a.jpg', null, 'c.jpg'],
      );
      expect(proj.effectivePlans.length, 3);
      expect(proj.planImageAt(3), 'c.jpg');
      expect(proj.hasAnyPlan, isTrue);
    });
  });

  testWidgets('SurveyPreviewPane plots Station 1 at X0 Y0 Z=H strum. and points', (
    WidgetTester tester,
  ) async {
    const stations = [
      SurveyStation(name: 'STAZIONE 1', height: '1.52'),
    ];
    const points = [
      SurveyPoint(
        id: 1,
        timestampMillis: 1000,
        fromPoint: 'STAZIONE 1',
        toPoint: 'Angolo',
        vd: '0.40',
        hd: '12.5',
        ha: '100 G',
        prismHeight: '1.30',
      ),
    ];
    final geom = computeSurveyGeometry(points, stations);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SurveyPreviewPane(
              stations: stations,
              points: points,
              geometry: geom,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Anteprima rilievo (1 punti)'), findsOneWidget);
    expect(find.textContaining('X=0.00  Y=0.00  Z=1.520 m'), findsOneWidget);
    expect(find.text('Planimetria X-Y'), findsOneWidget);
    expect(find.text('Profilo Z'), findsOneWidget);
  });
}
