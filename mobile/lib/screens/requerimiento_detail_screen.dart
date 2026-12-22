import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/storage.dart';
import 'cotizacion_crear_screen.dart';
import 'requerimiento_form_screen.dart';

/// Detalle de un Requerimiento con acciones según permisos y estado:
///
///   - **BORRADOR** propio → Editar / Eliminar (dueño del REQ).
///   - **ENVIADO / EN_REVISION / APROBADO** + usuario con
///     `puede_revisar_reqs_log` o `puede_aprobar_requerimientos` →
///     **Aprobar** (abre modal con cantidades editables por ítem).
///   - **APROBADO / PARCIAL** + mismo permiso → **Anular** (modal con
///     justificación obligatoria).
///
/// Las dos últimas replican exactamente las reglas de la web
/// (`logistica:req_revisar_log` y `logistica:req_anular_log`).
class RequerimientoDetailScreen extends StatefulWidget {
  final int       requerimientoId;
  final Proyecto  proyecto;

  const RequerimientoDetailScreen({
    super.key, required this.requerimientoId, required this.proyecto,
  });

  @override
  State<RequerimientoDetailScreen> createState() =>
      _RequerimientoDetailScreenState();
}

class _RequerimientoDetailScreenState extends State<RequerimientoDetailScreen> {
  late Future<Requerimiento> _future;
  bool _trabajando  = false;
  bool _puedeApr    = false;
  bool _puedeCot    = false;

