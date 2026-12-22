import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/storage.dart';
import '../screens/cotizaciones_screen.dart';
import '../screens/dashboard_almacenero_screen.dart';
import '../screens/dashboard_logistica_screen.dart';
import '../screens/dashboard_screen.dart';
import '../screens/entradas_screen.dart';
import '../screens/insumo_list_screen.dart';
import '../screens/oc_screen.dart';
import '../screens/cuadrilla_screen.dart';
import '../screens/requerimiento_list_screen.dart';
import '../screens/salidas_screen.dart';

/// Identifica cada tab posible para marcar cuál está activa. Una pantalla
/// pasa `activo` al construir el `AppBottomNav`; si el valor no existe en
/// los tabs del rol actual, no se marca ninguno.
enum TabActivo {
  dashboard,
  presupuesto,
  requerimientos,
  almacen,
  cuadrilla,
  cotizaciones,
  oc,
  entradas,
  salidas,
  otros,
}

class _TabDef {
  final TabActivo id;
  final IconData  icon;
  final String    label;
  final Widget Function(Proyecto) builder;
  const _TabDef({
    required this.id, required this.icon, required this.label,
    required this.builder,
  });
}

/// Barra de navegación inferior adaptativa por rol. Los tabs cambian según
/// quién esté logueado — mismo criterio que el drawer. El tap hace
/// `pushReplacement` a la pantalla destino, así el stack se mantiene chico.
///
/// Uso en cualquier pantalla "destino de tab":
/// ```dart
/// Scaffold(
///   drawer: AppDrawer(proyecto: proyecto),
///   appBar: AppBar(...),
///   bottomNavigationBar: AppBottomNav(
///     proyecto: proyecto, activo: TabActivo.dashboard,
///   ),
///   body: ...,
/// )
/// ```
class AppBottomNav extends StatelessWidget {
  final Proyecto proyecto;
  final TabActivo activo;

  const AppBottomNav({
    super.key, required this.proyecto, required this.activo,
  });

  bool _esRolLogistica(String? rol) {
    final n = (rol ?? '').trim().toLowerCase();
    return n == 'logística' || n == 'logistica' ||
           n == 'log' || n == 'logistic';
  }

  /// Construye la lista de tabs según el rol efectivo.
  List<_TabDef> _tabs(String? rol, Map<String, bool> p) {
    final esLogistica = _esRolLogistica(rol) || p['puede_ver_logistica'] == true;
    final esAlmacenero = (p['puede_crear_requerimientos'] == true) &&
                         (p['puede_aprobar_requerimientos'] != true);

    if (esLogistica) {
      return [
        _TabDef(id: TabActivo.dashboard,
          icon: BootstrapIcons.speedometer2, label: 'Inicio',
          builder: (pr) => DashboardLogisticaScreen(proyecto: pr)),
        _TabDef(id: TabActivo.requerimientos,
          icon: BootstrapIcons.file_earmark_text, label: 'Reqs',
          builder: (pr) => RequerimientoListScreen(proyecto: pr)),
        _TabDef(id: TabActivo.cotizaciones,
          icon: BootstrapIcons.tags, label: 'Cotiz.',
          builder: (pr) => CotizacionesScreen(proyecto: pr)),
        _TabDef(id: TabActivo.oc,
          icon: BootstrapIcons.send, label: 'OC',
          builder: (pr) => OcScreen(proyecto: pr)),
      ];
    }
    if (esAlmacenero) {
      return [
        _TabDef(id: TabActivo.dashboard,
          icon: BootstrapIcons.grid_1x2, label: 'Inicio',
          builder: (pr) => DashboardAlmaceneroScreen(proyecto: pr)),
        _TabDef(id: TabActivo.requerimientos,
          icon: BootstrapIcons.cart_plus, label: 'Pedir',
          builder: (pr) => RequerimientoListScreen(proyecto: pr)),
        _TabDef(id: TabActivo.entradas,
          icon: BootstrapIcons.arrow_down_circle, label: 'Entradas',
          builder: (pr) => EntradasScreen(proyecto: pr)),
        _TabDef(id: TabActivo.salidas,
          icon: BootstrapIcons.arrow_up_circle, label: 'Salidas',
          builder: (pr) => SalidasScreen(proyecto: pr)),
      ];
    }
    // Jefe de Obra / Superadmin
    return [
      _TabDef(id: TabActivo.dashboard,
        icon: BootstrapIcons.grid_1x2, label: 'Inicio',
        builder: (pr) => DashboardScreen(proyecto: pr)),
      _TabDef(id: TabActivo.presupuesto,
        icon: BootstrapIcons.table, label: 'Presup.',
        builder: (pr) => InsumoListScreen(
          proyecto: pr, modo: InsumoModo.presupuesto)),
      _TabDef(id: TabActivo.requerimientos,
        icon: BootstrapIcons.file_earmark_text, label: 'Reqs',
        builder: (pr) => RequerimientoListScreen(proyecto: pr)),
      _TabDef(id: TabActivo.almacen,
        icon: BootstrapIcons.box_seam, label: 'Almacén',
        builder: (pr) => InsumoListScreen(
          proyecto: pr, modo: InsumoModo.almacen)),
      _TabDef(id: TabActivo.cuadrilla,
        icon: BootstrapIcons.people_fill, label: 'Cuadrilla',
        builder: (pr) => CuadrillaScreen(proyecto: pr)),
    ];
  }

  Future<_Ctx> _ctx() async {
    final r = await Future.wait([
      Storage.getPermisosSnapshot(),
      Storage.getUserRol(),
    ]);
    return _Ctx(r[0] as Map<String, bool>, r[1] as String?);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Ctx>(
      future: _ctx(),
      builder: (_, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final tabs = _tabs(snap.data!.rol, snap.data!.permisos);
        if (tabs.isEmpty) return const SizedBox.shrink();

        var idx = tabs.indexWhere((t) => t.id == activo);
        if (idx < 0) idx = 0;

        return Container(
          decoration: const BoxDecoration(
            color: PolarisColors.surface,
            border: Border(top: BorderSide(
              color: PolarisColors.divider, width: 1,
            )),
          ),
          child: SafeArea(
            top: false,
            child: BottomNavigationBar(
              backgroundColor: PolarisColors.surface,
              elevation: 0,
              type: BottomNavigationBarType.fixed,
              currentIndex: idx,
              selectedItemColor: colorPrimarioNotifier.value,
              unselectedItemColor: PolarisColors.subdued,
              selectedFontSize: 11,
              unselectedFontSize: 11,
              selectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.w600),
              showUnselectedLabels: true,
              onTap: (i) {
                final t = tabs[i];
                // Evita pushReplacement si el destino es el mismo tab activo
                if (t.id == activo) return;
                Navigator.pushReplacement(context,
                    MaterialPageRoute(builder: (_) => t.builder(proyecto)));
              },
              items: [
                for (final t in tabs)
                  BottomNavigationBarItem(
                    icon: Icon(t.icon, size: 20),
                    label: t.label,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Ctx {
  final Map<String, bool> permisos;
  final String?           rol;
  _Ctx(this.permisos, this.rol);
}
