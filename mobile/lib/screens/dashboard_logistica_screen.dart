import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_drawer.dart';
import 'cotizaciones_screen.dart';
import 'oc_screen.dart';
import 'requerimiento_list_screen.dart';

/// Dashboard del rol Logística. Muestra los KPIs que necesita para revisar
/// requerimientos entrantes, cotizar y despachar guías.
///
/// El rol Logística **NO** ve el dashboard del Jefe de Obra — este es su
/// landing propia. Reglas: REGLAS_NEGOCIO.md §4.
class DashboardLogisticaScreen extends StatefulWidget {
  final Proyecto proyecto;
  const DashboardLogisticaScreen({super.key, required this.proyecto});

  @override
  State<DashboardLogisticaScreen> createState() =>
      _DashboardLogisticaScreenState();
}

class _DashboardLogisticaScreenState extends State<DashboardLogisticaScreen> {
  late Future<DashboardLogistica> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.dashboardLogistica(widget.proyecto.id);
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.dashboardLogistica(widget.proyecto.id);
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      bottomNavigationBar: AppBottomNav(
        proyecto: widget.proyecto, activo: TabActivo.dashboard),
      appBar: AppBar(
        title: const Text('Dashboard Logística', style: TextStyle(fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _recargar),
        ],
      ),
      body: FutureBuilder<DashboardLogistica>(
        future: _future,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(padding: const EdgeInsets.all(24),
                child: Text('Error: ${snap.error}'));
          }
          final d = snap.data!;
          return RefreshIndicator(
            onRefresh: _recargar,
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                _header(d),
                const SizedBox(height: 14),
                _seccion('Requerimientos recibidos'),
                Row(children: [
                  Expanded(child: _card(
                    icon: Icons.inbox,
                    color: Colors.orange,
                    label: 'Por revisar',
                    value: d.reqsPorRevisar,
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => RequerimientoListScreen(
                        proyecto: widget.proyecto,
                      ),
                    )),
                  )),
                  Expanded(child: _card(
                    icon: Icons.check_circle_outline,
                    color: Colors.blue,
                    label: 'Aprobados',
                    value: d.reqsAprobados,
                  )),
                ]),
                Row(children: [
                  Expanded(child: _card(
                    icon: Icons.request_quote_outlined,
                    color: Colors.purple,
                    label: 'Cotizados',
                    value: d.reqsCotizados,
                  )),
                  Expanded(child: _card(
                    icon: Icons.done_all,
                    color: Colors.green,
                    label: 'Atendidos',
                    value: d.reqsAtendidos,
                  )),
                ]),
                const SizedBox(height: 10),
                _seccion('Cotizaciones'),
                Row(children: [
                  Expanded(child: _card(
                    icon: Icons.hourglass_bottom,
                    color: Colors.orange,
                    label: 'Pendientes',
                    value: d.cotPendientes,
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) =>
                          CotizacionesScreen(proyecto: widget.proyecto),
                    )),
                  )),
                  Expanded(child: _card(
                    icon: Icons.verified_outlined,
                    color: Colors.green,
                    label: 'Aprobadas',
                    value: d.cotAprobadas,
                  )),
                ]),
                const SizedBox(height: 10),
                _seccion('Guías de remisión'),
                Row(children: [
                  Expanded(child: _card(
                    icon: Icons.local_shipping_outlined,
                    color: Colors.blue,
                    label: 'En tránsito',
                    value: d.guiasEnTransito,
                  )),
                  Expanded(child: _card(
                    icon: Icons.inventory_outlined,
                    color: Colors.teal,
                    label: 'Entregadas',
                    value: d.guiasEntregadas,
                  )),
                ]),
                const SizedBox(height: 20),
                Card(
                  color: Colors.amber.shade50,
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Row(children: [
                      Icon(Icons.info_outline, size: 18, color: Colors.amber),
                      SizedBox(width: 10),
                      Expanded(child: Text(
                        'Las acciones de aprobar REQs, crear cotizaciones y emitir guías '
                        'desde el móvil se habilitan en la siguiente iteración. Por ahora '
                        'estos contadores son de solo lectura.',
                        style: TextStyle(fontSize: 12),
                      )),
                    ]),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.receipt_long),
                  label: const Text('Ver órdenes de compra'),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => OcScreen(proyecto: widget.proyecto),
                  )),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _header(DashboardLogistica d) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(d.proyectoNombre,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        Text(d.proyectoCodigo,
            style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ]),
    ),
  );

  Widget _seccion(String texto) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
    child: Text(texto.toUpperCase(),
        style: const TextStyle(fontSize: 11,
            color: Colors.grey, fontWeight: FontWeight.w600, letterSpacing: .5)),
  );

  Widget _card({
    required IconData icon, required Color color,
    required String label, required int value, VoidCallback? onTap,
  }) => Card(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 8),
            Text('$value',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold,
                    color: color)),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
      ),
    ),
  );
}
