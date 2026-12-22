import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../utils/format.dart';
import '../widgets/app_drawer.dart';

/// "Actividad del presupuesto" — espeja `templates/presupuesto/lista.html`.
/// Muestra totales contractual vs vigente y la lista de modificaciones
/// (adicionales / deductivos / vinculantes) con su estado.
class PresupuestoActividadScreen extends StatefulWidget {
  final Proyecto proyecto;
  const PresupuestoActividadScreen({super.key, required this.proyecto});

  @override
  State<PresupuestoActividadScreen> createState() =>
      _PresupuestoActividadScreenState();
}

class _PresupuestoActividadScreenState
    extends State<PresupuestoActividadScreen> {
  late Future<PresupuestoActividad> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.presupuestoActividad(widget.proyecto.id);
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.presupuestoActividad(widget.proyecto.id);
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Actividad del presupuesto'),
        actions: [
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _recargar,
        child: FutureBuilder<PresupuestoActividad>(
          future: _future,
          builder: (_, snap) {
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
            final a = snap.data!;
            if (!a.tienePresupuesto) {
              return ListView(children: const [Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: Text(
                  'El proyecto aún no tiene presupuesto cargado.',
                  style: TextStyle(color: PolarisColors.subdued),
                )),
              )]);
            }
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                _hero(a),
                const SizedBox(height: 14),
                _breakdown(a),
                const SizedBox(height: 14),
                _insumosPorTipo(a),
                const SizedBox(height: 14),
                _modificaciones(a),
                const SizedBox(height: 20),
              ],
            );
          },
        ),
      ),
    );
  }

  // ── Hero: Contractual + Vigente ───────────────────────────────────────

  Widget _hero(PresupuestoActividad a) {
    final accent = colorPrimarioNotifier.value;
    final varPct = a.totalContractual > 0
        ? ((a.totalVigente - a.totalContractual) * 100 / a.totalContractual)
        : 0.0;
    final mejoro = varPct >= 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('TOTAL VIGENTE',
            style: TextStyle(fontSize: 10, letterSpacing: 0.5,
                color: PolarisColors.subdued, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(_soles(a.totalVigente),
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800,
                color: accent, letterSpacing: -0.5)),
        const SizedBox(height: 6),
        Row(children: [
          Icon(mejoro ? BootstrapIcons.arrow_up_right
                      : BootstrapIcons.arrow_down_right,
              size: 12,
              color: mejoro ? PolarisColors.success : PolarisColors.critical),
          const SizedBox(width: 4),
          Text('${varPct.abs().toStringAsFixed(2)}% vs contractual',
              style: TextStyle(fontSize: 11,
                  color: mejoro ? PolarisColors.success : PolarisColors.critical,
                  fontWeight: FontWeight.w600)),
          const SizedBox(width: 8),
          const Text('·', style: TextStyle(color: PolarisColors.subdued)),
          const SizedBox(width: 8),
          Text('Contractual ${_soles(a.totalContractual)}',
              style: const TextStyle(fontSize: 11,
                  color: PolarisColors.subdued)),
        ]),
      ]),
    );
  }

  // ── Grid de montos ─────────────────────────────────────────────────────

  Widget _breakdown(PresupuestoActividad a) => Row(children: [
    Expanded(child: _tile('Costo directo', _soles(a.costoDirecto),
        BootstrapIcons.cash, PolarisColors.text)),
    const SizedBox(width: 8),
    Expanded(child: _tile('Adicional', _soles(a.totalAdicional),
        BootstrapIcons.plus_circle, PolarisColors.success)),
    const SizedBox(width: 8),
    Expanded(child: _tile('Deductivo', _soles(a.totalDeductivo),
        BootstrapIcons.dash_circle, PolarisColors.critical)),
  ]);

  Widget _tile(String label, String valor, IconData icon, Color color) =>
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: PolarisColors.surface,
          border: Border.all(color: PolarisColors.divider),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(height: 6),
            Text(valor, style: TextStyle(fontSize: 12.5,
                fontWeight: FontWeight.w700, color: color)),
            const SizedBox(height: 2),
            Text(label.toUpperCase(),
                style: const TextStyle(fontSize: 9, letterSpacing: 0.5,
                    color: PolarisColors.subdued,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      );

  // ── Insumos por tipo (chips) ───────────────────────────────────────────

  Widget _insumosPorTipo(PresupuestoActividad a) {
    if (a.insumosTotal == 0) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(BootstrapIcons.boxes, size: 14,
              color: PolarisColors.subdued),
          const SizedBox(width: 8),
          Text('Insumos del presupuesto · ${a.insumosTotal}',
              style: const TextStyle(fontSize: 13,
                  fontWeight: FontWeight.w600, color: PolarisColors.text)),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in a.insumosPorTipo.entries)
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: PolarisColors.subtle,
                border: Border.all(color: PolarisColors.divider),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text('${e.key}: ${e.value}',
                  style: const TextStyle(fontSize: 11,
                      color: PolarisColors.text,
                      fontWeight: FontWeight.w600)),
            ),
        ]),
      ]),
    );
  }

  // ── Modificaciones ────────────────────────────────────────────────────

  Widget _modificaciones(PresupuestoActividad a) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(BootstrapIcons.pencil_square, size: 14,
              color: PolarisColors.subdued),
          const SizedBox(width: 8),
          Text('Modificaciones · ${a.modificaciones.length}',
              style: const TextStyle(fontSize: 13,
                  fontWeight: FontWeight.w600, color: PolarisColors.text)),
        ]),
        const SizedBox(height: 10),
        if (a.modificaciones.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Sin modificaciones registradas.',
                style: TextStyle(fontSize: 12, color: PolarisColors.subdued)),
          )
        else
          Column(children: [
            for (final m in a.modificaciones) ...[
              _modCard(m),
              if (m != a.modificaciones.last)
                const Divider(height: 1),
            ],
          ]),
      ]),
    );
  }

  Widget _modCard(ModificacionPres m) {
    final colorEstado = _colorEstado(m.estado);
    final colorTipo   = _colorTipo(m.tipo);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colorTipo.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(_labelTipo(m.tipo),
                style: TextStyle(fontSize: 9, color: colorTipo,
                    fontWeight: FontWeight.w700, letterSpacing: 0.5)),
          ),
          const SizedBox(width: 6),
          Text('N° ${m.numero}',
              style: const TextStyle(fontSize: 11,
                  color: PolarisColors.subdued)),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colorEstado.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(m.estado,
                style: TextStyle(fontSize: 9, color: colorEstado,
                    fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 4),
        Text(m.nombre,
            style: const TextStyle(fontSize: 13,
                fontWeight: FontWeight.w600, color: PolarisColors.text)),
        const SizedBox(height: 6),
        Row(children: [
          if (m.adicional > 0) ...[
            const Icon(BootstrapIcons.plus_circle, size: 11,
                color: PolarisColors.success),
            const SizedBox(width: 3),
            Text(_soles(m.adicional),
                style: const TextStyle(fontSize: 11,
                    color: PolarisColors.success,
                    fontWeight: FontWeight.w600)),
            const SizedBox(width: 10),
          ],
          if (m.deductivo > 0) ...[
            const Icon(BootstrapIcons.dash_circle, size: 11,
                color: PolarisColors.critical),
            const SizedBox(width: 3),
            Text(_soles(m.deductivo),
                style: const TextStyle(fontSize: 11,
                    color: PolarisColors.critical,
                    fontWeight: FontWeight.w600)),
            const SizedBox(width: 10),
          ],
          const Spacer(),
          Text('Neto ${_soles(m.neto)}',
              style: const TextStyle(fontSize: 11,
                  color: PolarisColors.text,
                  fontWeight: FontWeight.w700)),
        ]),
      ]),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────

  String _soles(double n) => formatearSoles(n);

  String _labelTipo(String t) => switch (t) {
    'ADICIONAL'  => 'ADICIONAL',
    'DEDUCTIVO'  => 'DEDUCTIVO',
    'VINCULANTE' => 'VINCULANTE',
    _            => t,
  };

  Color _colorTipo(String t) => switch (t) {
    'ADICIONAL'  => PolarisColors.success,
    'DEDUCTIVO'  => PolarisColors.critical,
    'VINCULANTE' => PolarisColors.info,
    _            => PolarisColors.subdued,
  };

  Color _colorEstado(String e) => switch (e) {
    'APROBADO'  => PolarisColors.success,
    'EJECUTADO' => PolarisColors.info,
    'PENDIENTE' => PolarisColors.warning,
    'RECHAZADO' => PolarisColors.critical,
    _           => PolarisColors.subdued,
  };
}
