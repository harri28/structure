import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/storage.dart';
import '../services/sync_queue.dart';
import '../services/sync_worker.dart';
import '../screens/actividad_screen.dart';
import '../screens/avance_fisico_screen.dart';
import '../screens/bandeja_entrada_screen.dart';
import '../screens/catalogo_screen.dart';
import '../screens/cola_sync_screen.dart';
import '../screens/compras_screen.dart';
import '../screens/config_hub_screen.dart';
import '../screens/consumo_screen.dart';
import '../screens/cotizaciones_screen.dart';
import '../screens/dashboard_almacenero_screen.dart';
import '../screens/dashboard_logistica_screen.dart';
import '../screens/dashboard_screen.dart';
import '../screens/entradas_screen.dart';
import '../screens/guias_almacen_screen.dart';
import '../screens/guias_screen.dart';
import '../screens/insumo_list_screen.dart';
import '../screens/login_screen.dart';
import '../screens/maquinaria_list_screen.dart';
import '../screens/oc_screen.dart';
import '../screens/pantalla_proximamente.dart';
import '../screens/perfil_screen.dart';
import '../screens/cuadrilla_screen.dart';
import '../screens/presupuesto_actividad_screen.dart';
import '../screens/proveedores_screen.dart';
import '../screens/reporte_cuadrilla_screen.dart';
import '../screens/reporte_maquinaria_screen.dart';
import '../screens/req_bandeja_log_screen.dart';
import '../screens/req_vs_atenciones_screen.dart';
import '../screens/requerimiento_list_screen.dart';
import '../screens/salidas_screen.dart';

/// Variante del drawer según el rol predominante del usuario. Mismo criterio
/// que `base.html`: Logística plano, Almacenero reducido, Jefe de Obra completo.
enum _VarianteDrawer { logistica, almacenero, jefeObra }

class _CtxDrawer {
  final Map<String, bool> permisos;
  final String?           nombreRol;
  _CtxDrawer(this.permisos, this.nombreRol);

  bool p(String k) => permisos[k] == true;

  bool get esRolLogistica {
    final n = (nombreRol ?? '').trim().toLowerCase();
    return n == 'logística' || n == 'logistica' ||
           n == 'log' || n == 'logistic';
  }

  _VarianteDrawer get variante {
    if (esRolLogistica || p('puede_ver_logistica')) {
      return _VarianteDrawer.logistica;
    }
    if (p('puede_crear_requerimientos') && !p('puede_aprobar_requerimientos')) {
      return _VarianteDrawer.almacenero;
    }
    return _VarianteDrawer.jefeObra;
  }
}

/// Drawer global. Los íconos usan el set de Bootstrap Icons para espejar
/// uno a uno los íconos `<i class="bi bi-*">` del sidebar web.
class AppDrawer extends StatelessWidget {
  final Proyecto proyecto;
  const AppDrawer({super.key, required this.proyecto});

