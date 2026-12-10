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
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE survey_projects (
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

        await db.execute('''
          CREATE TABLE survey_points (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            projectId TEXT NOT NULL DEFAULT 'proj_initial',
            timestampMillis INTEGER NOT NULL,
            distoModel TEXT NOT NULL,
            measure TEXT NOT NULL,
            screenImgPath TEXT,
            fromPoint TEXT NOT NULL,
            toPoint TEXT NOT NULL,
            notes TEXT NOT NULL,
            planIndex INTEGER NOT NULL DEFAULT 1,
            planX REAL,
            planY REAL,
            planScale REAL,
            planAngle REAL,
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
          await db.execute(
            "ALTER TABLE survey_points ADD COLUMN projectId TEXT NOT NULL DEFAULT 'proj_initial'",
          );
          await db.execute(
            'ALTER TABLE survey_points ADD COLUMN planIndex INTEGER NOT NULL DEFAULT 1',
          );
          await db.execute('ALTER TABLE survey_points ADD COLUMN planX REAL');
          await db.execute('ALTER TABLE survey_points ADD COLUMN planY REAL');
          await db
              .execute('ALTER TABLE survey_points ADD COLUMN planScale REAL');
          await db
              .execute('ALTER TABLE survey_points ADD COLUMN planAngle REAL');
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_survey_points_project ON survey_points(projectId)',
          );
        }
      },
    );
    return _db!;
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
        'plan1ImgPath': p.plan1ImgPath,
        'plan2ImgPath': p.plan2ImgPath,
        'status': p.status.wireName,
        'createdAtMillis': p.createdAtMillis,
        'updatedAtMillis': p.updatedAtMillis,
      };

  SurveyProject _projectFromRow(Map<String, Object?> row) => SurveyProject(
        id: (row['id'] as String?) ?? 'proj_initial',
        projectTitle: (row['projectTitle'] as String?) ?? '',
        surveyDateTime: (row['surveyDateTime'] as String?) ?? '',
        startCoordinates: (row['startCoordinates'] as String?) ?? '',
        plan1ImgPath: row['plan1ImgPath'] as String?,
        plan2ImgPath: row['plan2ImgPath'] as String?,
        status: ProjectStatus.fromName(row['status'] as String?),
        createdAtMillis: (row['createdAtMillis'] as int?) ?? 0,
        updatedAtMillis: (row['updatedAtMillis'] as int?) ?? 0,
      );

  Map<String, Object?> _toRow(SurveyPoint pt) => {
        'id': pt.id,
        'projectId': pt.projectId,
        'timestampMillis': pt.timestampMillis,
        'distoModel': pt.distoModel.wireName,
        'measure': pt.measure,
        'screenImgPath': pt.screenImgPath,
        'fromPoint': pt.fromPoint,
        'toPoint': pt.toPoint,
        'notes': pt.notes,
        'planIndex': pt.planIndex,
        'planX': pt.planParams?.xPct,
        'planY': pt.planParams?.yPct,
        'planScale': pt.planParams?.scale,
        'planAngle': pt.planParams?.angleDeg,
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

    return SurveyPoint(
      id: (row['id'] as int?) ?? 0,
      projectId: (row['projectId'] as String?) ?? 'proj_initial',
      timestampMillis: (row['timestampMillis'] as int?) ?? 0,
      distoModel: DistoModel.fromName(row['distoModel'] as String?),
      measure: (row['measure'] as String?) ?? '',
      screenImgPath: row['screenImgPath'] as String?,
      fromPoint: (row['fromPoint'] as String?) ?? '',
      toPoint: (row['toPoint'] as String?) ?? '',
      notes: (row['notes'] as String?) ?? '',
      planIndex: ((row['planIndex'] as int?) ?? 1) == 2 ? 2 : 1,
      planParams: planParams,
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
