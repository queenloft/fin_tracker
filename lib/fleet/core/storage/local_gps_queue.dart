import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../../domain/models/location_point.dart';

/// Persistent SQLite offline queue for GPS samples captured during poor/no connectivity.
class LocalGpsQueue {
  static final LocalGpsQueue instance = LocalGpsQueue._();
  LocalGpsQueue._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'machan_fleet_gps_queue.db');
    _db = await openDatabase(
      fullPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE gps_queue (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            vehicle_id TEXT NOT NULL,
            trip_id TEXT NOT NULL,
            driver_id TEXT NOT NULL,
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            speed_kmh REAL NOT NULL,
            accuracy REAL NOT NULL,
            heading REAL NOT NULL,
            is_mocked INTEGER NOT NULL DEFAULT 0,
            status_at_point TEXT NOT NULL,
            recorded_at_ms INTEGER NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_gps_queue_trip ON gps_queue(trip_id, recorded_at_ms)',
        );
      },
    );
    return _db!;
  }

  Future<int> enqueue(LocationPoint point) async {
    final db = await database;
    return db.insert('gps_queue', point.toSqlite());
  }

  Future<List<LocationPoint>> peekBatch({int limit = 40}) async {
    final db = await database;
    final rows = await db.query(
      'gps_queue',
      orderBy: 'recorded_at_ms ASC',
      limit: limit,
    );
    return rows.map(LocationPoint.fromSqlite).toList();
  }

  Future<void> deleteByIds(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await database;
    final placeholders = List.filled(ids.length, '?').join(',');
    await db.delete(
      'gps_queue',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }

  Future<int> pendingCount({String? tripId}) async {
    final db = await database;
    final result = await db.rawQuery(
      tripId == null
          ? 'SELECT COUNT(*) as c FROM gps_queue'
          : 'SELECT COUNT(*) as c FROM gps_queue WHERE trip_id = ?',
      tripId == null ? null : [tripId],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<void> clearAll() async {
    final db = await database;
    await db.delete('gps_queue');
  }
}
