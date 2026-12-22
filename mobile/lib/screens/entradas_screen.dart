import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../utils/format.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_drawer.dart';

/// Entradas de almacén — recepción de guías de remisión.
/// Solo lectura: la aceptación/rechazo de una entrada se hace desde la web
/// porque requiere validar línea por línea contra la guía.
class EntradasScreen extends StatefulWidget {
  final Proyecto proyecto;
  const EntradasScreen({super.key, required this.proyecto});

  @override
  State<EntradasScreen> createState() => _EntradasScreenState();
}

class _EntradasScreenState extends State<EntradasScreen> {
  late Future<List<Entrada>> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.listarEntradas(widget.proyecto.id);
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.listarEntradas(widget.proyecto.id);
    });
    await _future;
  }

  Color _colorEstado(String estado) {
    switch (estado) {
      case 'ACEPTADO':  return Colors.green;
      case 'PENDIENTE': return Colors.orange;
      case 'RECHAZADO': return Colors.red;
      default:          return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      bottomNavigationBar: AppBottomNav(
        proyecto: widget.proyecto, activo: TabActivo.entradas),
      appBar: AppBar(
        title: const Text('Entradas', style: TextStyle(fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _recargar),
        ],
      ),
      body: FutureBuilder<List<Entrada>>(
        future: _future,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(padding: const EdgeInsets.all(24),
                child: Text('Error: ${snap.error}'));
          }
          final list = snap.data ?? const <Entrada>[];
          if (list.isEmpty) {
            return const Center(child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No hay entradas registradas.',
                  style: TextStyle(color: Colors.grey)),
            ));
          }
          return RefreshIndicator(
            onRefresh: _recargar,
            child: ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final e = list[i];
                return ListTile(
                  dense: true,
                  leading: Icon(Icons.inbox,
                      color: _colorEstado(e.estado)),
                  title: Text('GUIA ${e.numeroCompleto}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${e.fecha} · ${e.proveedor.isEmpty ? '—' : e.proveedor}'),
                  trailing: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: _colorEstado(e.estado).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(e.estado,
                            style: TextStyle(fontSize: 10,
                                color: _colorEstado(e.estado),
                                fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(height: 2),
                      // Importes solo si el usuario no es Almacenero (regla
                      // de negocio: Almacén nunca ve precios/importes).
                      FutureBuilder<bool>(
                        future: esRolAlmacenero(),
                        builder: (_, snap) => (snap.data ?? false)
                            ? const SizedBox.shrink()
                            : Text(formatearSoles(e.total),
                                style: const TextStyle(
                                    fontSize: 11, color: Colors.grey)),
                      ),
                    ],
                  ),
                  onTap: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => _EntradaDetalleScreen(
                      proyecto: widget.proyecto, entradaId: e.id,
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

class _EntradaDetalleScreen extends StatefulWidget {
  final Proyecto proyecto;
  final int entradaId;
  const _EntradaDetalleScreen({required this.proyecto, required this.entradaId});

  @override
  State<_EntradaDetalleScreen> createState() => _EntradaDetalleScreenState();
}

class _EntradaDetalleScreenState extends State<_EntradaDetalleScreen> {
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
      appBar: AppBar(title: const Text('Detalle entrada', style: TextStyle(fontSize: 16))),
      body: FutureBuilder<Entrada>(
        future: ApiService.detalleEntrada(widget.entradaId),
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(padding: const EdgeInsets.all(24),
                child: Text('Error: ${snap.error}'));
          }
          final e = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Text('GUIA ${e.numeroCompleto}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              Text('${e.fecha} · ${e.estado}'),
              const SizedBox(height: 10),
              _info('Proveedor',    e.proveedor),
              _info('Descripción',  e.descripcion),
              _info('Observaciones',e.observaciones),
              if (e.motivoRechazo.isNotEmpty)
                _info('Motivo rechazo', e.motivoRechazo),
              const Divider(height: 24),
              const Text('Detalle', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              ...e.detalles.map((d) => Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  title: Text(d.descripcion,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(_ocultarPrecios
                      ? '${d.cantidad} ${d.unidad}'
                      : '${d.cantidad} ${d.unidad} × ${formatearSoles(d.precioUnitario)}'),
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
                  child: Text('Total: ${formatearSoles(e.total)}',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _info(String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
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
}
