import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_drawer.dart';
import 'requerimiento_detail_screen.dart';

/// Bandeja de Requerimientos del rol Logística. Reemplaza en mobile los
/// 5 sublinks del sidebar web de Logística:
///   - ingreso     → por revisar (ENVIADO / EN_REVISION)
///   - aprobados   → ya revisados con ítems aprobados (desde acá se cotiza)
///   - por_atender → ya revisados con diferencia pendiente
///   - anulados    → ANULADO
///   - historial   → todos los estados "ciclo cerrado"
///
/// Reusa el modelo `Requerimiento` y la card del flujo general.
class ReqBandejaLogScreen extends StatefulWidget {
  final Proyecto proyecto;
  final String   bandeja;   // ingreso | aprobados | por_atender | anulados | historial
  final String   titulo;
  final IconData icono;

  const ReqBandejaLogScreen({
    super.key, required this.proyecto, required this.bandeja,
    required this.titulo, required this.icono,
  });

  @override
  State<ReqBandejaLogScreen> createState() => _ReqBandejaLogScreenState();
}

class _ReqBandejaLogScreenState extends State<ReqBandejaLogScreen> {
  late Future<List<Requerimiento>> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.reqBandejaLog(widget.proyecto.id, widget.bandeja);
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.reqBandejaLog(widget.proyecto.id, widget.bandeja);
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      bottomNavigationBar: AppBottomNav(
        proyecto: widget.proyecto, activo: TabActivo.requerimientos),
      appBar: AppBar(
        title: Text(widget.titulo),
        actions: [
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      body: RefreshIndicator(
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
            return CustomScrollView(slivers: [
              SliverToBoxAdapter(child: _header(reqs.length)),
              if (reqs.isEmpty)
                SliverToBoxAdapter(child: _vacio())
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                  sliver: SliverList.separated(
                    itemCount: reqs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (_, i) => _tarjeta(reqs[i]),
                  ),
                ),
            ]);
          },
        ),
      ),
    );
  }

  // ── Header con contador + icono ───────────────────────────────────────

  Widget _header(int total) {
    final accent = colorPrimarioNotifier.value;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: PolarisColors.surface,
          border: Border.all(color: PolarisColors.divider),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(widget.icono, size: 16, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(_descripcion(),
              style: const TextStyle(fontSize: 12,
                  color: PolarisColors.subdued, height: 1.4))),
          const SizedBox(width: 10),
          Text('$total',
              style: TextStyle(fontSize: 22, color: accent,
                  fontWeight: FontWeight.w800, height: 1.0)),
        ]),
      ),
    );
  }

  String _descripcion() => switch (widget.bandeja) {
    'ingreso'     => 'REQs recién recibidos de obra, pendientes de tu revisión.',
    'aprobados'   => 'REQs ya revisados con ítems aprobados. Desde acá se cotiza.',
    'por_atender' => 'REQs con diferencia pendiente de aprobar en al menos un ítem.',
    'anulados'    => 'REQs anulados por logística.',
    'historial'   => 'Histórico de todos los REQs con ciclo cerrado (lectura).',
    _             => '',
  };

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

  // ── Vacío ─────────────────────────────────────────────────────────────

  Widget _vacio() => Padding(
    padding: const EdgeInsets.all(40),
    child: Column(children: [
      Container(width: 72, height: 72,
        decoration: BoxDecoration(
          color: PolarisColors.subtle, shape: BoxShape.circle,
          border: Border.all(color: PolarisColors.divider),
        ),
        child: Icon(widget.icono,
            size: 28, color: PolarisColors.subdued),
      ),
      const SizedBox(height: 14),
      Text(_vaciotexto(),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: PolarisColors.subdued)),
    ]),
  );

  String _vaciotexto() => switch (widget.bandeja) {
    'ingreso'     => 'No hay requerimientos pendientes de revisión.',
    'aprobados'   => 'Aún no hay requerimientos aprobados.',
    'por_atender' => 'Todo al día — nada pendiente de aprobación.',
    'anulados'    => 'No hay requerimientos anulados.',
    'historial'   => 'Sin movimientos en el historial.',
    _             => 'Sin resultados.',
  };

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
