import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/storage.dart';
import '../utils/format.dart';
import '../widgets/app_drawer.dart';

/// "Registro de Avance Físico" — KPIs del último mes + histórico de
/// valorizaciones mensuales + incidencias/eventos. El JO con
/// `puede_editar_presupuesto` puede agregar/editar una valorización
/// vía FAB.
class AvanceFisicoScreen extends StatefulWidget {
  final Proyecto proyecto;
  const AvanceFisicoScreen({super.key, required this.proyecto});

  @override
  State<AvanceFisicoScreen> createState() => _AvanceFisicoScreenState();
}

class _AvanceFisicoScreenState extends State<AvanceFisicoScreen> {
  late Future<AvanceFisicoSnap> _future;
  bool _puedeEditar = false;

  @override
  void initState() {
    super.initState();
    _future = ApiService.avanceFisico(widget.proyecto.id);
    Storage.puede('puede_editar_presupuesto').then((v) {
      if (mounted) setState(() => _puedeEditar = v);
    });
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.avanceFisico(widget.proyecto.id);
    });
    await _future;
  }

  Future<void> _nuevaValorizacion({AvanceMensualItem? existente}) async {
    final guardado = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FormValorizacion(
        proyectoId: widget.proyecto.id,
        existente:  existente,
      ),
    );
    if (guardado == true) _recargar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Avance Físico'),
        actions: [
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      floatingActionButton: _puedeEditar
          ? FloatingActionButton.extended(
              onPressed: () => _nuevaValorizacion(),
              icon: const Icon(BootstrapIcons.plus_lg, size: 16),
              label: const Text('Valorizar mes'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _recargar,
        child: FutureBuilder<AvanceFisicoSnap>(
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
            return ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
              children: [
                _kpisGrid(a),
                const SizedBox(height: 14),
                _curvaS(a),
                const SizedBox(height: 14),
                _historial(a),
                const SizedBox(height: 14),
                _incidencias(a),
              ],
            );
          },
        ),
      ),
    );
  }

  // ── KPIs grid ─────────────────────────────────────────────────────────

  Widget _kpisGrid(AvanceFisicoSnap a) {
    final desvOk = a.desviacion >= 0;
    return Column(children: [
      Row(children: [
        Expanded(child: _kpi('Avance físico',
          '${a.avanceFisico.toStringAsFixed(1)}%',
          BootstrapIcons.graph_up_arrow,
          colorPrimarioNotifier.value)),
        const SizedBox(width: 8),
        Expanded(child: _kpi('Avance financiero',
          '${a.avanceFinanciero.toStringAsFixed(1)}%',
          BootstrapIcons.cash_coin, PolarisColors.info)),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: _kpi('Desviación',
          '${desvOk ? "+" : ""}${a.desviacion.toStringAsFixed(1)}%',
          desvOk ? BootstrapIcons.arrow_up_right
                 : BootstrapIcons.arrow_down_right,
          desvOk ? PolarisColors.success : PolarisColors.critical)),
        const SizedBox(width: 8),
        Expanded(child: _kpi('Valorización mes',
          _soles(a.valorizacionMes),
          BootstrapIcons.receipt, PolarisColors.text)),
      ]),
      const SizedBox(height: 8),
      _kpiAncho('Monto acumulado',
          _soles(a.montoAcumulado),
          'de ${_soles(a.totalPresupuesto)}'),
    ]);
  }

  Widget _kpi(String label, String valor, IconData icon, Color color) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: PolarisColors.surface,
          border: Border.all(color: PolarisColors.divider),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(height: 6),
            Text(valor, style: TextStyle(fontSize: 16,
                fontWeight: FontWeight.w700, color: color)),
            const SizedBox(height: 2),
            Text(label.toUpperCase(),
                style: const TextStyle(fontSize: 9, letterSpacing: 0.5,
                    color: PolarisColors.subdued,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      );

  Widget _kpiAncho(String label, String valor, String sub) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: PolarisColors.surface,
      border: Border.all(color: PolarisColors.divider),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label.toUpperCase(),
          style: const TextStyle(fontSize: 9, letterSpacing: 0.5,
              color: PolarisColors.subdued, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(valor, style: TextStyle(fontSize: 17,
            fontWeight: FontWeight.w700,
            color: colorPrimarioNotifier.value)),
        const SizedBox(width: 6),
        Padding(padding: const EdgeInsets.only(bottom: 2),
          child: Text(sub, style: const TextStyle(fontSize: 11,
              color: PolarisColors.subdued)),
        ),
      ]),
    ]),
  );

  // ── Curva S simplificada (barras horizontales por mes) ────────────────

  Widget _curvaS(AvanceFisicoSnap a) {
    if (a.avances.isEmpty) return const SizedBox.shrink();
    final accent = colorPrimarioNotifier.value;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(BootstrapIcons.bar_chart_steps,
              size: 14, color: PolarisColors.subdued),
          const SizedBox(width: 8),
          const Expanded(child: Text('Curva S (acumulado)',
              style: TextStyle(fontSize: 13,
                  fontWeight: FontWeight.w600, color: PolarisColors.text))),
          Row(children: [
            _leyenda(PolarisColors.subdued, 'Prog.'),
            const SizedBox(width: 8),
            _leyenda(accent, 'Ejec.'),
          ]),
        ]),
        const SizedBox(height: 14),
        Column(children: [
          for (final m in a.avances)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    SizedBox(width: 60,
                      child: Text('${m.mesLabel} ${m.anio.toString().substring(2)}',
                          style: const TextStyle(fontSize: 11,
                              color: PolarisColors.text,
                              fontWeight: FontWeight.w600)),
                    ),
                    Expanded(child: _barraDual(
                      m.programadoPct, m.ejecutadoPct, accent,
                    )),
                    const SizedBox(width: 8),
                    Text('${m.ejecutadoPct.toStringAsFixed(0)}%',
                        style: TextStyle(fontSize: 11, color: accent,
                            fontWeight: FontWeight.w700)),
                  ]),
                ],
              ),
            ),
        ]),
      ]),
    );
  }

  Widget _leyenda(Color c, String t) => Row(children: [
    Container(width: 8, height: 8, decoration: BoxDecoration(
      color: c, borderRadius: BorderRadius.circular(2))),
    const SizedBox(width: 4),
    Text(t, style: const TextStyle(fontSize: 10,
        color: PolarisColors.subdued)),
  ]);

  Widget _barraDual(double prog, double ejec, Color accent) =>
      SizedBox(height: 14, child: Stack(children: [
        // Base
        Container(decoration: BoxDecoration(
          color: PolarisColors.subtle,
          borderRadius: BorderRadius.circular(3))),
        // Programado
        FractionallySizedBox(
          widthFactor: (prog / 100).clamp(0, 1).toDouble(),
          child: Container(decoration: BoxDecoration(
            color: PolarisColors.subdued.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(3))),
        ),
        // Ejecutado
        FractionallySizedBox(
          widthFactor: (ejec / 100).clamp(0, 1).toDouble(),
          child: Container(decoration: BoxDecoration(
            color: accent, borderRadius: BorderRadius.circular(3))),
        ),
      ]));

  // ── Historial de valorizaciones ───────────────────────────────────────

  Widget _historial(AvanceFisicoSnap a) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(BootstrapIcons.clock_history, size: 14,
              color: PolarisColors.subdued),
          const SizedBox(width: 8),
          Text('Valorizaciones mensuales · ${a.avances.length}',
              style: const TextStyle(fontSize: 13,
                  fontWeight: FontWeight.w600, color: PolarisColors.text)),
        ]),
        const SizedBox(height: 10),
        if (a.avances.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Sin valorizaciones registradas.',
                style: TextStyle(fontSize: 12, color: PolarisColors.subdued)),
          )
        else
          Column(children: [
            for (final m in a.avances.reversed) ...[
              _valorizacionRow(m),
              if (m != a.avances.first) const Divider(height: 1),
            ],
          ]),
      ]),
    );
  }

  Widget _valorizacionRow(AvanceMensualItem m) => InkWell(
    onTap: _puedeEditar
        ? () => _nuevaValorizacion(existente: m)
        : null,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Container(width: 38, height: 38,
          decoration: BoxDecoration(
            color: PolarisColors.subtle,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Column(mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(m.mesLabel.toUpperCase(),
                  style: const TextStyle(fontSize: 9,
                      color: PolarisColors.subdued,
                      fontWeight: FontWeight.w700)),
              Text('${m.anio}'.substring(2),
                  style: const TextStyle(fontSize: 11,
                      color: PolarisColors.text,
                      fontWeight: FontWeight.w700)),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ejec. ${m.ejecutadoPct.toStringAsFixed(1)}%'
                 ' · Prog. ${m.programadoPct.toStringAsFixed(1)}%',
                style: const TextStyle(fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: PolarisColors.text)),
            Text(_soles(m.montoEjecutado),
                style: const TextStyle(fontSize: 11,
                    color: PolarisColors.subdued)),
          ],
        )),
        if (_puedeEditar)
          const Icon(BootstrapIcons.chevron_right,
              size: 12, color: PolarisColors.subdued),
      ]),
    ),
  );

  // ── Incidencias ───────────────────────────────────────────────────────

  Widget _incidencias(AvanceFisicoSnap a) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(BootstrapIcons.exclamation_triangle, size: 14,
              color: PolarisColors.warning),
          const SizedBox(width: 8),
          const Text('Incidencias y eventos',
              style: TextStyle(fontSize: 13,
                  fontWeight: FontWeight.w600, color: PolarisColors.text)),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _chipKpi('Abiertas', a.incAbiertas, PolarisColors.warning),
          _chipKpi('Cerradas', a.incCerradas, PolarisColors.success),
          _chipKpi('Eventos',  a.incEventos,  PolarisColors.info),
          _chipKpi('Altas',    a.incAltas,    PolarisColors.critical),
        ]),
        const SizedBox(height: 10),
        if (a.incidencias.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Sin incidencias registradas.',
                style: TextStyle(fontSize: 12, color: PolarisColors.subdued)),
          )
        else
          Column(children: [
            for (final i in a.incidencias.take(5)) ...[
              Padding(padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(width: 6, height: 6,
                      margin: const EdgeInsets.only(top: 6, right: 8),
                      decoration: BoxDecoration(
                        color: _colorSeveridad(i.severidad),
                        shape: BoxShape.circle,
                      ),
                    ),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(i.descripcion,
                            maxLines: 2, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5,
                                color: PolarisColors.text,
                                fontWeight: FontWeight.w500)),
                        const SizedBox(height: 2),
                        Text('${i.fecha} · ${i.tipo} · ${i.estado}',
                            style: const TextStyle(fontSize: 10.5,
                                color: PolarisColors.subdued)),
                      ],
                    )),
                  ]),
              ),
              if (i != a.incidencias.take(5).last)
                const Divider(height: 1),
            ],
          ]),
      ]),
    );
  }

  Widget _chipKpi(String label, int n, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: c.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Text('$n', style: TextStyle(fontSize: 12, color: c,
          fontWeight: FontWeight.w700)),
      const SizedBox(width: 4),
      Text(label, style: TextStyle(fontSize: 11, color: c,
          fontWeight: FontWeight.w600)),
    ]),
  );

  // ── Helpers ───────────────────────────────────────────────────────────

  String _soles(double n) => formatearSoles(n);

  Color _colorSeveridad(String s) => switch (s) {
    'ALTA'  => PolarisColors.critical,
    'MEDIA' => PolarisColors.warning,
    'BAJA'  => PolarisColors.subdued,
    _       => PolarisColors.subdued,
  };
}

