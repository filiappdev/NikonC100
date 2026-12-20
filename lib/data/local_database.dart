import '../models/survey_models.dart';
import 'local_database_stub.dart'
    if (dart.library.io) 'local_database_io.dart'
    if (dart.library.js_interop) 'local_database_web.dart';

class LocalDatabase {
  LocalDatabase._();
  static final LocalDatabase instance = LocalDatabase._();

  final PlatformLocalDatabase _impl = PlatformLocalDatabase();

  Future<List<SurveyProject>> getAllProjects() => _impl.getAllProjects();
  Future<void> upsertProject(SurveyProject project) =>
      _impl.upsertProject(project);
  Future<void> deleteProject(String projectId) =>
      _impl.deleteProject(projectId);
  Future<List<SurveyPoint>> getAllPoints() => _impl.getAllPoints();
  Future<int> insertPoint(SurveyPoint point) => _impl.insertPoint(point);
  Future<void> upsertPoint(SurveyPoint point) => _impl.upsertPoint(point);
  Future<void> updatePoint(SurveyPoint point) => _impl.updatePoint(point);
  Future<void> deleteById(int id) => _impl.deleteById(id);
  Future<void> deletePointsByProject(String projectId) =>
      _impl.deletePointsByProject(projectId);
  Future<void> deleteAll() => _impl.deleteAll();
}
