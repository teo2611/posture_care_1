// db_service.dart
import 'dart:async';
import 'dart:io';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path_provider/path_provider.dart';

typedef SaveCsvFn = Future<String> Function(int sessionId, String csv);

class DBService {
  static Database? _db;

  /// Optional helper para exportar CSV desde UI.
  /// Se asigna internamente a saveSessionHourlyCsv.
  static SaveCsvFn? saveSessionHourlyCsv;

  static Future<Database> initDB() async {
    if (_db != null) return _db!;

    final databasesPath = await getDatabasesPath();
    final path = join(databasesPath, 'posture_app.db');

    _db = await openDatabase(
      path,
      version: 2,
      onCreate: (db, version) async {
        // Crear tablas desde cero
        await db.execute('''
          CREATE TABLE telemetry_points (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            ts INTEGER,
            angle REAL,
            offset REAL,
            threshold REAL,
            good INTEGER,
            gx REAL, gy REAL, gz REAL,
            ax REAL, ay REAL, az REAL,
            session_id INTEGER
          )
        ''');

        await db.execute('''
          CREATE TABLE sessions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            start_ts INTEGER,
            end_ts INTEGER,
            total_seconds INTEGER,
            good_seconds INTEGER,
            bad_seconds INTEGER
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // Si actualizamos desde versión 1 -> 2, aseguramos columna session_id
        if (oldVersion < 2) {
          // Añadir columna session_id si no existe
          final info = await db.rawQuery("PRAGMA table_info('telemetry_points')");
          final cols = info.map((r) => r['name'] as String).toList();
          if (!cols.contains('session_id')) {
            await db.execute('ALTER TABLE telemetry_points ADD COLUMN session_id INTEGER;');
          }
        }
      },
    );

    // También por si la DB ya existía en otra versión fuera de onUpgrade:
    await _ensureSessionIdColumnExists();

    // Inicializar helper para guardar CSV (usa path_provider)
    saveSessionHourlyCsv = (int sessionId, String csv) async {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/session_${sessionId}_hours_${DateTime.now().millisecondsSinceEpoch}.csv');
      await file.writeAsString(csv);
      return file.path;
    };

    return _db!;
  }

  static Future<void> _ensureSessionIdColumnExists() async {
    final db = await initDB();
    final info = await db.rawQuery("PRAGMA table_info('telemetry_points')");
    final cols = info.map((r) => r['name'] as String).toList();
    if (!cols.contains('session_id')) {
      await db.execute('ALTER TABLE telemetry_points ADD COLUMN session_id INTEGER;');
    }
  }

  /// Inserta un punto de telemetría.
  /// El mapa puede incluir 'session_id' para asociarlo a la sesión correspondiente.
  static Future<int> insertTelemetryPoint(Map<String, dynamic> p) async {
    final db = await initDB();
    // Asegurarse de que ts exista
    if (!p.containsKey('ts')) {
      p['ts'] = DateTime.now().millisecondsSinceEpoch;
    }
    // Forzar good a int 0/1 si viene bool
    if (p.containsKey('good')) {
      final g = p['good'];
      if (g is bool) p['good'] = g ? 1 : 0;
    }
    return await db.insert('telemetry_points', p);
  }

  /// Inserta una sesión.
  /// Espera un mapa con start_ts, end_ts, total_seconds, good_seconds, bad_seconds.
  /// Devuelve el id de la sesión insertada.
  static Future<int> insertSession(Map<String, dynamic> s) async {
    final db = await initDB();
    return await db.insert('sessions', s);
  }

  static Future<int> deleteSession(int id) async {
    final db = await initDB();
    return await db.delete('sessions', where: 'id = ?', whereArgs: [id]);
  }

  /// Lista sesiones transformadas para compatibilidad con el modelo de UI.
  /// Devuelve List<Map> con: id, date (ISO string), totalSeconds, goodSeconds
  static Future<List<Map<String, dynamic>>> getSessions() async {
    final db = await initDB();
    final rows = await db.query('sessions', orderBy: 'start_ts DESC');
    // Convertir a la forma que usa PostureSession.fromMap en tu UI:
    return rows.map((r) {
      final startTs = r['start_ts'] as int?;
      String dateIso;
      if (startTs != null) {
        dateIso = DateTime.fromMillisecondsSinceEpoch(startTs).toIso8601String();
      } else {
        dateIso = DateTime.now().toIso8601String();
      }
      return {
        'id': r['id'],
        'date': dateIso,
        'totalSeconds': r['total_seconds'] ?? r['totalSeconds'] ?? 0,
        'goodSeconds': r['good_seconds'] ?? r['goodSeconds'] ?? 0,
        // Mantener campos originales por si se necesitan
        'start_ts': r['start_ts'],
        'end_ts': r['end_ts'],
        'bad_seconds': r['bad_seconds'],
      };
    }).toList();
  }

  /// Obtiene las muestras de telemetría para una sesión determinada.
  /// Retorna List<Map> con { 't': millisecondsEpoch, 'good': 0|1, ... } ordenadas asc por ts.
  /// Si no existen puntos asociados a session_id, devuelve [].
  static Future<List<Map<String, dynamic>>> getSessionSamples(int sessionId, {int? limit, int? offset}) async {
    final db = await initDB();
    // Intentar filtrar por session_id
    final whereClause = 'session_id = ?';
    final args = [sessionId];
    final rows = await db.query(
      'telemetry_points',
      where: whereClause,
      whereArgs: args,
      orderBy: 'ts ASC',
      limit: limit,
      offset: offset,
    );
    // Si no hay rows, intentar fallback: si session tiene start_ts/end_ts, devolver telemetría por rango temporal
    if (rows.isNotEmpty) {
      return rows.map((r) {
        return {
          't': r['ts'],
          'good': r['good'],
          // entregamos más campos si quieres
          'angle': r['angle'],
          'gx': r['gx'],
          'gy': r['gy'],
          'gz': r['gz'],
          'ax': r['ax'],
          'ay': r['ay'],
          'az': r['az'],
        };
      }).toList();
    }

    // fallback: intentar obtener session timestamps y devolver puntos por rango
    final sessions = await db.query('sessions', where: 'id = ?', whereArgs: [sessionId], limit: 1);
    if (sessions.isNotEmpty) {
      final s = sessions.first;
      final start = s['start_ts'] as int?;
      final end = s['end_ts'] as int?;
      if (start != null && end != null) {
        final rows2 = await db.query(
          'telemetry_points',
          where: 'ts >= ? AND ts <= ?',
          whereArgs: [start, end],
          orderBy: 'ts ASC',
        );
        return rows2.map((r) => {
              't': r['ts'],
              'good': r['good'],
              'angle': r['angle'],
              'gx': r['gx'],
              'gy': r['gy'],
              'gz': r['gz'],
              'ax': r['ax'],
              'ay': r['ay'],
              'az': r['az'],
            }).toList();
      }
    }

    return [];
  }

  /// Obtener telemetría general (sin filtrar), mantiene compatibilidad con tu código previo
  static Future<List<Map<String, dynamic>>> getTelemetryForSession(int sessionId, {int? limit, int? offset}) async {
    final db = await initDB();
    // Si sessionId es -1 o null, devolver todos; si existe, filtrar por session_id
    if (sessionId == -1) {
      return await db.query('telemetry_points', orderBy: 'ts ASC', limit: limit, offset: offset);
    } else {
      return await db.query('telemetry_points',
          where: 'session_id = ?', whereArgs: [sessionId], orderBy: 'ts ASC', limit: limit, offset: offset);
    }
  }

  /// Guarda CSV en documentos y devuelve la ruta (usa path_provider)
  static Future<String> saveCsvToDocuments(String filename, String content) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$filename');
    await file.writeAsString(content);
    return file.path;
  }

  static Future<void> closeDB() async {
    await _db?.close();
    _db = null;
  }

    /// Borra todas las sesiones y puntos de telemetría.
  /// Útil para "limpiar historial" desde la UI.
  static Future<void> clearAllData() async {
    final db = await initDB();
    // Borrar todo de telemetry_points y sessions
    await db.delete('telemetry_points');
    await db.delete('sessions');
    // Compactar la DB (opcional)
    try {
      await db.execute('VACUUM;');
    } catch (_) {
      // VACUUM puede no estar soportado en algunas plataformas; ignorar errores.
    }
  }

}