  Future<void> _logout(BuildContext context) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cerrar sesión'),
        content: const Text('¿Cerrar la sesión en este dispositivo?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Cerrar sesión')),
        ],
      ),
    );
    if (confirmar != true) return;
    await Storage.clear();
    if (!context.mounted) return;
    Navigator.pushAndRemoveUntil(context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false);
  }

  void _irA(BuildContext context, Widget destino) {
    Navigator.pop(context);
    Navigator.pushReplacement(context,
        MaterialPageRoute(builder: (_) => destino));
  }

  Future<_CtxDrawer> _ctx() async {
    final r = await Future.wait([
      Storage.getPermisosSnapshot(),
      Storage.getUserRol(),
    ]);
    return _CtxDrawer(r[0] as Map<String, bool>, r[1] as String?);
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: SafeArea(
        child: FutureBuilder<_CtxDrawer>(
          future: _ctx(),
          builder: (_, snap) {
            final ctx = snap.data ?? _CtxDrawer(const {}, null);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(),
                _usuarioTile(),
                const Divider(),
                Expanded(child: ListView(
                  padding: EdgeInsets.zero,
                  children: _tilesPorRol(context, ctx),
                )),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(BootstrapIcons.box_arrow_right,
                      color: Colors.red, size: 18),
                  title: const Text('Cerrar sesión',
                      style: TextStyle(color: Colors.red)),
                  onTap: () => _logout(context),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _header() => ValueListenableBuilder<Color>(
    valueListenable: colorPrimarioNotifier,
    builder: (_, color, __) => DrawerHeader(
      decoration: BoxDecoration(color: color),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(BootstrapIcons.building,
              color: Colors.white, size: 32),
          const SizedBox(height: 10),
          Text(proyecto.nombre,
              style: const TextStyle(color: Colors.white, fontSize: 15,
                  fontWeight: FontWeight.w600)),
          Text(proyecto.codigo,
              style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ],
      ),
    ),
  );

  Widget _usuarioTile() => Builder(
    builder: (ctx) => FutureBuilder<String?>(
      future: Storage.getUserFull(),
      builder: (_, s) => ListTile(
        leading: const Icon(BootstrapIcons.person_circle, size: 18),
        title: Text(s.data ?? '—'),
        subtitle: FutureBuilder<String?>(
          future: Storage.getUserRol(),
          builder: (_, s2) => Text(s2.data ?? ''),
        ),
        trailing: const Icon(BootstrapIcons.chevron_right,
            size: 12, color: PolarisColors.subdued),
        onTap: () => _irA(ctx, PerfilScreen(proyecto: proyecto)),
      ),
    ),
  );

  List<Widget> _tilesPorRol(BuildContext context, _CtxDrawer ctx) {
    final List<Widget> tiles = [];
    switch (ctx.variante) {
      case _VarianteDrawer.logistica:
        tiles.addAll(_tilesLogistica(context, ctx));  break;
      case _VarianteDrawer.almacenero:
        tiles.addAll(_tilesAlmacenero(context, ctx)); break;
      case _VarianteDrawer.jefeObra:
        tiles.addAll(_tilesJefeObra(context, ctx));   break;
    }
    tiles.addAll(_tilesAdministracion(context, ctx));
    tiles.add(const Divider());
    tiles.addAll(_tilesServicio(context));
    return tiles;
  }

  // ── Variante: Rol Logística ────────────────────────────────────────────

  List<Widget> _tilesLogistica(BuildContext context, _CtxDrawer ctx) => [
    _label('Logística'),
    _tile(context,
      icon: BootstrapIcons.speedometer2, label: 'Dashboard Logística',
      onTap: () => _irA(context, DashboardLogisticaScreen(proyecto: proyecto)),
    ),
    if (ctx.p('puede_revisar_reqs_log'))
      _expansion(context,
        icon:  BootstrapIcons.file_earmark_text,
        label: 'Requerimientos',
        children: [
          _subtile(context,
            icon:  BootstrapIcons.inbox,
            label: 'Ingreso',
            onTap: () => _irA(context, ReqBandejaLogScreen(
              proyecto: proyecto, bandeja: 'ingreso',
              titulo: 'Ingreso de Requerimientos',
              icono: BootstrapIcons.inbox,
            )),
          ),
          _subtile(context,
            icon:  BootstrapIcons.check2_circle,
            label: 'Aprobados',
            onTap: () => _irA(context, ReqBandejaLogScreen(
              proyecto: proyecto, bandeja: 'aprobados',
              titulo: 'Aprobados',
              icono: BootstrapIcons.check2_circle,
            )),
          ),
          _subtile(context,
            icon:  BootstrapIcons.hourglass_split,
            label: 'Por atender',
            onTap: () => _irA(context, ReqBandejaLogScreen(
              proyecto: proyecto, bandeja: 'por_atender',
              titulo: 'Por atender',
              icono: BootstrapIcons.hourglass_split,
            )),
          ),
          _subtile(context,
            icon:  BootstrapIcons.x_circle,
            label: 'Anulados',
            onTap: () => _irA(context, ReqBandejaLogScreen(
              proyecto: proyecto, bandeja: 'anulados',
              titulo: 'Anulados',
              icono: BootstrapIcons.x_circle,
            )),
          ),
          _subtile(context,
            icon:  BootstrapIcons.journal_text,
            label: 'Historial',
            onTap: () => _irA(context, ReqBandejaLogScreen(
              proyecto: proyecto, bandeja: 'historial',
              titulo: 'Historial',
              icono: BootstrapIcons.journal_text,
            )),
          ),
        ],
      ),
    if (ctx.p('puede_gestionar_cotizaciones_log'))
      _tile(context,
        icon: BootstrapIcons.tags, label: 'Cotizaciones',
        onTap: () => _irA(context, CotizacionesScreen(proyecto: proyecto)),
      ),
    if (ctx.p('puede_gestionar_logistica'))
      _tile(context,
        icon: BootstrapIcons.send, label: 'Guías de Remisión',
        onTap: () => _irA(context, GuiasScreen(proyecto: proyecto)),
      ),
    _tile(context,
      icon: BootstrapIcons.receipt, label: 'Órdenes de compra',
      onTap: () => _irA(context, OcScreen(proyecto: proyecto)),
    ),
    if (ctx.p('puede_gestionar_almacen_log'))
      _tile(context,
        icon: BootstrapIcons.box_seam, label: 'Almacén Logística',
        onTap: () => _irA(context, EntradasScreen(proyecto: proyecto)),
      ),
    if (ctx.p('puede_gestionar_ctrl_maq_log'))
      _tile(context,
        icon: BootstrapIcons.gear_wide_connected,
        label: 'Control Maq. y Equipos',
        onTap: () => _irA(context, PantallaProximamente(
          proyecto: proyecto,
          titulo: 'Control de Maquinaria y Equipos',
          descripcion: 'Módulo en construcción — también en la web.',
        )),
      ),
    if (ctx.p('puede_gestionar_abastecimiento'))
      _tile(context,
        icon: BootstrapIcons.box_arrow_in_down,
        label: 'Abastecimiento',
        onTap: () => _irA(context, PantallaProximamente(
          proyecto: proyecto,
          titulo: 'Abastecimiento',
          descripcion: 'Módulo en construcción — también en la web.',
        )),
      ),
    const Divider(),
    _label('Compras'),
    _tile(context,
      icon: BootstrapIcons.cart_check, label: 'Compras',
      onTap: () => _irA(context, ComprasScreen(proyecto: proyecto)),
    ),
    _tile(context,
      icon: BootstrapIcons.people, label: 'Proveedores',
      onTap: () => _irA(context, ProveedoresScreen(proyecto: proyecto)),
    ),
    const Divider(),
    _label('Análisis'),
    if (ctx.p('puede_revisar_reqs_log'))
      _tile(context,
        icon: BootstrapIcons.bar_chart_steps, label: 'Req vs Atenciones',
        onTap: () => _irA(context, ReqVsAtencionesScreen(proyecto: proyecto)),
      ),
    _tile(context,
      icon: BootstrapIcons.people_fill, label: 'Cuadrilla',
      onTap: () => _irA(context, ReporteCuadrillaScreen(proyecto: proyecto)),
    ),
    _tile(context,
      icon: BootstrapIcons.truck, label: 'Maquinaria',
      onTap: () => _irA(context, ReporteMaquinariaScreen(proyecto: proyecto)),
    ),
  ];

  // ── Variante: Almacenero ───────────────────────────────────────────────

  List<Widget> _tilesAlmacenero(BuildContext context, _CtxDrawer ctx) => [
    _tile(context,
      icon: BootstrapIcons.grid_1x2, label: 'Dashboard',
      onTap: () => _irA(context, DashboardAlmaceneroScreen(proyecto: proyecto)),
    ),
    // El Almacenero NO envía a Logística — crea una solicitud que va a la
    // bandeja del Jefe de Obra (estado `SOLICITADO`, origen `ALMACEN`).
    // Ver REGLAS_NEGOCIO.md §10.
    if (ctx.p('puede_crear_requerimientos'))
      _tile(context,
        icon: BootstrapIcons.cart_plus, label: 'Solicitar al Jefe de Obra',
        onTap: () => _irA(context, RequerimientoListScreen(
          proyecto: proyecto,
          tituloCustom: 'Mis solicitudes',
        )),
      ),
    _almacenExpandible(context, ctx),
  ];

  // ── Variante: Jefe de Obra / Superadmin ────────────────────────────────
  //
  // Orden espeja el sidebar web (`templates/base.html`):
  //   Dashboard → Presupuesto → Requerimientos → Almacén → Cuadrilla → Maquinaria

  List<Widget> _tilesJefeObra(BuildContext context, _CtxDrawer ctx) => [
    if (ctx.p('puede_ver_dashboard'))
      _tile(context,
        icon: BootstrapIcons.grid_1x2, label: 'Dashboard',
        onTap: () => _irA(context, DashboardScreen(proyecto: proyecto)),
      ),
    _presupuestoExpandible(context, ctx),
    _requerimientosExpandible(context, ctx),
    _almacenExpandible(context, ctx),
    if (ctx.p('puede_gestionar_personal'))
      _tile(context,
        icon: BootstrapIcons.people_fill, label: 'Cuadrilla',
        onTap: () => _irA(context, CuadrillaScreen(proyecto: proyecto)),
      ),
    if (ctx.p('puede_ver_maquinaria'))
      _tile(context,
        icon: BootstrapIcons.truck, label: 'Maquinaria',
        onTap: () => _irA(context, MaquinariaListScreen(proyecto: proyecto)),
      ),
  ];

  // ── Grupo expandible "Presupuesto" ─────────────────────────────────────
  // Espeja el <div class="collapse"> del sidebar web: Actividad / Partidas /
  // Insumos / Importar / Avance Físico. Las pantallas que aún no existen en
  // mobile apuntan a `PantallaProximamente` con su título correspondiente.

  Widget _presupuestoExpandible(BuildContext context, _CtxDrawer ctx) {
    if (!ctx.p('puede_ver_presupuesto') && !ctx.p('puede_editar_presupuesto')) {
      return const SizedBox.shrink();
    }
    return _expansion(context,
      icon:  BootstrapIcons.table,
      label: 'Presupuesto',
      children: [
        _subtile(context,
          icon:  BootstrapIcons.bar_chart_line,
          label: 'Actividad',
          onTap: () => _irA(context,
              PresupuestoActividadScreen(proyecto: proyecto)),
        ),
        // Partidas: NO disponible en mobile por diseño.
        // La gestión del árbol de partidas se hace solo desde la web
        // (misma razón que Importar — es compleja y poco ergonómica en móvil).
        _subtile(context,
          icon:  BootstrapIcons.boxes,
          label: 'Insumos',
          onTap: () => _irA(context, InsumoListScreen(
            proyecto: proyecto, modo: InsumoModo.presupuesto)),
        ),
        // Importar presupuesto: NO disponible en mobile por diseño.
        // Solo se carga desde la web — ver REGLAS_NEGOCIO.md §12.
        _subtile(context,
          icon:  BootstrapIcons.graph_up_arrow,
          label: 'Registro de Avance Físico',
          onTap: () => _irA(context,
              AvanceFisicoScreen(proyecto: proyecto)),
        ),
      ],
    );
  }

  // ── Grupo expandible "Requerimientos" (Jefe de Obra) ───────────────────

  Widget _requerimientosExpandible(BuildContext context, _CtxDrawer ctx) {
    final puedeCrear   = ctx.p('puede_crear_requerimientos');
    final puedeAprobar = ctx.p('puede_aprobar_requerimientos');
    if (!puedeCrear && !puedeAprobar) return const SizedBox.shrink();
    return _expansion(context,
      icon:  BootstrapIcons.file_earmark_text,
      label: 'Requerimientos',
      children: [
        _subtile(context,
          icon:  BootstrapIcons.list_ul,
          label: 'Solicitar Requerimiento',
          onTap: () => _irA(context,
              RequerimientoListScreen(proyecto: proyecto)),
        ),
        if (puedeAprobar)
          _subtile(context,
            icon:  BootstrapIcons.inbox,
            label: 'Ingreso de Requerimiento de almacén',
            onTap: () => _irA(context,
                BandejaEntradaScreen(proyecto: proyecto)),
          ),
        if (puedeAprobar)
          _subtile(context,
            icon:  BootstrapIcons.bar_chart_steps,
            label: 'Req vs Atenciones',
            onTap: () => _irA(context,
                ReqVsAtencionesScreen(proyecto: proyecto)),
          ),
      ],
    );
  }

  // ── Grupo expandible "Almacén" (espeja el <div class="collapse"> del web) ─

  Widget _almacenExpandible(BuildContext context, _CtxDrawer ctx) {
    final puedeEntradas = ctx.p('puede_gestionar_entradas');
    final puedeSalidas  = ctx.p('puede_gestionar_salidas');
    final puedeStock    = ctx.p('puede_ver_almacen');
    if (!puedeEntradas && !puedeSalidas && !puedeStock) {
      return const SizedBox.shrink();
    }
    return _expansion(context,
      icon:  BootstrapIcons.box_seam,
      label: 'Almacén',
      children: [
        // Guías: el Almacenero usa la pantalla propia de recepción (lista
        // EN_TRANSITO/ENTREGADO, oculta ANULADAS, botón "Registrar entrada"
        // que crea la Entrada y actualiza el stock físico). Logística usa la
        // vista completa (`GuiasScreen`) donde también puede anular.
        if (puedeEntradas)
          _subtile(context,
            icon:  BootstrapIcons.truck,
            label: 'Guías por recibir',
            onTap: () => _irA(context, GuiasAlmacenScreen(proyecto: proyecto)),
          ),
        if (puedeEntradas)
          _subtile(context,
            icon:  BootstrapIcons.arrow_down_circle,
            label: 'Registro de Entradas',
            onTap: () => _irA(context, EntradasScreen(proyecto: proyecto)),
          ),
        if (puedeSalidas)
          _subtile(context,
            icon:  BootstrapIcons.arrow_up_circle,
            label: 'Registro de Salidas',
            onTap: () => _irA(context, SalidasScreen(proyecto: proyecto)),
          ),
        if (puedeStock)
          _subtile(context,
            icon:  BootstrapIcons.archive,
            label: 'Stock',
            onTap: () => _irA(context, InsumoListScreen(
              proyecto: proyecto, modo: InsumoModo.almacen)),
          ),
        if (puedeStock)
          _subtile(context,
            icon:  BootstrapIcons.graph_up_arrow,
            label: 'Consumo',
            onTap: () => _irA(context, ConsumoScreen(proyecto: proyecto)),
          ),
      ],
    );
  }

  // ── Administración ─────────────────────────────────────────────────────

  List<Widget> _tilesAdministracion(BuildContext context, _CtxDrawer ctx) {
    final puedeConfig = ctx.p('puede_configurar_proyecto') ||
                        ctx.p('puede_crear_proyectos') ||
                        ctx.p('puede_configurar_empresa');
    final hayAlgo = ctx.p('puede_editar_catalogo') ||
                    ctx.p('puede_ver_actividad') ||
                    puedeConfig;
    if (!hayAlgo) return const [];

    return [
      const Divider(),
      _label('Administración'),
      if (ctx.p('puede_editar_catalogo'))
        _tile(context,
          icon: BootstrapIcons.grid, label: 'Catálogo',
          onTap: () => _irA(context, CatalogoScreen(proyecto: proyecto)),
        ),
      if (ctx.p('puede_ver_actividad'))
        _tile(context,
          icon: BootstrapIcons.activity, label: 'Actividad',
          onTap: () => _irA(context, ActividadScreen(proyecto: proyecto)),
        ),
      if (puedeConfig)
        _tile(context,
          icon: BootstrapIcons.gear, label: 'Configuración',
          onTap: () => _irA(context, ConfigHubScreen(proyecto: proyecto)),
        ),
    ];
  }

  // ── Servicio ───────────────────────────────────────────────────────────

  List<Widget> _tilesServicio(BuildContext context) => [
    StreamBuilder<void>(
      stream: SyncWorker.cambios,
      builder: (_, __) => FutureBuilder<int>(
        future: SyncQueue.cuentaPendientes(),
        builder: (_, snap) {
          final n = snap.data ?? 0;
          return ListTile(
            leading: const Icon(BootstrapIcons.cloud_arrow_up, size: 18),
            title: const Text('Cola de sincronización'),
            trailing: n > 0
                ? Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.orange,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('$n', style: const TextStyle(
                        color: Colors.white, fontSize: 11,
                        fontWeight: FontWeight.bold)),
                  )
                : null,
            onTap: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(
                builder: (_) => const ColaSyncScreen(),
              ));
            },
          );
        },
      ),
    ),
    FutureBuilder<bool>(
      future: Storage.tieneVariosProyectos(),
      builder: (_, s) {
        if (s.data != true) return const SizedBox.shrink();
        return ListTile(
          leading: const Icon(BootstrapIcons.arrow_left_right, size: 18),
          title: const Text('Cambiar de proyecto'),
          onTap: () {
            Navigator.pop(context);
            Navigator.pop(context);
          },
        );
      },
    ),
  ];

  // ── Building blocks ────────────────────────────────────────────────────

  Widget _label(String texto) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
    child: Text(texto.toUpperCase(),
        style: const TextStyle(fontSize: 10,
            color: PolarisColors.subdued, fontWeight: FontWeight.w600,
            letterSpacing: 0.5)),
  );

  Widget _tile(BuildContext context, {
    required IconData icon, required String label,
    required VoidCallback onTap,
  }) => ListTile(
    leading: Icon(icon, size: 18, color: PolarisColors.subdued),
    title: Text(label,
        style: const TextStyle(fontSize: 13,
            color: PolarisColors.text, fontWeight: FontWeight.w500)),
    dense: true,
    visualDensity: const VisualDensity(vertical: -1),
    onTap: onTap,
  );

  /// Submódulo indentado dentro de un ExpansionTile.
  Widget _subtile(BuildContext context, {
    required IconData icon, required String label,
    required VoidCallback onTap,
  }) => Padding(
    padding: const EdgeInsets.only(left: 16),
    child: ListTile(
      leading: Icon(icon, size: 16, color: PolarisColors.subdued),
      title: Text(label,
          style: const TextStyle(fontSize: 12.5,
              color: PolarisColors.text, fontWeight: FontWeight.w400)),
      dense: true,
      visualDensity: const VisualDensity(vertical: -3),
      onTap: onTap,
    ),
  );

  /// Grupo expandible — espeja `<div class="collapse">` del sidebar web.
  Widget _expansion(BuildContext context, {
    required IconData icon, required String label,
    required List<Widget> children,
  }) {
    final visible = children.whereType<ListTile>().isNotEmpty ||
                    children.whereType<Padding>().isNotEmpty;
    if (!visible) return const SizedBox.shrink();
    return Theme(
      // Quita los dividers por default que ExpansionTile pone arriba/abajo
      data: Theme.of(context).copyWith(
        dividerColor: Colors.transparent,
        splashColor: Colors.transparent,
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: EdgeInsets.zero,
        leading: Icon(icon, size: 18, color: PolarisColors.subdued),
        title: Text(label,
            style: const TextStyle(fontSize: 13,
                color: PolarisColors.text, fontWeight: FontWeight.w500)),
        iconColor: PolarisColors.subdued,
        collapsedIconColor: PolarisColors.subdued,
        dense: true,
        visualDensity: const VisualDensity(vertical: -1),
        children: children,
      ),
    );
  }
}
