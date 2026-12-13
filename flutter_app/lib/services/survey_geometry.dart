import 'dart:math' as math;
import '../models/survey_models.dart';

class ComputedStationPose {
  ComputedStationPose({
    required this.index,
    required this.label,
    required this.height,
    required this.x,
    required this.y,
    required this.z,
    required this.hasExplicitPlanPin,
  });

  final int index;
  final String label;
  final double height;
  double x;
  double y;
  double z;
  final bool hasExplicitPlanPin;
}

class ComputedPointPose {
  const ComputedPointPose({
    required this.point,
    required this.index,
    required this.code,
    required this.label,
    required this.x,
    required this.y,
    required this.z,
    required this.originX,
    required this.originY,
    required this.originZ,
    required this.hasMeasuredPolar,
  });

  final SurveyPoint point;
  final int index;
  final String code;
  final String label;
  final double x;
  final double y;
  final double z;
  final double originX;
  final double originY;
  final double originZ;
  final bool hasMeasuredPolar;
}

class SurveyGeometryResult {
  const SurveyGeometryResult({
    required this.stations,
    required this.points,
  });

  final List<ComputedStationPose> stations;
  final List<ComputedPointPose> points;
}

double? parseMetricNumber(String? raw) {
  if (raw == null) return null;
  final cleaned = raw
      .trim()
      .replaceAll(',', '.')
      .replaceFirst(RegExp(r'\s*m$', caseSensitive: false), '')
      .trim();
  if (cleaned.isEmpty) return null;
  final numVal = double.tryParse(cleaned);
  return (numVal != null && numVal.isFinite) ? numVal : null;
}

double? parseHorizontalAngleDeg(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  final dmsMatch = RegExp(
    r'''^([+-]?\d+(?:[.,]\d+)?)\s*[°d\s]\s*(\d+(?:[.,]\d+)?)?\s*['′m\s]?\s*(\d+(?:[.,]\d+)?)?\s*["″s]?$''',
    caseSensitive: false,
  ).firstMatch(trimmed);

  if (dmsMatch != null &&
      (trimmed.contains('°') ||
          trimmed.contains("'") ||
          trimmed.contains(' ') ||
          trimmed.toLowerCase().contains('d'))) {
    final deg =
        double.tryParse((dmsMatch.group(1) ?? '').replaceAll(',', '.'));
    final min =
        double.tryParse((dmsMatch.group(2) ?? '0').replaceAll(',', '.')) ?? 0.0;
    final sec =
        double.tryParse((dmsMatch.group(3) ?? '0').replaceAll(',', '.')) ?? 0.0;
    if (deg != null && deg.isFinite && min.isFinite && sec.isFinite) {
      final sign = deg < 0 ? -1.0 : 1.0;
      return sign * (deg.abs() + min / 60.0 + sec / 3600.0);
    }
  }

  final decimal =
      double.tryParse(trimmed.replaceAll(',', '.').replaceAll('°', ''));
  return (decimal != null && decimal.isFinite) ? decimal : null;
}

String formatQuotaLabel(double z) {
  if (!z.isFinite) return 'Q: 0.000 m';
  final rounded = z.abs() < 0.0005 ? 0.0 : z;
  final sign = rounded > 0 ? '+' : '';
  return 'Q: $sign${rounded.toStringAsFixed(3)} m';
}

