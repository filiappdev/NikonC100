import '../models/survey_models.dart';

Map<String, Object?> projectToRow(SurveyProject p) => {
      'id': p.id,
      'projectTitle': p.projectTitle,
      'surveyDateTime': p.surveyDateTime,
      'startCoordinates': p.startCoordinates,
      'stationsJson': SurveyStation.encodeJson(p.stations),
      'distoModel': p.distoModel.wireName,
      'plan1ImgPath': p.plan1ImgPath,
      'plan2ImgPath': p.plan2ImgPath,
      'status': p.status.wireName,
      'createdAtMillis': p.createdAtMillis,
      'updatedAtMillis': p.updatedAtMillis,
    };

SurveyProject projectFromRow(Map<String, Object?> row) {
  final startCoords = (row['startCoordinates'] as String?) ?? '';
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
    plan1ImgPath: row['plan1ImgPath'] as String?,
    plan2ImgPath: row['plan2ImgPath'] as String?,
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
      'planIndex': pt.planIndex,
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
    planIndex: ((row['planIndex'] as num?)?.toInt() ?? 1) == 2 ? 2 : 1,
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
