import 'dart:async';

import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../utils/format.dart';
import '../widgets/app_drawer.dart';
import 'nueva_oc_screen.dart';

/// Órdenes de Compra del módulo Compras de Logística (modelo OrdenCompraLog
/// — flujo nuevo, independiente del legacy OrdenCompra de almacén).
///
/// Dos tabs: `Activas` (listar_compras_log) y `Eliminadas` (soft delete).
class ComprasScreen extends StatefulWidget {
  final Proyecto proyecto;
  const ComprasScreen({super.key, required this.proyecto});

  @override
  State<ComprasScreen> createState() => _ComprasScreenState();
}

class _ComprasScreenState extends State<ComprasScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  late Future<List<CompraLog>> _futActivas;
  late Future<List<CompraLog>> _futEliminadas;
  final _buscar = TextEditingController();
  String _query = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this)
        ..addListener(() { if (!_tabs.indexIsChanging) _recargar(); });
    _recargar();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _recargar() async {
    setState(() {
      _futActivas    = ApiService.listarCompras(widget.proyecto.id, query: _query);
      _futEliminadas = ApiService.listarOcEliminadas(widget.proyecto.id, query: _query);
    });
    await _futActivas;
  }

  void _onQuery(String v) {
    _query = v;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _recargar);
  }

  Future<void> _nuevaOc() async {
    final creada = await Navigator.push<CompraLog?>(
      context,
      MaterialPageRoute(
        builder: (_) => NuevaOcScreen(proyecto: widget.proyecto),
      ),
    );
    if (creada != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('OC ${creada.numero} creada.'),
        backgroundColor: PolarisColors.success,
        behavior: SnackBarBehavior.floating,
      ));
      _recargar();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Compras'),
        bottom: TabBar(
          controller: _tabs,
          labelColor:  colorPrimarioNotifier.value,
          unselectedLabelColor: PolarisColors.subdued,
          indicatorColor: colorPrimarioNotifier.value,
          labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          unselectedLabelStyle:
              const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
          tabs: const [
            Tab(icon: Icon(BootstrapIcons.cart_check, size: 15), text: 'Activas'),
            Tab(icon: Icon(BootstrapIcons.trash,      size: 15), text: 'Eliminadas'),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      floatingActionButton: _tabs.index == 0
          ? FloatingActionButton.extended(
              onPressed: _nuevaOc,
              icon: const Icon(BootstrapIcons.plus_lg, size: 16),
              label: const Text('Nueva OC'),
            )
          : null,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: TextField(
            controller: _buscar,
            onChanged: _onQuery,
            decoration: InputDecoration(
              hintText: 'Buscar por N° OC, proveedor, RUC o factura',
              prefixIcon: const Icon(BootstrapIcons.search, size: 14),
              prefixIconConstraints:
                  const BoxConstraints(minWidth: 40, minHeight: 20),
              isDense: true,
              suffixIcon: _query.isEmpty ? null : IconButton(
                icon: const Icon(BootstrapIcons.x, size: 14),
                onPressed: () {
                  _buscar.clear();
                  _query = '';
                  _recargar();
                },
              ),
            ),
          ),
        ),
        Expanded(child: TabBarView(
          controller: _tabs,
          children: [
            _listaOcs(_futActivas,    eliminada: false),
            _listaOcs(_futEliminadas, eliminada: true),
          ],
        )),
      ]),
    );
  }

  Widget _listaOcs(Future<List<CompraLog>> fut, {required bool eliminada}) =>
      RefreshIndicator(
        onRefresh: _recargar,
        child: FutureBuilder<List<CompraLog>>(
          future: fut,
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
            final ocs = snap.data ?? const <CompraLog>[];
            if (ocs.isEmpty) return _vacio(eliminada: eliminada);
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 90),
              itemCount: ocs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (_, i) => _tarjeta(ocs[i], eliminada: eliminada),
            );
          },
        ),
      );

  Future<void> _eliminarOc(CompraLog o) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title:   const Text('Eliminar OC'),
        content: Text('¿Eliminar la OC ${o.numero}? Podrás restaurarla desde la pestaña "Eliminadas".'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: PolarisColors.critical),
            onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService.eliminarOc(o.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('OC ${o.numero} eliminada.'),
        backgroundColor: PolarisColors.success,
        behavior: SnackBarBehavior.floating,
      ));
      _recargar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Error: $e'),
        backgroundColor: PolarisColors.critical,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  Future<void> _restaurarOc(CompraLog o) async {
    try {
      await ApiService.restaurarOc(o.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('OC ${o.numero} restaurada.'),
        backgroundColor: PolarisColors.success,
        behavior: SnackBarBehavior.floating,
      ));
      _recargar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Error: $e'),
        backgroundColor: PolarisColors.critical,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  Widget _tarjeta(CompraLog o, {required bool eliminada}) {
    final accent = colorPrimarioNotifier.value;
    return Material(
      color: PolarisColors.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => CompraDetailScreen(
            proyecto: widget.proyecto, compraId: o.id,
            eliminada: eliminada,
          ),
        )).then((_) => _recargar()),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: PolarisColors.divider),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(BootstrapIcons.cart_check,
                      size: 14, color: accent),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(o.numero,
                    style: TextStyle(fontSize: 14,
                        fontWeight: FontWeight.w700,
                        decoration: eliminada ? TextDecoration.lineThrough : null,
                        color: eliminada
                            ? PolarisColors.subdued : PolarisColors.text))),
                Text(_soles(o.total),
                    style: TextStyle(fontSize: 13, color: accent,
                        fontWeight: FontWeight.w700)),
                const SizedBox(width: 4),
                if (eliminada)
                  IconButton(
                    icon: const Icon(BootstrapIcons.arrow_counterclockwise,
                        size: 15, color: PolarisColors.success),
                    tooltip: 'Restaurar',
                    onPressed: () => _restaurarOc(o),
                  )
                else
                  PopupMenuButton<String>(
                    icon: const Icon(BootstrapIcons.three_dots_vertical,
                        size: 14, color: PolarisColors.subdued),
                    tooltip: 'Acciones',
                    onSelected: (v) {
                      if (v == 'eliminar') _eliminarOc(o);
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'eliminar',
                          child: ListTile(leading: Icon(BootstrapIcons.trash,
                              size: 14, color: PolarisColors.critical),
                              title: Text('Eliminar',
                                  style: TextStyle(color: PolarisColors.critical)),
                              dense: true)),
                    ],
                  ),
              ]),
              const SizedBox(height: 6),
              Text(o.proveedorNombre.isEmpty ? '—' : o.proveedorNombre,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5,
                      color: PolarisColors.text,
                      fontWeight: FontWeight.w500)),
              const SizedBox(height: 4),
              Row(children: [
                const Icon(BootstrapIcons.calendar3,
                    size: 11, color: PolarisColors.subdued),
                const SizedBox(width: 4),
                Text('Entrega ${o.fechaEntrega}',
                    style: const TextStyle(fontSize: 11,
                        color: PolarisColors.subdued)),
                const SizedBox(width: 12),
                Icon(_iconoPago(o.tipoPago), size: 11,
                    color: PolarisColors.subdued),
                const SizedBox(width: 4),
                Text(_labelPago(o.tipoPago),
                    style: const TextStyle(fontSize: 11,
                        color: PolarisColors.subdued)),
                const Spacer(),
                Text('${o.itemsN} ítems',
                    style: const TextStyle(fontSize: 11,
                        color: PolarisColors.subdued)),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _vacio({required bool eliminada}) => ListView(children: [Padding(
    padding: const EdgeInsets.all(40),
    child: Column(children: [
      Container(width: 72, height: 72,
        decoration: BoxDecoration(
          color: PolarisColors.subtle, shape: BoxShape.circle,
          border: Border.all(color: PolarisColors.divider),
        ),
        child: Icon(eliminada ? BootstrapIcons.trash : BootstrapIcons.cart_check,
            size: 28, color: PolarisColors.subdued),
      ),
      const SizedBox(height: 14),
      Text(
        _query.isEmpty
            ? (eliminada
                ? 'No hay OC eliminadas.'
                : 'No hay órdenes de compra.')
            : 'Sin resultados para "$_query".',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: PolarisColors.subdued),
      ),
    ]),
  )]);

  String _soles(String v) => formatearSoles(v);

  IconData _iconoPago(String t) => switch (t) {
    'EFECTIVO'      => BootstrapIcons.cash,
    'TRANSFERENCIA' => BootstrapIcons.bank,
    'CREDITO'       => BootstrapIcons.credit_card,
    _               => BootstrapIcons.wallet2,
  };

  String _labelPago(String t) => switch (t) {
    'EFECTIVO'      => 'Efectivo',
    'TRANSFERENCIA' => 'Transferencia',
    'CREDITO'       => 'Crédito',
    _               => t,
  };
}

