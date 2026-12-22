import 'package:intl/intl.dart';

import '../services/storage.dart';

/// Formato de soles consistente para toda la app: **símbolo siempre al
/// inicio** (`S/ 100.00`, no `100.00 S/`). Parsea strings del backend
/// (Decimal viene como String — puede ser `"123.45"`, `"0"`, `"0E-8"` cuando
/// un Decimal cero se serializa con precisión alta).
///
/// Nota: cuando [valor] es null o no parseable, devuelve `S/ 0.00`.
/// Se construye con un NumberFormat de solo dígitos y se prefija `S/ `
/// manualmente para evitar el layout local peruano de `intl` que coloca
/// el símbolo al final.
String formatearSoles(dynamic valor, {int decimales = 2}) {
  final n = _parseNumero(valor);
  final numeroFmt = NumberFormat('#,##0.${'0' * decimales}', 'es_PE').format(n);
  return 'S/ $numeroFmt';
}

/// Formato de número grande sin símbolo (p. ej. cantidades: 1,234.56).
String formatearNumero(dynamic valor, {int decimales = 2}) {
  final n = _parseNumero(valor);
  return NumberFormat('#,##0.${'0' * decimales}', 'es_PE').format(n);
}

double _parseNumero(dynamic v) {
  if (v == null) return 0;
  if (v is num)  return v.toDouble();
  final s = v.toString().trim();
  if (s.isEmpty) return 0;
  // Dart parsea notación científica correctamente (1E-8 → 0.00000001).
  return double.tryParse(s) ?? 0;
}

// ─── Rol / permisos de UI ───────────────────────────────────────────────

/// `true` si el usuario autenticado es Almacenero.
///
/// Mismo criterio que `app_drawer.dart` para definir la variante del
/// drawer: se compara el nombre del rol contra las variantes "almacen" /
/// "almacenero". Se evalúa cacheado — pensá en wraparlo en un FutureBuilder.
Future<bool> esRolAlmacenero() async {
  final rol = (await Storage.getUserRol() ?? '').trim().toLowerCase();
  return rol == 'almacenero' || rol == 'almacen' || rol == 'almacén';
}

/// `true` si el almacenero debe ocultar precios/costos/subtotales en esta
/// pantalla. Regla de negocio: Almacén nunca ve precios ni importes.
///
/// Superadmin / Jefe de Obra / Logística **sí** ven los importes.
Future<bool> ocultarPreciosParaAlmacenero() => esRolAlmacenero();
