import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/storage.dart';
import '../widgets/app_drawer.dart';
import 'guia_crear_screen.dart';

/// Lista de Guías de Remisión del proyecto. Visible para Logística y
/// para el Almacenero (ambos tienen interés: uno las emite, el otro las
/// recibe). Filtrable por estado desde el menú de la AppBar.
class GuiasScreen extends StatefulWidget {
  final Proyecto proyecto;
  const GuiasScreen({super.key, required this.proyecto});

  @override
  State<GuiasScreen> createState() => _GuiasScreenState();
}

class _GuiasScreenState extends State<GuiasScreen> {
  late Future<List<GuiaRemisionItem>> _future;
  String _filtro = '';
  bool _puedeCrear = false;

  @override
  void initState() {
    super.initState();
    _future = ApiService.listarGuias(widget.proyecto.id);
    Storage.puede('puede_gestionar_logistica').then((v) {
      if (mounted) setState(() => _puedeCrear = v);
    });
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.listarGuias(widget.proyecto.id, estado: _filtro);
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      floatingActionButton: !_puedeCrear ? null : FloatingActionButton.extended(
        onPressed: () async {
          final creada = await Navigator.push<bool>(context, MaterialPageRoute(
            builder: (_) => GuiaCrearScreen(proyecto: widget.proyecto),
          ));
          if (creada == true) _recargar();
        },
        icon: const Icon(BootstrapIcons.plus_lg, size: 16),
        label: const Text('Nueva guía'),
      ),
      appBar: AppBar(
        title: const Text('Guías de Remisión'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(BootstrapIcons.filter, size: 16),
            onSelected: (v) { setState(() => _filtro = v); _recargar(); },
            itemBuilder: (_) => const [
              PopupMenuItem(value: '',             child: Text('Todas')),
              PopupMenuItem(value: 'PENDIENTE',    child: Text('Pendientes')),
              PopupMenuItem(value: 'EN_TRANSITO',  child: Text('En tránsito')),
              PopupMenuItem(value: 'ENTREGADO',    child: Text('Entregadas')),
              PopupMenuItem(value: 'ANULADO',      child: Text('Anuladas')),
            ],
          ),
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _recargar,
        child: FutureBuilder<List<GuiaRemisionItem>>(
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
            final guias = snap.data ?? const <GuiaRemisionItem>[];
            if (guias.isEmpty) return _vacio();
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
              itemCount: guias.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (_, i) => _tarjeta(guias[i]),
            );
          },
        ),
      ),
    );
  }

  // ── Card de una guía ──────────────────────────────────────────────────

  Widget _tarjeta(GuiaRemisionItem g) {
    final c = _colorEstado(g.estado);
    return Material(
      color: PolarisColors.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => GuiaDetailScreen(
            proyecto: widget.proyecto, guiaId: g.id,
          ),
        )),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(
              color: g.vistaPorAlmacen
                  ? PolarisColors.divider
                  : PolarisColors.success.withValues(alpha: 0.4),
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: c.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(BootstrapIcons.truck, size: 14, color: c),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text('Guía ${g.numero}',
                  style: const TextStyle(fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: PolarisColors.text))),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: c.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(_labelEstado(g.estado),
                    style: TextStyle(fontSize: 9, color: c,
                        fontWeight: FontWeight.w700, letterSpacing: 0.3)),
              ),
            ]),
            const SizedBox(height: 10),
            if (g.destino.isNotEmpty)
              Row(children: [
                const Icon(BootstrapIcons.geo_alt,
                    size: 11, color: PolarisColors.subdued),
                const SizedBox(width: 4),
                Expanded(child: Text(g.destino,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5,
                        color: PolarisColors.text,
                        fontWeight: FontWeight.w500))),
              ]),
            const SizedBox(height: 4),
            Row(children: [
              const Icon(BootstrapIcons.calendar3,
                  size: 11, color: PolarisColors.subdued),
              const SizedBox(width: 4),
              Text(g.fechaEmision,
                  style: const TextStyle(fontSize: 11,
                      color: PolarisColors.subdued)),
              if (g.transportistaNombre.isNotEmpty) ...[
                const SizedBox(width: 12),
                const Icon(BootstrapIcons.person,
                    size: 11, color: PolarisColors.subdued),
                const SizedBox(width: 4),
                Expanded(child: Text(g.transportistaNombre,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11,
                        color: PolarisColors.subdued))),
              ],
              if (g.placa.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: PolarisColors.subtle,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(g.placa,
                      style: const TextStyle(fontSize: 10,
                          color: PolarisColors.subdued,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'monospace')),
                ),
              ],
            ]),
            if (!g.vistaPorAlmacen) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: PolarisColors.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text('NUEVA',
                    style: TextStyle(fontSize: 9,
                        color: PolarisColors.success,
                        fontWeight: FontWeight.w700, letterSpacing: 0.5)),
              ),
            ],
          ]),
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
        child: const Icon(BootstrapIcons.truck,
            size: 28, color: PolarisColors.subdued),
      ),
      const SizedBox(height: 14),
      Text(
        _filtro.isEmpty
            ? 'No hay guías de remisión.'
            : 'Sin guías en ${_labelEstado(_filtro).toLowerCase()}.',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: PolarisColors.subdued),
      ),
    ]),
  )]);

  String _labelEstado(String e) => switch (e) {
    'PENDIENTE'   => 'Pendiente',
    'EN_TRANSITO' => 'En tránsito',
    'ENTREGADO'   => 'Entregada',
    'ANULADO'     => 'Anulada',
    _             => e,
  };

  Color _colorEstado(String e) => switch (e) {
    'PENDIENTE'   => PolarisColors.warning,
    'EN_TRANSITO' => PolarisColors.info,
    'ENTREGADO'   => PolarisColors.success,
    'ANULADO'     => PolarisColors.critical,
    _             => PolarisColors.subdued,
  };
}

