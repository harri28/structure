import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/storage.dart';
import '../utils/format.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_drawer.dart';

/// Cotizaciones del proyecto — lista + detalle con acciones Aprobar/Rechazar
/// cuando el rol tiene `puede_gestionar_cotizaciones_log` (o el vestigio
/// `puede_gestionar_cotizaciones`). Replica la lógica de la web.
class CotizacionesScreen extends StatefulWidget {
  final Proyecto proyecto;
  const CotizacionesScreen({super.key, required this.proyecto});

  @override
  State<CotizacionesScreen> createState() => _CotizacionesScreenState();
}

class _CotizacionesScreenState extends State<CotizacionesScreen> {
  late Future<List<Cotizacion>> _future;
  String _filtro = '';

  @override
  void initState() {
    super.initState();
    _future = ApiService.listarCotizaciones(widget.proyecto.id);
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.listarCotizaciones(widget.proyecto.id, estado: _filtro);
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      bottomNavigationBar: AppBottomNav(
        proyecto: widget.proyecto, activo: TabActivo.cotizaciones),
      appBar: AppBar(
        title: const Text('Cotizaciones'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(BootstrapIcons.filter, size: 16),
            onSelected: (v) { setState(() => _filtro = v); _recargar(); },
            itemBuilder: (_) => const [
              PopupMenuItem(value: '',          child: Text('Todas')),
              PopupMenuItem(value: 'PENDIENTE', child: Text('Pendientes')),
              PopupMenuItem(value: 'APROBADA',  child: Text('Aprobadas')),
              PopupMenuItem(value: 'RECHAZADA', child: Text('Rechazadas')),
            ],
          ),
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _recargar,
        child: FutureBuilder<List<Cotizacion>>(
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
            final cots = snap.data ?? const <Cotizacion>[];
            if (cots.isEmpty) return _vacio();
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
              itemCount: cots.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (_, i) => _tarjeta(cots[i]),
            );
          },
        ),
      ),
    );
  }

  Widget _tarjeta(Cotizacion c) {
    final color = _colorEstado(c.estado);
    return Material(
      color: PolarisColors.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () async {
          final cambio = await Navigator.push<bool>(context, MaterialPageRoute(
            builder: (_) => CotizacionDetailScreen(
              proyecto: widget.proyecto, cotizacionId: c.id,
            ),
          ));
          if (cambio == true) _recargar();
        },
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
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(BootstrapIcons.tags, size: 14, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(c.numeroCompleto,
                    style: const TextStyle(fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: PolarisColors.text))),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(_labelEstado(c.estado),
                      style: TextStyle(fontSize: 9, color: color,
                          fontWeight: FontWeight.w700, letterSpacing: 0.3)),
                ),
              ]),
              const SizedBox(height: 8),
              Text(c.proveedor.isEmpty ? 'Sin proveedor' : c.proveedor,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5,
                      color: PolarisColors.text,
                      fontWeight: FontWeight.w500)),
              const SizedBox(height: 4),
              Row(children: [
                const Icon(BootstrapIcons.calendar3,
                    size: 11, color: PolarisColors.subdued),
                const SizedBox(width: 4),
                Text(c.fecha,
                    style: const TextStyle(fontSize: 11,
                        color: PolarisColors.subdued)),
                if (c.ruc.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  const Icon(BootstrapIcons.credit_card_2_front,
                      size: 11, color: PolarisColors.subdued),
                  const SizedBox(width: 4),
                  Text('RUC ${c.ruc}',
                      style: const TextStyle(fontSize: 11,
                          color: PolarisColors.subdued)),
                ],
                if (c.reqOrigenNum.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: PolarisColors.subtle,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text('REQ ${c.reqOrigenNum}',
                        style: const TextStyle(fontSize: 10,
                            color: PolarisColors.subdued,
                            fontWeight: FontWeight.w600)),
                  ),
                ],
                const Spacer(),
                Text(formatearSoles(c.total),
                    style: const TextStyle(fontSize: 12,
                        color: PolarisColors.text,
                        fontWeight: FontWeight.w700)),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _vacio() => ListView(children: [Padding(
    padding: const EdgeInsets.all(40),
    child: Column(children: [
      Container(width: 72, height: 72,
        decoration: BoxDecoration(
          color: PolarisColors.subtle, shape: BoxShape.circle,
          border: Border.all(color: PolarisColors.divider),
        ),
        child: const Icon(BootstrapIcons.tags,
            size: 28, color: PolarisColors.subdued),
      ),
      const SizedBox(height: 14),
      Text(
        _filtro.isEmpty
            ? 'No hay cotizaciones.'
            : 'Sin cotizaciones ${_labelEstado(_filtro).toLowerCase()}.',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: PolarisColors.subdued),
      ),
    ]),
  )]);

  String _labelEstado(String e) => switch (e) {
    'PENDIENTE' => 'Pendiente',
    'APROBADA'  => 'Aprobada',
    'RECHAZADA' => 'Rechazada',
    _           => e,
  };

  Color _colorEstado(String e) => switch (e) {
    'PENDIENTE' => PolarisColors.warning,
    'APROBADA'  => PolarisColors.success,
    'RECHAZADA' => PolarisColors.critical,
    _           => PolarisColors.subdued,
  };
}

