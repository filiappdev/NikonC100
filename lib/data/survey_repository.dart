import 'dart:typed_data';
import 'package:image/image.dart' as img;
import '../models/survey_models.dart';
import '../platform/media_store.dart';
import 'local_database.dart';
import 'settings_store.dart';

class WorkspaceBootstrapResult {
  const WorkspaceBootstrapResult({
    required this.settings,
    required this.photoSource,
    required this.projects,
    required this.points,
    required this.activeProjectId,
  });

  final SurveySettings settings;
  final PhotoSource photoSource;
  final List<SurveyProject> projects;
  final List<SurveyPoint> points;
  final String activeProjectId;
}

class SurveyRepository {
  SurveyRepository({
    LocalDatabase? database,
    SettingsStore? settingsStore,
  })  : _db = database ?? LocalDatabase.instance,
        _settings = settingsStore ?? SettingsStore();

  final LocalDatabase _db;
  final SettingsStore _settings;

  Future<WorkspaceBootstrapResult> bootstrapWorkspaceStorage() async {
    var settings = await _settings.loadSettings();
    final photoSource = await _settings.loadPhotoSource();
    var projects = await _db.getAllProjects();
    var points = await _db.getAllPoints();
    final now = DateTime.now().millisecondsSinceEpoch;

    if (projects.isEmpty) {
      final initialId = settings.activeProjectId.isNotEmpty
          ? settings.activeProjectId
          : 'proj_initial';
      final initialProject = SurveyProject(
        id: initialId,
        projectTitle: settings.projectTitle,
        surveyDateTime: settings.surveyDateTime,
        startCoordinates: settings.startCoordinates,
        stations: settings.stations,
        distoModel: settings.distoModel,
        status: ProjectStatus.active,
        createdAtMillis: now,
        updatedAtMillis: now,
      );
      await _db.upsertProject(initialProject);
      projects = [initialProject];

      final migrated = <SurveyPoint>[];
      for (final pt in points) {
        if (pt.projectId != initialId) {
          final updated = pt.copyWith(projectId: initialId);
          await _db.upsertPoint(updated);
          migrated.add(updated);
        } else {
          migrated.add(pt);
        }
      }
      points = migrated;
    }

    var activeId = settings.activeProjectId;
    if (!projects.any((pr) => pr.id == activeId)) {
      activeId = projects.first.id;
      settings = settings.copyWith(activeProjectId: activeId);
      await _settings.setActiveProjectId(activeId);
    }

    return WorkspaceBootstrapResult(
      settings: settings,
      photoSource: photoSource,
      projects: projects,
      points: points,
      activeProjectId: activeId,
    );
  }

  Future<List<SurveyProject>> getAllProjects() => _db.getAllProjects();
  Future<void> saveProject(SurveyProject project) => _db.upsertProject(project);

  Future<void> deleteProjectAndPoints(
    SurveyProject project,
    List<SurveyPoint> projectPoints,
  ) async {
    for (final planPath in project.effectivePlans) {
      await deleteFileIfExists(planPath);
    }
    for (final pt in projectPoints) {
      await _deletePointFiles(pt);
    }
    await _db.deletePointsByProject(project.id);
    await _db.deleteProject(project.id);
  }

  Future<List<SurveyPoint>> getAllPoints() => _db.getAllPoints();

  Future<int> addPoint(SurveyPoint point) => _db.insertPoint(point);

  Future<void> upsertPoint(SurveyPoint point) => _db.upsertPoint(point);

  Future<void> updatePoint(SurveyPoint point) => _db.updatePoint(point);

  Future<void> _deletePointFiles(SurveyPoint point) async {
    await deleteFileIfExists(point.screenImgPath);
    await deleteFileIfExists(point.refDaImgPath);
    await deleteFileIfExists(point.refDaRawPath);
    await deleteFileIfExists(point.refAImgPath);
    await deleteFileIfExists(point.refARawPath);
  }

  Future<void> deletePoint(SurveyPoint point) async {
    await _deletePointFiles(point);
    await _db.deleteById(point.id);
  }

  Future<void> clearPointsForProject(
    String projectId,
    List<SurveyPoint> points,
  ) async {
    for (final pt in points) {
      await _deletePointFiles(pt);
    }
    await _db.deletePointsByProject(projectId);
  }

  Future<void> clearAll(List<SurveyPoint> points) async {
    for (final pt in points) {
      await _deletePointFiles(pt);
    }
    await _db.deleteAll();
  }

  Future<SurveySettings> loadSettings() => _settings.loadSettings();
  Future<PhotoSource> loadPhotoSource() => _settings.loadPhotoSource();
  Future<void> setPhotoSource(PhotoSource source) =>
      _settings.setPhotoSource(source);
  Future<void> setThemePreference(ThemePreference pref) =>
      _settings.setThemePreference(pref);
  Future<void> setDarkTheme(bool isDark) => _settings.setDarkTheme(isDark);
  Future<void> setProjectTitle(String title) => _settings.setProjectTitle(title);
  Future<void> setSurveyDateTime(String dateTime) =>
      _settings.setSurveyDateTime(dateTime);
  Future<void> setStartCoordinates(String coords) =>
      _settings.setStartCoordinates(coords);
  Future<void> setStations(List<SurveyStation> stations) =>
      _settings.setStations(stations);
  Future<void> setDistoModel(DistoModel model) => _settings.setDistoModel(model);
  Future<void> setActiveProjectId(String projectId) =>
      _settings.setActiveProjectId(projectId);

  Future<String> saveJpegBytes({
    required Uint8List bytes,
    required String prefix,
  }) {
    return writeMediaBytes(bytes, prefix: prefix, ext: 'jpg');
  }

  Future<String?> copyPreparedJpeg({
    required String sourcePath,
    required String prefix,
  }) async {
    final rawBytes = await readMediaBytes(sourcePath);
    if (rawBytes == null || rawBytes.isEmpty) return null;
    return saveJpegBytes(bytes: rawBytes, prefix: prefix);
  }

  Future<String?> copyAndNormalizeFileToJpeg({
    String? sourcePath,
    Uint8List? sourceBytes,
    required String prefix,
    int maxDimension = 1440,
    int quality = 88,
  }) async {
    final rawBytes = (sourceBytes != null && sourceBytes.isNotEmpty)
        ? sourceBytes
        : await readMediaBytes(sourcePath);
    if (rawBytes == null || rawBytes.isEmpty) return null;

    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return null;

    final oriented = img.bakeOrientation(decoded);
    final maxSide =
        oriented.width > oriented.height ? oriented.width : oriented.height;
    final resized = maxSide > maxDimension
        ? (oriented.width >= oriented.height
            ? img.copyResize(oriented, width: maxDimension)
            : img.copyResize(oriented, height: maxDimension))
        : oriented;

    final jpgBytes =
        Uint8List.fromList(img.encodeJpg(resized, quality: quality));
    return saveJpegBytes(bytes: jpgBytes, prefix: prefix);
  }

  Future<void> deleteFileIfExists(String? path) => deleteMediaIfExists(path);
}
