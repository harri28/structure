import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/storage.dart';
import 'dashboard_almacenero_screen.dart';
import 'dashboard_logistica_screen.dart';
import 'dashboard_screen.dart';
import 'insumo_list_screen.dart';
import 'maquinaria_list_screen.dart';
import 'requerimiento_list_screen.dart';

/// Shell inicial del proyecto. No tiene bottom nav — toda la navegación
/// entre módulos vive en el drawer (`AppDrawer`), igual que la sidebar web.
///
/// Decide la pantalla "landing" según el **rol** del usuario (no solo sus
/// permisos sueltos). Regla espejo del sidebar de la web:
///   1. Rol "Logística" → Dashboard Logística (su landing propia)
///   2. Almacenero (puede_crear_reqs AND NOT puede_aprobar) → Dashboard Almacén
///   3. `puede_ver_dashboard` → Dashboard del proyecto (Jefe de Obra/Superadmin)
///   4. Fallbacks: Maquinaria, Presupuesto, Almacén
///   5. Sin ningún permiso útil → se queda con el mensaje de "sin permisos"
class HomeShellScreen extends StatefulWidget {
  final Proyecto proyecto;
  const HomeShellScreen({super.key, required this.proyecto});

  @override
  State<HomeShellScreen> createState() => _HomeShellScreenState();
}

class _HomeShellScreenState extends State<HomeShellScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _resolverLanding());
  }

  /// Normaliza el nombre del rol (tolera acentos/mayúsculas) para la
  /// comparación — igual que `Rol.es_rol_logistica` en el backend.
  bool _esRolLogistica(String? rol) {
    final n = (rol ?? '').trim().toLowerCase();
    return n == 'logística' || n == 'logistica' ||
           n == 'log' || n == 'logistic';
  }

  Future<void> _resolverLanding() async {
    final permisos = await Storage.getPermisosSnapshot();
    final rol      = await Storage.getUserRol();
    if (!mounted) return;

    Widget? landing;

    // 1) Rol Logística — landing dedicada, no la del Jefe de Obra.
    if (_esRolLogistica(rol) ||
        permisos['puede_ver_logistica'] == true) {
      landing = DashboardLogisticaScreen(proyecto: widget.proyecto);
    }
    // 2) Almacenero: crea pero no aprueba requerimientos.
    else if (permisos['puede_crear_requerimientos'] == true &&
             permisos['puede_aprobar_requerimientos'] != true) {
      landing = DashboardAlmaceneroScreen(proyecto: widget.proyecto);
    }
    // 3) Jefe de Obra / Superadmin con dashboard.
    else if (permisos['puede_ver_dashboard'] == true) {
      landing = DashboardScreen(proyecto: widget.proyecto);
    }
    // 4) Fallbacks para roles atípicos.
    else if (permisos['puede_aprobar_requerimientos'] == true) {
      landing = RequerimientoListScreen(proyecto: widget.proyecto);
    } else if (permisos['puede_ver_maquinaria'] == true) {
      landing = MaquinariaListScreen(proyecto: widget.proyecto);
    } else if (permisos['puede_ver_presupuesto'] == true) {
      landing = InsumoListScreen(
          proyecto: widget.proyecto, modo: InsumoModo.presupuesto);
    } else if (permisos['puede_ver_almacen'] == true) {
      landing = InsumoListScreen(
          proyecto: widget.proyecto, modo: InsumoModo.almacen);
    }

    if (landing == null) return; // deja el mensaje por defecto
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => landing!),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Pantalla de transición mientras resolvemos cuál es la landing.
    return Scaffold(
      appBar: AppBar(title: Text(widget.proyecto.nombre)),
      body: const Center(child: CircularProgressIndicator()),
    );
  }
}
