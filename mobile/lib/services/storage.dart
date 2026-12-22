import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Persistencia local simple: token de auth, proyecto activo, datos y permisos
/// del user. Guarda en SharedPreferences.
///
/// Los permisos reflejan lo que el backend expone en `/api/me/` → es la misma
/// fuente de verdad que la web (ver `config/permisos.py::permisos_dict`).
/// Nunca se calculan en el cliente: siempre se consultan al backend.
class Storage {
  static const _kToken        = 'token';
  static const _kUserName     = 'user_name';
  static const _kUserFull     = 'user_full';
  static const _kUserRol      = 'user_rol';
  static const _kIsSuperuser  = 'is_superuser';
  static const _kPermisos     = 'permisos_json';
  static const _kProyectoId   = 'proyecto_id';
  static const _kProyectoNom  = 'proyecto_nombre';
  static const _kVariosProy   = 'tiene_varios_proyectos';
  static const _kColorPrimario = 'color_primario'; // '#RRGGBB'
  static const _kRazonSocial   = 'razon_social';
  static const _kLogoUrl       = 'logo_url';

  static Future<SharedPreferences> get _prefs async =>
      await SharedPreferences.getInstance();

  /// Guarda la sesión completa (token + perfil + permisos).
  /// Se usa tanto tras el POST /auth/token/ como tras el GET /me/.
  static Future<void> saveSession({
    required String token,
    required String username,
    required String fullName,
    required String rol,
    required bool   isSuperuser,
    required Map<String, dynamic> permisos,
  }) async {
    final p = await _prefs;
    await p.setString(_kToken, token);
    await p.setString(_kUserName, username);
    await p.setString(_kUserFull, fullName);
    await p.setString(_kUserRol, rol);
    await p.setBool(_kIsSuperuser, isSuperuser);
    await p.setString(_kPermisos, jsonEncode(permisos));
  }

  /// Actualiza solo los permisos (usado cuando llega una respuesta de /me/
  /// sin un login nuevo).
  static Future<void> savePermisos({
    required String rol,
    required bool isSuperuser,
    required Map<String, dynamic> permisos,
  }) async {
    final p = await _prefs;
    await p.setString(_kUserRol, rol);
    await p.setBool(_kIsSuperuser, isSuperuser);
    await p.setString(_kPermisos, jsonEncode(permisos));
  }

  static Future<String?> getToken()    async => (await _prefs).getString(_kToken);
  static Future<String?> getUserFull() async => (await _prefs).getString(_kUserFull);
  static Future<String?> getUserRol()  async => (await _prefs).getString(_kUserRol);
  static Future<bool>    isSuperuser() async => (await _prefs).getBool(_kIsSuperuser) ?? false;

  /// Devuelve true si el usuario tiene el permiso. Misma semántica que
  /// `config.permisos.tiene()` del backend. Superuser siempre true.
  static Future<bool> puede(String permiso) async {
    if (await isSuperuser()) return true;
    final raw = (await _prefs).getString(_kPermisos);
    if (raw == null) return false;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map[permiso] == true;
    } catch (_) {
      return false;
    }
  }

  /// Variante síncrona cuando ya se tiene el snapshot en memoria. Uso típico:
  /// FutureBuilder carga `getPermisosSnapshot()` una vez y después pasa el
  /// snapshot a widgets para decisiones rápidas.
  static Future<Map<String, bool>> getPermisosSnapshot() async {
    final raw = (await _prefs).getString(_kPermisos);
    if (raw == null) return const {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final su  = await isSuperuser();
      return {
        for (final e in map.entries) e.key: su ? true : (e.value == true),
      };
    } catch (_) {
      return const {};
    }
  }

  static Future<void> setProyecto(int id, String nombre) async {
    final p = await _prefs;
    await p.setInt(_kProyectoId, id);
    await p.setString(_kProyectoNom, nombre);
  }

  static Future<int?>    getProyectoId()     async => (await _prefs).getInt(_kProyectoId);
  static Future<String?> getProyectoNombre() async => (await _prefs).getString(_kProyectoNom);

  /// Guarda si el usuario tiene más de un proyecto asignado (gobierna la
  /// visibilidad del botón "Cambiar de proyecto" en el drawer).
  static Future<void> setTieneVariosProyectos(bool v) async =>
      (await _prefs).setBool(_kVariosProy, v);

  static Future<bool> tieneVariosProyectos() async =>
      (await _prefs).getBool(_kVariosProy) ?? false;

  /// Branding de empresa. Se refresca en cada login/me.
  static Future<void> setBranding({
    required String colorHex,     // '#RRGGBB'
    required String razonSocial,
    String logoUrl = '',
  }) async {
    final p = await _prefs;
    await p.setString(_kColorPrimario, colorHex);
    await p.setString(_kRazonSocial, razonSocial);
    await p.setString(_kLogoUrl, logoUrl);
  }

  static Future<String> getColorPrimario() async =>
      (await _prefs).getString(_kColorPrimario) ?? '#2563eb';

  static Future<String> getRazonSocial() async =>
      (await _prefs).getString(_kRazonSocial) ?? 'Inted';

  /// URL absoluta del logo de la empresa (cache de `ConfigEmpresa.logo_url`).
  /// Vacío si el backend aún no fue consultado o no hay logo cargado.
  static Future<String> getLogoUrl() async =>
      (await _prefs).getString(_kLogoUrl) ?? '';

  static Future<void> clear() async {
    final p = await _prefs;
    await p.clear();
  }
}
