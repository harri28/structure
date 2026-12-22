import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_drawer.dart';

/// Reporte read-only del catálogo de maquinaria con horas acumuladas en el
/// proyecto activo. Réplica de `logistica:maquinaria_log` en la web.
class ReporteMaquinariaScreen extends StatefulWidget {
  final Proyecto proyecto;
  const ReporteMaquinariaScreen({super.key, required this.proyecto});

  @override
  State<ReporteMaquinariaScreen> createState() =>
      _ReporteMaquinariaScreenState();
}

class _ReporteMaquinariaScreenState extends State<ReporteMaquinariaScreen> {
  late Future<ReporteMaquinariaLog> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.reporteMaquinariaLog(widget.proyecto.id);
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.reporteMaquinariaLog(widget.proyecto.id);
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Maquinaria'),
        actions: [
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _recargar,
        child: FutureBuilder<ReporteMaquinariaLog>(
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
                _hero(r),
                const SizedBox(height: 14),
                if (r.maquinas.isEmpty)
                  _vacio()
                else
                  for (final m in r.maquinas) ...[
                    _tarjeta(m),
                    const SizedBox(height: 6),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _hero(ReporteMaquinariaLog r) {
    final accent = colorPrimarioNotifier.value;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Container(width: 48, height: 48,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Icon(BootstrapIcons.truck, size: 22, color: accent),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${r.totalHmProyecto.toStringAsFixed(1)} h · m',
                style: TextStyle(fontSize: 18, color: accent,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text('TOTAL HM EN EL PROYECTO',
                style: const TextStyle(fontSize: 10, letterSpacing: 0.5,
                    color: PolarisColors.subdued,
                    fontWeight: FontWeight.w600)),
          ],
        )),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${r.conUso}/${r.totalMaquinas}',
              style: const TextStyle(fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: PolarisColors.text)),
          const Text('Máq. usadas',
              style: TextStyle(fontSize: 10,
                  color: PolarisColors.subdued)),
        ]),
      ]),
    );
  }

  Widget _tarjeta(ReporteMaquina m) {
    final accent = colorPrimarioNotifier.value;
    final color = m.turnos > 0 ? accent : PolarisColors.disabled;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        Container(width: 40, height: 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Icon(BootstrapIcons.truck, size: 18, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(m.nombre,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: PolarisColors.text))),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: PolarisColors.subtle,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(m.codigo.isEmpty ? '—' : m.codigo,
                    style: const TextStyle(fontSize: 10,
                        color: PolarisColors.subdued,
                        fontWeight: FontWeight.w600)),
              ),
            ]),
            const SizedBox(height: 3),
            Row(children: [
              if (m.tipoEquipo.isNotEmpty) ...[
                const Icon(BootstrapIcons.gear_wide_connected,
                    size: 10, color: PolarisColors.subdued),
                const SizedBox(width: 3),
                Text(m.tipoEquipo,
                    style: const TextStyle(fontSize: 10.5,
                        color: PolarisColors.subdued)),
                const SizedBox(width: 10),
              ],
              if (m.placa.isNotEmpty) ...[
                const Icon(BootstrapIcons.credit_card_2_front,
                    size: 10, color: PolarisColors.subdued),
                const SizedBox(width: 3),
                Text(m.placa,
                    style: const TextStyle(fontSize: 10.5,
                        color: PolarisColors.subdued,
                        fontFamily: 'monospace')),
              ],
            ]),
          ],
        )),
        const SizedBox(width: 10),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${m.totalHm.toStringAsFixed(1)} h',
              style: TextStyle(fontSize: 13, color: color,
                  fontWeight: FontWeight.w800)),
          Text('${m.turnos} turnos',
              style: const TextStyle(fontSize: 10,
                  color: PolarisColors.subdued)),
        ]),
      ]),
    );
  }

  Widget _vacio() => Padding(
    padding: const EdgeInsets.all(28),
    child: Column(children: [
      Container(width: 64, height: 64,
        decoration: BoxDecoration(
          color: PolarisColors.subtle, shape: BoxShape.circle,
          border: Border.all(color: PolarisColors.divider),
        ),
        child: const Icon(BootstrapIcons.truck,
            size: 24, color: PolarisColors.subdued),
      ),
      const SizedBox(height: 12),
      const Text('No hay máquinas registradas.',
          style: TextStyle(fontSize: 12.5, color: PolarisColors.subdued)),
    ]),
  );
}
