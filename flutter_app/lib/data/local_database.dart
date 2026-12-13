import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/survey_models.dart';

class LocalDatabase {
  LocalDatabase._();
  static final LocalDatabase instance = LocalDatabase._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'rilievo_disto.db');
    _db = await openDatabase(
      path,
      version: 3,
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
    return rows.map(_projectFromRow).toList();
  }

  Future<void> upsertProject(SurveyProject project) async {
    final db = await database;
    await db.insert(
      'survey_projects',
      _projectToRow(project),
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
    return rows.map(_fromRow).toList();
  }

  Future<int> insertPoint(SurveyPoint point) async {
    final db = await database;
    final map = _toRow(point)..remove('id');
    return db.insert('survey_points', map);
  }

  Future<void> upsertPoint(SurveyPoint point) async {
    final db = await database;
    await db.insert(
      'survey_points',
      _toRow(point),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updatePoint(SurveyPoint point) async {
    final db = await database;
    await db.update(
      'survey_points',
      _toRow(point),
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

  Map<String, Object?> _projectToRow(SurveyProject p) => {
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

  SurveyProject _projectFromRow(Map<String, Object?> row) {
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
      createdAtMillis: (row['createdAtMillis'] as int?) ?? 0,
      updatedAtMillis: (row['updatedAtMillis'] as int?) ?? 0,
    );
  }

  Map<String, Object?> _toRow(SurveyPoint pt) => {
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

  SurveyPoint _fromRow(Map<String, Object?> row) {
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
      id: (row['id'] as int?) ?? 0,
      projectId: (row['projectId'] as String?) ?? 'proj_initial',
      timestampMillis: (row['timestampMillis'] as int?) ?? 0,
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
      planIndex: ((row['planIndex'] as int?) ?? 1) == 2 ? 2 : 1,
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
}
