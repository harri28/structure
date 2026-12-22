import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../utils/format.dart';

/// Detalle de un insumo del presupuesto: cantidad presupuestada, saldo
/// disponible, lo comprometido en REQs vigentes y stock físico.
class InsumoDetailScreen extends StatefulWidget {
  final int proyectoId;
  final int insumoId;

  const InsumoDetailScreen({
    super.key, required this.proyectoId, required this.insumoId,
  });

  @override
  State<InsumoDetailScreen> createState() => _InsumoDetailScreenState();
}

class _InsumoDetailScreenState extends State<InsumoDetailScreen> {
  late Future<InsumoDetalle> _future;
  bool _ocultarPrecios = false;

  @override
  void initState() {
    super.initState();
    _future = ApiService.detalleInsumo(widget.proyectoId, widget.insumoId);
    esRolAlmacenero().then((v) {
      if (mounted) setState(() => _ocultarPrecios = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Detalle de insumo')),
      body: FutureBuilder<InsumoDetalle>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Error: ${snap.error}'),
            );
          }
          final d = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.descripcion, style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text('Cod. ${d.codigo} · ${d.tipo} · ${d.unidad}',
                          style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _Fila(
                label: 'Cantidad presupuestada',
                value: '${d.cantidadTotal} ${d.unidad}',
                color: Colors.blue,
                icon: Icons.inventory_2_outlined,
              ),
              _Fila(
                label: 'Comprometido en REQs',
                value: '${d.comprometido} ${d.unidad}',
                color: Colors.orange,
                icon: Icons.schedule,
              ),
              _Fila(
                label: 'Saldo disponible para pedir',
                value: '${d.saldoDisponible} ${d.unidad}',
                color: Colors.green,
                icon: Icons.check_circle_outline,
                destacado: true,
              ),
              const Divider(height: 24),
              _Fila(
                label: 'Stock físico en almacén',
                value: '${d.stockAlmacen} ${d.unidad}',
                color: Colors.brown,
                icon: Icons.warehouse_outlined,
              ),
              // Regla de negocio: Almacén no ve precios/costos.
              if (!_ocultarPrecios) _Fila(
                label: 'Costo unitario',
                value: formatearSoles(d.costoUnitario),
                color: Colors.indigo,
                icon: Icons.attach_money,
              ),
              const SizedBox(height: 16),
              Card(
                color: Colors.blue.shade50,
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'El saldo disponible ya descuenta lo pedido en requerimientos '
                    'en curso (ENVIADO, EN_REVISION, APROBADO, COTIZADO, PARCIAL, '
                    'ATENDIDO). BORRADOR y ANULADO no cuentan.',
                    style: TextStyle(fontSize: 11, color: Colors.black87),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  final String label;
  final String value;
  final Color  color;
  final IconData icon;
  final bool   destacado;
  const _Fila({required this.label, required this.value,
      required this.color, required this.icon, this.destacado = false});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: destacado ? color.withValues(alpha: 0.08) : null,
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(label, style: const TextStyle(fontSize: 13)),
        trailing: Text(value, style: TextStyle(
            fontSize: destacado ? 16 : 14,
            fontWeight: destacado ? FontWeight.bold : FontWeight.w600,
            color: color)),
      ),
    );
  }
}