// ─── Detalle ─────────────────────────────────────────────────────────────

class CompraDetailScreen extends StatefulWidget {
  final Proyecto proyecto;
  final int      compraId;
  final bool     eliminada;
  const CompraDetailScreen({
    super.key, required this.proyecto, required this.compraId,
    this.eliminada = false,
  });

  @override
  State<CompraDetailScreen> createState() => _CompraDetailScreenState();
}

class _CompraDetailScreenState extends State<CompraDetailScreen> {
  late Future<CompraLog> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.detalleCompra(widget.compraId);
  }

  Future<void> _eliminar(CompraLog o) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title:   const Text('Eliminar OC'),
        content: Text('¿Eliminar la OC ${o.numero}? Podrás restaurarla desde la pestaña "Eliminadas".'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: PolarisColors.critical),
            onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService.eliminarOc(o.id);
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Error: $e'),
        backgroundColor: PolarisColors.critical,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  Future<void> _restaurar(CompraLog o) async {
    try {
      await ApiService.restaurarOc(o.id);
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Error: $e'),
        backgroundColor: PolarisColors.critical,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Detalle de OC'),
        actions: [
          FutureBuilder<CompraLog>(
            future: _future,
            builder: (_, snap) {
              if (!snap.hasData) return const SizedBox.shrink();
              final o = snap.data!;
              return widget.eliminada
                  ? IconButton(
                      icon: const Icon(BootstrapIcons.arrow_counterclockwise,
                          size: 15, color: PolarisColors.success),
                      tooltip: 'Restaurar',
                      onPressed: () => _restaurar(o),
                    )
                  : IconButton(
                      icon: const Icon(BootstrapIcons.trash,
                          size: 15, color: PolarisColors.critical),
                      tooltip: 'Eliminar',
                      onPressed: () => _eliminar(o),
                    );
            },
          ),
        ],
      ),
      body: FutureBuilder<CompraLog>(
        future: _future,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(padding: const EdgeInsets.all(24),
                child: Text('Error: ${snap.error}',
                    style: const TextStyle(color: PolarisColors.critical)));
          }
          final o = snap.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              _hero(o),
              const SizedBox(height: 14),
              _seccionProveedor(o),
              const SizedBox(height: 14),
              _seccionPago(o),
              const SizedBox(height: 14),
              _seccionItems(o),
              if (o.observaciones.isNotEmpty) ...[
                const SizedBox(height: 14),
                _seccionObs(o),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _hero(CompraLog o) {
    final accent = colorPrimarioNotifier.value;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Container(width: 56, height: 56,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Icon(BootstrapIcons.cart_check, size: 26, color: accent),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(o.numero,
                style: const TextStyle(fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: PolarisColors.text)),
            const SizedBox(height: 2),
            Text('Entrega ${o.fechaEntrega}  ·  ${o.itemsN} ítems',
                style: const TextStyle(fontSize: 11.5,
                    color: PolarisColors.subdued)),
          ],
        )),
        Text(_soles(o.total),
            style: TextStyle(fontSize: 16, color: accent,
                fontWeight: FontWeight.w800)),
      ]),
    );
  }

  Widget _seccionProveedor(CompraLog o) => _card(
    titulo: 'Proveedor', icono: BootstrapIcons.building,
    hijos: [
      _row('RAZÓN SOCIAL',
           o.proveedorNombre.isEmpty ? '—' : o.proveedorNombre),
      _row('RUC',
           o.proveedorRuc.isEmpty ? '—' : o.proveedorRuc),
    ],
  );

  Widget _seccionPago(CompraLog o) {
    return _card(
      titulo: 'Pago y factura', icono: BootstrapIcons.receipt,
      hijos: [
        _row('TIPO PAGO', _labelPago(o.tipoPago)),
        _row('N° FACTURA',
             o.numeroFactura.isEmpty ? '—' : o.numeroFactura),
        _row('COSTO ENVÍO', _soles(o.costoEnvio)),
        _row('SUBTOTAL',    _soles(o.subtotalItems)),
      ],
    );
  }

  Widget _seccionItems(CompraLog o) {
    final accent = colorPrimarioNotifier.value;
    return _card(
      titulo: 'Ítems · ${o.detalles.length}', icono: BootstrapIcons.boxes,
      hijos: [
        if (o.detalles.isEmpty)
          const Text('Sin ítems.',
              style: TextStyle(fontSize: 12, color: PolarisColors.subdued))
        else
          Column(children: [
            for (final d in o.detalles) ...[
              Padding(padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(d.descripcion,
                            maxLines: 2, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: PolarisColors.text)),
                        const SizedBox(height: 2),
                        Text('${d.cantidad} ${d.unidad} × ${_soles(d.precioUnitario)}',
                            style: const TextStyle(fontSize: 11,
                                color: PolarisColors.subdued)),
                      ],
                    )),
                    const SizedBox(width: 10),
                    Text(_soles(d.subtotal),
                        style: const TextStyle(fontSize: 12.5,
                            color: PolarisColors.text,
                            fontWeight: FontWeight.w700)),
                  ]),
              ),
              if (d != o.detalles.last) const Divider(height: 1),
            ],
          ]),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(children: [
            Text('TOTAL',
                style: TextStyle(fontSize: 12, color: accent,
                    fontWeight: FontWeight.w700, letterSpacing: 0.3)),
            const Spacer(),
            Text(_soles(o.total),
                style: TextStyle(fontSize: 14, color: accent,
                    fontWeight: FontWeight.w800)),
          ]),
        ),
      ],
    );
  }

  Widget _seccionObs(CompraLog o) => _card(
    titulo: 'Observaciones', icono: BootstrapIcons.card_text,
    hijos: [
      Text(o.observaciones,
          style: const TextStyle(fontSize: 12.5,
              color: PolarisColors.text, height: 1.4)),
    ],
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

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 110,
        child: Text(label,
            style: const TextStyle(fontSize: 10, letterSpacing: 0.3,
                color: PolarisColors.subdued,
                fontWeight: FontWeight.w600)),
      ),
      Expanded(child: Text(value,
          style: const TextStyle(fontSize: 12.5,
              color: PolarisColors.text,
              fontWeight: FontWeight.w500))),
    ]),
  );

  String _soles(String v) => formatearSoles(v);

  String _labelPago(String t) => switch (t) {
    'EFECTIVO'      => 'Efectivo',
    'TRANSFERENCIA' => 'Transferencia',
    'CREDITO'       => 'Crédito',
    _               => t,
  };
}
