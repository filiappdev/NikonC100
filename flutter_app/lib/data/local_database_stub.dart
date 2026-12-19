import '../models/survey_models.dart';

class PlatformLocalDatabase {
  Future<List<SurveyProject>> getAllProjects() async => const [];
  Future<void> upsertProject(SurveyProject project) async {}
  Future<void> deleteProject(String projectId) async {}
  Future<List<SurveyPoint>> getAllPoints() async => const [];
  Future<int> insertPoint(SurveyPoint point) async => 1;
  Future<void> upsertPoint(SurveyPoint point) async {}
  Future<void> updatePoint(SurveyPoint point) async {}
  Future<void> deleteById(int id) async {}
  Future<void> deletePointsByProject(String projectId) async {}
  Future<void> deleteAll() async {}
}
