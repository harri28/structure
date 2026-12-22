import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_drawer.dart';

/// Reporte read-only de personal y cuadrillas del proyecto (versión Logística).
/// Réplica de `logistica:cuadrilla_log` en la web.
class ReporteCuadrillaScreen extends StatefulWidget {
  final Proyecto proyecto;
  const ReporteCuadrillaScreen({super.key, required this.proyecto});

  @override
  State<ReporteCuadrillaScreen> createState() =>
      _ReporteCuadrillaScreenState();
}

class _ReporteCuadrillaScreenState extends State<ReporteCuadrillaScreen> {
  late Future<ReporteCuadrillaLog> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.reporteCuadrillaLog(widget.proyecto.id);
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.reporteCuadrillaLog(widget.proyecto.id);
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Cuadrilla'),
        actions: [
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _recargar,
        child: FutureBuilder<ReporteCuadrillaLog>(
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
            final r = snap.data!;
            return ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                _kpisGrid(r),
                const SizedBox(height: 14),
                _seccionCuadrillas(r),
                const SizedBox(height: 14),
                _seccionTrabajadores(r),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _kpisGrid(ReporteCuadrillaLog r) => Row(children: [
    Expanded(child: _kpi('Trabajadores', '${r.activosTrabaj}/${r.totalTrabaj}',
        BootstrapIcons.people_fill, colorPrimarioNotifier.value)),
    const SizedBox(width: 8),
    Expanded(child: _kpi('Cuadrillas',   '${r.activasCuadr}/${r.totalCuadr}',
        BootstrapIcons.diagram_3, PolarisColors.info)),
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
            Text(valor, style: TextStyle(fontSize: 18,
                fontWeight: FontWeight.w700, color: color)),
            const SizedBox(height: 2),
            Text(label.toUpperCase(),
                style: const TextStyle(fontSize: 9, letterSpacing: 0.5,
                    color: PolarisColors.subdued,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      );

  Widget _seccionCuadrillas(ReporteCuadrillaLog r) => _card(
    titulo: 'Cuadrillas · ${r.cuadrillas.length}',
    icono: BootstrapIcons.diagram_3,
    hijos: r.cuadrillas.isEmpty
        ? [const Text('Sin cuadrillas.',
            style: TextStyle(fontSize: 12, color: PolarisColors.subdued))]
        : [Column(children: [
            for (final c in r.cuadrillas) ...[
              Padding(padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Container(width: 32, height: 32,
                    decoration: BoxDecoration(
                      color: PolarisColors.info.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(BootstrapIcons.diagram_3,
                        size: 14, color: PolarisColors.info),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.nombre,
                          style: const TextStyle(fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: PolarisColors.text)),
                      const SizedBox(height: 2),
                      Text(
                        c.capataz.isEmpty
                            ? '${c.integrantes} integrantes'
                            : '${c.capataz} · ${c.integrantes} integrantes',
                        style: const TextStyle(fontSize: 11,
                            color: PolarisColors.subdued),
                      ),
                    ],
                  )),
                  if (!c.activo)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: PolarisColors.subtle,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text('Inactiva',
                          style: TextStyle(fontSize: 9,
                              color: PolarisColors.subdued,
                              fontWeight: FontWeight.w700)),
                    ),
                ]),
              ),
              if (c != r.cuadrillas.last) const Divider(height: 1),
            ],
          ])],
  );

  Widget _seccionTrabajadores(ReporteCuadrillaLog r) => _card(
    titulo: 'Trabajadores · ${r.trabajadores.length}',
    icono: BootstrapIcons.people_fill,
    hijos: r.trabajadores.isEmpty
        ? [const Text('Sin trabajadores.',
            style: TextStyle(fontSize: 12, color: PolarisColors.subdued))]
        : [Column(children: [
            for (final t in r.trabajadores) ...[
              Padding(padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Container(width: 32, height: 32,
                    decoration: BoxDecoration(
                      color: colorPrimarioNotifier.value.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      t.nombreCompleto.isEmpty
                          ? '?' : t.nombreCompleto[0].toUpperCase(),
                      style: TextStyle(fontSize: 12,
                          color: colorPrimarioNotifier.value,
                          fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.nombreCompleto.isEmpty ? '—' : t.nombreCompleto,
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: PolarisColors.text)),
                      const SizedBox(height: 2),
                      Text([
                        if (t.cargo.isNotEmpty)    t.cargo,
                        if (t.dni.isNotEmpty)      'DNI ${t.dni}',
                        if (t.telefono.isNotEmpty) t.telefono,
                      ].join(' · '),
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11,
                              color: PolarisColors.subdued)),
                    ],
                  )),
                  if (!t.activo)
                    const Icon(BootstrapIcons.slash_circle,
                        size: 12, color: PolarisColors.disabled),
                ]),
              ),
              if (t != r.trabajadores.last) const Divider(height: 1),
            ],
          ])],
  );

  Widget _card({
    required String titulo, required IconData icono,
    required List<Widget> hijos,
  }) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
    decoration: BoxDecoration(
      color: PolarisColors.surface,
      border: Border.all(color: PolarisColors.divider),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(icono, size: 14, color: PolarisColors.subdued),
        const SizedBox(width: 8),
        Text(titulo,
            style: const TextStyle(fontSize: 13,
                fontWeight: FontWeight.w700, color: PolarisColors.text)),
      ]),
      const SizedBox(height: 10),
      ...hijos,
    ]),
  );
}