// ─── Detalle con acciones ────────────────────────────────────────────────

class CotizacionDetailScreen extends StatefulWidget {
  final Proyecto proyecto;
  final int      cotizacionId;
  const CotizacionDetailScreen({
    super.key, required this.proyecto, required this.cotizacionId,
  });

  @override
  State<CotizacionDetailScreen> createState() =>
      _CotizacionDetailScreenState();
}

class _CotizacionDetailScreenState extends State<CotizacionDetailScreen> {
  late Future<Cotizacion> _future;
  bool _puedeGestionar = false;
  bool _actuando = false;

  @override
  void initState() {
    super.initState();
    _future = ApiService.detalleCotizacion(widget.cotizacionId);
    Storage.getPermisosSnapshot().then((p) {
      if (!mounted) return;
      setState(() => _puedeGestionar =
          p['puede_gestionar_cotizaciones_log'] == true ||
          p['puede_gestionar_cotizaciones']     == true);
    });
  }

  Future<void> _recargar() async {
    setState(() { _future = ApiService.detalleCotizacion(widget.cotizacionId); });
    await _future;
  }

  Future<void> _ejecutar(Future<Cotizacion> Function() accion,
                        String confirm, String ok) async {
    final sigue = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Confirmar?'),
        content: Text(confirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirmar')),
        ],
      ),
    );
    if (sigue != true) return;
    setState(() => _actuando = true);
    try {
      await accion();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok),
      ));
      // Devuelve true para que la lista se refresque al volver.
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _actuando = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString()),
        backgroundColor: PolarisColors.critical,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(title: const Text('Detalle cotización')),
      body: FutureBuilder<Cotizacion>(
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
          final c = snap.data!;
          return RefreshIndicator(
            onRefresh: _recargar,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                _hero(c),
                const SizedBox(height: 14),
                _seccionProveedor(c),
                if (c.reqOrigenNum.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _seccionReqOrigen(c),
                ],
                const SizedBox(height: 14),
                _seccionItems(c),
                if (c.observaciones.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _seccionObs(c),
                ],
                if (_puedeGestionar && c.estado == 'PENDIENTE') ...[
                  const SizedBox(height: 20),
                  _acciones(c),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  // ── Hero ──────────────────────────────────────────────────────────────

  Widget _hero(Cotizacion c) {
    final color = _colorEstado(c.estado);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Container(
          width: 56, height: 56,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Icon(BootstrapIcons.tags, size: 26, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(c.numeroCompleto,
                style: const TextStyle(fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: PolarisColors.text)),
            const SizedBox(height: 2),
            Text('${c.fecha} · ${formatearSoles(c.total)}',
                style: const TextStyle(fontSize: 11.5,
                    color: PolarisColors.subdued)),
          ],
        )),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(_labelEstado(c.estado),
              style: TextStyle(fontSize: 10.5, color: color,
                  fontWeight: FontWeight.w700, letterSpacing: 0.3)),
        ),
      ]),
    );
  }

  Widget _seccionProveedor(Cotizacion c) => _card(
    titulo: 'Proveedor', icono: BootstrapIcons.building,
    hijos: [
      _row('RAZÓN SOCIAL', c.proveedor.isEmpty ? '—' : c.proveedor),
      _row('RUC/DNI',      c.ruc.isEmpty       ? '—' : c.ruc),
    ],
  );

  Widget _seccionReqOrigen(Cotizacion c) => _card(
    titulo: 'Requerimiento origen', icono: BootstrapIcons.link_45deg,
    hijos: [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: PolarisColors.subtle,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(children: [
          const Icon(BootstrapIcons.file_earmark_text,
              size: 14, color: PolarisColors.info),
          const SizedBox(width: 8),
          Text('REQ ${c.reqOrigenNum}',
              style: const TextStyle(fontSize: 13,
                  color: PolarisColors.text,
                  fontWeight: FontWeight.w700)),
        ]),
      ),
    ],
  );

  Widget _seccionItems(Cotizacion c) => _card(
    titulo: 'Materiales cotizados · ${c.detalles.length}',
    icono: BootstrapIcons.boxes,
    hijos: [
      if (c.detalles.isEmpty)
        const Text('Sin ítems.',
            style: TextStyle(fontSize: 12, color: PolarisColors.subdued))
      else
        Column(children: [
          for (final d in c.detalles) ...[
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
                      Text('${d.cantidad} ${d.unidad} × ${formatearSoles(d.precioUnitario)}',
                          style: const TextStyle(fontSize: 11,
                              color: PolarisColors.subdued)),
                    ],
                  )),
                  const SizedBox(width: 10),
                  Text(_fmt(d.subtotal),
                      style: const TextStyle(fontSize: 12.5,
                          color: PolarisColors.text,
                          fontWeight: FontWeight.w700)),
                ]),
            ),
            if (d != c.detalles.last) const Divider(height: 1),
          ],
        ]),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: colorPrimarioNotifier.value.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(children: [
          Text('Total',
              style: TextStyle(fontSize: 12,
                  color: colorPrimarioNotifier.value,
                  fontWeight: FontWeight.w700, letterSpacing: 0.3)),
          const Spacer(),
          Text(formatearSoles(c.total),
              style: TextStyle(fontSize: 14,
                  color: colorPrimarioNotifier.value,
                  fontWeight: FontWeight.w800)),
        ]),
      ),
    ],
  );

  Widget _seccionObs(Cotizacion c) => _card(
    titulo: 'Observaciones', icono: BootstrapIcons.card_text,
    hijos: [
      Text(c.observaciones,
          style: const TextStyle(fontSize: 12.5,
              color: PolarisColors.text, height: 1.4)),
    ],
  );

  Widget _acciones(Cotizacion c) {
    return Column(children: [
      const Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Icon(BootstrapIcons.info_circle, size: 12,
              color: PolarisColors.subdued),
          SizedBox(width: 6),
          Expanded(child: Text(
            'Aprobar persiste las cantidades y precios actuales. '
            'Rechazar libera el saldo al requerimiento origen.',
            style: TextStyle(fontSize: 10.5, color: PolarisColors.subdued),
          )),
        ]),
      ),
      Row(children: [
        Expanded(child: OutlinedButton.icon(
          onPressed: _actuando ? null : () => _ejecutar(
            () => ApiService.rechazarCotizacion(c.id),
            '¿Rechazar la cotización ${c.numeroCompleto}? '
            'El saldo volverá al requerimiento origen.',
            'Cotización rechazada.',
          ),
          icon: const Icon(BootstrapIcons.x_lg, size: 14,
              color: PolarisColors.critical),
          label: const Text('Rechazar',
              style: TextStyle(color: PolarisColors.critical)),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: PolarisColors.critical),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        )),
        const SizedBox(width: 10),
        Expanded(child: FilledButton.icon(
          onPressed: _actuando ? null : () => _ejecutar(
            () => ApiService.aprobarCotizacion(c.id),
            '¿Aprobar la cotización ${c.numeroCompleto} con los '
            'valores actuales? Se bloquea el saldo cotizable.',
            'Cotización aprobada.',
          ),
          icon: _actuando
              ? const SizedBox(width: 14, height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2,
                      color: Colors.white))
              : const Icon(BootstrapIcons.check_lg, size: 14),
          label: const Text('Aprobar'),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        )),
      ]),
    ]);
  }

  // ── Building blocks ───────────────────────────────────────────────────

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

  String _fmt(String v) {
    final n = double.tryParse(v) ?? 0;
    return formatearSoles(n);
  }

  String _labelEstado(String e) => switch (e) {
    'PENDIENTE' => 'Pendiente',
    'APROBADA'  => 'Aprobada',
    'RECHAZADA' => 'Rechazada',
    _           => e,
  };

  Color _colorEstado(String e) => switch (e) {
    'PENDIENTE' => PolarisColors.warning,
    'APROBADA'  => PolarisColors.success,
    'RECHAZADA' => PolarisColors.critical,
    _           => PolarisColors.subdued,
  };
}
