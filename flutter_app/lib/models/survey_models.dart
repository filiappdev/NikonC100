enum DistoModel {
  classic('DISTO Classic'),
  d5('DISTO D5');

  const DistoModel(this.label);
  final String label;

  static DistoModel fromName(String? name) {
    if (name == null) return DistoModel.classic;
    final upper = name.toUpperCase();
    return upper == 'D5' ? DistoModel.d5 : DistoModel.classic;
  }

  String get wireName => this == DistoModel.d5 ? 'D5' : 'CLASSIC';
}

enum PhotoSource {
  camera('Fotocamera'),
  gallery('Galleria');

  const PhotoSource(this.label);
  final String label;

  static PhotoSource fromName(String? name) {
    if (name == null) return PhotoSource.camera;
    return name.toUpperCase() == 'GALLERY'
        ? PhotoSource.gallery
        : PhotoSource.camera;
  }

  String get wireName => this == PhotoSource.gallery ? 'GALLERY' : 'CAMERA';
}

enum ProjectStatus {
  active('ACTIVE'),
  closed('CLOSED');

  const ProjectStatus(this.wireName);
  final String wireName;

  static ProjectStatus fromName(String? name) {
    if (name == null) return ProjectStatus.active;
    return name.toUpperCase() == 'CLOSED'
        ? ProjectStatus.closed
        : ProjectStatus.active;
  }
}

class CrosshairParams {
  const CrosshairParams({
    this.xPct = 50.0,
    this.yPct = 50.0,
    this.scale = 1.2,
    this.angleDeg = 0.0,
  });

  final double xPct;
  final double yPct;
  final double scale;
  final double angleDeg;

  CrosshairParams copyWith({
    double? xPct,
    double? yPct,
    double? scale,
    double? angleDeg,
  }) {
    return CrosshairParams(
      xPct: xPct ?? this.xPct,
      yPct: yPct ?? this.yPct,
      scale: scale ?? this.scale,
      angleDeg: angleDeg ?? this.angleDeg,
    );
  }

  Map<String, dynamic> toMap() => {
        'xPct': xPct,
        'yPct': yPct,
        'scale': scale,
        'angleDeg': angleDeg,
      };

  factory CrosshairParams.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const CrosshairParams();
    return CrosshairParams(
      xPct: ((map['xPct'] as num?)?.toDouble() ?? 50.0).clamp(0.0, 100.0),
      yPct: ((map['yPct'] as num?)?.toDouble() ?? 50.0).clamp(0.0, 100.0),
      scale: ((map['scale'] as num?)?.toDouble() ?? 1.2).clamp(0.2, 3.0),
      angleDeg:
          ((map['angleDeg'] as num?)?.toDouble() ?? 0.0).clamp(-180.0, 180.0),
    );
  }
}

const CrosshairParams kDefaultPlanCrosshairParams = CrosshairParams(
  xPct: 50.0,
  yPct: 50.0,
  scale: 0.75,
  angleDeg: 0.0,
);

class SurveyProject {
  const SurveyProject({
    required this.id,
    this.projectTitle = '',
    this.surveyDateTime = '',
    this.startCoordinates = '',
    this.plan1ImgPath,
    this.plan2ImgPath,
    this.status = ProjectStatus.active,
    required this.createdAtMillis,
    required this.updatedAtMillis,
  });

  final String id;
  final String projectTitle;
  final String surveyDateTime;
  final String startCoordinates;
  final String? plan1ImgPath;
  final String? plan2ImgPath;
  final ProjectStatus status;
  final int createdAtMillis;
  final int updatedAtMillis;

  SurveyProject copyWith({
    String? id,
    String? projectTitle,
    String? surveyDateTime,
    String? startCoordinates,
    String? plan1ImgPath,
    bool clearPlan1Img = false,
    String? plan2ImgPath,
    bool clearPlan2Img = false,
    ProjectStatus? status,
    int? createdAtMillis,
    int? updatedAtMillis,
  }) {
    return SurveyProject(
      id: id ?? this.id,
      projectTitle: projectTitle ?? this.projectTitle,
      surveyDateTime: surveyDateTime ?? this.surveyDateTime,
      startCoordinates: startCoordinates ?? this.startCoordinates,
      plan1ImgPath:
          clearPlan1Img ? null : (plan1ImgPath ?? this.plan1ImgPath),
      plan2ImgPath:
          clearPlan2Img ? null : (plan2ImgPath ?? this.plan2ImgPath),
      status: status ?? this.status,
      createdAtMillis: createdAtMillis ?? this.createdAtMillis,
      updatedAtMillis: updatedAtMillis ?? this.updatedAtMillis,
    );
  }
}