// ─── Detalle ─────────────────────────────────────────────────────────────

class GuiaDetailScreen extends StatelessWidget {
  final Proyecto proyecto;
  final int      guiaId;

  const GuiaDetailScreen({
    super.key, required this.proyecto, required this.guiaId,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: proyecto),
      appBar: AppBar(title: const Text('Detalle de guía')),
      body: FutureBuilder<GuiaRemisionItem>(
        future: ApiService.detalleGuia(guiaId),
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(padding: const EdgeInsets.all(24),
                child: Text('Error: ${snap.error}',
                    style: const TextStyle(color: PolarisColors.critical)));
          }
          final g = snap.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              _hero(g),
              const SizedBox(height: 14),
              _seccionTraslado(g),
              const SizedBox(height: 14),
              _seccionVehiculo(g),
              const SizedBox(height: 14),
              _seccionItems(g),
              if (g.observaciones.isNotEmpty) ...[
                const SizedBox(height: 14),
                _seccionObservaciones(g),
              ],
            ],
          );
        },
      ),
    );
  }

  // ── Hero con número y estado ──────────────────────────────────────────

  Widget _hero(GuiaRemisionItem g) {
    final c = _colorEstado(g.estado);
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
            color: c.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Icon(BootstrapIcons.truck, size: 26, color: c),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Guía ${g.numero}',
                style: const TextStyle(fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: PolarisColors.text)),
            const SizedBox(height: 2),
            Text(g.motivoTexto,
                style: const TextStyle(fontSize: 11.5,
                    color: PolarisColors.subdued)),
          ],
        )),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(_labelEstado(g.estado),
              style: TextStyle(fontSize: 10.5, color: c,
                  fontWeight: FontWeight.w700, letterSpacing: 0.3)),
        ),
      ]),
    );
  }

  // ── Secciones ─────────────────────────────────────────────────────────

  Widget _seccionTraslado(GuiaRemisionItem g) => _card(
    titulo: 'Traslado', icono: BootstrapIcons.signpost_2,
    hijos: [
      _row('FECHA EMISIÓN',   g.fechaEmision),
      _row('FECHA TRASLADO',  g.fechaTraslado),
      _row('PUNTO PARTIDA',   g.origen.isEmpty ? '—' : g.origen),
      _row('PUNTO LLEGADA',   g.destino.isEmpty ? '—' : g.destino),
      if (g.reqNumero.isNotEmpty)
        _row('REQUERIMIENTO',  'REQ ${g.reqNumero}'),
    ],
  );

  Widget _seccionVehiculo(GuiaRemisionItem g) => _card(
    titulo: 'Vehículo y conductor', icono: BootstrapIcons.truck,
    hijos: [
      _row('TRANSPORTISTA',
           g.transportistaNombre.isEmpty ? '—' : g.transportistaNombre),
      _row('PLACA',     g.placa.isEmpty ? '—' : g.placa),
      _row('CONDUCTOR', g.conductor.isEmpty ? '—' : g.conductor),
      if (g.licencia.isNotEmpty)
        _row('LICENCIA', g.licencia),
      if (g.pesoKg != null && g.pesoKg!.isNotEmpty)
        _row('PESO BRUTO', '${g.pesoKg} kg'),
    ],
  );

  Widget _seccionItems(GuiaRemisionItem g) => _card(
    titulo: 'Bienes trasladados · ${g.detalles.length}',
    icono: BootstrapIcons.box_seam,
    hijos: [
      if (g.detalles.isEmpty)
        const Text('Sin ítems registrados.',
            style: TextStyle(fontSize: 12, color: PolarisColors.subdued))
      else
        Column(children: [
          for (final d in g.detalles) ...[
            Padding(padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Expanded(child: Text(d.descripcion,
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5,
                        color: PolarisColors.text,
                        fontWeight: FontWeight.w500))),
                const SizedBox(width: 10),
                Text('${d.cantidad} ${d.unidad}',
                    style: const TextStyle(fontSize: 12,
                        color: PolarisColors.text,
                        fontWeight: FontWeight.w700)),
              ]),
            ),
            if (d != g.detalles.last) const Divider(height: 1),
          ],
        ]),
    ],
  );

  Widget _seccionObservaciones(GuiaRemisionItem g) => _card(
    titulo: 'Observaciones', icono: BootstrapIcons.card_text,
    hijos: [
      Text(g.observaciones,
          style: const TextStyle(fontSize: 12.5,
              color: PolarisColors.text, height: 1.4)),
    ],
  );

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

  String _labelEstado(String e) => switch (e) {
    'PENDIENTE'   => 'Pendiente',
    'EN_TRANSITO' => 'En tránsito',
    'ENTREGADO'   => 'Entregada',
    'ANULADO'     => 'Anulada',
    _             => e,
  };

  Color _colorEstado(String e) => switch (e) {
    'PENDIENTE'   => PolarisColors.warning,
    'EN_TRANSITO' => PolarisColors.info,
    'ENTREGADO'   => PolarisColors.success,
    'ANULADO'     => PolarisColors.critical,
    _             => PolarisColors.subdued,
  };
}
