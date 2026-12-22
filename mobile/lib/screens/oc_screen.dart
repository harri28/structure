import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../utils/format.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_drawer.dart';

/// Órdenes de compra del proyecto — solo lectura.
class OcScreen extends StatefulWidget {
  final Proyecto proyecto;
  const OcScreen({super.key, required this.proyecto});

  @override
  State<OcScreen> createState() => _OcScreenState();
}

class _OcScreenState extends State<OcScreen> {
  late Future<List<OrdenCompra>> _future;
  String _filtro = '';

  @override
  void initState() {
    super.initState();
    _future = ApiService.listarOC(widget.proyecto.id);
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.listarOC(widget.proyecto.id, estado: _filtro);
    });
    await _future;
  }

  Color _colorEstado(String estado) {
    switch (estado) {
      case 'COMPLETADA': return Colors.green;
      case 'ENVIADA':    return Colors.blue;
      case 'PARCIAL':    return Colors.orange;
      case 'BORRADOR':   return Colors.grey;
      case 'ANULADA':    return Colors.red;
      default:           return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      bottomNavigationBar: AppBottomNav(
        proyecto: widget.proyecto, activo: TabActivo.oc),
      appBar: AppBar(
        title: const Text('Órdenes de compra', style: TextStyle(fontSize: 16)),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.filter_list),
            onSelected: (v) { setState(() => _filtro = v); _recargar(); },
            itemBuilder: (_) => const [
              PopupMenuItem(value: '',           child: Text('Todas')),
              PopupMenuItem(value: 'BORRADOR',   child: Text('Borrador')),
              PopupMenuItem(value: 'ENVIADA',    child: Text('Enviadas')),
              PopupMenuItem(value: 'PARCIAL',    child: Text('Recibida parcial')),
              PopupMenuItem(value: 'COMPLETADA', child: Text('Completadas')),
              PopupMenuItem(value: 'ANULADA',    child: Text('Anuladas')),
            ],
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _recargar),
        ],
      ),
      body: FutureBuilder<List<OrdenCompra>>(
        future: _future,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(padding: const EdgeInsets.all(24),
                child: Text('Error: ${snap.error}'));
          }
          final list = snap.data ?? const <OrdenCompra>[];
          if (list.isEmpty) {
            return const Center(child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No hay órdenes de compra.',
                  style: TextStyle(color: Colors.grey)),
            ));
          }
          return RefreshIndicator(
            onRefresh: _recargar,
            child: ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final o = list[i];
                return ListTile(
                  dense: true,
                  leading: Icon(Icons.receipt_long, color: _colorEstado(o.estado)),
                  title: Text('${o.numeroCompleto} · ${o.proveedor}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${o.fecha}${o.plazoEntrega.isNotEmpty ? " · plazo ${o.plazoEntrega}" : ""}'),
                  trailing: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: _colorEstado(o.estado).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(o.estado,
                            style: TextStyle(fontSize: 10,
                                color: _colorEstado(o.estado),
                                fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(height: 2),
                      Text(formatearSoles(o.total),
                          style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    ],
                  ),
                  onTap: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => _OcDetalleScreen(
                      proyecto: widget.proyecto, ocId: o.id,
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

class _OcDetalleScreen extends StatelessWidget {
  final Proyecto proyecto;
  final int ocId;
  const _OcDetalleScreen({required this.proyecto, required this.ocId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: proyecto),
      appBar: AppBar(title: const Text('Detalle OC', style: TextStyle(fontSize: 16))),
      body: FutureBuilder<OrdenCompra>(
        future: ApiService.detalleOC(ocId),
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(padding: const EdgeInsets.all(24),
                child: Text('Error: ${snap.error}'));
          }
          final o = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Text(o.numeroCompleto,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              Text('${o.fecha} · ${o.estado}'),
              const SizedBox(height: 10),
              _info('Proveedor',     o.proveedor),
              if (o.plazoEntrega.isNotEmpty) _info('Plazo entrega', o.plazoEntrega),
              if (o.observaciones.isNotEmpty) _info('Observaciones', o.observaciones),
              const Divider(height: 24),
              const Text('Detalle', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              ...o.detalles.map((d) => Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  title: Text(d.descripcion,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${d.cantidad} ${d.unidad} × ${formatearSoles(d.precioUnitario)}'),
                  trailing: Text(formatearSoles(d.subtotal),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              )),
              const Divider(height: 24),
              Align(
                alignment: Alignment.centerRight,
                child: Text('Total: ${formatearSoles(o.total)}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              ),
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
