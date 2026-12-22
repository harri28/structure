import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import 'storage.dart';
import 'sync_queue.dart';

/// Worker en memoria que vacía la cola [SyncQueue] contra la API.
///
/// Dispara en tres momentos:
///   1. Al arrancar la app (via [bootstrap]).
///   2. Cuando `connectivity_plus` notifica que volvió la red.
///   3. Manualmente desde la UI (pull-to-refresh o botón "reintentar").
///
/// Mientras la app está cerrada no hay sync. Para eso haría falta
/// `workmanager` (v2 futura).
class SyncWorker {
  static bool _running = false;
  static StreamSubscription? _conectivitySub;
  static final StreamController<void> _cambios = StreamController.broadcast();

  /// Stream para que la UI escuche y refresque el badge cuando algo cambia.
  static Stream<void> get cambios => _cambios.stream;

  /// Llamar una sola vez al iniciar la app.
  static void bootstrap() {
    _conectivitySub?.cancel();
    _conectivitySub = Connectivity().onConnectivityChanged.listen((_) async {
      if (await hayInternet()) {
        procesarCola();
      }
    });
    // Intento al arrancar sin esperar al stream.
    procesarCola();
  }

  /// true si hay al menos una conexión activa (WiFi o móvil).
  static Future<bool> hayInternet() async {
    final r = await Connectivity().checkConnectivity();
    return r.any((c) => c != ConnectivityResult.none);
  }

  /// Toma todas las acciones pendientes listas y las envía una a una.
  /// Reentrante: si ya hay un ciclo activo, el segundo llamador vuelve.
  static Future<void> procesarCola() async {
    if (_running) return;
    _running = true;
    try {
      if (!await hayInternet()) return;
      final pendientes = await SyncQueue.pendientesParaEnviar();
      for (final p in pendientes) {
        await SyncQueue.marcarEnviando(p.id);
        final res = await _enviar(p);
        if (res.ok) {
          await SyncQueue.marcarSincronizado(p.id);
        } else if (res.rechazoDefinitivo) {
          await SyncQueue.marcarRechazado(p.id, res.mensaje);
        } else {
          await SyncQueue.marcarError(p.id, res.mensaje, p.intentos);
        }
        _cambios.add(null);
      }
    } finally {
      _running = false;
      _cambios.add(null);
    }
  }

  static Future<_ResultadoEnvio> _enviar(PendingAction p) async {
    final token = await Storage.getToken();
    if (token == null) {
      return _ResultadoEnvio(ok: false, rechazoDefinitivo: true,
          mensaje: 'Sesión cerrada.');
    }
    final headers = {
      'Content-Type':  'application/json',
      'Authorization': 'Token $token',
    };
    final uri = _uriPara(p);
    if (uri == null) {
      return _ResultadoEnvio(ok: false, rechazoDefinitivo: true,
          mensaje: 'Endpoint desconocido: ${p.endpoint}');
    }

    try {
      final r = await http.post(uri, headers: headers, body: p.payloadJson)
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 200 || r.statusCode == 201) {
        return _ResultadoEnvio(ok: true, rechazoDefinitivo: false, mensaje: '');
      }
      // 4xx que no es 401/408/429 → error de datos, no reintenta solo.
      final def = r.statusCode >= 400 && r.statusCode < 500
          && r.statusCode != 401 && r.statusCode != 408 && r.statusCode != 429;
      return _ResultadoEnvio(
        ok: false, rechazoDefinitivo: def,
        mensaje: _parseError(r.body, r.statusCode),
      );
    } on TimeoutException {
      return _ResultadoEnvio(ok: false, rechazoDefinitivo: false,
          mensaje: 'Timeout al enviar.');
    } catch (e) {
      return _ResultadoEnvio(ok: false, rechazoDefinitivo: false,
          mensaje: 'Red: ${e.toString()}');
    }
  }

  static Uri? _uriPara(PendingAction p) {
    final base = ApiConfig.baseUrl;
    switch (p.endpoint) {
      case 'requerimientos:crear':
        return Uri.parse('$base/proyectos/${p.proyectoId}/requerimientos/crear/');
      case 'maquinaria:crear_parte':
        return Uri.parse('$base/proyectos/${p.proyectoId}/registros-maquinaria/crear/');
      default: return null;
    }
  }

  static String _parseError(String body, int code) {
    try {
      final d = jsonDecode(body);
      if (d is Map) {
        if (d['detail'] != null) return d['detail'].toString();
        if (d['saldo'] is List)  return (d['saldo'] as List).join('\n');
        return d.entries.map((e) => '${e.key}: ${e.value}').join(' · ');
      }
    } catch (_) {}
    return 'Error $code';
  }
}

class _ResultadoEnvio {
  final bool   ok;
  final bool   rechazoDefinitivo;
  final String mensaje;
  const _ResultadoEnvio({required this.ok, required this.rechazoDefinitivo, required this.mensaje});
}