SurveyGeometryResult computeSurveyGeometry(
  List<SurveyPoint> points,
  List<SurveyStation> stations,
) {
  final safeStations = stations.isNotEmpty
      ? stations
      : const [SurveyStation(name: 'STAZIONE 1', height: '')];

  final computedStations = List<ComputedStationPose>.generate(
    safeStations.length,
    (idx) {
      final st = safeStations[idx];
      final label = st.name.trim().isNotEmpty
          ? st.name.trim()
          : 'STAZIONE ${idx + 1}';
      final hi = parseMetricNumber(st.height) ?? 0.0;
      var x = idx * 40.0;
      var y = 0.0;

      if (idx == 0) {
        x = 0.0;
        y = 0.0;
      } else if (st.planParams != null && safeStations.first.planParams != null) {
        final refPin = safeStations.first.planParams!;
        x = (st.planParams!.xPct - refPin.xPct) * 0.5;
        y = (refPin.yPct - st.planParams!.yPct) * 0.5;
      }

      return ComputedStationPose(
        index: idx,
        label: label,
        height: hi,
        x: x,
        y: y,
        z: 0.0,
        hasExplicitPlanPin: st.planParams != null,
      );
    },
  );

  ComputedStationPose? findStationByFromText(String fromText) {
    final norm = fromText.trim().toLowerCase();
    if (norm.isEmpty) return computedStations.first;
    for (final cs in computedStations) {
      final defaultTag = 'stazione ${cs.index + 1}';
      final shortTag = 'st${cs.index + 1}';
      if (cs.label.toLowerCase() == norm ||
          defaultTag == norm ||
          shortTag == norm ||
          '${cs.index + 1}' == norm) {
        return cs;
      }
    }
    return null;
  }

  final pointByName = <String, ComputedPointPose>{};
  final computedPoints = <ComputedPointPose>[];

  for (var idx = 0; idx < points.length; idx++) {
    final pt = points[idx];
    final code = 'P${(idx + 1).toString().padLeft(2, '0')}';
    final label = pt.toPoint.trim().isNotEmpty ? pt.toPoint.trim() : code;
    final fromKey = pt.fromPoint.trim().toLowerCase();

    final matchedStation = findStationByFromText(pt.fromPoint);
    final matchedPrevPoint =
        (matchedStation == null && fromKey.isNotEmpty) ? pointByName[fromKey] : null;

    final originX = matchedStation?.x ??
        matchedPrevPoint?.x ??
        (computedStations.isNotEmpty ? computedStations.first.x : 0.0);
    final originY = matchedStation?.y ??
        matchedPrevPoint?.y ??
        (computedStations.isNotEmpty ? computedStations.first.y : 0.0);
    final originZ = matchedStation?.z ??
        matchedPrevPoint?.z ??
        (computedStations.isNotEmpty ? computedStations.first.z : 0.0);

    final hi = matchedStation?.height ?? 0.0;
    final hp = parseMetricNumber(pt.prismHeight) ?? 0.0;
    final hd = parseMetricNumber(pt.effectiveHd);
    final haDeg = parseHorizontalAngleDeg(pt.ha);
    final vd = parseMetricNumber(pt.vd) ?? 0.0;

    final double x;
    final double y;
    final double z = originZ + hi + vd - hp;
    final hasMeasuredPolar = hd != null;

    if (hd != null) {
      final haRad = ((haDeg ?? 0.0) * math.pi) / 180.0;
      x = originX + hd * math.sin(haRad);
      y = originY + hd * math.cos(haRad);
    } else if (pt.planParams != null) {
      final refPin = safeStations.first.planParams;
      if (refPin != null) {
        x = (pt.planParams!.xPct - refPin.xPct) * 0.5;
        y = (refPin.yPct - pt.planParams!.yPct) * 0.5;
      } else {
        x = pt.planParams!.xPct * 0.5;
        y = (100.0 - pt.planParams!.yPct) * 0.5;
      }
    } else {
      x = originX + (idx + 1) * 2.0;
      y = originY - 2.0;
    }

    final pose = ComputedPointPose(
      point: pt,
      index: idx,
      code: code,
      label: label,
      x: x,
      y: y,
      z: z,
      originX: originX,
      originY: originY,
      originZ: originZ,
      hasMeasuredPolar: hasMeasuredPolar,
    );

    computedPoints.add(pose);
    if (pt.toPoint.trim().isNotEmpty) {
      pointByName[pt.toPoint.trim().toLowerCase()] = pose;
    }
    pointByName[code.toLowerCase()] = pose;

    final targetLower = label.toLowerCase();
    for (final st in computedStations) {
      if (st.index > 0 && st.label.toLowerCase() == targetLower) {
        st.x = x;
        st.y = y;
        st.z = z;
      }
    }
  }

  return SurveyGeometryResult(
    stations: computedStations,
    points: computedPoints,
  );
}
