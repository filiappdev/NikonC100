import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/survey_models.dart';
import 'local_database_codec.dart';

class PlatformLocalDatabase {
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'rilievo_disto.db');
    _db = await openDatabase(
      path,
      version: 4,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE survey_projects (
            id TEXT PRIMARY KEY,
            projectTitle TEXT NOT NULL,
            surveyDateTime TEXT NOT NULL,
            startCoordinates TEXT NOT NULL,
            stationsJson TEXT NOT NULL DEFAULT '[{"name":"","height":""}]',
            distoModel TEXT NOT NULL DEFAULT 'CLASSIC',
            plan1ImgPath TEXT,
            plan2ImgPath TEXT,
            planImgPathsJson TEXT,
            status TEXT NOT NULL,
            createdAtMillis INTEGER NOT NULL,
            updatedAtMillis INTEGER NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE survey_points (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            projectId TEXT NOT NULL DEFAULT 'proj_initial',
            timestampMillis INTEGER NOT NULL,
            distoModel TEXT NOT NULL,
            measure TEXT NOT NULL,
            ha TEXT NOT NULL DEFAULT '',
            hd TEXT NOT NULL DEFAULT '',
            vd TEXT NOT NULL DEFAULT '',
            screenImgPath TEXT,
            fromPoint TEXT NOT NULL,
            toPoint TEXT NOT NULL,
            prismHeight TEXT NOT NULL DEFAULT '',
            notes TEXT NOT NULL,
            planIndex INTEGER NOT NULL DEFAULT 1,
            planX REAL,
            planY REAL,
            planScale REAL,
            planAngle REAL,
            refDaNotes TEXT NOT NULL DEFAULT '',
            refDaImgPath TEXT,
            refDaRawPath TEXT,
            refDaX REAL NOT NULL,
            refDaY REAL NOT NULL,
            refDaScale REAL NOT NULL,
            refDaAngle REAL NOT NULL,
            refAImgPath TEXT,
            refARawPath TEXT,
            refAX REAL NOT NULL,
            refAY REAL NOT NULL,
            refAScale REAL NOT NULL,
            refAAngle REAL NOT NULL
          )
        ''');

        await db.execute(
          'CREATE INDEX idx_survey_points_project ON survey_points(projectId)',
        );
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS survey_projects (
              id TEXT PRIMARY KEY,
              projectTitle TEXT NOT NULL,
              surveyDateTime TEXT NOT NULL,
              startCoordinates TEXT NOT NULL,
              plan1ImgPath TEXT,
              plan2ImgPath TEXT,
              status TEXT NOT NULL,
              createdAtMillis INTEGER NOT NULL,
              updatedAtMillis INTEGER NOT NULL
            )
          ''');
          await _addColumnIfMissing(
            db,
            'survey_points',
            'projectId',
            "TEXT NOT NULL DEFAULT 'proj_initial'",
          );
          await _addColumnIfMissing(
            db,
            'survey_points',
            'planIndex',
            'INTEGER NOT NULL DEFAULT 1',
          );
          await _addColumnIfMissing(db, 'survey_points', 'planX', 'REAL');
          await _addColumnIfMissing(db, 'survey_points', 'planY', 'REAL');
          await _addColumnIfMissing(db, 'survey_points', 'planScale', 'REAL');
          await _addColumnIfMissing(db, 'survey_points', 'planAngle', 'REAL');
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_survey_points_project ON survey_points(projectId)',
          );
        }
        if (oldVersion < 3) {
          await _addColumnIfMissing(
            db,
            'survey_projects',
            'stationsJson',
            'TEXT NOT NULL DEFAULT \'[{"name":"","height":""}]\'',
          );
          await _addColumnIfMissing(
            db,
            'survey_projects',
            'distoModel',
            "TEXT NOT NULL DEFAULT 'CLASSIC'",
          );
          await _addColumnIfMissing(
            db,
            'survey_points',
            'ha',
            "TEXT NOT NULL DEFAULT ''",
          );
          await _addColumnIfMissing(
            db,
            'survey_points',
            'hd',
            "TEXT NOT NULL DEFAULT ''",
          );
          await _addColumnIfMissing(
            db,
            'survey_points',
            'vd',
            "TEXT NOT NULL DEFAULT ''",
          );
          await _addColumnIfMissing(
            db,
            'survey_points',
            'prismHeight',
            "TEXT NOT NULL DEFAULT ''",
          );
          await _addColumnIfMissing(
            db,
            'survey_points',
            'refDaNotes',
            "TEXT NOT NULL DEFAULT ''",
          );
        }
        if (oldVersion < 4) {
          await _addColumnIfMissing(
            db,
            'survey_projects',
            'planImgPathsJson',
            'TEXT',
          );
        }
      },
    );
    return _db!;
  }

  Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    final cols = await db.rawQuery('PRAGMA table_info($table)');
    final exists = cols.any((c) => c['name'] == column);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  Future<List<SurveyProject>> getAllProjects() async {
    final db = await database;
    final rows = await db.query(
      'survey_projects',
      orderBy: 'updatedAtMillis DESC',
    );
    return rows.map(projectFromRow).toList();
  }

  Future<void> upsertProject(SurveyProject project) async {
    final db = await database;
    await db.insert(
      'survey_projects',
      projectToRow(project),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteProject(String projectId) async {
    final db = await database;
    await db.delete(
      'survey_projects',
      where: 'id = ?',
      whereArgs: [projectId],
    );
  }

  Future<List<SurveyPoint>> getAllPoints() async {
    final db = await database;
    final rows = await db.query(
      'survey_points',
      orderBy: 'timestampMillis ASC, id ASC',
    );
    return rows.map(pointFromRow).toList();
  }

  Future<int> insertPoint(SurveyPoint point) async {
    final db = await database;
    final map = pointToRow(point)..remove('id');
    return db.insert('survey_points', map);
  }

  Future<void> upsertPoint(SurveyPoint point) async {
    final db = await database;
    await db.insert(
      'survey_points',
      pointToRow(point),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updatePoint(SurveyPoint point) async {
    final db = await database;
    await db.update(
      'survey_points',
      pointToRow(point),
      where: 'id = ?',
      whereArgs: [point.id],
    );
  }

  Future<void> deleteById(int id) async {
    final db = await database;
    await db.delete('survey_points', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deletePointsByProject(String projectId) async {
    final db = await database;
    await db.delete(
      'survey_points',
      where: 'projectId = ?',
      whereArgs: [projectId],
    );
  }

  Future<void> deleteAll() async {
    final db = await database;
    await db.delete('survey_points');
  }
}