class SurveyPoint {
  const SurveyPoint({
    this.id = 0,
    this.projectId = 'proj_initial',
    required this.timestampMillis,
    this.distoModel = DistoModel.classic,
    this.measure = '',
    this.screenImgPath,
    this.fromPoint = '',
    this.toPoint = '',
    this.notes = '',
    this.planIndex = 1,
    this.planParams,
    this.refDaImgPath,
    this.refDaRawPath,
    this.refDaParams = const CrosshairParams(),
    this.refAImgPath,
    this.refARawPath,
    this.refAParams = const CrosshairParams(),
  });

  final int id;
  final String projectId;
  final int timestampMillis;
  final DistoModel distoModel;
  final String measure;
  final String? screenImgPath;
  final String fromPoint;
  final String toPoint;
  final String notes;
  final int planIndex; // 1 o 2
  final CrosshairParams? planParams;
  final String? refDaImgPath;
  final String? refDaRawPath;
  final CrosshairParams refDaParams;
  final String? refAImgPath;
  final String? refARawPath;
  final CrosshairParams refAParams;

  SurveyPoint copyWith({
    int? id,
    String? projectId,
    int? timestampMillis,
    DistoModel? distoModel,
    String? measure,
    String? screenImgPath,
    bool clearScreenImg = false,
    String? fromPoint,
    String? toPoint,
    String? notes,
    int? planIndex,
    CrosshairParams? planParams,
    bool clearPlanParams = false,
    String? refDaImgPath,
    bool clearRefDaImg = false,
    String? refDaRawPath,
    bool clearRefDaRaw = false,
    CrosshairParams? refDaParams,
    String? refAImgPath,
    bool clearRefAImg = false,
    String? refARawPath,
    bool clearRefARaw = false,
    CrosshairParams? refAParams,
  }) {
    return SurveyPoint(
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      timestampMillis: timestampMillis ?? this.timestampMillis,
      distoModel: distoModel ?? this.distoModel,
      measure: measure ?? this.measure,
      screenImgPath:
          clearScreenImg ? null : (screenImgPath ?? this.screenImgPath),
      fromPoint: fromPoint ?? this.fromPoint,
      toPoint: toPoint ?? this.toPoint,
      notes: notes ?? this.notes,
      planIndex: planIndex ?? this.planIndex,
      planParams: clearPlanParams ? null : (planParams ?? this.planParams),
      refDaImgPath: clearRefDaImg ? null : (refDaImgPath ?? this.refDaImgPath),
      refDaRawPath: clearRefDaRaw ? null : (refDaRawPath ?? this.refDaRawPath),
      refDaParams: refDaParams ?? this.refDaParams,
      refAImgPath: clearRefAImg ? null : (refAImgPath ?? this.refAImgPath),
      refARawPath: clearRefARaw ? null : (refARawPath ?? this.refARawPath),
      refAParams: refAParams ?? this.refAParams,
    );
  }
}

String formatLocalDateTimeInput([DateTime? dateTime]) {
  final dt = dateTime ?? DateTime.now();
  String pad(int v) => v.toString().padLeft(2, '0');
  return '${dt.year}-${pad(dt.month)}-${pad(dt.day)}T${pad(dt.hour)}:${pad(dt.minute)}';
}

class SurveySettings {
  const SurveySettings({
    this.isDarkTheme = false,
    this.projectTitle = '',
    this.surveyDateTime = '',
    this.startCoordinates = '',
    this.distoModel = DistoModel.classic,
    this.activeProjectId = 'proj_initial',
  });

  final bool isDarkTheme;
  final String projectTitle;
  final String surveyDateTime;
  final String startCoordinates;
  final DistoModel distoModel;
  final String activeProjectId;

