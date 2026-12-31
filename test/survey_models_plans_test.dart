import 'package:flutter_test/flutter_test.dart';
import 'package:rilievo_nikon_c100/models/survey_models.dart';
import 'package:rilievo_nikon_c100/services/survey_geometry.dart';

void main() {
  group('Plan index and paths normalization', () {
    test('normalizePlanIndex clamps between 1 and safeMax', () {
      expect(normalizePlanIndex(null), 1);
      expect(normalizePlanIndex(0), 1);
      expect(normalizePlanIndex(-5), 1);
      expect(normalizePlanIndex(1), 1);
      expect(normalizePlanIndex(3), 3);
      expect(normalizePlanIndex(10, 4), 4);
      expect(normalizePlanIndex(25), kMaxPlanCount);
      expect(normalizePlanIndex(5, 1), kDefaultPlanCount);
    });

    test('normalizePlanPathsList preserves slots and legacy fallbacks', () {
      final empty = normalizePlanPathsList();
      expect(empty.length, kDefaultPlanCount);
      expect(empty[0], isNull);
      expect(empty[1], isNull);

      final legacy = normalizePlanPathsList(
        planImgPaths: [null, null],
        plan1ImgPath: 'legacy_p1.jpg',
        plan2ImgPath: 'legacy_p2.jpg',
      );
      expect(legacy[0], 'legacy_p1.jpg');
      expect(legacy[1], 'legacy_p2.jpg');

      final many = normalizePlanPathsList(
        planImgPaths: List<String?>.generate(25, (i) => 'p${i + 1}.jpg'),
      );
      expect(many.length, kMaxPlanCount);
      expect(many.first, 'p1.jpg');
      expect(many.last, 'p20.jpg');
    });
  });

  group('CrosshairParams', () {
    test('round-trips through map and clamps invalid values', () {
      const p = CrosshairParams(
        xPct: 32.5,
        yPct: 74.0,
        scale: 1.5,
        angleDeg: -12.0,
      );
      final restored = CrosshairParams.fromMap(p.toMap());
      expect(restored.xPct, closeTo(32.5, 1e-6));
      expect(restored.yPct, closeTo(74.0, 1e-6));
      expect(restored.scale, closeTo(1.5, 1e-6));
      expect(restored.angleDeg, closeTo(-12.0, 1e-6));

      final clamped = CrosshairParams.fromMap({
        'xPct': 150.0,
        'yPct': -20.0,
        'scale': 9.0,
        'angleDeg': 300.0,
      });
      expect(clamped.xPct, 100.0);
      expect(clamped.yPct, 0.0);
      expect(clamped.scale, 3.0);
      expect(clamped.angleDeg, 180.0);
    });
  });

  group('SurveyStation serialization', () {
    test('encodes and decodes list with plan pin', () {
      const stations = [
        SurveyStation(
          name: 'ST1',
          height: '1.55',
          groundElevation: '0.00',
          planIndex: 2,
          planParams: CrosshairParams(xPct: 40.0, yPct: 60.0),
        ),
      ];
      final raw = SurveyStation.encodeJson(stations);
      final decoded = SurveyStation.decodeJson(raw);
      expect(decoded.length, 1);
      expect(decoded.first.name, 'ST1');
      expect(decoded.first.height, '1.55');
      expect(decoded.first.planIndex, 2);
      expect(decoded.first.planParams, isNotNull);
      expect(decoded.first.planParams!.xPct, closeTo(40.0, 1e-6));

      final cleared = decoded.first.copyWith(clearPlanParams: true);
      expect(cleared.planParams, isNull);
    });

    test('decodeJson falls back to legacyCoords on empty input', () {
      final decoded = SurveyStation.decodeJson('', legacyCoords: '1.48');
      expect(decoded.length, 1);
      expect(decoded.first.height, '1.48');
    });
  });

  group('SurveyProject and SurveyPoint', () {
    test('manages multi-plan list and clearing flags', () {
      const project = SurveyProject(
        id: 'proj_test',
        projectTitle: 'Cantiere Test',
        plan1ImgPath: 'p1.jpg',
        plan2ImgPath: 'p2.jpg',
        planImgPaths: ['p1.jpg', 'p2.jpg', 'p3.jpg'],
        createdAtMillis: 1000,
        updatedAtMillis: 2000,
      );
      expect(project.hasAnyPlan, isTrue);
      expect(project.effectivePlans.length, 3);
      expect(project.planImageAt(1), 'p1.jpg');
      expect(project.planImageAt(3), 'p3.jpg');

      final updated = project.copyWith(
        planImgPaths: ['p1.jpg', null, 'p3.jpg'],
      );
      expect(updated.planImageAt(2), isNull);
      expect(updated.plan2ImgPath, isNull);
    });

    test('effectiveHd prefers hd and falls back to measure', () {
      const pt1 = SurveyPoint(
        timestampMillis: 1,
        measure: '4.20',
        hd: '5.10',
      );
      const pt2 = SurveyPoint(
        timestampMillis: 2,
        measure: '4.20',
        hd: '   ',
      );
      expect(pt1.effectiveHd, '5.10');
      expect(pt2.effectiveHd, '4.20');
    });
  });

  group('Plan markers and geometry', () {
    test('PlanExistingMarker allows omitting optional label and resolves kind', () {
      const blueMarker = PlanExistingMarker(
        id: 1,
        code: 'P01',
        params: CrosshairParams(xPct: 25.0, yPct: 35.0),
      );
      const redMarker = PlanExistingMarker(
        id: 2,
        code: 'ST1',
        label: 'Stazione 1',
        params: CrosshairParams(xPct: 50.0, yPct: 50.0),
        color: PlanMarkerColor.red,
      );
      expect(blueMarker.label, '');
      expect(blueMarker.resolvedKind, PlanMarkerKind.point);
      expect(redMarker.label, 'Stazione 1');
      expect(redMarker.resolvedKind, PlanMarkerKind.station);
    });

    test('PlanEditTarget resolves default kind from markerColor', () {
      const stationTarget = PlanEditTarget(
        planIndex: 1,
        planImgPath: 'p1.jpg',
        labelText: 'ST1',
        markerColor: PlanMarkerColor.red,
      );
      const pointTarget = PlanEditTarget(
        planIndex: 1,
        planImgPath: 'p1.jpg',
        labelText: 'P01',
      );
      expect(stationTarget.resolvedKind, PlanMarkerKind.station);
      expect(pointTarget.resolvedKind, PlanMarkerKind.point);
    });

    test('Survey geometry anchors ST1 at origin and computes point coordinates', () {
      const stations = [
        SurveyStation(name: 'ST1', height: '1.50'),
      ];
      const points = [
        SurveyPoint(
          id: 1,
          timestampMillis: 1000,
          fromPoint: 'ST1',
          toPoint: 'P1',
          ha: '100 G',
          hd: '10.0',
          vd: '0.20',
          prismHeight: '1.30',
        ),
      ];
      final geom = computeSurveyGeometry(points, stations);
      expect(geom.stations.first.x, closeTo(0.0, 1e-6));
      expect(geom.stations.first.y, closeTo(0.0, 1e-6));
      expect(geom.stations.first.z, closeTo(0.0, 1e-6));
      expect(geom.stations.first.height, closeTo(1.50, 1e-6));
      expect(geom.points.first.x, closeTo(10.0, 1e-5));
      expect(geom.points.first.y, closeTo(0.0, 1e-5));
      expect(geom.points.first.z, closeTo(0.40, 1e-6));
    });
  });

  group('Enum wire conversions', () {
    test('parses ThemePreference, DistoModel, PhotoSource, ProjectStatus', () {
      expect(ThemePreference.fromWire('LIGHT'), ThemePreference.light);
      expect(ThemePreference.fromWire('DARK'), ThemePreference.dark);
      expect(ThemePreference.fromWire(null), ThemePreference.system);
      expect(DistoModel.fromName('d5'), DistoModel.d5);
      expect(DistoModel.fromName(null), DistoModel.classic);
      expect(PhotoSource.fromName('GALLERY'), PhotoSource.gallery);
      expect(PhotoSource.fromName(null), PhotoSource.camera);
      expect(ProjectStatus.fromName('CLOSED'), ProjectStatus.closed);
      expect(ProjectStatus.fromName(null), ProjectStatus.active);
    });
  });
}