  @override
  void initState() {
    super.initState();
    _future = ApiService.detalleRequerimiento(widget.requerimientoId);
    Storage.getPermisosSnapshot().then((p) {
      if (!mounted) return;
      setState(() {
        _puedeApr = p['puede_revisar_reqs_log']       == true ||
                    p['puede_aprobar_requerimientos'] == true;
        _puedeCot = p['puede_gestionar_cotizaciones_log'] == true ||
                    p['puede_gestionar_cotizaciones']     == true;
      });
    });
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.detalleRequerimiento(widget.requerimientoId);
    });
    await _future;
  }

  // ── Acciones ──────────────────────────────────────────────────────────

  Future<void> _editarBorrador(Requerimiento req) async {
    final cambiado = await Navigator.push<bool>(context,
        MaterialPageRoute(builder: (_) => RequerimientoFormScreen(
          proyecto: widget.proyecto, requerimientoExistente: req,
        )));
    if (cambiado == true) _recargar();
  }

  Future<void> _eliminarBorrador(Requerimiento req) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar borrador'),
        content: Text('¿Eliminar el requerimiento ${req.numeroCompleto}? '
            'Esta acción no se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: PolarisColors.critical),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _trabajando = true);
    try {
      await ApiService.eliminarRequerimiento(req.id);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _trabajando = false);
      _snackErr(e.toString());
    }
  }

  Future<void> _aprobar(Requerimiento req) async {
    final items = await showModalBottomSheet<List<Map<String, dynamic>>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AprobarModal(req: req),
    );
    if (items == null) return;
    setState(() => _trabajando = true);
    try {
      await ApiService.aprobarRequerimiento(req.id, items: items);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Requerimiento aprobado.'),
      ));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _trabajando = false);
      _snackErr(e.toString());
    }
  }

  Future<void> _cotizar(Requerimiento req) async {
    final creada = await Navigator.push<bool>(context, MaterialPageRoute(
      builder: (_) => CotizacionCrearScreen(
        proyecto: widget.proyecto,
        reqId: req.id, reqNumero: req.numero,
      ),
    ));
    if (creada == true) _recargar();
  }

  Future<void> _anular(Requerimiento req) async {
    final justif = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AnularModal(numero: req.numeroCompleto),
    );
    if (justif == null || justif.trim().isEmpty) return;
    setState(() => _trabajando = true);
    try {
      await ApiService.anularRequerimiento(req.id, justif.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Requerimiento anulado.'),
      ));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _trabajando = false);
      _snackErr(e.toString());
    }
  }

  void _snackErr(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: PolarisColors.critical),
      );

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Requerimiento'),
        actions: [
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      body: FutureBuilder<Requerimiento>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(padding: const EdgeInsets.all(24),
                child: Text('Error: ${snap.error}',
                    style: const TextStyle(color: PolarisColors.critical)));
          }
          final req = snap.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              _hero(req),
              const SizedBox(height: 14),
              _seccionItems(req),
              if (req.observaciones.isNotEmpty) ...[
                const SizedBox(height: 14),
                _seccionObs(req),
              ],
              const SizedBox(height: 20),
              ..._acciones(req),
            ],
          );
        },
      ),
    );
  }

  // ── Hero ──────────────────────────────────────────────────────────────

  Widget _hero(Requerimiento req) {
    final color = _colorEstado(req.estado);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 48, height: 48,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Icon(BootstrapIcons.file_earmark_text,
                size: 22, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(req.numeroCompleto,
                  style: const TextStyle(fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: PolarisColors.text)),
              const SizedBox(height: 2),
              Text(req.fecha,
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
            child: Text(_labelEstado(req.estado),
                style: TextStyle(fontSize: 10.5, color: color,
                    fontWeight: FontWeight.w700, letterSpacing: 0.3)),
          ),
        ]),
        if (req.solicitante.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(children: [
            const Icon(BootstrapIcons.person,
                size: 12, color: PolarisColors.subdued),
            const SizedBox(width: 6),
            Expanded(child: Text(req.solicitante,
                style: const TextStyle(fontSize: 12,
                    color: PolarisColors.text,
                    fontWeight: FontWeight.w500))),
          ]),
        ],
      ]),
    );
  }

  // ── Items ─────────────────────────────────────────────────────────────

  Widget _seccionItems(Requerimiento req) => _card(
    titulo: 'Ítems · ${req.detalles.length}',
    icono: BootstrapIcons.list_ol,
    hijos: req.detalles.isEmpty
        ? [const Text('Sin ítems.',
            style: TextStyle(fontSize: 12, color: PolarisColors.subdued))]
        : [Column(children: [
            for (final d in req.detalles) ...[
              Padding(padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(d.descripcion,
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: PolarisColors.text)),
                    const SizedBox(height: 4),
                    Row(children: [
                      _chipMini('Solicitado',
                          '${d.cantidadRequerida} ${d.unidad}',
                          PolarisColors.subdued),
                      if (_tieneAprobada(d)) ...[
                        const SizedBox(width: 8),
                        _chipMini('Aprobado',
                            '${d.cantidadAprobada} ${d.unidad}',
                            PolarisColors.success),
                      ],
                    ]),
                    if (d.observacion.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(d.observacion,
                          style: const TextStyle(fontSize: 11,
                              color: PolarisColors.subdued,
                              fontStyle: FontStyle.italic)),
                    ],
                  ],
                ),
              ),
              if (d != req.detalles.last) const Divider(height: 1),
            ],
          ])],
  );

  Widget _chipMini(String label, String valor, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(4),
    ),
    child: RichText(text: TextSpan(
      style: const TextStyle(fontSize: 10.5),
      children: [
        TextSpan(text: '$label: ',
            style: const TextStyle(color: PolarisColors.subdued,
                fontWeight: FontWeight.w600)),
        TextSpan(text: valor,
            style: TextStyle(color: color, fontWeight: FontWeight.w700)),
      ],
    )),
  );

  Widget _seccionObs(Requerimiento req) => _card(
    titulo: 'Observaciones', icono: BootstrapIcons.card_text,
    hijos: [
      Text(req.observaciones,
          style: const TextStyle(fontSize: 12.5,
              color: PolarisColors.text, height: 1.4)),
    ],
  );

  // ── Acciones por permiso + estado ─────────────────────────────────────

  List<Widget> _acciones(Requerimiento req) {
    final List<Widget> ws = [];
    final esBorradorPropio = req.estado == 'BORRADOR';
    final puedeAprobarAhora =
        _puedeApr && const ['ENVIADO','EN_REVISION','APROBADO']
            .contains(req.estado);
    final puedeAnularAhora =
        _puedeApr && const ['APROBADO','PARCIAL'].contains(req.estado);
    final puedeCotizarAhora = _puedeCot &&
        const ['APROBADO','COTIZADO','PARCIAL','ATENDIDO'].contains(req.estado);

    if (esBorradorPropio) {
      ws.add(Row(children: [
        Expanded(child: OutlinedButton.icon(
          onPressed: _trabajando ? null : () => _editarBorrador(req),
          icon: const Icon(BootstrapIcons.pencil, size: 14),
          label: const Text('Editar'),
          style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 13)),
        )),
        const SizedBox(width: 10),
        Expanded(child: OutlinedButton.icon(
          onPressed: _trabajando ? null : () => _eliminarBorrador(req),
          icon: const Icon(BootstrapIcons.trash, size: 14,
              color: PolarisColors.critical),
          label: const Text('Eliminar',
              style: TextStyle(color: PolarisColors.critical)),
          style: OutlinedButton.styleFrom(
              side: const BorderSide(color: PolarisColors.critical),
              padding: const EdgeInsets.symmetric(vertical: 13)),
        )),
      ]));
    }

    if (puedeAprobarAhora || puedeAnularAhora || puedeCotizarAhora) {
      ws.add(const SizedBox(height: 10));
      ws.add(const Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Icon(BootstrapIcons.info_circle, size: 12,
              color: PolarisColors.subdued),
          SizedBox(width: 6),
          Expanded(child: Text(
            'Aprobar persiste cantidades. Anular requiere justificación. '
            'Cotizar genera una COT pre-cargada desde el REQ.',
            style: TextStyle(fontSize: 10.5, color: PolarisColors.subdued),
          )),
        ]),
      ));
      if (puedeCotizarAhora) {
        ws.add(Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: OutlinedButton.icon(
            onPressed: _trabajando ? null : () => _cotizar(req),
            icon: const Icon(BootstrapIcons.tags, size: 14),
            label: const Text('Generar cotización'),
            style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13)),
          ),
        ));
      }
      if (!puedeAprobarAhora && !puedeAnularAhora) {
        // Solo cotizar, ya se mostró como botón ancho arriba.
        return ws;
      }
      ws.add(Row(children: [
        if (puedeAnularAhora)
          Expanded(child: OutlinedButton.icon(
            onPressed: _trabajando ? null : () => _anular(req),
            icon: const Icon(BootstrapIcons.x_lg, size: 14,
                color: PolarisColors.critical),
            label: const Text('Anular',
                style: TextStyle(color: PolarisColors.critical)),
            style: OutlinedButton.styleFrom(
                side: const BorderSide(color: PolarisColors.critical),
                padding: const EdgeInsets.symmetric(vertical: 14)),
          )),
        if (puedeAnularAhora && puedeAprobarAhora) const SizedBox(width: 10),
        if (puedeAprobarAhora)
          Expanded(child: FilledButton.icon(
            onPressed: _trabajando ? null : () => _aprobar(req),
            icon: _trabajando
                ? const SizedBox(width: 14, height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2,
                        color: Colors.white))
                : const Icon(BootstrapIcons.check_lg, size: 14),
            label: Text(req.estado == 'APROBADO'
                ? 'Completar aprobación' : 'Aprobar'),
            style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14)),
          )),
      ]));
    }
    return ws;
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

  bool _tieneAprobada(DetalleReq d) {
    final v = d.cantidadAprobada;
    if (v == null || v.isEmpty || v == 'None') return false;
    final n = double.tryParse(v) ?? 0;
    return n > 0;
  }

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

