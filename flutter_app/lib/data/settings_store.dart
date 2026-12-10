import 'package:shared_preferences/shared_preferences.dart';
import '../models/survey_models.dart';

class SettingsStore {
  static const _keyDarkTheme = 'is_dark_theme';
  static const _keyProjectTitle = 'project_title';
  static const _keySurveyDateTime = 'survey_date_time';
  static const _keyStartCoordinates = 'start_coordinates';
  static const _keyDistoModel = 'disto_model';
  static const _keyPhotoSource = 'photo_source';
  static const _keyActiveProjectId = 'active_project_id';

  Future<SurveySettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final savedDate = prefs.getString(_keySurveyDateTime)?.trim() ?? '';
    return SurveySettings(
      isDarkTheme: prefs.getBool(_keyDarkTheme) ?? false,
      projectTitle: prefs.getString(_keyProjectTitle) ?? '',
      surveyDateTime:
          savedDate.isNotEmpty ? savedDate : formatLocalDateTimeInput(),
      startCoordinates: prefs.getString(_keyStartCoordinates) ?? '',
      distoModel: DistoModel.fromName(prefs.getString(_keyDistoModel)),
      activeProjectId:
          prefs.getString(_keyActiveProjectId)?.trim().isNotEmpty == true
              ? prefs.getString(_keyActiveProjectId)!
              : 'proj_initial',
    );
  }

  Future<PhotoSource> loadPhotoSource() async {
    final prefs = await SharedPreferences.getInstance();
    return PhotoSource.fromName(prefs.getString(_keyPhotoSource));
  }

  Future<void> setPhotoSource(PhotoSource source) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPhotoSource, source.wireName);
  }

  Future<void> setDarkTheme(bool isDark) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDarkTheme, isDark);
  }

  Future<void> setProjectTitle(String title) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyProjectTitle, title);
  }

  Future<void> setSurveyDateTime(String dateTime) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySurveyDateTime, dateTime);
  }

  Future<void> setStartCoordinates(String coordinates) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyStartCoordinates, coordinates);
  }

  Future<void> setDistoModel(DistoModel model) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDistoModel, model.wireName);
  }

  Future<void> setActiveProjectId(String projectId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyActiveProjectId, projectId);
  }
}
