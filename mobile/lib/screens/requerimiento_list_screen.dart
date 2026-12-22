import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/storage.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_drawer.dart';
import 'requerimiento_detail_screen.dart';
import 'requerimiento_form_screen.dart';

/// Lista de Requerimientos — refactor Polaris con filtros rápidos.
///
/// Filtros:
///   - Toggle "Míos / Todos" (Mios usa `?mios=1`; Todos requiere permiso).
///   - Chips de estado rápido en la parte superior.
///
/// La `estadoFijo` y `origenFijo` permiten que otras pantallas reusen esta
/// vista como "bandeja especializada" (ej: la Bandeja de Entrada del JO
/// fija `estado=SOLICITADO & origen=ALMACEN`).
class RequerimientoListScreen extends StatefulWidget {
  final Proyecto proyecto;
  final String?  tituloCustom;
  final String?  estadoFijo;
  final String?  origenFijo;
  final bool     soloAjenos; // Si true, inicia con "Todos" (no solo míos)

  const RequerimientoListScreen({
    super.key, required this.proyecto,
    this.tituloCustom, this.estadoFijo, this.origenFijo,
    this.soloAjenos = false,
  });

  @override
  State<RequerimientoListScreen> createState() => _RequerimientoListScreenState();
}

class _RequerimientoListScreenState extends State<RequerimientoListScreen> {
  late Future<List<Requerimiento>> _future;
  bool _puedeCrear = false;
  bool _mios       = true;
  String _estado   = '';

  /// Estados mostrados como chips. Si hay estadoFijo, no se muestran.
  static const _estadosRapidos = <String, String>{
    '':            'Todos',
    'BORRADOR':    'Borrador',
    'ENVIADO':     'Enviado',
    'EN_REVISION': 'En revisión',
    'APROBADO':    'Aprobado',
    'COTIZADO':    'Cotizado',
    'ATENDIDO':    'Atendido',
    'ANULADO':     'Anulado',
  };

  @override
  void initState() {
    super.initState();
    if (widget.soloAjenos) _mios = false;
    if (widget.estadoFijo != null) _estado = widget.estadoFijo!;
    _future = _cargar();
    Storage.puede('puede_crear_requerimientos').then((v) {
      if (mounted) setState(() => _puedeCrear = v);
    });
  }

  Future<List<Requerimiento>> _cargar() {
    return ApiService.listarRequerimientos(
      widget.proyecto.id,
      mios:   _mios,
      estado: _estado,
      origen: widget.origenFijo ?? '',
    );
  }