// ─── Modal: Aprobar con cantidades editables ─────────────────────────────

class _AprobarModal extends StatefulWidget {
  final Requerimiento req;
  const _AprobarModal({required this.req});
  @override
  State<_AprobarModal> createState() => _AprobarModalState();
}

class _AprobarModalState extends State<_AprobarModal> {
  late final Map<int, TextEditingController> _ctrls;

  @override
  void initState() {
    super.initState();
    _ctrls = {
      for (final d in widget.req.detalles)
        if (d.id != null) d.id!: TextEditingController(
            text: _defaultValor(d))
    };
  }

  String _defaultValor(DetalleReq d) {
    // Si ya tiene cantidad_aprobada, usar esa; sino la cantidad requerida.
    final v = d.cantidadAprobada;
    if (v != null && v.isNotEmpty && v != 'None') {
      final n = double.tryParse(v) ?? 0;
      if (n > 0) return _fmt(n);
    }
    return d.cantidadRequerida;
  }

  String _fmt(double n) {
    if (n == n.roundToDouble()) return n.toInt().toString();
    return n.toString();
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<Map<String, dynamic>>? _validarYRecolectar() {
    final List<Map<String, dynamic>> items = [];
    for (final d in widget.req.detalles) {
      if (d.id == null) continue;
      final raw = _ctrls[d.id!]!.text.trim();
      final v   = double.tryParse(raw.isEmpty ? '0' : raw);
      if (v == null || v < 0) {
        _err('"${d.descripcion}": cantidad inválida.');
        return null;
      }
      final reqCant = double.tryParse(d.cantidadRequerida) ?? 0;
      if (v > reqCant) {
        _err('"${d.descripcion}": $v supera lo requerido ($reqCant).');
        return null;
      }
      items.add({'id': d.id, 'cantidad_aprobada': raw.isEmpty ? '0' : raw});
    }
    return items;
  }

  void _err(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg), backgroundColor: PolarisColors.critical,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      padding: EdgeInsets.only(bottom: bottom),
      decoration: const BoxDecoration(
        color: PolarisColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 10),
        Container(width: 40, height: 4,
          decoration: BoxDecoration(
            color: PolarisColors.disabled,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 14),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            const Icon(BootstrapIcons.check_lg,
                size: 16, color: PolarisColors.success),
            const SizedBox(width: 8),
            Text('Aprobar ${widget.req.numeroCompleto}',
                style: const TextStyle(fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: PolarisColors.text)),
          ]),
        ),
        const SizedBox(height: 4),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Text(
            'Ajustá cantidad aprobada por ítem (default = solicitada). '
            'Debe ser ≤ solicitada.',
            style: TextStyle(fontSize: 11, color: PolarisColors.subdued),
          ),
        ),
        const Divider(height: 1),
        Flexible(child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          itemCount: widget.req.detalles.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (_, i) {
            final d = widget.req.detalles[i];
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.descripcion,
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: PolarisColors.text)),
                  const SizedBox(height: 2),
                  Text('Solicitado: ${d.cantidadRequerida} ${d.unidad}',
                      style: const TextStyle(fontSize: 11,
                          color: PolarisColors.subdued)),
                  const SizedBox(height: 6),
                  if (d.id != null)
                    TextField(
                      controller: _ctrls[d.id!],
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Cantidad aprobada',
                        suffixText: d.unidad,
                      ),
                    ),
                ],
              ),
            );
          },
        )),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13)),
              child: const Text('Cancelar'),
            )),
            const SizedBox(width: 10),
            Expanded(child: FilledButton.icon(
              icon: const Icon(BootstrapIcons.check_lg, size: 14),
              label: const Text('Aprobar'),
              onPressed: () {
                final items = _validarYRecolectar();
                if (items != null) Navigator.pop(context, items);
              },
              style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13)),
            )),
          ]),
        ),
      ]),
    );
  }
}

