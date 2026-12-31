import 'dart:convert';

enum ThemePreference {
  system('Sistema', 'SYSTEM'),
  light('Chiaro', 'LIGHT'),
  dark('Scuro', 'DARK');

  const ThemePreference(this.label, this.wireName);
  final String label;
  final String wireName;

  static ThemePreference fromWire(String? raw) {
    switch ((raw ?? '').toUpperCase()) {
      case 'LIGHT':
        return ThemePreference.light;
      case 'DARK':
        return ThemePreference.dark;
      default:
        return ThemePreference.system;
    }
  }
}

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

enum PlanMarkerColor { red, blue }

enum PlanMarkerKind { station, point }

const int kDefaultPlanCount = 2;
const int kMaxPlanCount = 20;

int normalizePlanIndex(int? raw, [int maxPlanCount = kMaxPlanCount]) {
  final safeMax = maxPlanCount.clamp(kDefaultPlanCount, kMaxPlanCount);
  final n = raw ?? 1;
  if (n < 1) return 1;
  if (n > safeMax) return safeMax;
  return n;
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

class SurveyStation {
  const SurveyStation({
    this.name = '',
    this.height = '',
    this.groundElevation = '',
    this.planIndex = 1,
    this.planParams,
  });

  final String name;
  final String height;
  final String groundElevation;
  final int planIndex;
  final CrosshairParams? planParams;

  SurveyStation copyWith({
    String? name,
    String? height,
    String? groundElevation,
    int? planIndex,
    CrosshairParams? planParams,
    bool clearPlanParams = false,
  }) {
    return SurveyStation(
      name: name ?? this.name,
      height: height ?? this.height,
      groundElevation: groundElevation ?? this.groundElevation,
      planIndex: planIndex ?? this.planIndex,
      planParams: clearPlanParams ? null : (planParams ?? this.planParams),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'height': height,
        'groundElevation': groundElevation,
        'planIndex': normalizePlanIndex(planIndex),
        'planParams': planParams?.toMap(),
      };

  factory SurveyStation.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const SurveyStation();
    final rawPlan = (map['planIndex'] as num?)?.toInt();
    final rawParams = map['planParams'];
    return SurveyStation(
      name: (map['name'] as String?) ?? '',
      height: (map['height'] as String?) ?? '',
      groundElevation: (map['groundElevation'] as String?) ?? '',
      planIndex: normalizePlanIndex(rawPlan),
      planParams: rawParams is Map<String, dynamic>
          ? CrosshairParams.fromMap(rawParams)
          : (rawParams is Map
              ? CrosshairParams.fromMap(Map<String, dynamic>.from(rawParams))
              : null),
    );
  }

  static List<SurveyStation> normalizeList(dynamic rawList,
      {String? legacyStationName, String? legacyStationHeight}) {
    if (rawList is List && rawList.isNotEmpty) {
      final parsed = rawList
          .take(20)
          .whereType<Map>()
          .map((m) => SurveyStation.fromMap(Map<String, dynamic>.from(m)))
          .toList();
      if (parsed.isNotEmpty) return parsed;
    }
    return [
      SurveyStation(
        name: legacyStationName ?? '',
        height: legacyStationHeight ?? '',
      ),
    ];
  }

  static String encodeJson(List<SurveyStation> stations) {
    final safe =
        stations.isEmpty ? const [SurveyStation()] : stations.take(20).toList();
    return jsonEncode(safe.map((s) => s.toMap()).toList());
  }

  static List<SurveyStation> decodeJson(String? rawJson,
      {String? legacyCoords}) {
    if (rawJson != null && rawJson.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawJson);
        return normalizeList(decoded);
      } catch (_) {}
    }
    return [SurveyStation(name: '', height: legacyCoords ?? '')];
  }
}

List<String?> normalizePlanPathsList({
  List<String?>? planImgPaths,
  String? plan1ImgPath,
  String? plan2ImgPath,
}) {
  final list = <String?>[
    if (planImgPaths != null) ...planImgPaths.take(kMaxPlanCount),
  ];
  while (list.length < kDefaultPlanCount) {
    list.add(null);
  }
  if ((list[0] == null || list[0]!.isEmpty) &&
      plan1ImgPath != null &&
      plan1ImgPath.isNotEmpty) {
    list[0] = plan1ImgPath;
  }
  if ((list[1] == null || list[1]!.isEmpty) &&
      plan2ImgPath != null &&
      plan2ImgPath.isNotEmpty) {
    list[1] = plan2ImgPath;
  }
  return list;
}

class SurveyProject {
  const SurveyProject({
    required this.id,
    this.projectTitle = '',
    this.surveyDateTime = '',
    this.startCoordinates = '',
    this.stations = const [SurveyStation()],
    this.distoModel = DistoModel.classic,
    this.plan1ImgPath,
    this.plan2ImgPath,
    this.planImgPaths = const [null, null],
    this.status = ProjectStatus.active,
    required this.createdAtMillis,
    required this.updatedAtMillis,
  });