  SurveySettings copyWith({
    bool? isDarkTheme,
    String? projectTitle,
    String? surveyDateTime,
    String? startCoordinates,
    DistoModel? distoModel,
    String? activeProjectId,
  }) {
    return SurveySettings(
      isDarkTheme: isDarkTheme ?? this.isDarkTheme,
      projectTitle: projectTitle ?? this.projectTitle,
      surveyDateTime: surveyDateTime ?? this.surveyDateTime,
      startCoordinates: startCoordinates ?? this.startCoordinates,
      distoModel: distoModel ?? this.distoModel,
      activeProjectId: activeProjectId ?? this.activeProjectId,
    );
  }
}

class SurveyDraftState {
  const SurveyDraftState({
    this.measure = '',
    this.screenImgPath,
    this.fromPoint = '',
    this.toPoint = '',
    this.notes = '',
    this.planIndex = 1,
    this.planParams,
    this.refDaImgPath,
    this.refDaRawPath,
    this.refDaParams = const CrosshairParams(),
    this.refAImgPath,
    this.refARawPath,
    this.refAParams = const CrosshairParams(),
  });

  final String measure;
  final String? screenImgPath;
  final String fromPoint;
  final String toPoint;
  final String notes;
  final int planIndex; // default 1
  final CrosshairParams? planParams;
  final String? refDaImgPath;
  final String? refDaRawPath;
  final CrosshairParams refDaParams;
  final String? refAImgPath;
  final String? refARawPath;
  final CrosshairParams refAParams;

  SurveyDraftState copyWith({
    String? measure,
    String? screenImgPath,
    bool clearScreenImg = false,
    String? fromPoint,
    String? toPoint,
    String? notes,
    int? planIndex,
    CrosshairParams? planParams,
    bool clearPlanParams = false,
    String? refDaImgPath,
    bool clearRefDaImg = false,
    String? refDaRawPath,
    bool clearRefDaRaw = false,
    CrosshairParams? refDaParams,
    String? refAImgPath,
    bool clearRefAImg = false,
    String? refARawPath,
    bool clearRefARaw = false,
    CrosshairParams? refAParams,
  }) {
    return SurveyDraftState(
      measure: measure ?? this.measure,
      screenImgPath:
          clearScreenImg ? null : (screenImgPath ?? this.screenImgPath),
      fromPoint: fromPoint ?? this.fromPoint,
      toPoint: toPoint ?? this.toPoint,
      notes: notes ?? this.notes,
      planIndex: planIndex ?? this.planIndex,
      planParams: clearPlanParams ? null : (planParams ?? this.planParams),
      refDaImgPath: clearRefDaImg ? null : (refDaImgPath ?? this.refDaImgPath),
      refDaRawPath: clearRefDaRaw ? null : (refDaRawPath ?? this.refDaRawPath),
      refDaParams: refDaParams ?? this.refDaParams,
      refAImgPath: clearRefAImg ? null : (refAImgPath ?? this.refAImgPath),
      refARawPath: clearRefARaw ? null : (refARawPath ?? this.refARawPath),
      refAParams: refAParams ?? this.refAParams,
    );
  }
}

enum VoiceField { fromPoint, toPoint, notes }

class CrosshairEditTarget {
  const CrosshairEditTarget({
    required this.isDa,
    required this.rawPath,
    required this.initialParams,
    this.existingPointId,
  });

  final bool isDa;
  final String rawPath;
  final CrosshairParams initialParams;
  final int? existingPointId;
}

class PlanExistingMarker {
  const PlanExistingMarker({
    required this.id,
    required this.code,
    required this.label,
    required this.params,
  });

  final int id;
  final String code;
  final String label;
  final CrosshairParams params;
}

class PlanEditTarget {
  const PlanEditTarget({
    required this.planIndex,
    required this.planImgPath,
    required this.labelText,
    this.initialParams,
    this.existingMarkers = const [],
    this.existingPointId,
  });

  final int planIndex; // 1 o 2
  final String planImgPath;
  final String labelText;
  final CrosshairParams? initialParams;
  final List<PlanExistingMarker> existingMarkers;
  final int? existingPointId;
}

enum ExportFormat {
  xlsx(
      'xlsx',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
  csv('csv', 'text/csv'),
  zip('zip', 'application/zip');

  const ExportFormat(this.ext, this.mimeType);
  final String ext;
  final String mimeType;
}