// ─── Modal: Anular con justificación obligatoria ─────────────────────────

class _AnularModal extends StatefulWidget {
  final String numero;
  const _AnularModal({required this.numero});
  @override
  State<_AnularModal> createState() => _AnularModalState();
}

class _AnularModalState extends State<_AnularModal> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: PolarisColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 10),
          Container(width: 40, height: 4,
            decoration: BoxDecoration(
              color: PolarisColors.disabled,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              const Icon(BootstrapIcons.x_lg, size: 16,
                  color: PolarisColors.critical),
              const SizedBox(width: 8),
              Text('Anular ${widget.numero}',
                  style: const TextStyle(fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: PolarisColors.text)),
            ]),
          ),
          const SizedBox(height: 4),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text(
              'La justificación es obligatoria y queda registrada en el historial.',
              style: TextStyle(fontSize: 11, color: PolarisColors.subdued),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _ctrl,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Motivo de la anulación...',
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Expanded(child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13)),
                child: const Text('Cancelar'),
              )),
              const SizedBox(width: 10),
              Expanded(child: FilledButton.icon(
                icon: const Icon(BootstrapIcons.x_lg, size: 14),
                label: const Text('Anular'),
                style: FilledButton.styleFrom(
                    backgroundColor: PolarisColors.critical,
                    padding: const EdgeInsets.symmetric(vertical: 13)),
                onPressed: () {
                  if (_ctrl.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('La justificación es obligatoria.'),
                      backgroundColor: PolarisColors.critical,
                    ));
                    return;
                  }
                  Navigator.pop(context, _ctrl.text.trim());
                },
              )),
            ]),
          ),
        ]),
      ),
    );
  }
}
