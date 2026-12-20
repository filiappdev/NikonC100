import 'dart:convert';
import '../models/survey_models.dart';

Map<String, Object?> projectToRow(SurveyProject p) {
  final plans = p.effectivePlans;
  return {
    'id': p.id,
    'projectTitle': p.projectTitle,
    'surveyDateTime': p.surveyDateTime,
    'startCoordinates': p.startCoordinates,
    'stationsJson': SurveyStation.encodeJson(p.stations),
    'distoModel': p.distoModel.wireName,
    'plan1ImgPath': plans.isNotEmpty ? plans[0] : p.plan1ImgPath,
    'plan2ImgPath': plans.length > 1 ? plans[1] : p.plan2ImgPath,
    'planImgPathsJson': jsonEncode(plans),
    'status': p.status.wireName,
    'createdAtMillis': p.createdAtMillis,
    'updatedAtMillis': p.updatedAtMillis,
  };
}

SurveyProject projectFromRow(Map<String, Object?> row) {
  final startCoords = (row['startCoordinates'] as String?) ?? '';
  final p1 = row['plan1ImgPath'] as String?;
  final p2 = row['plan2ImgPath'] as String?;
  List<String?>? parsedPlans;
  final rawPlansJson = row['planImgPathsJson'] as String?;
  if (rawPlansJson != null && rawPlansJson.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(rawPlansJson);
      if (decoded is List) {
        parsedPlans = decoded
            .map((e) => (e is String && e.isNotEmpty) ? e : null)
            .toList();
      }
    } catch (_) {}
  }
  final effectivePlans = normalizePlanPathsList(
    planImgPaths: parsedPlans,
    plan1ImgPath: p1,
    plan2ImgPath: p2,
  );
  return SurveyProject(
    id: (row['id'] as String?) ?? 'proj_initial',
    projectTitle: (row['projectTitle'] as String?) ?? '',
    surveyDateTime: (row['surveyDateTime'] as String?) ?? '',
    startCoordinates: startCoords,
    stations: SurveyStation.decodeJson(
      row['stationsJson'] as String?,
      legacyCoords: startCoords,
    ),
    distoModel: DistoModel.fromName(row['distoModel'] as String?),
    plan1ImgPath: effectivePlans.isNotEmpty ? effectivePlans[0] : p1,
    plan2ImgPath: effectivePlans.length > 1 ? effectivePlans[1] : p2,
    planImgPaths: effectivePlans,
    status: ProjectStatus.fromName(row['status'] as String?),
    createdAtMillis: (row['createdAtMillis'] as num?)?.toInt() ?? 0,
    updatedAtMillis: (row['updatedAtMillis'] as num?)?.toInt() ?? 0,
  );
}

Map<String, Object?> pointToRow(SurveyPoint pt) => {
      'id': pt.id,
      'projectId': pt.projectId,
      'timestampMillis': pt.timestampMillis,
      'distoModel': pt.distoModel.wireName,
      'measure': pt.hd.trim().isNotEmpty ? pt.hd.trim() : pt.measure,
      'ha': pt.ha,
      'hd': pt.hd,
      'vd': pt.vd,
      'screenImgPath': pt.screenImgPath,
      'fromPoint': pt.fromPoint,
      'toPoint': pt.toPoint,
      'prismHeight': pt.prismHeight,
      'notes': pt.notes,
      'planIndex': normalizePlanIndex(pt.planIndex),
      'planX': pt.planParams?.xPct,
      'planY': pt.planParams?.yPct,
      'planScale': pt.planParams?.scale,
      'planAngle': pt.planParams?.angleDeg,
      'refDaNotes': pt.refDaNotes,
      'refDaImgPath': pt.refDaImgPath,
      'refDaRawPath': pt.refDaRawPath,
      'refDaX': pt.refDaParams.xPct,
      'refDaY': pt.refDaParams.yPct,
      'refDaScale': pt.refDaParams.scale,
      'refDaAngle': pt.refDaParams.angleDeg,
      'refAImgPath': pt.refAImgPath,
      'refARawPath': pt.refARawPath,
      'refAX': pt.refAParams.xPct,
      'refAY': pt.refAParams.yPct,
      'refAScale': pt.refAParams.scale,
      'refAAngle': pt.refAParams.angleDeg,
    };

SurveyPoint pointFromRow(Map<String, Object?> row) {
  final planX = row['planX'] as num?;
  final planY = row['planY'] as num?;
  final planParams = (planX != null && planY != null)
      ? CrosshairParams(
          xPct: planX.toDouble(),
          yPct: planY.toDouble(),
          scale: ((row['planScale'] as num?) ?? 0.75).toDouble(),
          angleDeg: ((row['planAngle'] as num?) ?? 0.0).toDouble(),
        )
      : null;

  final measureVal = (row['measure'] as String?) ?? '';
  final hdRaw = (row['hd'] as String?) ?? '';

  return SurveyPoint(
    id: (row['id'] as num?)?.toInt() ?? 0,
    projectId: (row['projectId'] as String?) ?? 'proj_initial',
    timestampMillis: (row['timestampMillis'] as num?)?.toInt() ?? 0,
    distoModel: DistoModel.fromName(row['distoModel'] as String?),
    measure: measureVal,
    ha: (row['ha'] as String?) ?? '',
    hd: hdRaw.isNotEmpty ? hdRaw : measureVal,
    vd: (row['vd'] as String?) ?? '',
    screenImgPath: row['screenImgPath'] as String?,
    fromPoint: (row['fromPoint'] as String?) ?? '',
    toPoint: (row['toPoint'] as String?) ?? '',
    prismHeight: (row['prismHeight'] as String?) ?? '',
    notes: (row['notes'] as String?) ?? '',
    planIndex: normalizePlanIndex((row['planIndex'] as num?)?.toInt()),
    planParams: planParams,
    refDaNotes: (row['refDaNotes'] as String?) ?? '',
    refDaImgPath: row['refDaImgPath'] as String?,
    refDaRawPath: row['refDaRawPath'] as String?,
    refDaParams: CrosshairParams(
      xPct: ((row['refDaX'] as num?) ?? 50.0).toDouble(),
      yPct: ((row['refDaY'] as num?) ?? 50.0).toDouble(),
      scale: ((row['refDaScale'] as num?) ?? 1.2).toDouble(),
      angleDeg: ((row['refDaAngle'] as num?) ?? 0.0).toDouble(),
    ),
    refAImgPath: row['refAImgPath'] as String?,
    refARawPath: row['refARawPath'] as String?,
    refAParams: CrosshairParams(
      xPct: ((row['refAX'] as num?) ?? 50.0).toDouble(),
      yPct: ((row['refAY'] as num?) ?? 50.0).toDouble(),
      scale: ((row['refAScale'] as num?) ?? 1.2).toDouble(),
      angleDeg: ((row['refAAngle'] as num?) ?? 0.0).toDouble(),
    ),
  );
}