  Future<void> _recargar() async {
    setState(() { _future = _cargar(); });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      bottomNavigationBar: AppBottomNav(
        proyecto: widget.proyecto, activo: TabActivo.requerimientos),
      appBar: AppBar(
        title: Text(widget.tituloCustom ?? 'Requerimientos'),
        actions: [
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      floatingActionButton: !_puedeCrear ? null : FloatingActionButton.extended(
        onPressed: () async {
          final creado = await Navigator.push<bool>(context, MaterialPageRoute(
            builder: (_) => RequerimientoFormScreen(proyecto: widget.proyecto),
          ));
          if (creado == true) _recargar();
        },
        icon: const Icon(BootstrapIcons.plus_lg, size: 16),
        label: const Text('Nuevo'),
      ),
      body: Column(children: [
        if (widget.estadoFijo == null) _barraFiltros(),
        Expanded(child: RefreshIndicator(
          onRefresh: _recargar,
          child: FutureBuilder<List<Requerimiento>>(
            future: _future,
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
              final reqs = snap.data ?? const <Requerimiento>[];
              if (reqs.isEmpty) return _vacio();
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 80),
                itemCount: reqs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (_, i) => _tarjeta(reqs[i]),
              );
            },
          ),
        )),
      ]),
    );
  }

  // ── Barra de filtros ──────────────────────────────────────────────────

  Widget _barraFiltros() {
    return Container(
      color: PolarisColors.surface,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: _tabToggle('Míos',  _mios,  () {
            if (!_mios) return;
            setState(() { _mios = true;  _future = _cargar(); });
          }, cuando: _mios)),
          const SizedBox(width: 8),
          Expanded(child: _tabToggle('Todos', !_mios, () {
            if (_mios == false) return;
            setState(() { _mios = false; _future = _cargar(); });
          }, cuando: !_mios)),
        ]),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final e in _estadosRapidos.entries) ...[
              _chipEstado(e.key, e.value),
              const SizedBox(width: 6),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _tabToggle(String label, bool activo, VoidCallback onTap,
      {bool cuando = false}) {
    final accent = colorPrimarioNotifier.value;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: cuando ? accent.withValues(alpha: 0.12) : PolarisColors.subtle,
          border: Border.all(
            color: cuando ? accent : PolarisColors.divider),
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.center,
        child: Text(label,
            style: TextStyle(fontSize: 12.5,
                color: cuando ? accent : PolarisColors.subdued,
                fontWeight: FontWeight.w600)),
      ),
    );
  }

  Widget _chipEstado(String estado, String label) {
    final activo = _estado == estado;
    final c = estado.isEmpty
        ? PolarisColors.text
        : _colorEstado(estado);
    return InkWell(
      onTap: () {
        if (_estado == estado) return;
        setState(() { _estado = estado; _future = _cargar(); });
      },
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: activo ? c.withValues(alpha: 0.12) : PolarisColors.subtle,
          border: Border.all(
            color: activo ? c : PolarisColors.divider),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(label,
            style: TextStyle(fontSize: 11,
                color: activo ? c : PolarisColors.subdued,
                fontWeight: FontWeight.w600)),
      ),
    );
  }

  // ── Card de un REQ ────────────────────────────────────────────────────

  Widget _tarjeta(Requerimiento r) {
    final c = _colorEstado(r.estado);
    return Material(
      color: PolarisColors.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () async {
          final cambiado = await Navigator.push<bool>(context, MaterialPageRoute(
            builder: (_) => RequerimientoDetailScreen(
              requerimientoId: r.id, proyecto: widget.proyecto,
            ),
          ));
          if (cambiado == true) _recargar();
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
                    color: c.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(BootstrapIcons.file_earmark_text,
                      size: 14, color: c),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(r.numeroCompleto,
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
                  child: Text(_labelEstado(r.estado),
                      style: TextStyle(fontSize: 9, color: c,
                          fontWeight: FontWeight.w700, letterSpacing: 0.3)),
                ),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                const Icon(BootstrapIcons.calendar3,
                    size: 11, color: PolarisColors.subdued),
                const SizedBox(width: 4),
                Text(r.fecha,
                    style: const TextStyle(fontSize: 11,
                        color: PolarisColors.subdued)),
                const SizedBox(width: 12),
                const Icon(BootstrapIcons.list_ol,
                    size: 11, color: PolarisColors.subdued),
                const SizedBox(width: 4),
                Text('${r.detalles.length} ítems',
                    style: const TextStyle(fontSize: 11,
                        color: PolarisColors.subdued)),
                if (r.origen.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Icon(r.origen == 'ALMACEN'
                          ? BootstrapIcons.box_seam
                          : BootstrapIcons.hammer,
                      size: 11, color: PolarisColors.subdued),
                  const SizedBox(width: 4),
                  Text(r.origen,
                      style: const TextStyle(fontSize: 11,
                          color: PolarisColors.subdued)),
                ],
              ]),
              if (r.solicitante.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(r.solicitante,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5,
                        color: PolarisColors.text,
                        fontWeight: FontWeight.w500)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ── Empty state ───────────────────────────────────────────────────────

  Widget _vacio() => ListView(children: [Padding(
    padding: const EdgeInsets.all(40),
    child: Column(children: [
      Container(width: 72, height: 72,
        decoration: BoxDecoration(
          color: PolarisColors.subtle,
          shape: BoxShape.circle,
          border: Border.all(color: PolarisColors.divider),
        ),
        child: const Icon(BootstrapIcons.inbox,
            size: 28, color: PolarisColors.subdued),
      ),
      const SizedBox(height: 14),
      Text(
        widget.estadoFijo != null
            ? 'No hay requerimientos en esta bandeja.'
            : (_mios
                ? 'Aún no has creado requerimientos.'
                : 'No hay requerimientos${_estado.isNotEmpty ? " en estado ${_labelEstado(_estado)}" : ""}.'),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: PolarisColors.subdued),
      ),
      if (_puedeCrear && widget.estadoFijo == null) ...[
        const SizedBox(height: 4),
        const Text('Pulsa + para crear uno nuevo.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: PolarisColors.disabled)),
      ],
    ]),
  )]);

  // ── Helpers ───────────────────────────────────────────────────────────

  String _labelEstado(String e) => switch (e) {
    'BORRADOR'    => 'Borrador',
    'SOLICITADO'  => 'Solicitado',
    'ENVIADO'     => 'Enviado',
    'EN_REVISION' => 'En revisión',
    'APROBADO'    => 'Aprobado',
    'COTIZADO'    => 'Cotizado',
    'PARCIAL'     => 'Parcial',
    'ATENDIDO'    => 'Atendido',
    'ANULADO'     => 'Anulado',
    _             => e,
  };

  Color _colorEstado(String e) => switch (e) {
    'BORRADOR'    => Colors.grey.shade600,
    'SOLICITADO'  => Colors.blueGrey,
    'ENVIADO'     => PolarisColors.info,
    'EN_REVISION' => PolarisColors.warning,
    'APROBADO'    => PolarisColors.success,
    'COTIZADO'    => Colors.purple.shade600,
    'PARCIAL'     => Colors.amber.shade700,
    'ATENDIDO'    => Colors.teal.shade600,
    'ANULADO'     => PolarisColors.critical,
    _             => Colors.grey,
  };
}
