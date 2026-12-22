import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/storage.dart';
import '../utils/format.dart';
import 'parte_diario_form_screen.dart';

/// Detalle de una máquina (estilo Polaris): hero con datos de la máquina,
/// stats acumulados del proyecto activo (total de horas, partes, combustible,
/// costo total) y lista de partes diarios más recientes.
class MaquinariaDetailScreen extends StatefulWidget {
  final Proyecto   proyecto;
  final Maquinaria maquinaria;

  const MaquinariaDetailScreen({
    super.key, required this.proyecto, required this.maquinaria,
  });

  @override
  State<MaquinariaDetailScreen> createState() => _MaquinariaDetailScreenState();
}

class _MaquinariaDetailScreenState extends State<MaquinariaDetailScreen> {
  late Future<List<ParteMaquinaria>> _future;
  bool _puedeGestionar = false;

  @override
  void initState() {
    super.initState();
    _future = _cargar();
    Storage.puede('puede_gestionar_maquinaria').then((v) {
      if (mounted) setState(() => _puedeGestionar = v);
    });
  }

  Future<List<ParteMaquinaria>> _cargar() => ApiService.listarPartesMaquinaria(
    widget.proyecto.id, maquinariaId: widget.maquinaria.id,
  );

  Future<void> _recargar() async {
    setState(() { _future = _cargar(); });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.maquinaria;
    return Scaffold(
      appBar: AppBar(
        title: Text(m.codigo.isEmpty ? m.nombre : m.codigo),
      ),
      floatingActionButton: !_puedeGestionar ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                final creado = await Navigator.push<bool>(context,
                    MaterialPageRoute(builder: (_) => ParteDiarioFormScreen(
                      proyecto: widget.proyecto, maquinaria: m,
                    )));
                if (creado == true) _recargar();
              },
              icon: const Icon(BootstrapIcons.plus_lg, size: 16),
              label: const Text('Nuevo turno'),
            ),
      body: RefreshIndicator(
        onRefresh: _recargar,
        child: FutureBuilder<List<ParteMaquinaria>>(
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
            final partes = snap.data ?? const <ParteMaquinaria>[];
            final stats = _stats(partes, m.costoHoraNum);
            return ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              children: [
                _hero(m),
                const SizedBox(height: 14),
                _statsGrid(stats),
                const SizedBox(height: 14),
                _historial(partes),
              ],
            );
          },
        ),
      ),
    );
  }

  // ── Hero con datos de la máquina ──────────────────────────────────────

  Widget _hero(Maquinaria m) {
    final accent = colorPrimarioNotifier.value;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Container(
            width: 56, height: 56,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(BootstrapIcons.truck, size: 26, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(m.nombre,
                  style: const TextStyle(fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: PolarisColors.text)),
              const SizedBox(height: 2),
              Text(m.codigo.isEmpty ? '—' : m.codigo,
                  style: const TextStyle(fontSize: 11.5,
                      color: PolarisColors.subdued,
                      fontWeight: FontWeight.w500)),
            ],
          )),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: m.activo
                  ? PolarisColors.success.withValues(alpha: 0.12)
                  : PolarisColors.subtle,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(m.activo ? 'Activa' : 'Inactiva',
                style: TextStyle(fontSize: 10,
                    color: m.activo
                        ? PolarisColors.success : PolarisColors.subdued,
                    fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 12),
        _tableInfo([
          if (m.tipoEquipo.isNotEmpty) ('Tipo', m.tipoEquipo),
          if (m.marca.isNotEmpty || m.modelo.isNotEmpty)
            ('Marca/Modelo', '${m.marca} ${m.modelo}'.trim()),
          if (m.placa.isNotEmpty) ('Placa', m.placa),
          if (m.operador.isNotEmpty) ('Operador', m.operador),
          if (m.modalidadCosto.isNotEmpty)
            ('Modalidad', '${_labelModalidad(m.modalidadCosto)} · '
                           '${_soles(m.costoHoraNum)}'),
        ]),
      ]),
    );
  }

  Widget _tableInfo(List<(String, String)> rows) {
    return Column(children: [
      for (var i = 0; i < rows.length; i++) ...[
        Row(children: [
          SizedBox(width: 90,
            child: Text(rows[i].$1.toUpperCase(),
                style: const TextStyle(fontSize: 10, letterSpacing: 0.3,
                    color: PolarisColors.subdued,
                    fontWeight: FontWeight.w600)),
          ),
          Expanded(child: Text(rows[i].$2,
              style: const TextStyle(fontSize: 12.5,
                  color: PolarisColors.text,
                  fontWeight: FontWeight.w500))),
        ]),
        if (i != rows.length - 1)
          const Padding(padding: EdgeInsets.symmetric(vertical: 6),
            child: Divider(height: 1)),
      ],
    ]);
  }

  // ── Stats del proyecto activo ─────────────────────────────────────────

  _Stats _stats(List<ParteMaquinaria> partes, double costoHora) {
    double hs = 0, combustible = 0;
    for (final p in partes) {
      hs          += double.tryParse(p.horas) ?? 0;
      combustible += double.tryParse(p.combustible ?? '0') ?? 0;
    }
    return _Stats(
      partes:      partes.length,
      horas:       hs,
      combustible: combustible,
      costoTotal:  hs * costoHora,
      ultimaFecha: partes.isEmpty ? '' : partes.first.fecha,
    );
  }

  Widget _statsGrid(_Stats s) => Column(children: [
    Row(children: [
      Expanded(child: _kpi('Partes', '${s.partes}',
          BootstrapIcons.clipboard_data, PolarisColors.info)),
      const SizedBox(width: 8),
      Expanded(child: _kpi('Horas trab.', s.horas.toStringAsFixed(1),
          BootstrapIcons.clock, colorPrimarioNotifier.value)),
    ]),
    const SizedBox(height: 8),
    Row(children: [
      Expanded(child: _kpi('Combustible',
          s.combustible > 0 ? '${s.combustible.toStringAsFixed(1)} gal' : '—',
          BootstrapIcons.fuel_pump, PolarisColors.warning)),
      const SizedBox(width: 8),
      Expanded(child: _kpi('Costo total', _soles(s.costoTotal),
          BootstrapIcons.cash_coin, PolarisColors.success)),
    ]),
  ]);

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
            Text(valor, style: TextStyle(fontSize: 15,
                fontWeight: FontWeight.w700, color: color)),
            const SizedBox(height: 2),
            Text(label.toUpperCase(),
                style: const TextStyle(fontSize: 9, letterSpacing: 0.5,
                    color: PolarisColors.subdued,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      );

  // ── Historial de partes ───────────────────────────────────────────────

  Widget _historial(List<ParteMaquinaria> partes) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(BootstrapIcons.clipboard_data, size: 14,
              color: PolarisColors.subdued),
          const SizedBox(width: 8),
          Text('Partes diarios · ${partes.length}',
              style: const TextStyle(fontSize: 13,
                  fontWeight: FontWeight.w600, color: PolarisColors.text)),
        ]),
        const SizedBox(height: 10),
        if (partes.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Esta máquina aún no tiene partes registrados en este proyecto.',
              style: TextStyle(fontSize: 12, color: PolarisColors.subdued),
            ),
          )
        else
          Column(children: [
            for (final p in partes) ...[
              _parteRow(p),
              if (p != partes.last) const Divider(height: 1),
            ],
          ]),
      ]),
    );
  }

  Widget _parteRow(ParteMaquinaria p) {
    final fecha = _fmtFechaCorta(p.fecha);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Container(width: 48, height: 48,
          decoration: BoxDecoration(
            color: PolarisColors.subtle,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Column(mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(fecha.$1,
                  style: const TextStyle(fontSize: 9,
                      color: PolarisColors.subdued,
                      fontWeight: FontWeight.w700, letterSpacing: 0.3)),
              Text(fecha.$2,
                  style: const TextStyle(fontSize: 13,
                      color: PolarisColors.text,
                      fontWeight: FontWeight.w800, height: 1.0)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(BootstrapIcons.clock, size: 11,
                  color: colorPrimarioNotifier.value),
              const SizedBox(width: 4),
              Text('${p.horas} h',
                  style: TextStyle(fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: colorPrimarioNotifier.value)),
              const SizedBox(width: 10),
              const Icon(BootstrapIcons.arrow_right, size: 10,
                  color: PolarisColors.subdued),
              const SizedBox(width: 4),
              Text(p.turnoLabel,
                  style: const TextStyle(fontSize: 11,
                      color: PolarisColors.subdued)),
            ]),
            const SizedBox(height: 2),
            Text(
              'Horóm. ${p.horaInicio ?? "—"} → ${p.horaFin ?? "—"}'
              '${p.combustible != null && p.combustible!.isNotEmpty
                  ? "  ·  ${p.combustible} gal" : ""}',
              style: const TextStyle(fontSize: 11,
                  color: PolarisColors.subdued),
            ),
            if (p.operador.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 1),
                child: Text(p.operador,
                    style: const TextStyle(fontSize: 10.5,
                        color: PolarisColors.subdued,
                        fontStyle: FontStyle.italic)),
              ),
          ],
        )),
      ]),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────

  String _soles(double n) => formatearSoles(n);

  /// ('MAR', '15') desde 'YYYY-MM-DD'.
  (String, String) _fmtFechaCorta(String isoFecha) {
    try {
      final d = DateTime.parse(isoFecha);
      final mesesCortos = ['ENE','FEB','MAR','ABR','MAY','JUN',
                           'JUL','AGO','SEP','OCT','NOV','DIC'];
      return (mesesCortos[d.month - 1], d.day.toString().padLeft(2, '0'));
    } catch (_) {
      return ('—', '—');
    }
  }

  String _labelModalidad(String m) => switch (m) {
    'HORA' => 'Por hora',
    'DIA'  => 'Por día',
    'MES'  => 'Por mes',
    'GLB'  => 'Global',
    _      => m,
  };
}

class _Stats {
  final int    partes;
  final double horas;
  final double combustible;
  final double costoTotal;
  final String ultimaFecha;
  _Stats({
    required this.partes, required this.horas,
    required this.combustible, required this.costoTotal,
    required this.ultimaFecha,
  });
}
