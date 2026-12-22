import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/storage.dart';
import '../utils/format.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_drawer.dart';
import 'insumo_list_screen.dart';
import 'maquinaria_list_screen.dart';
import 'cuadrilla_screen.dart';
import 'requerimiento_list_screen.dart';

/// Pantalla de inicio para el Jefe de Obra. Secciones:
/// 1. Saludo + fecha + avance del presupuesto (hero).
/// 2. 4 KPIs principales (insumos, cuadrillas, trabajadores, asistencia hoy).
/// 3. Requerimientos por estado (chips) + totales.
/// 4. Insumos en alerta (>80% del cupo consumido).
/// 5. Actividad reciente (últimos 5 REQs).
/// 6. Acciones rápidas (nuevo REQ, parte de maquinaria).
class DashboardScreen extends StatefulWidget {
  final Proyecto proyecto;
  const DashboardScreen({super.key, required this.proyecto});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<DashboardProyecto> _future;
  String? _nombreUsuario;

  @override
  void initState() {
    super.initState();
    _future = ApiService.dashboard(widget.proyecto.id);
    Storage.getUserFull().then((v) {
      if (mounted) setState(() => _nombreUsuario = v);
    });
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.dashboard(widget.proyecto.id);
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      bottomNavigationBar: AppBottomNav(
        proyecto: widget.proyecto, activo: TabActivo.dashboard),
      appBar: AppBar(title: const Text('Inicio')),
      body: RefreshIndicator(
        onRefresh: _recargar,
        child: FutureBuilder<DashboardProyecto>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ListView(children: [Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Error: ${snap.error}',
                    style: const TextStyle(color: PolarisColors.critical)),
              )]);
            }
            final d = snap.data!;
            return ListView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
              children: [
                _saludo(),
                const SizedBox(height: 12),
                _heroPresupuesto(d),
                const SizedBox(height: 14),
                _kpisGrid(d),
                const SizedBox(height: 14),
                _seccionRequerimientos(d),
                if (d.insumosAlerta.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _seccionAlertas(d),
                ],
                const SizedBox(height: 14),
                _seccionActividad(d),
                const SizedBox(height: 14),
                _accionesRapidas(context),
              ],
            );
          },
        ),
      ),
    );
  }

  // ── Secciones ──────────────────────────────────────────────────────────

  Widget _saludo() {
    final hoy = DateFormat('EEEE d MMM', 'es').format(DateTime.now());
    final hora = DateTime.now().hour;
    final greet = hora < 12 ? 'Buenos días'
                : hora < 19 ? 'Buenas tardes' : 'Buenas noches';
    final nombre = (_nombreUsuario ?? '').split(' ').first;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('$greet${nombre.isEmpty ? '' : ', $nombre'}',
          style: const TextStyle(
            fontSize: 20, fontWeight: FontWeight.w700,
            color: PolarisColors.text,
          )),
      const SizedBox(height: 2),
      Text(hoy[0].toUpperCase() + hoy.substring(1),
          style: const TextStyle(fontSize: 12, color: PolarisColors.subdued)),
    ]);
  }

  Widget _heroPresupuesto(DashboardProyecto d) {
    final accent = colorPrimarioNotifier.value;
    final pct = d.pctAvance.clamp(0, 100);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(BootstrapIcons.cash_coin, size: 18, color: accent),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Text('Avance del presupuesto',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                  color: PolarisColors.text))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text('${d.pctAvance.toStringAsFixed(1)}%',
                style: TextStyle(fontSize: 12, color: accent,
                    fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: pct / 100,
            minHeight: 8,
            backgroundColor: PolarisColors.subtle,
            valueColor: AlwaysStoppedAnimation(accent),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _miniNum(
            'Comprometido', _fmtSoles(d.costoEjecutado), accent,
          )),
          Container(width: 1, height: 28, color: PolarisColors.divider),
          Expanded(child: _miniNum(
            'Presupuestado', _fmtSoles(d.costoPresupuesto),
            PolarisColors.subdued,
          )),
        ]),
      ]),
    );
  }

  Widget _miniNum(String label, String value, Color color) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label.toUpperCase(),
          style: const TextStyle(fontSize: 9, letterSpacing: 0.5,
              color: PolarisColors.subdued, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700,
          color: color)),
    ]),
  );

  Widget _kpisGrid(DashboardProyecto d) {
    return Column(children: [
      Row(children: [
        Expanded(child: _kpi(
          icon: BootstrapIcons.boxes, label: 'Insumos',
          value: '${d.totalInsumos}', color: Colors.blue.shade700,
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => InsumoListScreen(
              proyecto: widget.proyecto, modo: InsumoModo.presupuesto,
            ),
          )),
        )),
        const SizedBox(width: 10),
        Expanded(child: _kpi(
          icon: BootstrapIcons.people_fill, label: 'Cuadrillas',
          value: '${d.cuadrillasActivas}',
          color: PolarisColors.info,
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => CuadrillaScreen(proyecto: widget.proyecto, tabInicial: 1),
          )),
        )),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _kpi(
          icon: BootstrapIcons.person_badge, label: 'Personal activo',
          value: '${d.trabajadoresActivos}',
          color: Colors.deepOrange.shade400,
          onTap: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => CuadrillaScreen(proyecto: widget.proyecto),
          )),
        )),
        const SizedBox(width: 10),
        Expanded(child: _kpi(
          icon: BootstrapIcons.check2_square, label: 'Asistencia hoy',
          value: '${d.asistenciaHoy}',
          color: PolarisColors.success,
        )),
      ]),
    ]);
  }

  Widget _kpi({
    required IconData icon, required String label, required String value,
    required Color color, VoidCallback? onTap,
  }) => Container(
    decoration: BoxDecoration(
      color: PolarisColors.surface,
      border: Border.all(color: PolarisColors.divider),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(icon, size: 16, color: color),
                const Spacer(),
                if (onTap != null)
                  const Icon(BootstrapIcons.arrow_right, size: 12,
                      color: PolarisColors.subdued),
              ]),
              const SizedBox(height: 10),
              Text(value, style: TextStyle(fontSize: 22,
                  fontWeight: FontWeight.w700, color: color, height: 1.0)),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(fontSize: 11,
                  color: PolarisColors.subdued, fontWeight: FontWeight.w500)),
            ],
          ),
        ),
      ),
    ),
  );

  // ── Requerimientos por estado ─────────────────────────────────────────

  Widget _seccionRequerimientos(DashboardProyecto d) {
    const orden = ['BORRADOR','ENVIADO','EN_REVISION','APROBADO','COTIZADO',
                   'PARCIAL','ATENDIDO','ANULADO'];
    return _cardSeccion(
      titulo: 'Requerimientos',
      subtitulo: 'Total ${d.reqsTotal} · mis REQs ${d.miosTotal} ·'
                 ' en curso ${d.miosEnVuelo}',
      icono: BootstrapIcons.file_earmark_text,
      verMas: () => Navigator.push(context, MaterialPageRoute(
        builder: (_) => RequerimientoListScreen(proyecto: widget.proyecto),
      )),
      hijo: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in orden)
          if ((d.reqsPorEstado[e] ?? 0) > 0)
            _chipEstado(e, d.reqsPorEstado[e]!),
      ]),
    );
  }

  Widget _chipEstado(String estado, int n) {
    final c = _colorEstado(estado);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withValues(alpha: 0.25)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 6, height: 6, decoration: BoxDecoration(
          color: c, shape: BoxShape.circle,
        )),
        const SizedBox(width: 6),
        Text(_labelEstado(estado),
            style: TextStyle(fontSize: 11, color: c,
                fontWeight: FontWeight.w600)),
        const SizedBox(width: 4),
        Text('$n', style: TextStyle(fontSize: 11, color: c,
            fontWeight: FontWeight.w800)),
      ]),
    );
  }

  // ── Insumos en alerta ─────────────────────────────────────────────────

  Widget _seccionAlertas(DashboardProyecto d) {
    return _cardSeccion(
      titulo: 'Insumos sobre el 80% del cupo',
      subtitulo: '${d.insumosAlerta.length} '
                 '${d.insumosAlerta.length == 1 ? "ítem" : "ítems"} '
                 'requieren atención',
      icono: BootstrapIcons.exclamation_triangle,
      colorIcono: PolarisColors.warning,
      hijo: Column(children: [
        for (final a in d.insumosAlerta) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Text(a.nombre,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: PolarisColors.text))),
                  const SizedBox(width: 8),
                  Text('${a.pct.toStringAsFixed(0)}%',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                          color: a.excede ? PolarisColors.critical
                                          : PolarisColors.warning)),
                ]),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: (a.pct / 100).clamp(0, 1).toDouble(),
                    minHeight: 4,
                    backgroundColor: PolarisColors.subtle,
                    valueColor: AlwaysStoppedAnimation(
                      a.excede ? PolarisColors.critical
                               : PolarisColors.warning,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text('${a.aprob.toStringAsFixed(2)} / ${a.cupo.toStringAsFixed(2)} ${a.unidad}',
                    style: const TextStyle(fontSize: 10.5,
                        color: PolarisColors.subdued)),
              ],
            ),
          ),
          if (a != d.insumosAlerta.last)
            const Divider(height: 1),
        ],
      ]),
    );
  }

  // ── Actividad reciente (últimos REQs) ─────────────────────────────────

  Widget _seccionActividad(DashboardProyecto d) {
    return _cardSeccion(
      titulo: 'Actividad reciente',
      subtitulo: 'Últimos requerimientos del proyecto',
      icono: BootstrapIcons.clock_history,
      verMas: () => Navigator.push(context, MaterialPageRoute(
        builder: (_) => RequerimientoListScreen(proyecto: widget.proyecto),
      )),
      hijo: d.ultimosReqs.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Sin actividad aún.',
                  style: TextStyle(fontSize: 12, color: PolarisColors.subdued)),
            )
          : Column(children: [
              for (final r in d.ultimosReqs) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    Container(width: 36, height: 36,
                      decoration: BoxDecoration(
                        color: _colorEstado(r.estado).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Icon(BootstrapIcons.file_earmark_text,
                          size: 15, color: _colorEstado(r.estado)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('REQ ${r.numero}',
                            style: const TextStyle(fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: PolarisColors.text)),
                        if (r.solicitante.isNotEmpty)
                          Text(r.solicitante,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11,
                                  color: PolarisColors.subdued)),
                      ],
                    )),
                    Column(crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(_labelEstado(r.estado),
                            style: TextStyle(fontSize: 10.5,
                                color: _colorEstado(r.estado),
                                fontWeight: FontWeight.w700)),
                        if (r.fecha.isNotEmpty)
                          Text(r.fecha,
                              style: const TextStyle(fontSize: 10,
                                  color: PolarisColors.subdued)),
                      ],
                    ),
                  ]),
                ),
                if (r != d.ultimosReqs.last)
                  const Divider(height: 1),
              ],
            ]),
    );
  }

  // ── Acciones rápidas ──────────────────────────────────────────────────

  Widget _accionesRapidas(BuildContext context) {
    return Row(children: [
      Expanded(child: _accion(
        icon: BootstrapIcons.plus_circle,
        label: 'Nuevo requerimiento',
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => RequerimientoListScreen(proyecto: widget.proyecto),
        )),
      )),
      const SizedBox(width: 10),
      Expanded(child: _accion(
        icon: BootstrapIcons.truck,
        label: 'Parte de maquinaria',
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => MaquinariaListScreen(proyecto: widget.proyecto),
        )),
      )),
    ]);
  }

  Widget _accion({
    required IconData icon, required String label, required VoidCallback onTap,
  }) => OutlinedButton.icon(
    onPressed: onTap,
    icon: Icon(icon, size: 15),
    label: Text(label, textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12.5)),
    style: OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      alignment: Alignment.center,
    ),
  );

  // ── Building blocks ───────────────────────────────────────────────────

  Widget _cardSeccion({
    required String titulo,
    required IconData icono,
    required Widget hijo,
    String? subtitulo,
    VoidCallback? verMas,
    Color? colorIcono,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icono, size: 15,
              color: colorIcono ?? PolarisColors.subdued),
          const SizedBox(width: 8),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: const TextStyle(fontSize: 13,
                  fontWeight: FontWeight.w600, color: PolarisColors.text)),
              if (subtitulo != null && subtitulo.isNotEmpty)
                Text(subtitulo, style: const TextStyle(fontSize: 11,
                    color: PolarisColors.subdued)),
            ],
          )),
          if (verMas != null)
            TextButton(
              onPressed: verMas,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Ver todo',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ),
        ]),
        const SizedBox(height: 10),
        hijo,
      ]),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────

  String _fmtSoles(double n) => formatearSoles(n, decimales: 0);

  String _labelEstado(String e) => switch (e) {
    'BORRADOR'    => 'Borrador',
    'SOLICITADO'  => 'Solicitado',
    'ENVIADO'     => 'Enviado',
    'EN_REVISION' => 'En revisión',
    'APROBADO'    => 'Aprobado',
    'COTIZADO'    => 'Cotizado',
    'PARCIAL'     => 'Parcial',
    'ATENDIDO'    => 'Atendido',
    'ANULADO'     => 'Anulado',
    _             => e,
  };

  Color _colorEstado(String e) => switch (e) {
    'BORRADOR'    => Colors.grey.shade600,
    'SOLICITADO'  => Colors.blueGrey,
    'ENVIADO'     => PolarisColors.info,
    'EN_REVISION' => PolarisColors.warning,
    'APROBADO'    => PolarisColors.success,
    'COTIZADO'    => Colors.purple.shade600,
    'PARCIAL'     => Colors.amber.shade700,
    'ATENDIDO'    => Colors.teal.shade600,
    'ANULADO'     => PolarisColors.critical,
    _             => Colors.grey,
  };
}
