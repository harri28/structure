import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Un ítem de la cola de sincronización. Cada vez que el Jefe de Obra
/// crea algo sin internet (o la red falla al enviar), se graba una fila.
/// El [SyncWorker] las consume y las reenvía.
class PendingAction {
  final int    id;
  final String clientUuid;
  final String endpoint;        // ej 'requerimientos:crear' | 'maquinaria:crear_parte'
  final String payloadJson;     // body JSON crudo
  final int    proyectoId;      // para rearmar la URL
  final String estado;          // PENDIENTE | ENVIANDO | ERROR
  final int    intentos;
  final String? ultimoError;
  final int    proximoIntentoAt; // epoch ms
  final int    createdAt;        // epoch ms

  const PendingAction({
    required this.id, required this.clientUuid, required this.endpoint,
    required this.payloadJson, required this.proyectoId,
    required this.estado, required this.intentos,
    required this.ultimoError, required this.proximoIntentoAt,
    required this.createdAt,
  });

  factory PendingAction.fromMap(Map<String, dynamic> m) => PendingAction(
        id:              m['id'] as int,
        clientUuid:      m['client_uuid'] as String,
        endpoint:        m['endpoint'] as String,
        payloadJson:     m['payload_json'] as String,
        proyectoId:      m['proyecto_id'] as int,
        estado:          m['estado'] as String,
        intentos:        m['intentos'] as int,
        ultimoError:     m['ultimo_error'] as String?,
        proximoIntentoAt: m['proximo_intento_at'] as int,
        createdAt:       m['created_at'] as int,
      );

  Map<String, dynamic> get payload =>
      jsonDecode(payloadJson) as Map<String, dynamic>;

  /// Etiqueta visible por tipo de acción.
  String get etiqueta {
    switch (endpoint) {
      case 'requerimientos:crear':   return 'Requerimiento';
      case 'maquinaria:crear_parte': return 'Parte diario';
      default: return endpoint;
    }
  }

  /// Resumen corto a mostrar en la lista de la cola.
  String get resumen {
    final data = payload;
    switch (endpoint) {
      case 'requerimientos:crear':
        final items = (data['detalles'] as List?)?.length ?? 0;
        final obs   = (data['observaciones'] ?? '').toString();
        return '$items ítems${obs.isNotEmpty ? " · $obs" : ""}';
      case 'maquinaria:crear_parte':
        final maqId = data['maquinaria_id'];
        final fecha = data['fecha'] ?? '';
        return 'Máquina #$maqId · $fecha · horas ${data['hora_inicio']}→${data['hora_fin']}';
      default: return '';
    }
  }
}

/// Persistencia local en SQLite para la cola de acciones offline.
/// Una única tabla `pending_action`. Sin migraciones aún — si cambia el
/// schema se sube la version y se usa `onUpgrade`.
class SyncQueue {
  static Database? _db;

  static Future<Database> get _database async {
    if (_db != null) return _db!;
    final dir  = await getDatabasesPath();
    final path = p.join(dir, 'ssgestion_sync.db');
    _db = await openDatabase(
      path, version: 1,
      onCreate: (db, v) async {
        await db.execute('''
          CREATE TABLE pending_action (
            id                  INTEGER PRIMARY KEY AUTOINCREMENT,
            client_uuid         TEXT    UNIQUE NOT NULL,
            endpoint            TEXT    NOT NULL,
            payload_json        TEXT    NOT NULL,
            proyecto_id         INTEGER NOT NULL,
            estado              TEXT    NOT NULL DEFAULT 'PENDIENTE',
            intentos            INTEGER NOT NULL DEFAULT 0,
            ultimo_error        TEXT,
            proximo_intento_at  INTEGER NOT NULL,
            created_at          INTEGER NOT NULL
          )
        ''');
        await db.execute('CREATE INDEX idx_estado ON pending_action(estado)');
      },
    );
    return _db!;
  }