// ── Form modal: crear/editar valorización ────────────────────────────────

class _FormValorizacion extends StatefulWidget {
  final int proyectoId;
  final AvanceMensualItem? existente;

  const _FormValorizacion({
    required this.proyectoId, this.existente,
  });

  @override
  State<_FormValorizacion> createState() => _FormValorizacionState();
}

class _FormValorizacionState extends State<_FormValorizacion> {
  late int _anio;
  late int _mes;
  final _progPct = TextEditingController();
  final _ejecPct = TextEditingController();
  final _montoProg = TextEditingController();
  final _montoEjec = TextEditingController();
  final _obs = TextEditingController();
  bool _guardando = false;

  static const _meses = <int, String>{
    1:'Enero', 2:'Febrero', 3:'Marzo', 4:'Abril', 5:'Mayo', 6:'Junio',
    7:'Julio', 8:'Agosto', 9:'Setiembre', 10:'Octubre',
    11:'Noviembre', 12:'Diciembre',
  };

  @override
  void initState() {
    super.initState();
    final e = widget.existente;
    final now = DateTime.now();
    _anio = e?.anio ?? now.year;
    _mes  = e?.mes  ?? now.month;
    if (e != null) {
      _progPct.text   = e.programadoPct.toString();
      _ejecPct.text   = e.ejecutadoPct.toString();
      _montoProg.text = e.montoProgramado.toString();
      _montoEjec.text = e.montoEjecutado.toString();
      _obs.text       = e.observaciones;
    }
  }

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    try {
      await ApiService.guardarAvanceMensual(
        proyectoId:      widget.proyectoId,
        anio:            _anio,
        mes:             _mes,
        programadoPct:   double.tryParse(_progPct.text.trim()) ?? 0,
        ejecutadoPct:    double.tryParse(_ejecPct.text.trim()) ?? 0,
        montoProgramado: double.tryParse(_montoProg.text.trim()) ?? 0,
        montoEjecutado:  double.tryParse(_montoEjec.text.trim()) ?? 0,
        observaciones:   _obs.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Valorización guardada.'),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString()), backgroundColor: Colors.red,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final ahora = DateTime.now();
    final anios = [for (var y = ahora.year - 3; y <= ahora.year + 1; y++) y];
    return Container(
      padding: EdgeInsets.only(bottom: bottom),
      decoration: const BoxDecoration(
        color: PolarisColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: Container(width: 40, height: 4,
              decoration: BoxDecoration(
                color: PolarisColors.disabled,
                borderRadius: BorderRadius.circular(2),
              ),
            )),
            const SizedBox(height: 14),
            Text(widget.existente == null
                    ? 'Nueva valorización' : 'Editar valorización',
                style: const TextStyle(fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: PolarisColors.text)),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: DropdownButtonFormField<int>(
                initialValue: _anio,
                decoration: const InputDecoration(labelText: 'Año'),
                items: [for (final y in anios)
                  DropdownMenuItem(value: y, child: Text('$y'))],
                onChanged: (v) => setState(() => _anio = v ?? _anio),
              )),
              const SizedBox(width: 10),
              Expanded(child: DropdownButtonFormField<int>(
                initialValue: _mes,
                decoration: const InputDecoration(labelText: 'Mes'),
                items: [for (final e in _meses.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => setState(() => _mes = v ?? _mes),
              )),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(
                controller: _progPct,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Programado %', suffixText: '%',
                ),
              )),
              const SizedBox(width: 10),
              Expanded(child: TextField(
                controller: _ejecPct,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Ejecutado %', suffixText: '%',
                ),
              )),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: _montoProg,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Monto programado (S/)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _montoEjec,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Monto ejecutado (S/)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _obs, maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Observaciones',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _guardando ? null : _guardar,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: _guardando
                    ? const SizedBox(height: 18, width: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('Guardar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