  final String id;
  final String projectTitle;
  final String surveyDateTime;
  final String startCoordinates;
  final List<SurveyStation> stations;
  final DistoModel distoModel;
  final String? plan1ImgPath;
  final String? plan2ImgPath;
  final List<String?> planImgPaths;
  final ProjectStatus status;
  final int createdAtMillis;
  final int updatedAtMillis;

  List<String?> get effectivePlans => normalizePlanPathsList(
        planImgPaths: planImgPaths,
        plan1ImgPath: plan1ImgPath,
        plan2ImgPath: plan2ImgPath,
      );

  String? planImageAt(int planIndex) {
    final plans = effectivePlans;
    final idx = normalizePlanIndex(planIndex, plans.length) - 1;
    final p = plans[idx];
    return (p != null && p.isNotEmpty) ? p : null;
  }

  bool get hasAnyPlan =>
      effectivePlans.any((p) => p != null && p.isNotEmpty);

  SurveyProject copyWith({
    String? id,
    String? projectTitle,
    String? surveyDateTime,
    String? startCoordinates,
    List<SurveyStation>? stations,
    DistoModel? distoModel,
    String? plan1ImgPath,
    bool clearPlan1Img = false,
    String? plan2ImgPath,
    bool clearPlan2Img = false,
    List<String?>? planImgPaths,
    ProjectStatus? status,
    int? createdAtMillis,
    int? updatedAtMillis,
  }) {
    final nextP1 = clearPlan1Img ? null : (plan1ImgPath ?? this.plan1ImgPath);
    final nextP2 = clearPlan2Img ? null : (plan2ImgPath ?? this.plan2ImgPath);
    final List<String?> nextPlans;
    if (planImgPaths != null) {
      nextPlans = [
        for (var i = 0; i < planImgPaths.length.clamp(0, kMaxPlanCount); i++)
          planImgPaths[i],
      ];
      while (nextPlans.length < kDefaultPlanCount) {
        nextPlans.add(null);
      }
    } else {
      final base = effectivePlans;
      base[0] = nextP1;
      if (base.length > 1) base[1] = nextP2;
      nextPlans = base;
    }
    return SurveyProject(
      id: id ?? this.id,
      projectTitle: projectTitle ?? this.projectTitle,
      surveyDateTime: surveyDateTime ?? this.surveyDateTime,
      startCoordinates: startCoordinates ?? this.startCoordinates,
      stations: stations ?? this.stations,
      distoModel: distoModel ?? this.distoModel,
      plan1ImgPath: nextPlans.isNotEmpty ? nextPlans[0] : nextP1,
      plan2ImgPath: nextPlans.length > 1 ? nextPlans[1] : nextP2,
      planImgPaths: nextPlans,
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
    this.ha = '',
    this.hd = '',
    this.vd = '',
    this.screenImgPath,
    this.fromPoint = '',
    this.toPoint = '',
    this.prismHeight = '',
    this.notes = '',
    this.planIndex = 1,
    this.planParams,
    this.refDaNotes = '',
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
  final String ha;
  final String hd;
  final String vd;
  final String? screenImgPath;
  final String fromPoint;
  final String toPoint;
  final String prismHeight;
  final String notes;
  final int planIndex; // 1 o 2
  final CrosshairParams? planParams;
  final String refDaNotes;
  final String? refDaImgPath;
  final String? refDaRawPath;
  final CrosshairParams refDaParams;
  final String? refAImgPath;
  final String? refARawPath;
  final CrosshairParams refAParams;

  String get effectiveHd => hd.trim().isNotEmpty ? hd.trim() : measure.trim();

  SurveyPoint copyWith({
    int? id,
    String? projectId,
    int? timestampMillis,
    DistoModel? distoModel,
    String? measure,
    String? ha,
    String? hd,
    String? vd,
    String? screenImgPath,
    bool clearScreenImg = false,
    String? fromPoint,
    String? toPoint,
    String? prismHeight,
    String? notes,
    int? planIndex,
    CrosshairParams? planParams,
    bool clearPlanParams = false,
    String? refDaNotes,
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
      ha: ha ?? this.ha,
      hd: hd ?? this.hd,
      vd: vd ?? this.vd,
      screenImgPath:
          clearScreenImg ? null : (screenImgPath ?? this.screenImgPath),
      fromPoint: fromPoint ?? this.fromPoint,
      toPoint: toPoint ?? this.toPoint,
      prismHeight: prismHeight ?? this.prismHeight,
      notes: notes ?? this.notes,
      planIndex: planIndex ?? this.planIndex,
      planParams: clearPlanParams ? null : (planParams ?? this.planParams),
      refDaNotes: refDaNotes ?? this.refDaNotes,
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
    this.themePreference = ThemePreference.system,
    this.isDarkTheme = false,
    this.projectTitle = '',
    this.surveyDateTime = '',
    this.startCoordinates = '',
    this.stations = const [SurveyStation()],
    this.distoModel = DistoModel.classic,
    this.activeProjectId = 'proj_initial',
  });

  final ThemePreference themePreference;
  final bool isDarkTheme;
  final String projectTitle;
  final String surveyDateTime;
  final String startCoordinates;
  final List<SurveyStation> stations;
  final DistoModel distoModel;
  final String activeProjectId;

  SurveySettings copyWith({
    ThemePreference? themePreference,
    bool? isDarkTheme,
    String? projectTitle,
    String? surveyDateTime,
    String? startCoordinates,
    List<SurveyStation>? stations,
    DistoModel? distoModel,
    String? activeProjectId,
  }) {
    return SurveySettings(
      themePreference: themePreference ?? this.themePreference,
      isDarkTheme: isDarkTheme ?? this.isDarkTheme,
      projectTitle: projectTitle ?? this.projectTitle,
      surveyDateTime: surveyDateTime ?? this.surveyDateTime,
      startCoordinates: startCoordinates ?? this.startCoordinates,
      stations: stations ?? this.stations,
      distoModel: distoModel ?? this.distoModel,
      activeProjectId: activeProjectId ?? this.activeProjectId,
    );
  }
}

class SurveyDraftState {
  const SurveyDraftState({
    this.measure = '',
    this.ha = '',
    this.hd = '',
    this.vd = '',
    this.screenImgPath,
    this.fromPoint = '',
    this.toPoint = '',
    this.prismHeight = '',
    this.notes = '',
    this.planIndex = 1,
    this.planParams,
    this.refDaNotes = '',
    this.refDaImgPath,
    this.refDaRawPath,
    this.refDaParams = const CrosshairParams(),
    this.refAImgPath,
    this.refARawPath,
    this.refAParams = const CrosshairParams(),
  });

  final String measure;
  final String ha;
  final String hd;
  final String vd;
  final String? screenImgPath;
  final String fromPoint;
  final String toPoint;
  final String prismHeight;
  final String notes;
  final int planIndex; // default 1
  final CrosshairParams? planParams;
  final String refDaNotes;
  final String? refDaImgPath;
  final String? refDaRawPath;
  final CrosshairParams refDaParams;
  final String? refAImgPath;
  final String? refARawPath;
  final CrosshairParams refAParams;

  SurveyDraftState copyWith({
    String? measure,
    String? ha,
    String? hd,
    String? vd,
    String? screenImgPath,
    bool clearScreenImg = false,
    String? fromPoint,
    String? toPoint,
    String? prismHeight,
    String? notes,
    int? planIndex,
    CrosshairParams? planParams,
    bool clearPlanParams = false,
    String? refDaNotes,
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
      ha: ha ?? this.ha,
      hd: hd ?? this.hd,
      vd: vd ?? this.vd,
      screenImgPath:
          clearScreenImg ? null : (screenImgPath ?? this.screenImgPath),
      fromPoint: fromPoint ?? this.fromPoint,
      toPoint: toPoint ?? this.toPoint,
      prismHeight: prismHeight ?? this.prismHeight,
      notes: notes ?? this.notes,
      planIndex: planIndex ?? this.planIndex,
      planParams: clearPlanParams ? null : (planParams ?? this.planParams),
      refDaNotes: refDaNotes ?? this.refDaNotes,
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
    this.pointName = '',
  });

  final bool isDa;
  final String rawPath;
  final CrosshairParams initialParams;
  final int? existingPointId;
  final String pointName;
}

class PlanExistingMarker {
  const PlanExistingMarker({
    required this.id,
    required this.code,
    this.label = '',
    required this.params,
    this.subLabel = '',
    this.color = PlanMarkerColor.blue,
    this.kind,
  });

  final int id;
  final String code;
  final String label;
  final CrosshairParams params;
  final String subLabel;
  final PlanMarkerColor color;
  final PlanMarkerKind? kind;

  PlanMarkerKind get resolvedKind =>
      kind ??
      (color == PlanMarkerColor.red
          ? PlanMarkerKind.station
          : PlanMarkerKind.point);
}

class PlanEditTarget {
  const PlanEditTarget({
    required this.planIndex,
    required this.planImgPath,
    required this.labelText,
    this.subLabel = '',
    this.initialParams,
    this.existingMarkers = const [],
    this.existingPointId,
    this.stationIndex,
    this.markerColor = PlanMarkerColor.blue,
    this.kind,
    this.availablePlans = const [],
  });

  final int planIndex;
  final String planImgPath;
  final String labelText;
  final String subLabel;
  final CrosshairParams? initialParams;
  final List<PlanExistingMarker> existingMarkers;
  final int? existingPointId;
  final int? stationIndex;
  final PlanMarkerColor markerColor;
  final PlanMarkerKind? kind;
  final List<String?> availablePlans;

  PlanMarkerKind get resolvedKind =>
      kind ??
      (markerColor == PlanMarkerColor.red
          ? PlanMarkerKind.station
          : PlanMarkerKind.point);
}

enum ExportFormat {
  xlsx(
      'xlsx',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
  dxf('dxf', 'application/dxf'),
  csv('csv', 'text/csv'),
  zip('zip', 'application/zip');

  const ExportFormat(this.ext, this.mimeType);
  final String ext;
  final String mimeType;
}