  /// Encola una nueva acción. Devuelve el id local.
  static Future<int> enqueue({
    required String clientUuid,
    required String endpoint,
    required Map<String, dynamic> payload,
    required int proyectoId,
  }) async {
    final db  = await _database;
    final now = DateTime.now().millisecondsSinceEpoch;
    return db.insert('pending_action', {
      'client_uuid':        clientUuid,
      'endpoint':           endpoint,
      'payload_json':       jsonEncode(payload),
      'proyecto_id':        proyectoId,
      'estado':             'PENDIENTE',
      'intentos':           0,
      'ultimo_error':       null,
      'proximo_intento_at': now,
      'created_at':         now,
    });
  }

  /// Acciones listas para enviar (PENDIENTE y con proximo_intento_at pasado).
  static Future<List<PendingAction>> pendientesParaEnviar() async {
    final db  = await _database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final rows = await db.query('pending_action',
        where: 'estado = ? AND proximo_intento_at <= ?',
        whereArgs: ['PENDIENTE', now],
        orderBy: 'created_at ASC');
    return rows.map((r) => PendingAction.fromMap(r)).toList();
  }

  /// Todas las acciones (pendientes + con error), para la pantalla de cola.
  static Future<List<PendingAction>> todas() async {
    final db = await _database;
    final rows = await db.query('pending_action',
        where: "estado IN ('PENDIENTE', 'ENVIANDO', 'ERROR')",
        orderBy: 'created_at DESC');
    return rows.map((r) => PendingAction.fromMap(r)).toList();
  }

  /// Cuántas pendientes/con error hay (para el badge).
  static Future<int> cuentaPendientes() async {
    final db = await _database;
    final r  = await db.rawQuery(
      "SELECT COUNT(*) AS n FROM pending_action WHERE estado IN ('PENDIENTE','ERROR')",
    );
    return (r.first['n'] as int?) ?? 0;
  }

  static Future<void> marcarEnviando(int id) async {
    final db = await _database;
    await db.update('pending_action',
        {'estado': 'ENVIANDO'},
        where: 'id = ?', whereArgs: [id]);
  }

  /// Envío exitoso: borra la acción de la cola.
  static Future<void> marcarSincronizado(int id) async {
    final db = await _database;
    await db.delete('pending_action', where: 'id = ?', whereArgs: [id]);
  }

  /// Falla recuperable: re-pone PENDIENTE con backoff exponencial y mensaje.
  static Future<void> marcarError(int id, String mensaje, int intentos) async {
    final db     = await _database;
    final delays = [5, 30, 120, 600, 3600]; // segundos: 5s 30s 2m 10m 1h
    final idx    = intentos.clamp(0, delays.length - 1);
    final nextAt = DateTime.now()
        .add(Duration(seconds: delays[idx]))
        .millisecondsSinceEpoch;
    await db.update('pending_action', {
      'estado':             'PENDIENTE',
      'intentos':           intentos + 1,
      'ultimo_error':       mensaje,
      'proximo_intento_at': nextAt,
    }, where: 'id = ?', whereArgs: [id]);
  }

  /// Falla no recuperable (ej: 400 validación) — queda en ERROR para que el
  /// usuario decida descartar o editar manualmente.
  static Future<void> marcarRechazado(int id, String mensaje) async {
    final db = await _database;
    await db.update('pending_action', {
      'estado':       'ERROR',
      'ultimo_error': mensaje,
    }, where: 'id = ?', whereArgs: [id]);
  }

  /// El usuario descartó una acción con error.
  static Future<void> descartar(int id) async {
    final db = await _database;
    await db.delete('pending_action', where: 'id = ?', whereArgs: [id]);
  }

  /// Reintenta inmediatamente una acción con error (usuario → "reintentar").
  static Future<void> reintentarYa(int id) async {
    final db = await _database;
    await db.update('pending_action', {
      'estado':             'PENDIENTE',
      'proximo_intento_at': DateTime.now().millisecondsSinceEpoch,
    }, where: 'id = ?', whereArgs: [id]);
  }
}
