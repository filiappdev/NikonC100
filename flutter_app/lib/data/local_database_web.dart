import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/survey_models.dart';
import 'local_database_codec.dart';

class PlatformLocalDatabase {
  static const String _projectsKey = 'rilievo_web_projects_v1';
  static const String _pointsKey = 'rilievo_web_points_v1';
  static const String _nextIdKey = 'rilievo_web_next_point_id_v1';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<List<SurveyProject>> _loadProjects() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_projectsKey);
    if (raw == null || raw.isEmpty) return <SurveyProject>[];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map>()
          .map((m) => projectFromRow(Map<String, Object?>.from(m)))
          .toList();
    } catch (_) {
      return <SurveyProject>[];
    }
  }

  Future<void> _saveProjects(List<SurveyProject> projects) async {
    final prefs = await _prefs;
    await prefs.setString(
      _projectsKey,
      jsonEncode(projects.map(projectToRow).toList()),
    );
  }

  Future<List<SurveyPoint>> _loadPoints() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_pointsKey);
    if (raw == null || raw.isEmpty) return <SurveyPoint>[];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map>()
          .map((m) => pointFromRow(Map<String, Object?>.from(m)))
          .toList();
    } catch (_) {
      return <SurveyPoint>[];
    }
  }

  Future<void> _savePoints(List<SurveyPoint> points) async {
    final prefs = await _prefs;
    await prefs.setString(
      _pointsKey,
      jsonEncode(points.map(pointToRow).toList()),
    );
  }

  Future<List<SurveyProject>> getAllProjects() async {
    final list = await _loadProjects();
    list.sort((a, b) => b.updatedAtMillis.compareTo(a.updatedAtMillis));
    return list;
  }

  Future<void> upsertProject(SurveyProject project) async {
    final list = await _loadProjects();
    final idx = list.indexWhere((p) => p.id == project.id);
    if (idx >= 0) {
      list[idx] = project;
    } else {
      list.add(project);
    }
    await _saveProjects(list);
  }

  Future<void> deleteProject(String projectId) async {
    final list = await _loadProjects();
    list.removeWhere((p) => p.id == projectId);
    await _saveProjects(list);
  }

  Future<List<SurveyPoint>> getAllPoints() async {
    final list = await _loadPoints();
    list.sort((a, b) {
      final tsCmp = a.timestampMillis.compareTo(b.timestampMillis);
      return tsCmp != 0 ? tsCmp : a.id.compareTo(b.id);
    });
    return list;
  }

  Future<int> insertPoint(SurveyPoint point) async {
    final prefs = await _prefs;
    final list = await _loadPoints();
    var maxId = prefs.getInt(_nextIdKey) ?? 0;
    for (final pt in list) {
      if (pt.id > maxId) maxId = pt.id;
    }
    final nextId = maxId + 1;
    await prefs.setInt(_nextIdKey, nextId);
    list.add(point.copyWith(id: nextId));
    await _savePoints(list);
    return nextId;
  }

  Future<void> upsertPoint(SurveyPoint point) async {
    final list = await _loadPoints();
    final idx = list.indexWhere((p) => p.id == point.id);
    if (idx >= 0) {
      list[idx] = point;
    } else {
      list.add(point);
    }
    await _savePoints(list);
  }

  Future<void> updatePoint(SurveyPoint point) async {
    final list = await _loadPoints();
    final idx = list.indexWhere((p) => p.id == point.id);
    if (idx >= 0) {
      list[idx] = point;
      await _savePoints(list);
    }
  }

  Future<void> deleteById(int id) async {
    final list = await _loadPoints();
    list.removeWhere((p) => p.id == id);
    await _savePoints(list);
  }

  Future<void> deletePointsByProject(String projectId) async {
    final list = await _loadPoints();
    list.removeWhere((p) => p.projectId == projectId);
    await _savePoints(list);
  }

  Future<void> deleteAll() async {
    await _savePoints(const <SurveyPoint>[]);
  }
}
