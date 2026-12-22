import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../config/theme.dart';
import '../models/models.dart';
import 'storage.dart';
import 'sync_queue.dart';
import 'sync_worker.dart';

/// Resultado de una operación con cola offline.
enum ResultadoSync { enviado, encolado }

/// Cliente HTTP delgado sobre la API REST del backend Django.
///
/// Todos los métodos devuelven el modelo tipado o lanzan [ApiException] con
/// el mensaje a mostrar al usuario.
class ApiService {
  static Uri _uri(String path) => Uri.parse('${ApiConfig.baseUrl}$path');

  static Future<Map<String, String>> _authHeaders() async {
    final token = await Storage.getToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Token $token',
    };
  }

  /// POST /auth/token/ — guarda la sesión en Storage y devuelve el nombre.
  static Future<Map<String, dynamic>> login(String username, String password) async {
    final r = await http.post(
      _uri('/auth/token/'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': username, 'password': password}),
    );
    if (r.statusCode == 401) {
      throw ApiException('Usuario o contraseña incorrectos.');
    }
    if (r.statusCode != 200) {
      throw ApiException('Error inesperado (${r.statusCode}).');
    }
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    await Storage.saveSession(
      token:       data['token'],
      username:    data['username'],
      fullName:    data['full_name'] ?? '',
      rol:         data['rol'] ?? '',
      isSuperuser: data['is_superuser'] == true,
      permisos:    (data['permisos'] as Map<String, dynamic>?) ?? const {},
    );
    return data;
  }

  /// GET /me/ — refresca rol y permisos del usuario. La app lo llama tras
  /// login y al bootstrap para alinear la UI con lo que el backend dice.
  static Future<Map<String, dynamic>> me() async {
    final r = await http.get(_uri('/me/'), headers: await _authHeaders());
    _checkOk(r);
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    await Storage.savePermisos(
      rol:         data['rol'] ?? '',
      isSuperuser: data['is_superuser'] == true,
      permisos:    (data['permisos'] as Map<String, dynamic>?) ?? const {},
    );
    return data;
  }

  /// GET /proyectos/
  static Future<List<Proyecto>> listarProyectos() async {
    final r = await http.get(_uri('/proyectos/'), headers: await _authHeaders());
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => Proyecto.fromJson(j)).toList();
  }

  /// GET /proyectos/{pid}/insumos/?q=...
  static Future<List<Insumo>> buscarInsumos(int proyectoId, String query) async {
    final url = _uri('/proyectos/$proyectoId/insumos/?q=${Uri.encodeQueryComponent(query)}');
    final r = await http.get(url, headers: await _authHeaders());
    _checkOk(r);
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    final list = (data['results'] as List?) ?? [];
    return list.map((j) => Insumo.fromJson(j)).toList();
  }

  /// GET /proyectos/{pid}/requerimientos/?mios=1&estado=X&origen=Y
  /// - `mios` filtra por los REQs creados por el usuario autenticado.
  /// - `estado` opcional (BORRADOR | SOLICITADO | ENVIADO | ...)
  /// - `origen` opcional (OBRA | ALMACEN)
  static Future<List<Requerimiento>> listarRequerimientos(
      int proyectoId, {
    bool   mios   = true,
    String estado = '',
    String origen = '',
  }) async {
    final params = <String, String>{'mios': mios ? '1' : '0'};
    if (estado.isNotEmpty) params['estado'] = estado;
    if (origen.isNotEmpty) params['origen'] = origen;
    final qs = params.entries
        .map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    final url = _uri('/proyectos/$proyectoId/requerimientos/?$qs');
    final r = await http.get(url, headers: await _authHeaders());
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => Requerimiento.fromJson(j)).toList();
  }

  /// GET /proyectos/{pid}/req-bandeja/?bandeja=X — bandejas de Logística.
  /// bandeja ∈ {ingreso | aprobados | por_atender | anulados | historial}
  static Future<List<Requerimiento>> reqBandejaLog(int proyectoId,
      String bandeja) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/req-bandeja/'
           '?bandeja=${Uri.encodeQueryComponent(bandeja)}'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    final items = (data['items'] as List?) ?? const [];
    return items.map((j) => Requerimiento.fromJson(j)).toList();
  }

  /// GET /proyectos/{pid}/req-vs-atenciones/ — matriz consolidada por insumo.
  static Future<List<VsAtencionFila>> reqVsAtenciones(int proyectoId) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/req-vs-atenciones/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    return ((data['filas'] as List?) ?? const [])
        .map((e) => VsAtencionFila.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// POST /proyectos/{pid}/requerimientos/crear/
  static Future<Requerimiento> crearRequerimiento({
    required int    proyectoId,
    required String clientUuid,
    required String accion, // 'borrador' | 'enviar'
    required String fecha,  // 'YYYY-MM-DD'
    required String obra,
    required String solicitante,
    required String cargoSolicitante,
    required String sectorObra,
    required String observaciones,
    required List<DetalleReq> detalles,
  }) async {
    final url = _uri('/proyectos/$proyectoId/requerimientos/crear/');
    final r = await http.post(
      url,
      headers: await _authHeaders(),
      body: jsonEncode({
        'client_uuid':       clientUuid,
        'accion':            accion,
        'fecha':             fecha,
        'obra':              obra,
        'solicitante':       solicitante,
        'cargo_solicitante': cargoSolicitante,
        'sector_obra':       sectorObra,
        'observaciones':     observaciones,
        'detalles':          detalles.map((d) => d.toPayload()).toList(),
      }),
    );
    if (r.statusCode != 200 && r.statusCode != 201) {
      throw ApiException(_parseError(r));
    }
    return Requerimiento.fromJson(jsonDecode(r.body));
  }

  /// GET /requerimientos/{pk}/
  static Future<Requerimiento> detalleRequerimiento(int id) async {
    final r = await http.get(_uri('/requerimientos/$id/'), headers: await _authHeaders());
    _checkOk(r);
    return Requerimiento.fromJson(jsonDecode(r.body));
  }

  /// PATCH /requerimientos/{pk}/editar/ — solo borradores propios.
  static Future<Requerimiento> actualizarRequerimiento({
    required int    id,
    required String accion, // 'borrador' | 'enviar'
    required String fecha,
    required String obra,
    required String solicitante,
    required String cargoSolicitante,
    required String sectorObra,
    required String observaciones,
    required List<DetalleReq> detalles,
  }) async {
    final r = await http.patch(
      _uri('/requerimientos/$id/editar/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'accion':            accion,
        'fecha':             fecha,
        'obra':              obra,
        'solicitante':       solicitante,
        'cargo_solicitante': cargoSolicitante,
        'sector_obra':       sectorObra,
        'observaciones':     observaciones,
        'detalles':          detalles.map((d) => d.toPayload()).toList(),
      }),
    );
    if (r.statusCode != 200) throw ApiException(_parseError(r));
    return Requerimiento.fromJson(jsonDecode(r.body));
  }

  /// POST /requerimientos/{pk}/aprobar/
  /// `items` opcional: lista de {id, cantidad_aprobada}. Si se omite,
  /// el backend aprueba con `cantidad_aprobada = cantidad_requerida`.
  static Future<Requerimiento> aprobarRequerimiento(int id,
      {List<Map<String, dynamic>> items = const []}) async {
    final r = await http.post(
      _uri('/requerimientos/$id/aprobar/'),
      headers: await _authHeaders(),
      body: jsonEncode({'items': items}),
    );
    if (r.statusCode != 200) throw ApiException(_parseError(r));
    return Requerimiento.fromJson(jsonDecode(r.body));
  }

  /// POST /requerimientos/{pk}/anular/
  /// `justificacion` obligatoria (no vacía).
  static Future<Requerimiento> anularRequerimiento(int id,
      String justificacion) async {
    final r = await http.post(
      _uri('/requerimientos/$id/anular/'),
      headers: await _authHeaders(),
      body: jsonEncode({'justificacion': justificacion}),
    );
    if (r.statusCode != 200) throw ApiException(_parseError(r));
    return Requerimiento.fromJson(jsonDecode(r.body));
  }

  /// DELETE /requerimientos/{pk}/eliminar/
  static Future<void> eliminarRequerimiento(int id) async {
    final r = await http.delete(
      _uri('/requerimientos/$id/eliminar/'),
      headers: await _authHeaders(),
    );
    if (r.statusCode != 204 && r.statusCode != 200) {
      throw ApiException(_parseError(r));
    }
  }

  /// GET /maquinarias/?q=...
  static Future<List<Maquinaria>> listarMaquinarias({String query = ''}) async {
    final path = query.isEmpty
        ? '/maquinarias/'
        : '/maquinarias/?q=${Uri.encodeQueryComponent(query)}';
    final r = await http.get(_uri(path), headers: await _authHeaders());
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => Maquinaria.fromJson(j)).toList();
  }

  /// GET /proyectos/{pid}/registros-maquinaria/?maquinaria_id=X
  static Future<List<ParteMaquinaria>> listarPartesMaquinaria(
      int proyectoId, {int? maquinariaId}) async {
    var path = '/proyectos/$proyectoId/registros-maquinaria/';
    if (maquinariaId != null) path += '?maquinaria_id=$maquinariaId';
    final r = await http.get(_uri(path), headers: await _authHeaders());
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => ParteMaquinaria.fromJson(j)).toList();
  }

  /// POST /proyectos/{pid}/registros-maquinaria/crear/
  static Future<ParteMaquinaria> crearParteMaquinaria({
    required int    proyectoId,
    required String clientUuid,
    required int    maquinariaId,
    required String fecha,         // 'YYYY-MM-DD'
    required String horaInicio,    // numérico como string
    required String horaFin,
    required String operador,
    String? combustible,
    String  observacion = '',
  }) async {
    final r = await http.post(
      _uri('/proyectos/$proyectoId/registros-maquinaria/crear/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'client_uuid':    clientUuid,
        'maquinaria_id':  maquinariaId,
        'fecha':          fecha,
        'hora_inicio':    horaInicio,
        'hora_fin':       horaFin,
        'operador':       operador,
        if (combustible != null && combustible.isNotEmpty)
          'combustible':  combustible,
        'observacion':    observacion,
      }),
    );
    if (r.statusCode != 200 && r.statusCode != 201) {
      throw ApiException(_parseError(r));
    }
    return ParteMaquinaria.fromJson(jsonDecode(r.body));
  }

  // ── Wrappers offline-first ─────────────────────────────────────────────
  //
  // Para las acciones críticas (crear REQ, crear parte) usamos un wrapper que
  // chequea red antes: si no hay, encola y devuelve `encolado`; si hay, intenta
  // el POST y si falla por red, encola. Idempotencia garantizada por el
  // client_uuid del payload.

  static Future<ResultadoSync> _enqueueOrSend({
    required String endpoint,
    required int    proyectoId,
    required String clientUuid,
    required Map<String, dynamic> payload,
    required Future<void> Function() tryOnline,
  }) async {
    final conMensaje = payload['_online_fallback_only'] == true;
    payload.remove('_online_fallback_only');

    final online = await SyncWorker.hayInternet();
    if (!online) {
      await SyncQueue.enqueue(
        clientUuid: clientUuid, endpoint: endpoint,
        payload: payload, proyectoId: proyectoId,
      );
      return ResultadoSync.encolado;
    }
    try {
      await tryOnline();
      return ResultadoSync.enviado;
    } on ApiException {
      // Error devuelto por el backend (400, 403, 500…): es fallo de datos o
      // del server, NO de red → no encolamos; re-lanzamos para que la UI
      // muestre el mensaje. El usuario corrige y reenvía.
      rethrow;
    } catch (_) {
      // Error de red (SocketException, timeout, ...) → encolamos.
      if (!conMensaje) {
        await SyncQueue.enqueue(
          clientUuid: clientUuid, endpoint: endpoint,
          payload: payload, proyectoId: proyectoId,
        );
      }
      return ResultadoSync.encolado;
    }
  }

  /// POST crear REQ con cola offline. Si hay red, llama a [crearRequerimiento];
  /// si no, encola y el worker lo enviará después.
  static Future<ResultadoSync> crearRequerimientoOffline({
    required int    proyectoId,
    required String clientUuid,
    required String accion,
    required String fecha,
    required String obra,
    required String solicitante,
    required String cargoSolicitante,
    required String sectorObra,
    required String observaciones,
    required List<DetalleReq> detalles,
  }) {
    final payload = {
      'client_uuid':       clientUuid,
      'accion':            accion,
      'fecha':             fecha,
      'obra':              obra,
      'solicitante':       solicitante,
      'cargo_solicitante': cargoSolicitante,
      'sector_obra':       sectorObra,
      'observaciones':     observaciones,
      'detalles':          detalles.map((d) => d.toPayload()).toList(),
    };
    return _enqueueOrSend(
      endpoint:   'requerimientos:crear',
      proyectoId: proyectoId,
      clientUuid: clientUuid,
      payload:    payload,
      tryOnline: () async {
        await crearRequerimiento(
          proyectoId:       proyectoId,
          clientUuid:       clientUuid,
          accion:           accion,
          fecha:            fecha,
          obra:             obra,
          solicitante:      solicitante,
          cargoSolicitante: cargoSolicitante,
          sectorObra:       sectorObra,
          observaciones:    observaciones,
          detalles:         detalles,
        );
      },
    );
  }

  /// POST crear parte diario con cola offline.
  static Future<ResultadoSync> crearParteMaquinariaOffline({
    required int    proyectoId,
    required String clientUuid,
    required int    maquinariaId,
    required String fecha,
    required String horaInicio,
    required String horaFin,
    required String operador,
    String? combustible,
    String  observacion = '',
  }) {
    final payload = {
      'client_uuid':   clientUuid,
      'maquinaria_id': maquinariaId,
      'fecha':         fecha,
      'hora_inicio':   horaInicio,
      'hora_fin':      horaFin,
      'operador':      operador,
      if (combustible != null && combustible.isNotEmpty)
        'combustible': combustible,
      'observacion':   observacion,
    };
    return _enqueueOrSend(
      endpoint:   'maquinaria:crear_parte',
      proyectoId: proyectoId,
      clientUuid: clientUuid,
      payload:    payload,
      tryOnline: () async {
        await crearParteMaquinaria(
          proyectoId:   proyectoId,
          clientUuid:   clientUuid,
          maquinariaId: maquinariaId,
          fecha:        fecha,
          horaInicio:   horaInicio,
          horaFin:      horaFin,
          operador:     operador,
          combustible:  combustible,
          observacion:  observacion,
        );
      },
    );
  }

  /// GET /proyectos/{pid}/dashboard/
  static Future<DashboardProyecto> dashboard(int proyectoId) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/dashboard/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    return DashboardProyecto.fromJson(jsonDecode(r.body));
  }

  /// GET /proyectos/{pid}/dashboard-logistica/
  static Future<DashboardLogistica> dashboardLogistica(int proyectoId) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/dashboard-logistica/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    return DashboardLogistica.fromJson(jsonDecode(r.body));
  }

  /// GET /proyectos/{pid}/dashboard-almacenero/
  static Future<DashboardAlmacenero> dashboardAlmacenero(int proyectoId) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/dashboard-almacenero/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    return DashboardAlmacenero.fromJson(jsonDecode(r.body));
  }

  /// GET /proyectos/{pid}/insumos/{id}/
  static Future<InsumoDetalle> detalleInsumo(int proyectoId, int insumoId) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/insumos/$insumoId/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    return InsumoDetalle.fromJson(jsonDecode(r.body));
  }

  /// GET /proyectos/{pid}/trabajadores/
  static Future<List<Trabajador>> listarTrabajadores(int proyectoId,
      {String query = ''}) async {
    final path = query.isEmpty
        ? '/proyectos/$proyectoId/trabajadores/'
        : '/proyectos/$proyectoId/trabajadores/?q=${Uri.encodeQueryComponent(query)}';
    final r = await http.get(_uri(path), headers: await _authHeaders());
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => Trabajador.fromJson(j)).toList();
  }

  /// GET /proyectos/{pid}/asistencias/?fecha=YYYY-MM-DD
  /// Devuelve {fecha, asistencias:[...]}. Entrega el map con ambas claves.
  static Future<Map<String, dynamic>> asistenciasDelDia(
      int proyectoId, {String? fecha}) async {
    final qs = fecha != null ? '?fecha=$fecha' : '';
    final r = await http.get(
      _uri('/proyectos/$proyectoId/asistencias/$qs'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    final list = ((data['asistencias'] as List?) ?? [])
        .map((j) => Asistencia.fromJson(j as Map<String, dynamic>)).toList();
    return {'fecha': data['fecha'], 'asistencias': list};
  }

  /// POST /proyectos/{pid}/asistencias/crear/  (upsert)
  static Future<Asistencia> marcarAsistencia({
    required int    proyectoId,
    required int    trabajadorId,
    required String fecha,       // YYYY-MM-DD
    required String estado,      // P | F | T | PM | D | FE
    String  observacion = '',
  }) async {
    final r = await http.post(
      _uri('/proyectos/$proyectoId/asistencias/crear/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'trabajador_id': trabajadorId,
        'fecha':         fecha,
        'estado':        estado,
        'observacion':   observacion,
      }),
    );
    if (r.statusCode != 200 && r.statusCode != 201) {
      throw ApiException(_parseError(r));
    }
    return Asistencia.fromJson(jsonDecode(r.body));
  }

  // ── Cuadrilla ────────────────────────────────────────────────────────────

  /// GET /proyectos/{pid}/cuadrilla-resumen/
  static Future<CuadrillaResumen> cuadrillaResumen(int proyectoId) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/cuadrilla-resumen/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    return CuadrillaResumen.fromJson(jsonDecode(r.body));
  }

  /// POST /proyectos/{pid}/trabajadores/crear/
  static Future<Trabajador> crearTrabajador({
    required int    proyectoId,
    required String nombres,
    required String apellidos,
    String? dni, String? telefono, String? email,
    int?    cargoId, int? aniosExperiencia,
    String? fechaIngreso, // YYYY-MM-DD
  }) async {
    final r = await http.post(
      _uri('/proyectos/$proyectoId/trabajadores/crear/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'nombres':            nombres,
        'apellidos':          apellidos,
        if (dni != null)               'dni':               dni,
        if (telefono != null)          'telefono':          telefono,
        if (email != null)             'email':             email,
        if (cargoId != null)           'cargo_id':          cargoId,
        if (aniosExperiencia != null)  'anios_experiencia': aniosExperiencia,
        if (fechaIngreso != null)      'fecha_ingreso':     fechaIngreso,
      }),
    );
    if (r.statusCode != 201) throw ApiException(_parseError(r));
    return Trabajador.fromJson(jsonDecode(r.body));
  }

  /// GET /trabajadores/{pk}/
  static Future<Trabajador> detalleTrabajador(int pk) async {
    final r = await http.get(_uri('/trabajadores/$pk/'),
        headers: await _authHeaders());
    _checkOk(r);
    return Trabajador.fromJson(jsonDecode(r.body));
  }

  /// PATCH /trabajadores/{pk}/editar/
  static Future<Trabajador> editarTrabajador({
    required int pk,
    String? nombres, String? apellidos, String? dni, String? telefono,
    String? email, int? cargoId, int? aniosExperiencia, String? fechaIngreso,
  }) async {
    final r = await http.patch(
      _uri('/trabajadores/$pk/editar/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        if (nombres != null)           'nombres':           nombres,
        if (apellidos != null)         'apellidos':         apellidos,
        if (dni != null)               'dni':               dni,
        if (telefono != null)          'telefono':          telefono,
        if (email != null)             'email':             email,
        if (cargoId != null)           'cargo_id':          cargoId,
        if (aniosExperiencia != null)  'anios_experiencia': aniosExperiencia,
        if (fechaIngreso != null)      'fecha_ingreso':     fechaIngreso,
      }),
    );
    _checkOk(r);
    return Trabajador.fromJson(jsonDecode(r.body));
  }

  /// POST /trabajadores/{pk}/dar-baja/
  static Future<void> darBajaTrabajador(int pk) async {
    final r = await http.post(_uri('/trabajadores/$pk/dar-baja/'),
        headers: await _authHeaders());
    _checkOk(r);
  }

  /// POST /trabajadores/{pk}/reactivar/
  static Future<void> reactivarTrabajador(int pk) async {
    final r = await http.post(_uri('/trabajadores/$pk/reactivar/'),
        headers: await _authHeaders());
    _checkOk(r);
  }

  /// GET /proyectos/{pid}/cuadrillas/
  static Future<List<Cuadrilla>> listarCuadrillas(int proyectoId) async {
    final r = await http.get(_uri('/proyectos/$proyectoId/cuadrillas/'),
        headers: await _authHeaders());
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => Cuadrilla.fromJson(j as Map<String, dynamic>)).toList();
  }

  /// POST /proyectos/{pid}/cuadrillas/crear/
  static Future<Cuadrilla> crearCuadrilla({
    required int    proyectoId,
    required String nombre,
    String? descripcion, String? ubicacion,
    int?    capatazId,
    String? fechaInicio, String? fechaFin,
    bool    activo = true,
  }) async {
    final r = await http.post(
      _uri('/proyectos/$proyectoId/cuadrillas/crear/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'nombre':      nombre,
        if (descripcion != null) 'descripcion':  descripcion,
        if (ubicacion != null)   'ubicacion':    ubicacion,
        if (capatazId != null)   'capataz':      capatazId,
        if (fechaInicio != null) 'fecha_inicio': fechaInicio,
        if (fechaFin != null)    'fecha_fin':    fechaFin,
        'activo': activo,
      }),
    );
    if (r.statusCode != 201) throw ApiException(_parseError(r));
    return Cuadrilla.fromJson(jsonDecode(r.body));
  }

  /// GET /cuadrillas/{pk}/  — devuelve datos + lista de integrantes.
  static Future<Map<String, dynamic>> detalleCuadrilla(int pk) async {
    final r = await http.get(_uri('/cuadrillas/$pk/'),
        headers: await _authHeaders());
    _checkOk(r);
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    final integrantes = ((j['integrantes'] as List?) ?? [])
        .map((e) => Trabajador.fromJson(e as Map<String, dynamic>)).toList();
    return {
      'cuadrilla':    Cuadrilla.fromJson(j),
      'integrantes':  integrantes,
    };
  }

  /// GET /cargos/
  static Future<List<Cargo>> listarCargos() async {
    final r = await http.get(_uri('/cargos/'), headers: await _authHeaders());
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => Cargo.fromJson(j as Map<String, dynamic>)).toList();
  }

  /// POST /cargos/crear/
  static Future<Cargo> crearCargo(String nombre) async {
    final r = await http.post(
      _uri('/cargos/crear/'),
      headers: await _authHeaders(),
      body: jsonEncode({'nombre': nombre}),
    );
    if (r.statusCode != 201) throw ApiException(_parseError(r));
    return Cargo.fromJson(jsonDecode(r.body));
  }

  /// DELETE /cargos/{pk}/eliminar/
  static Future<void> eliminarCargo(int pk) async {
    final r = await http.delete(_uri('/cargos/$pk/eliminar/'),
        headers: await _authHeaders());
    _checkOk(r);
  }

  /// POST /proyectos/{pid}/asistencias/masivo/
  static Future<Map<String, dynamic>> asistenciaMasivo({
    required int        proyectoId,
    required String     fecha,         // YYYY-MM-DD
    required List<int>  presentes,     // ids de trabajadores presentes
    String              observaciones = '',
  }) async {
    final r = await http.post(
      _uri('/proyectos/$proyectoId/asistencias/masivo/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'fecha':         fecha,
        'presentes':     presentes,
        'observaciones': observaciones,
      }),
    );
    _checkOk(r);
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  /// GET /empresa/ — branding (color primario, logo, razón social). Guarda
  /// color/razón social en Storage y refresca el notifier para que el tema
  /// cambie en vivo.
  static Future<ConfigEmpresa> getEmpresa() async {
    final r = await http.get(_uri('/empresa/'), headers: await _authHeaders());
    _checkOk(r);
    final emp = ConfigEmpresa.fromJson(jsonDecode(r.body));
    await Storage.setBranding(
      colorHex:    emp.colorPrimario,
      razonSocial: emp.razonSocial,
      logoUrl:     emp.logoUrl,
    );
    colorPrimarioNotifier.value = colorDesdeHex(emp.colorPrimario);
    return emp;
  }

  /// PATCH /empresa/editar/ — edita config empresa. Requiere permiso backend.
  static Future<ConfigEmpresa> editarEmpresa(Map<String, dynamic> cambios) async {
    final r = await http.patch(
      _uri('/empresa/editar/'),
      headers: await _authHeaders(),
      body: jsonEncode(cambios),
    );
    if (r.statusCode != 200) throw ApiException(_parseError(r));
    final emp = ConfigEmpresa.fromJson(jsonDecode(r.body));
    await Storage.setBranding(
      colorHex:    emp.colorPrimario,
      razonSocial: emp.razonSocial,
      logoUrl:     emp.logoUrl,
    );
    colorPrimarioNotifier.value = colorDesdeHex(emp.colorPrimario);
    return emp;
  }

  /// GET /proyectos/{pid}/ — ficha completa del proyecto (para editar).
  static Future<Map<String, dynamic>> detalleProyecto(int proyectoId) async {
    final r = await http.get(_uri('/proyectos/$proyectoId/'),
        headers: await _authHeaders());
    _checkOk(r);
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  /// PATCH /proyectos/{pid}/editar/
  static Future<Map<String, dynamic>> editarProyecto(
      int proyectoId, Map<String, dynamic> cambios) async {
    final r = await http.patch(
      _uri('/proyectos/$proyectoId/editar/'),
      headers: await _authHeaders(),
      body: jsonEncode(cambios),
    );
    if (r.statusCode != 200) throw ApiException(_parseError(r));
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  /// POST /proyectos/crear/
  static Future<Map<String, dynamic>> crearProyecto(Map<String, dynamic> data) async {
    final r = await http.post(
      _uri('/proyectos/crear/'),
      headers: await _authHeaders(),
      body: jsonEncode(data),
    );
    if (r.statusCode != 201 && r.statusCode != 200) {
      throw ApiException(_parseError(r));
    }
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  // ── Catálogo global ──────────────────────────────────────────────────

  /// GET /catalogo/productos/?q=...&categoria=...
  static Future<List<Producto>> listarProductos({
    String query = '', String categoria = '',
  }) async {
    final params = <String, String>{};
    if (query.isNotEmpty) params['q'] = query;
    if (categoria.isNotEmpty) params['categoria'] = categoria;
    final qs = params.isEmpty
        ? ''
        : '?${params.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&')}';
    final r = await http.get(_uri('/catalogo/productos/$qs'),
        headers: await _authHeaders());
    _checkOk(r);
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    final list = (data['results'] as List?) ?? [];
    return list.map((j) => Producto.fromJson(j)).toList();
  }

  /// POST /catalogo/productos/crear/
  static Future<Producto> crearProducto({
    required String codigo, required String descripcion,
    required String categoria, required String unidad, bool activo = true,
  }) async {
    final r = await http.post(
      _uri('/catalogo/productos/crear/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'codigo': codigo, 'descripcion': descripcion,
        'categoria': categoria, 'unidad': unidad, 'activo': activo,
      }),
    );
    if (r.statusCode != 201 && r.statusCode != 200) {
      throw ApiException(_parseError(r));
    }
    return Producto.fromJson(jsonDecode(r.body));
  }

  /// PATCH /catalogo/productos/{pk}/editar/
  static Future<Producto> editarProducto(
      int id, Map<String, dynamic> cambios) async {
    final r = await http.patch(
      _uri('/catalogo/productos/$id/editar/'),
      headers: await _authHeaders(),
      body: jsonEncode(cambios),
    );
    if (r.statusCode != 200) throw ApiException(_parseError(r));
    return Producto.fromJson(jsonDecode(r.body));
  }

  // ── Almacén: Entradas ─────────────────────────────────────────────────

  static Future<List<Entrada>> listarEntradas(int proyectoId,
      {String estado = ''}) async {
    final qs = estado.isEmpty ? '' : '?estado=$estado';
    final r = await http.get(
      _uri('/proyectos/$proyectoId/entradas/$qs'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => Entrada.fromJson(j)).toList();
  }

  static Future<Entrada> detalleEntrada(int id) async {
    final r = await http.get(_uri('/entradas/$id/'), headers: await _authHeaders());
    _checkOk(r);
    return Entrada.fromJson(jsonDecode(r.body));
  }

  // ── Almacén: Salidas ──────────────────────────────────────────────────

  static Future<List<Salida>> listarSalidas(int proyectoId) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/salidas/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => Salida.fromJson(j)).toList();
  }

  static Future<Salida> detalleSalida(int id) async {
    final r = await http.get(_uri('/salidas/$id/'), headers: await _authHeaders());
    _checkOk(r);
    return Salida.fromJson(jsonDecode(r.body));
  }

  /// POST /proyectos/{pid}/salidas/crear/
  static Future<Salida> crearSalida({
    required int    proyectoId,
    required String fecha,
    required String destino,
    required String responsable,
    required String observaciones,
    required List<LineaDocumento> detalles,
  }) async {
    final r = await http.post(
      _uri('/proyectos/$proyectoId/salidas/crear/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'fecha':         fecha,
        'destino':       destino,
        'responsable':   responsable,
        'observaciones': observaciones,
        'detalles':      detalles.map((d) => d.toPayload()).toList(),
      }),
    );
    if (r.statusCode != 201 && r.statusCode != 200) {
      throw ApiException(_parseError(r));
    }
    return Salida.fromJson(jsonDecode(r.body));
  }

  // ── Almacén: Cotizaciones (solo lectura) ─────────────────────────────

  static Future<List<Cotizacion>> listarCotizaciones(int proyectoId,
      {String estado = ''}) async {
    final qs = estado.isEmpty ? '' : '?estado=$estado';
    final r = await http.get(
      _uri('/proyectos/$proyectoId/cotizaciones/$qs'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => Cotizacion.fromJson(j)).toList();
  }

  static Future<Cotizacion> detalleCotizacion(int id) async {
    final r = await http.get(_uri('/cotizaciones/$id/'),
        headers: await _authHeaders());
    _checkOk(r);
    return Cotizacion.fromJson(jsonDecode(r.body));
  }

  /// GET /requerimientos/{pk}/saldo-cotizable/
  /// Trae los ítems aprobados del REQ con sus saldos cotizables.
  static Future<SaldoCotizableSnap> saldoCotizableReq(int reqId) async {
    final r = await http.get(
      _uri('/requerimientos/$reqId/saldo-cotizable/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    return SaldoCotizableSnap.fromJson(jsonDecode(r.body));
  }

  /// POST /requerimientos/{pk}/cotizar/
  /// Crea una cotización PENDIENTE pre-cargada desde los ítems del REQ.
  static Future<Cotizacion> crearCotizacionDesdeReq({
    required int reqId,
    required String proveedor,
    String ruc = '', String direccion = '', String celular = '',
    required List<Map<String, dynamic>> items,
  }) async {
    final r = await http.post(
      _uri('/requerimientos/$reqId/cotizar/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'proveedor': proveedor,
        'ruc':       ruc,
        'direccion': direccion,
        'celular':   celular,
        'items':     items,
      }),
    );
    if (r.statusCode != 201 && r.statusCode != 200) {
      throw ApiException(_parseError(r));
    }
    return Cotizacion.fromJson(jsonDecode(r.body));
  }

  /// POST /cotizaciones/{pk}/aprobar/ — pasa la COT a APROBADA.
  /// Si `items` se omite, aprueba con los valores actuales (requiere que ya
  /// tengan cantidad y precio > 0). Si viene, permite editar cada ítem:
  /// `{"id": X, "cantidad": "Y", "precio_unitario": "Z"}` o
  /// `{"id": X, "eliminar": true}` para quitarlo.
  static Future<Cotizacion> aprobarCotizacion(int id,
      {List<Map<String, dynamic>> items = const []}) async {
    final r = await http.post(
      _uri('/cotizaciones/$id/aprobar/'),
      headers: await _authHeaders(),
      body: jsonEncode({'items': items}),
    );
    if (r.statusCode != 200) throw ApiException(_parseError(r));
    return Cotizacion.fromJson(jsonDecode(r.body));
  }

  /// POST /cotizaciones/{pk}/rechazar/ — pasa la COT a RECHAZADA.
  /// Libera el saldo cotizable al REQ origen.
  static Future<Cotizacion> rechazarCotizacion(int id) async {
    final r = await http.post(_uri('/cotizaciones/$id/rechazar/'),
        headers: await _authHeaders());
    if (r.statusCode != 200) throw ApiException(_parseError(r));
    return Cotizacion.fromJson(jsonDecode(r.body));
  }

  // ── Almacén: Órdenes de Compra (solo lectura) ────────────────────────

  static Future<List<OrdenCompra>> listarOC(int proyectoId,
      {String estado = ''}) async {
    final qs = estado.isEmpty ? '' : '?estado=$estado';
    final r = await http.get(
      _uri('/proyectos/$proyectoId/oc/$qs'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => OrdenCompra.fromJson(j)).toList();
  }

  static Future<OrdenCompra> detalleOC(int id) async {
    final r = await http.get(_uri('/oc/$id/'), headers: await _authHeaders());
    _checkOk(r);
    return OrdenCompra.fromJson(jsonDecode(r.body));
  }

  /// GET /proyectos/{pid}/presupuesto-resumen/ — totales financieros del
  /// presupuesto del proyecto activo.
  static Future<PresupuestoResumen> presupuestoResumen(int proyectoId) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/presupuesto-resumen/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    return PresupuestoResumen.fromJson(jsonDecode(r.body));
  }

  /// GET /proyectos/{pid}/guias/?estado=X — guías de remisión del proyecto.
  static Future<List<GuiaRemisionItem>> listarGuias(int proyectoId,
      {String estado = ''}) async {
    final qs = estado.isEmpty ? '' : '?estado=$estado';
    final r = await http.get(
      _uri('/proyectos/$proyectoId/guias/$qs'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => GuiaRemisionItem.fromJson(j)).toList();
  }

  /// GET /proyectos/{pid}/guias/ocs-disponibles/
  /// Trae OCs elegibles para generar una guía + siguiente N° sugerido.
  static Future<OcsDisponiblesSnap> ocsDisponiblesGuia(int proyectoId) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/guias/ocs-disponibles/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    return OcsDisponiblesSnap.fromJson(jsonDecode(r.body));
  }

  /// POST /proyectos/{pid}/guias/crear/
  /// Crea una guía EN_TRANSITO con las OCs elegidas.
  static Future<GuiaRemisionItem> crearGuia({
    required int    proyectoId,
    required List<int> ocsIds,
    required String fechaTraslado,
    required String origen,
    required String destino,
    String motivo       = 'TRASLADO_OBRA',
    String motivoOtro   = '',
    String conductor    = '',
    String placa        = '',
    String licencia     = '',
    String pesoKg       = '',
    String observaciones = '',
    bool   unirDuplicados = false,
  }) async {
    final r = await http.post(
      _uri('/proyectos/$proyectoId/guias/crear/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'ocs':             ocsIds,
        'fecha_traslado':  fechaTraslado,
        'motivo':          motivo,
        'motivo_otro':     motivoOtro,
        'origen':          origen,
        'destino':         destino,
        'conductor':       conductor,
        'placa':           placa,
        'licencia':        licencia,
        'peso_kg':         pesoKg,
        'observaciones':   observaciones,
        'unir_duplicados': unirDuplicados,
      }),
    );
    if (r.statusCode != 201 && r.statusCode != 200) {
      throw ApiException(_parseError(r));
    }
    return GuiaRemisionItem.fromJson(jsonDecode(r.body));
  }

  /// POST /guias/{pk}/anular/ — anula la guía (devuelve stock al presupuesto).
  static Future<GuiaRemisionItem> anularGuia(int id,
      {String justificacion = ''}) async {
    final r = await http.post(
      _uri('/guias/$id/anular/'),
      headers: await _authHeaders(),
      body: jsonEncode({'justificacion': justificacion}),
    );
    if (r.statusCode != 200) throw ApiException(_parseError(r));
    return GuiaRemisionItem.fromJson(jsonDecode(r.body));
  }

  /// GET /guias/{pk}/ — detalle de una guía (con ítems y transportista).
  static Future<GuiaRemisionItem> detalleGuia(int id) async {
    final r = await http.get(_uri('/guias/$id/'), headers: await _authHeaders());
    _checkOk(r);
    return GuiaRemisionItem.fromJson(jsonDecode(r.body));
  }

  // ── Logística: Compras (OrdenCompraLog) ───────────────────────────────

  static Future<List<CompraLog>> listarCompras(int proyectoId,
      {String query = ''}) async {
    final qs = query.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(query)}';
    final r = await http.get(
      _uri('/proyectos/$proyectoId/compras/$qs'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => CompraLog.fromJson(j)).toList();
  }

  static Future<CompraLog> detalleCompra(int id) async {
    final r = await http.get(_uri('/compras/$id/'),
        headers: await _authHeaders());
    _checkOk(r);
    return CompraLog.fromJson(jsonDecode(r.body));
  }

  // ── Logística: Proveedores (catálogo global) ──────────────────────────

  static Future<List<Proveedor>> listarProveedores({
    String query = '', String estado = '',
  }) async {
    final params = <String, String>{};
    if (query.isNotEmpty)  params['q']      = query;
    if (estado.isNotEmpty) params['estado'] = estado;
    final qs = params.isEmpty
        ? ''
        : '?${params.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&')}';
    final r = await http.get(
      _uri('/proveedores/$qs'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => Proveedor.fromJson(j)).toList();
  }

  static Future<Proveedor> detalleProveedor(int id) async {
    final r = await http.get(_uri('/proveedores/$id/'),
        headers: await _authHeaders());
    _checkOk(r);
    return Proveedor.fromJson(jsonDecode(r.body));
  }

  // ── Compras: CRUD ──────────────────────────────────────────────────────

  /// GET /proyectos/{pid}/compras/insumos-comprables/?q=
  static Future<List<InsumoComprable>> ocInsumosComprables(
      int proyectoId, {String query = ''}) async {
    final qs = query.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(query)}';
    final r = await http.get(
      _uri('/proyectos/$proyectoId/compras/insumos-comprables/$qs'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    return ((data['items'] as List?) ?? [])
        .map((j) => InsumoComprable.fromJson(j as Map<String, dynamic>))
        .toList();
  }

  /// POST /proyectos/{pid}/compras/crear/
  ///
  /// `items` = lista de maps con {insumo_id?, descripcion, unidad, cantidad, precio_unitario}.
  static Future<CompraLog> crearOc({
    required int                    proyectoId,
    required int                    proveedorId,
    required String                 fechaEntrega,  // YYYY-MM-DD
    required List<Map<String, dynamic>> items,
    String tipoPago       = 'EFECTIVO',
    String numeroFactura  = '',
    String costoEnvio     = '0',
    String observaciones  = '',
  }) async {
    final r = await http.post(
      _uri('/proyectos/$proyectoId/compras/crear/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'proveedor_id':   proveedorId,
        'fecha_entrega':  fechaEntrega,
        'tipo_pago':      tipoPago,
        'numero_factura': numeroFactura,
        'costo_envio':    costoEnvio,
        'observaciones':  observaciones,
        'items':          items,
      }),
    );
    if (r.statusCode != 201) throw ApiException(_parseError(r));
    return CompraLog.fromJson(jsonDecode(r.body));
  }

  /// POST /compras/{pk}/eliminar/  (soft delete)
  static Future<void> eliminarOc(int id) async {
    final r = await http.post(_uri('/compras/$id/eliminar/'),
        headers: await _authHeaders());
    _checkOk(r);
  }

  /// POST /compras/{pk}/restaurar/
  static Future<void> restaurarOc(int id) async {
    final r = await http.post(_uri('/compras/$id/restaurar/'),
        headers: await _authHeaders());
    _checkOk(r);
  }

  /// GET /proyectos/{pid}/compras/eliminadas/?q=
  static Future<List<CompraLog>> listarOcEliminadas(
      int proyectoId, {String query = ''}) async {
    final qs = query.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(query)}';
    final r = await http.get(
      _uri('/proyectos/$proyectoId/compras/eliminadas/$qs'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => CompraLog.fromJson(j as Map<String, dynamic>)).toList();
  }

  // ── Proveedores: CRUD ──────────────────────────────────────────────────

  /// GET /proveedores/buscar/?q=  — autocomplete, solo activos, top 20.
  static Future<List<Proveedor>> buscarProveedores({String query = ''}) async {
    final qs = query.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(query)}';
    final r = await http.get(_uri('/proveedores/buscar/$qs'),
        headers: await _authHeaders());
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => Proveedor.fromJson(j as Map<String, dynamic>)).toList();
  }

  /// POST /proveedores/crear/  ·  PATCH /proveedores/{pk}/editar/
  ///
  /// Si [id] viene null, crea; si viene con valor, edita.
  static Future<Proveedor> guardarProveedor({
    int?    id,
    required String razonSocial,
    String  ruc = '', String nombreComercial = '',
    String  telefono = '', String email = '', String personaContacto = '',
    String  direccion = '', String referencia = '',
    String  estadoSunat = '', String condicionSunat = '',
    String  tipoContribuyente = '', String fechaInicioActividades = '',
  }) async {
    final body = jsonEncode({
      'ruc':                       ruc,
      'razon_social':              razonSocial,
      'nombre_comercial':          nombreComercial,
      'telefono':                  telefono,
      'email':                     email,
      'persona_contacto':          personaContacto,
      'direccion':                 direccion,
      'referencia':                referencia,
      'estado_sunat':              estadoSunat,
      'condicion_sunat':           condicionSunat,
      'tipo_contribuyente':        tipoContribuyente,
      'fecha_inicio_actividades':  fechaInicioActividades,
    });
    final headers = await _authHeaders();
    final r = id == null
        ? await http.post(_uri('/proveedores/crear/'), headers: headers, body: body)
        : await http.patch(_uri('/proveedores/$id/editar/'), headers: headers, body: body);
    if (r.statusCode != 200 && r.statusCode != 201) {
      throw ApiException(_parseError(r));
    }
    return Proveedor.fromJson(jsonDecode(r.body));
  }

  /// POST /proveedores/{pk}/toggle/ — devuelve el nuevo estado activo.
  static Future<bool> toggleProveedor(int id) async {
    final r = await http.post(_uri('/proveedores/$id/toggle/'),
        headers: await _authHeaders());
    _checkOk(r);
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    return j['activo'] == true;
  }

  /// DELETE /proveedores/{pk}/eliminar/
  static Future<void> eliminarProveedor(int id) async {
    final r = await http.delete(_uri('/proveedores/$id/eliminar/'),
        headers: await _authHeaders());
    _checkOk(r);
  }

  // ── Almacén: Salidas — Nueva Atención ──────────────────────────────────

  /// GET /proyectos/{pid}/salidas/insumos-buscar/?q=
  /// Lista insumos con stock_almacen > 0 (disponibles para despachar).
  static Future<List<InsumoConStock>> salidaInsumosBuscar(
      int proyectoId, {String query = ''}) async {
    final qs = query.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(query)}';
    final r = await http.get(
      _uri('/proyectos/$proyectoId/salidas/insumos-buscar/$qs'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    return ((data['items'] as List?) ?? [])
        .map((j) => InsumoConStock.fromJson(j as Map<String, dynamic>))
        .toList();
  }

  /// GET /proyectos/{pid}/salidas/trabajadores-buscar/?q=
  /// Trabajadores asignados a alguna cuadrilla del proyecto.
  static Future<List<TrabajadorChip>> salidaTrabajadoresBuscar(
      int proyectoId, {String query = ''}) async {
    final qs = query.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(query)}';
    final r = await http.get(
      _uri('/proyectos/$proyectoId/salidas/trabajadores-buscar/$qs'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    return ((data['items'] as List?) ?? [])
        .map((j) => TrabajadorChip.fromJson(j as Map<String, dynamic>))
        .toList();
  }

  /// POST /proyectos/{pid}/salidas/crear/ — crea la Atención.
  ///
  /// `items` = lista de `{insumo_id, cantidad}`. El backend valida que
  /// cada cantidad ≤ stock_almacen del insumo.
  static Future<Salida> crearAtencion({
    required int    proyectoId,
    required String fecha,            // YYYY-MM-DD
    required List<Map<String, dynamic>> items,
    String? hora,                     // HH:MM
    String destino      = '',
    String responsable  = '',
    int?   trabajadorId,
    String observaciones = '',
  }) async {
    final r = await http.post(
      _uri('/proyectos/$proyectoId/salidas/crear/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'fecha':         fecha,
        if (hora != null) 'hora': hora,
        'destino':       destino,
        'responsable':   responsable,
        if (trabajadorId != null) 'trabajador_id': trabajadorId,
        'observaciones': observaciones,
        'items':         items,
      }),
    );
    if (r.statusCode != 201) throw ApiException(_parseError(r));
    return Salida.fromJson(jsonDecode(r.body));
  }

  // ── Almacén: Recepción de guías ────────────────────────────────────────

  /// GET /proyectos/{pid}/almacen/guias/ — guías del Almacenero (EN_TRANSITO/ENTREGADO).
  static Future<List<GuiaAlmacen>> almacenGuias(int proyectoId) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/almacen/guias/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final list = jsonDecode(r.body) as List;
    return list.map((j) => GuiaAlmacen.fromJson(j as Map<String, dynamic>)).toList();
  }

  /// GET /almacen/guias/{pk}/recepcion/ — detalle + items para recepcionar.
  /// Marca la guía como `vista_por_almacen=True` al abrir.
  static Future<GuiaRecepcion> almacenGuiaRecepcion(int pk) async {
    final r = await http.get(
      _uri('/almacen/guias/$pk/recepcion/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    return GuiaRecepcion.fromJson(jsonDecode(r.body));
  }

  /// POST /almacen/guias/{pk}/recepcionar/ — registra la Entrada y pasa la
  /// guía a ENTREGADO.
  ///
  /// `items` = lista de maps con {detalle_guia_pk, cantidad_recibida, observaciones?}.
  static Future<Map<String, dynamic>> almacenGuiaRecepcionar({
    required int pk,
    required List<Map<String, dynamic>> items,
    String proveedor     = '',
    String observaciones = '',
  }) async {
    final r = await http.post(
      _uri('/almacen/guias/$pk/recepcionar/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'proveedor':     proveedor,
        'observaciones': observaciones,
        'items':         items,
      }),
    );
    if (r.statusCode != 201) throw ApiException(_parseError(r));
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  // ── Lookup SUNAT ───────────────────────────────────────────────────────

  /// POST /consulta-doc/  body: {numero}  — RUC (11) o DNI (8).
  static Future<SunatInfo> consultaSunat(String numero) async {
    final r = await http.post(
      _uri('/consulta-doc/'),
      headers: await _authHeaders(),
      body: jsonEncode({'numero': numero}),
    );
    if (r.statusCode != 200) throw ApiException(_parseError(r));
    return SunatInfo.fromJson(jsonDecode(r.body));
  }

  /// GET /proyectos/{pid}/consumo/?tipo=&desde=&hasta=
  /// Reporte de consumo de almacén agregado por insumo.
  static Future<ConsumoAlmacen> consumoAlmacen(int proyectoId, {
    String tipo = '', String desde = '', String hasta = '',
  }) async {
    final params = <String, String>{};
    if (tipo.isNotEmpty)  params['tipo']  = tipo;
    if (desde.isNotEmpty) params['desde'] = desde;
    if (hasta.isNotEmpty) params['hasta'] = hasta;
    final qs = params.isEmpty
        ? ''
        : '?${params.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&')}';
    final r = await http.get(
      _uri('/proyectos/$proyectoId/consumo/$qs'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    return ConsumoAlmacen.fromJson(jsonDecode(r.body));
  }

  // ── Logística: Reportes ──────────────────────────────────────────────

  /// GET /proyectos/{pid}/reportes/cuadrilla/
  static Future<ReporteCuadrillaLog> reporteCuadrillaLog(int proyectoId) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/reportes/cuadrilla/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    return ReporteCuadrillaLog.fromJson(jsonDecode(r.body));
  }

  /// GET /proyectos/{pid}/reportes/maquinaria/
  static Future<ReporteMaquinariaLog> reporteMaquinariaLog(int proyectoId) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/reportes/maquinaria/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    return ReporteMaquinariaLog.fromJson(jsonDecode(r.body));
  }

  /// GET /proyectos/{pid}/presupuesto-actividad/ — modificaciones + totales.
  static Future<PresupuestoActividad> presupuestoActividad(int proyectoId) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/presupuesto-actividad/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    return PresupuestoActividad.fromJson(jsonDecode(r.body));
  }

  /// GET /proyectos/{pid}/avance-fisico/ — KPIs + histórico + incidencias.
  static Future<AvanceFisicoSnap> avanceFisico(int proyectoId) async {
    final r = await http.get(
      _uri('/proyectos/$proyectoId/avance-fisico/'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    return AvanceFisicoSnap.fromJson(jsonDecode(r.body));
  }

  /// POST /proyectos/{pid}/avance-fisico/crear/ — upsert de valorización mensual.
  static Future<AvanceMensualItem> guardarAvanceMensual({
    required int proyectoId,
    required int anio, required int mes,
    required double programadoPct, required double ejecutadoPct,
    required double montoProgramado, required double montoEjecutado,
    String observaciones = '',
  }) async {
    final r = await http.post(
      _uri('/proyectos/$proyectoId/avance-fisico/crear/'),
      headers: await _authHeaders(),
      body: jsonEncode({
        'anio':             anio,
        'mes':              mes,
        'programado_pct':   programadoPct,
        'ejecutado_pct':    ejecutadoPct,
        'monto_programado': montoProgramado,
        'monto_ejecutado':  montoEjecutado,
        'observaciones':    observaciones,
      }),
    );
    if (r.statusCode != 200 && r.statusCode != 201) {
      throw ApiException(_parseError(r));
    }
    return AvanceMensualItem.fromJson(jsonDecode(r.body));
  }

  /// GET /perfil/ — datos del usuario autenticado + su PerfilUsuario.
  static Future<Map<String, dynamic>> miPerfil() async {
    final r = await http.get(_uri('/perfil/'), headers: await _authHeaders());
    _checkOk(r);
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  /// PATCH /perfil/ — edita first_name, last_name, email, cargo, telefono, etc.
  static Future<Map<String, dynamic>> editarMiPerfil(
      Map<String, dynamic> cambios) async {
    final r = await http.patch(
      _uri('/perfil/'),
      headers: await _authHeaders(),
      body: jsonEncode(cambios),
    );
    if (r.statusCode != 200) throw ApiException(_parseError(r));
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  /// GET /actividad/?page=N — log global paginado.
  static Future<List<RegistroActividad>> listarActividad({int page = 1}) async {
    final r = await http.get(
      _uri('/actividad/?page=$page'),
      headers: await _authHeaders(),
    );
    _checkOk(r);
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    final list = (data['results'] as List?) ?? [];
    return list.map((j) => RegistroActividad.fromJson(j)).toList();
  }

  /// GET /proyectos/{pid}/stock/?q=...  — enfoque Almacén (stock_almacen).
  static Future<List<Insumo>> listarStock(int proyectoId, {String query = ''}) async {
    final path = query.isEmpty
        ? '/proyectos/$proyectoId/stock/'
        : '/proyectos/$proyectoId/stock/?q=${Uri.encodeQueryComponent(query)}';
    final r = await http.get(_uri(path), headers: await _authHeaders());
    _checkOk(r);
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    final list = (data['results'] as List?) ?? [];
    return list.map((j) => Insumo.fromJson(j)).toList();
  }

  static void _checkOk(http.Response r) {
    if (r.statusCode >= 200 && r.statusCode < 300) return;
    throw ApiException(_parseError(r));
  }

  static String _parseError(http.Response r) {
    try {
      final body = jsonDecode(r.body);
      if (body is Map) {
        if (body['detail'] != null) return body['detail'].toString();
        if (body['saldo'] is List)  return (body['saldo'] as List).join('\n');
        return body.entries.map((e) => '${e.key}: ${e.value}').join('\n');
      }
    } catch (_) {}
    return 'Error ${r.statusCode}';
  }
}

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}
