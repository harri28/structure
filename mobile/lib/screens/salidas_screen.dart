import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../services/storage.dart';
import '../utils/format.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_drawer.dart';
import 'nueva_atencion_screen.dart';

/// Salidas de almacén — consumo hacia la obra.
/// El Jefe de Obra con `puede_gestionar_salidas` puede registrar salidas.
class SalidasScreen extends StatefulWidget {
  final Proyecto proyecto;
  const SalidasScreen({super.key, required this.proyecto});

  @override
  State<SalidasScreen> createState() => _SalidasScreenState();
}

class _SalidasScreenState extends State<SalidasScreen> {
  late Future<List<Salida>> _future;
  bool _puedeCrear = false;

  @override
  void initState() {
    super.initState();
    _future = ApiService.listarSalidas(widget.proyecto.id);
    Storage.puede('puede_gestionar_salidas').then((v) {
      if (mounted) setState(() => _puedeCrear = v);
    });
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.listarSalidas(widget.proyecto.id);
    });
    await _future;
  }

  Future<void> _nuevaSalida() async {
    final creada = await Navigator.push<Salida?>(
      context, MaterialPageRoute(
        builder: (_) => NuevaAtencionScreen(proyecto: widget.proyecto),
      ),
    );
    if (creada != null) _recargar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      bottomNavigationBar: AppBottomNav(
        proyecto: widget.proyecto, activo: TabActivo.salidas),
      appBar: AppBar(
        title: const Text('Salidas', style: TextStyle(fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _recargar),
        ],
      ),
      floatingActionButton: _puedeCrear
          ? FloatingActionButton.extended(
              onPressed: _nuevaSalida,
              icon: const Icon(Icons.add),
              label: const Text('Nueva salida'),
            )
          : null,
      body: FutureBuilder<List<Salida>>(
        future: _future,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(padding: const EdgeInsets.all(24),
                child: Text('Error: ${snap.error}'));
          }
          final list = snap.data ?? const <Salida>[];
          if (list.isEmpty) {
            return const Center(child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No hay salidas registradas.',
                  style: TextStyle(color: Colors.grey)),
            ));
          }
          return RefreshIndicator(
            onRefresh: _recargar,
            child: ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final s = list[i];
                return ListTile(
                  dense: true,
                  leading: const Icon(Icons.outbox, color: Colors.deepOrange),
                  title: Text(s.numeroCompleto,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${s.fecha} · ${s.destino.isEmpty ? '—' : s.destino}'),
                  trailing: FutureBuilder<bool>(
                    future: esRolAlmacenero(),
                    builder: (_, snap) => (snap.data ?? false)
                        ? const SizedBox.shrink()
                        : Text(formatearSoles(s.total),
                            style: const TextStyle(
                                fontSize: 12, color: Colors.grey)),
                  ),
                  onTap: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => _SalidaDetalleScreen(
                      proyecto: widget.proyecto, salidaId: s.id,
                    ),
                  )),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _SalidaDetalleScreen extends StatefulWidget {
  final Proyecto proyecto;
  final int salidaId;
  const _SalidaDetalleScreen({required this.proyecto, required this.salidaId});

  @override
  State<_SalidaDetalleScreen> createState() => _SalidaDetalleScreenState();
}

class _SalidaDetalleScreenState extends State<_SalidaDetalleScreen> {
  bool _ocultarPrecios = false;

  @override
  void initState() {
    super.initState();
    esRolAlmacenero().then((v) {
      if (mounted) setState(() => _ocultarPrecios = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(title: const Text('Detalle salida', style: TextStyle(fontSize: 16))),
      body: FutureBuilder<Salida>(
        future: ApiService.detalleSalida(widget.salidaId),
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(padding: const EdgeInsets.all(24),
                child: Text('Error: ${snap.error}'));
          }
          final s = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Text(s.numeroCompleto,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              Text(s.fecha),
              const SizedBox(height: 10),
              if (s.destino.isNotEmpty)      _info('Destino', s.destino),
              if (s.responsable.isNotEmpty)  _info('Responsable', s.responsable),
              if (s.observaciones.isNotEmpty)_info('Observaciones', s.observaciones),
              const Divider(height: 24),
              const Text('Detalle', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              ...s.detalles.map((d) => Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  title: Text(d.descripcion,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${d.cantidad} ${d.unidad}'),
                  trailing: _ocultarPrecios
                      ? null
                      : Text(formatearSoles(d.subtotal),
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              )),
              if (!_ocultarPrecios) ...[
                const Divider(height: 24),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text('Total: ${formatearSoles(s.total)}',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _info(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: RichText(text: TextSpan(
      style: const TextStyle(color: Colors.black87, fontSize: 13),
      children: [
        TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w600)),
        TextSpan(text: value),
      ],
    )),
  );
}
