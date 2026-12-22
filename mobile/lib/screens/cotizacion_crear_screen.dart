import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_drawer.dart';
import 'cotizaciones_screen.dart';

/// Pantalla para generar una cotización pre-cargada desde los ítems
/// aprobados de un REQ. Replica el modal "Generar cotización" de la web
/// (`almacen:cot_desde_req`).
class CotizacionCrearScreen extends StatefulWidget {
  final Proyecto proyecto;
  final int      reqId;
  final String   reqNumero;

  const CotizacionCrearScreen({
    super.key, required this.proyecto,
    required this.reqId, required this.reqNumero,
  });

  @override
  State<CotizacionCrearScreen> createState() => _CotizacionCrearScreenState();
}

class _CotizacionCrearScreenState extends State<CotizacionCrearScreen> {
  late Future<SaldoCotizableSnap> _future;

  final _proveedor = TextEditingController();
  final _ruc       = TextEditingController();
  final _direccion = TextEditingController();
  final _celular   = TextEditingController();

  // Por detalleId: controller de cantidad + incluido (default true).
  final Map<int, TextEditingController> _cants = {};
  final Map<int, bool> _incluir = {};

  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _future = _cargarPreview();
  }

  Future<SaldoCotizableSnap> _cargarPreview() async {
    final snap = await ApiService.saldoCotizableReq(widget.reqId);
    for (final it in snap.items) {
      if (it.detalleId == null) continue;
      // Default: cantidad = saldo cotizable, incluido si saldo > 0.
      _cants[it.detalleId!] = TextEditingController(
        text: _fmt(it.saldo > 0 ? it.saldo : 0),
      );
      _incluir[it.detalleId!] = it.saldo > 0;
    }
    return snap;
  }

  @override
  void dispose() {
    for (final c in _cants.values) {
      c.dispose();
    }
    _proveedor.dispose();
    _ruc.dispose();
    _direccion.dispose();
    _celular.dispose();
    super.dispose();
  }

  String _fmt(double n) {
    if (n == n.roundToDouble()) return n.toInt().toString();
    return n.toString();
  }

  String? _primerError(List<ItemCotizable> items) {
    if (_proveedor.text.trim().isEmpty) return 'Ingresá la razón social del proveedor.';
    final elegidos = items.where((it) =>
        it.detalleId != null && (_incluir[it.detalleId!] ?? false)).toList();
    if (elegidos.isEmpty) return 'Marcá al menos un ítem para cotizar.';
    for (final it in elegidos) {
      final raw = _cants[it.detalleId!]?.text.trim() ?? '';
      final v   = double.tryParse(raw);
      if (v == null || v <= 0) {
        return '"${it.descripcion}": cantidad inválida.';
      }
      if (v > it.saldo) {
        return '"${it.descripcion}": cantidad ($v) supera el saldo cotizable (${it.saldo}).';
      }
    }
    return null;
  }

  Future<void> _generar(List<ItemCotizable> items) async {
    final err = _primerError(items);
    if (err != null) {
      _snack(err, PolarisColors.critical);
      return;
    }
    setState(() => _guardando = true);
    try {
      final body = <Map<String, dynamic>>[];
      for (final it in items) {
        if (it.detalleId == null) continue;
        if (_incluir[it.detalleId!] != true) continue;
        body.add({
          'detalle_id':  it.detalleId,
          'cantidad':    _cants[it.detalleId!]!.text.trim(),
          'descripcion': it.descripcion,
          'unidad':      it.unidad,
        });
      }
      final cot = await ApiService.crearCotizacionDesdeReq(
        reqId:     widget.reqId,
        proveedor: _proveedor.text.trim(),
        ruc:       _ruc.text.trim(),
        direccion: _direccion.text.trim(),
        celular:   _celular.text.trim(),
        items:     body,
      );
      if (!mounted) return;
      _snack('Cotización ${cot.numeroCompleto} generada.', PolarisColors.success);
      Navigator.pop(context, true);
      Navigator.push(context, MaterialPageRoute(
        builder: (_) => CotizacionDetailScreen(
          proyecto: widget.proyecto, cotizacionId: cot.id,
        ),
      ));
    } catch (e) {
      if (!mounted) return;
      _snack(e.toString(), PolarisColors.critical);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _snack(String msg, Color bg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg), backgroundColor: bg,
      ));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(title: const Text('Nueva cotización')),
      body: FutureBuilder<SaldoCotizableSnap>(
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
          final s = snap.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              _hero(s),
              const SizedBox(height: 14),
              _seccionProveedor(),
              const SizedBox(height: 14),
              _seccionItems(s.items),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _guardando ? null : () => _generar(s.items),
                icon: _guardando
                    ? const SizedBox(height: 14, width: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(BootstrapIcons.tags, size: 14),
                label: Text(_guardando
                    ? 'Generando...' : 'Generar cotización'),
                style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _hero(SaldoCotizableSnap s) {
    final accent = colorPrimarioNotifier.value;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Container(width: 48, height: 48,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Icon(BootstrapIcons.tags, size: 22, color: accent),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.siguienteNumeroCot.isEmpty
                ? 'COT nueva' : 'COT${s.siguienteNumeroCot}',
                style: const TextStyle(fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: PolarisColors.text)),
            const SizedBox(height: 2),
            Text('Desde REQ ${widget.reqNumero}',
                style: const TextStyle(fontSize: 11.5,
                    color: PolarisColors.subdued)),
          ],
        )),
      ]),
    );
  }

  Widget _seccionProveedor() => _card(
    titulo: 'Proveedor', icono: BootstrapIcons.building,
    hijos: [
      _campo('Razón social', _proveedor),
      Row(children: [
        Expanded(child: _campo('RUC / DNI', _ruc,
            keyboard: TextInputType.number)),
        const SizedBox(width: 10),
        Expanded(child: _campo('Celular', _celular,
            keyboard: TextInputType.phone)),
      ]),
      _campo('Dirección', _direccion),
    ],
  );

  Widget _seccionItems(List<ItemCotizable> items) {
    return _card(
      titulo: 'Ítems a cotizar',
      icono: BootstrapIcons.boxes,
      hijos: items.isEmpty
          ? [const Text('El REQ no tiene ítems aprobados para cotizar.',
              style: TextStyle(fontSize: 12, color: PolarisColors.subdued))]
          : [Column(children: [
              for (final it in items) ...[
                _tileItem(it),
                if (it != items.last) const Divider(height: 1),
              ],
            ])],
    );
  }

  Widget _tileItem(ItemCotizable it) {
    if (it.detalleId == null) return const SizedBox.shrink();
    final incluido = _incluir[it.detalleId!] ?? false;
    final sinSaldo = it.saldo <= 0;
    final accent   = colorPrimarioNotifier.value;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InkWell(
            onTap: sinSaldo ? null : () => setState(() =>
                _incluir[it.detalleId!] = !incluido),
            child: Padding(padding: const EdgeInsets.only(top: 2),
              child: Container(
                width: 20, height: 20,
                decoration: BoxDecoration(
                  color: sinSaldo
                      ? PolarisColors.disabled.withValues(alpha: 0.1)
                      : (incluido ? accent : Colors.transparent),
                  border: Border.all(
                      color: sinSaldo
                          ? PolarisColors.disabled
                          : (incluido ? accent : PolarisColors.border),
                      width: 1.5),
                  borderRadius: BorderRadius.circular(4),
                ),
                alignment: Alignment.center,
                child: incluido && !sinSaldo
                    ? const Icon(BootstrapIcons.check_lg,
                        size: 12, color: Colors.white)
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(it.descripcion,
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: sinSaldo
                          ? PolarisColors.disabled : PolarisColors.text)),
              const SizedBox(height: 4),
              Wrap(spacing: 8, children: [
                _chipMini('Aprobado',
                    '${_fmt(it.cantidadAprobada)} ${it.unidad}',
                    PolarisColors.subdued),
                if (it.yaCotizado > 0)
                  _chipMini('Cotizado',
                      '${_fmt(it.yaCotizado)} ${it.unidad}',
                      Colors.purple.shade600),
                _chipMini('Saldo',
                    '${_fmt(it.saldo)} ${it.unidad}',
                    it.saldo > 0 ? PolarisColors.success
                                 : PolarisColors.critical),
              ]),
            ],
          )),
        ]),
        if (incluido && !sinSaldo) ...[
          const SizedBox(height: 8),
          Row(children: [
            const SizedBox(width: 30),
            Expanded(child: TextField(
              controller: _cants[it.detalleId!],
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Cantidad a cotizar',
                helperText: 'Máx: ${_fmt(it.saldo)} ${it.unidad}',
                suffixText: it.unidad,
              ),
            )),
          ]),
        ],
      ]),
    );
  }

  Widget _chipMini(String label, String valor, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(4),
    ),
    child: RichText(text: TextSpan(
      style: const TextStyle(fontSize: 10),
      children: [
        TextSpan(text: '$label: ',
            style: const TextStyle(color: PolarisColors.subdued,
                fontWeight: FontWeight.w600)),
        TextSpan(text: valor,
            style: TextStyle(color: color, fontWeight: FontWeight.w700)),
      ],
    )),
  );

  Widget _campo(String label, TextEditingController c,
      {TextInputType? keyboard}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: c, keyboardType: keyboard,
      decoration: InputDecoration(labelText: label),
    ),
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
}
