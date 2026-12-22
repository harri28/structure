import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_drawer.dart';
import 'entradas_screen.dart';
import 'insumo_list_screen.dart';
import 'requerimiento_list_screen.dart';
import 'salidas_screen.dart';

/// Dashboard del rol Almacenero. Muestra las guías que le llegan por recibir,
/// el movimiento del mes y sus requerimientos pendientes de atender.
///
/// El Almacenero **NO** ve el dashboard general del Jefe de Obra — este es
/// su landing propia. Reglas: REGLAS_NEGOCIO.md §4.
class DashboardAlmaceneroScreen extends StatefulWidget {
  final Proyecto proyecto;
  const DashboardAlmaceneroScreen({super.key, required this.proyecto});

  @override
  State<DashboardAlmaceneroScreen> createState() =>
      _DashboardAlmaceneroScreenState();
}

class _DashboardAlmaceneroScreenState extends State<DashboardAlmaceneroScreen> {
  late Future<DashboardAlmacenero> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.dashboardAlmacenero(widget.proyecto.id);
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.dashboardAlmacenero(widget.proyecto.id);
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
        title: const Text('Dashboard Almacén', style: TextStyle(fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _recargar),
        ],
      ),
      body: FutureBuilder<DashboardAlmacenero>(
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
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(d.proyectoNombre,
                            style: const TextStyle(fontSize: 15,
                                fontWeight: FontWeight.w600)),
                        Text(d.proyectoCodigo,
                            style: const TextStyle(fontSize: 12,
                                color: Colors.grey)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Guías que esperan recepción
                Card(
                  color: d.guiasPorRecibir > 0
                      ? Colors.orange.shade50 : null,
                  child: ListTile(
                    leading: Icon(Icons.local_shipping,
                        color: d.guiasPorRecibir > 0
                            ? Colors.orange : Colors.grey),
                    title: Text('${d.guiasPorRecibir} guías por recibir',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text(
                        'Guías en tránsito esperando que registres la entrada'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => EntradasScreen(proyecto: widget.proyecto),
                    )),
                  ),
                ),
                const SizedBox(height: 10),

                _seccion('Movimiento del mes'),
                Row(children: [
                  Expanded(child: _card(
                    icon: Icons.arrow_downward,
                    color: Colors.green,
                    label: 'Entradas',
                    value: d.entradasMes,
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) =>
                          EntradasScreen(proyecto: widget.proyecto),
                    )),
                  )),
                  Expanded(child: _card(
                    icon: Icons.arrow_upward,
                    color: Colors.deepOrange,
                    label: 'Salidas',
                    value: d.salidasMes,
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) =>
                          SalidasScreen(proyecto: widget.proyecto),
                    )),
                  )),
                ]),
                const SizedBox(height: 10),

                _seccion('Mis requerimientos'),
                Row(children: [
                  Expanded(child: _card(
                    icon: Icons.schedule,
                    color: Colors.blue,
                    label: 'En vuelo',
                    value: d.miosEnVuelo,
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => RequerimientoListScreen(
                        proyecto: widget.proyecto,
                      ),
                    )),
                  )),
                  Expanded(child: _card(
                    icon: Icons.check_circle,
                    color: Colors.teal,
                    label: 'Atendidos',
                    value: d.miosAtendidos,
                  )),
                ]),
                const SizedBox(height: 14),

                OutlinedButton.icon(
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: const Text('Ver stock del almacén'),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => InsumoListScreen(
                      proyecto: widget.proyecto, modo: InsumoModo.almacen,
                    ),
                  )),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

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
