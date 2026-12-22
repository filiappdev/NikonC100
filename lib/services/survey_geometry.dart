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
    required this.relGroundElevation,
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
  final double relGroundElevation;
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

/// Parses Horizontal Angle (HA) into decimal degrees.
/// Supports Gon (`300.5 G`, `399.9998G` -> `* 0.9`), DMS (`123°45'12"`, `123 45 12`),
/// and bare decimal degrees (`123.45`).
double? parseHorizontalAngleDeg(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  final gonMatch = RegExp(
    r'^([+-]?\d+(?:[.,]\d+)?)\s*(?:gon|g)$',
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (gonMatch != null) {
    final gon =
        double.tryParse((gonMatch.group(1) ?? '').replaceAll(',', '.'));
    return (gon != null && gon.isFinite) ? gon * 0.9 : null;
  }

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

String formatRelGroundQuotaLabel(double val) {
  if (!val.isFinite) return 'q=0.00';
  final rounded = val.abs() < 0.0005 ? 0.0 : val;
  final sign = rounded > 0 ? '+' : '';
  return 'q=$sign${rounded.toStringAsFixed(2)}';
}

String formatStationGroundQuotaLabel(
  SurveyStation? st, [
  double? computedZ,
]) {
  final g = (computedZ != null && computedZ.isFinite)
      ? computedZ
      : (parseMetricNumber(st?.groundElevation) ?? 0.0);
  final rounded = g.abs() < 0.0005 ? 0.0 : g;
  final sign = rounded > 0 ? '+' : '';
  return 'q=$sign${rounded.toStringAsFixed(2)}';
}

double computePointRelGroundElevation({
  required String vdStr,
  required String prismHeightStr,
  required String fromPointStr,
  required List<SurveyStation> stations,
  List<ComputedStationPose>? computedStations,
}) {
  final safeStations = stations.isNotEmpty
      ? stations
      : const [SurveyStation(name: 'STAZIONE 1', height: '')];
  final norm = fromPointStr.trim().toLowerCase();
  var matchedIdx = -1;
  if (norm.isNotEmpty) {
    for (var idx = 0; idx < safeStations.length; idx++) {
      final st = safeStations[idx];
      final n = idx + 1;
      final label = st.name.trim().isNotEmpty
          ? st.name.trim().toLowerCase()
          : 'stazione $n';
      if (label == norm ||
          'stazione $n' == norm ||
          'staz $n' == norm ||
          'staz. $n' == norm ||
          'st$n' == norm ||
          's$n' == norm ||
          '$n' == norm) {
        matchedIdx = idx;
        break;
      }
    }
  }
  final effectiveIdx = matchedIdx >= 0 ? matchedIdx : 0;
  final matchedStation =
      effectiveIdx < safeStations.length ? safeStations[effectiveIdx] : null;
  final computedPose = (computedStations != null &&
          effectiveIdx < computedStations.length)
      ? computedStations[effectiveIdx]
      : null;

  final stGround = (computedPose != null && computedPose.z.isFinite)
      ? computedPose.z
      : (parseMetricNumber(matchedStation?.groundElevation) ?? 0.0);
  final hi = parseMetricNumber(matchedStation?.height) ?? 0.0;
  final vd = parseMetricNumber(vdStr) ?? 0.0;
  final hp = parseMetricNumber(prismHeightStr) ?? 0.0;

  return stGround + hi + vd - hp;
}

int _matchStationIndex(
  String? text,
  List<ComputedStationPose> stations, {
  bool allowBareNumber = true,
}) {
  final norm = (text ?? '').trim().toLowerCase();
  if (norm.isEmpty) return -1;
  for (final cs in stations) {
    final n = cs.index + 1;
    if (cs.label.toLowerCase() == norm ||
        'stazione $n' == norm ||
        'staz $n' == norm ||
        'staz. $n' == norm ||
        'st$n' == norm ||
        's$n' == norm ||
        (allowBareNumber && '$n' == norm)) {
      return cs.index;
    }
  }
  return -1;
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
      final manualGround = parseMetricNumber(st.groundElevation);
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
        z: manualGround ?? 0.0,
        hasExplicitPlanPin: st.planParams != null,
      );
    },
  );

  // Pass 1: Resolve station ground elevations relative to ST1.
  // Supports explicit groundElevation, inverse backsight (ST2 -> s1/ST1:
  // Q_ST2 = Q_ST1 - (h_st2 + vd - hp)), and foresight (ST1 -> s2/ST2).
  // Never treats bare numeric detail points ('1', '2', ...) as station targets.
  final stationResolved = List<bool>.generate(
    safeStations.length,
    (idx) => idx == 0 || parseMetricNumber(safeStations[idx].groundElevation) != null,
  );

  for (var round = 0; round < computedStations.length; round++) {
    var changed = false;

    // 1A: Prefer backsight links first (e.g. ST2 shooting s1 / ST1)
    for (final pt in points) {
      final fromIdxRaw = _matchStationIndex(pt.fromPoint, computedStations, allowBareNumber: true);
      final fromIdx =
          fromIdxRaw >= 0 ? fromIdxRaw : (pt.fromPoint.trim().isNotEmpty ? -1 : 0);
      final toIdx = _matchStationIndex(pt.toPoint, computedStations, allowBareNumber: false);
      if (fromIdx < 0 || toIdx < 0 || fromIdx == toIdx) continue;
      if (!stationResolved[fromIdx] && stationResolved[toIdx]) {
        final vd = parseMetricNumber(pt.vd) ?? 0.0;
        final hp = parseMetricNumber(pt.prismHeight) ?? 0.0;
        final dz = computedStations[fromIdx].height + vd - hp;
        computedStations[fromIdx].z = computedStations[toIdx].z - dz;
        stationResolved[fromIdx] = true;
        final hd = parseMetricNumber(pt.effectiveHd);
        final haDeg = parseHorizontalAngleDeg(pt.ha);
        if (hd != null && !computedStations[fromIdx].hasExplicitPlanPin) {
          final haRad = ((haDeg ?? 0.0) * math.pi) / 180.0;
          computedStations[fromIdx].x =
              computedStations[toIdx].x - hd * math.sin(haRad);
          computedStations[fromIdx].y =
              computedStations[toIdx].y - hd * math.cos(haRad);
        }
        changed = true;
      }
    }

    // 1B: Foresight links (e.g. ST1 shooting s2 / ST2)
    for (final pt in points) {
      final fromIdxRaw = _matchStationIndex(pt.fromPoint, computedStations, allowBareNumber: true);
      final fromIdx =
          fromIdxRaw >= 0 ? fromIdxRaw : (pt.fromPoint.trim().isNotEmpty ? -1 : 0);
      final toIdx = _matchStationIndex(pt.toPoint, computedStations, allowBareNumber: false);
      if (fromIdx < 0 || toIdx < 0 || fromIdx == toIdx) continue;
      if (stationResolved[fromIdx] && !stationResolved[toIdx]) {
        final vd = parseMetricNumber(pt.vd) ?? 0.0;
        final hp = parseMetricNumber(pt.prismHeight) ?? 0.0;
        final dz = computedStations[fromIdx].height + vd - hp;
        computedStations[toIdx].z = computedStations[fromIdx].z + dz;
        stationResolved[toIdx] = true;
        final hd = parseMetricNumber(pt.effectiveHd);
        final haDeg = parseHorizontalAngleDeg(pt.ha);
        if (hd != null && !computedStations[toIdx].hasExplicitPlanPin) {
          final haRad = ((haDeg ?? 0.0) * math.pi) / 180.0;
          computedStations[toIdx].x =
              computedStations[fromIdx].x + hd * math.sin(haRad);
          computedStations[toIdx].y =
              computedStations[fromIdx].y + hd * math.cos(haRad);
        }
        changed = true;
      }
    }

    if (!changed) break;
  }

  // Pass 2: Compute final coordinates and elevation transposed to ST1 for every point.
  final pointByName = <String, ComputedPointPose>{};
  final computedPoints = <ComputedPointPose>[];

  for (var idx = 0; idx < points.length; idx++) {
    final pt = points[idx];
    final code = 'P${(idx + 1).toString().padLeft(2, '0')}';
    final label = pt.toPoint.trim().isNotEmpty ? pt.toPoint.trim() : code;
    final fromKey = pt.fromPoint.trim().toLowerCase();

    final matchedIdx = _matchStationIndex(pt.fromPoint, computedStations);
    final matchedStation = matchedIdx >= 0
        ? computedStations[matchedIdx]
        : (fromKey.isEmpty ? computedStations.first : null);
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

    final hi = matchedStation?.height ??
        (matchedPrevPoint == null && computedStations.isNotEmpty
            ? computedStations.first.height
            : 0.0);
    final hp = parseMetricNumber(pt.prismHeight) ?? 0.0;
    final hd = parseMetricNumber(pt.effectiveHd);
    final haDeg = parseHorizontalAngleDeg(pt.ha);
    final vd = parseMetricNumber(pt.vd) ?? 0.0;

    final relGroundElevation = originZ + hi + vd - hp;
    final z = relGroundElevation;
    final hasMeasuredPolar = hd != null;

    final double x;
    final double y;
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
      relGroundElevation: relGroundElevation,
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
  }

  return SurveyGeometryResult(
    stations: computedStations,
    points: computedPoints,
  );
}
