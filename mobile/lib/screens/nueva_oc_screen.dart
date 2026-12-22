import 'dart:async';

import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../utils/format.dart';

/// Pantalla completa para crear una nueva Orden de Compra.
///
/// Flujo: elegir proveedor (autocompletado contra `/proveedores/buscar/`),
/// fecha de entrega, tipo de pago, número de factura y costo de envío,
/// más la lista de ítems. Cada ítem se agrega desde un selector que lista
/// los insumos del proyecto con saldo comprable > 0 (helper web
/// `_saldos_comprables`). También se puede agregar un ítem libre sin
/// insumo (solo descripción + unidad + cantidad + PU).
///
/// Al guardar, devuelve el [CompraLog] creado para que el caller lo use
/// (toast "OC {numero} creada" y refresh de la lista).
class NuevaOcScreen extends StatefulWidget {
  final Proyecto proyecto;
  const NuevaOcScreen({super.key, required this.proyecto});

  @override
  State<NuevaOcScreen> createState() => _NuevaOcScreenState();
}

class _NuevaOcScreenState extends State<NuevaOcScreen> {
  Proveedor? _proveedor;
  DateTime   _fechaEntrega = DateTime.now().add(const Duration(days: 3));
  String     _tipoPago     = 'EFECTIVO';
  final _factura      = TextEditingController();
  final _costoEnvio   = TextEditingController(text: '0');
  final _observ       = TextEditingController();
  final List<_LineaOc> _items = [];
  bool _guardando = false;

  static const _tiposPago = <String, String>{
    'EFECTIVO':      'Efectivo',
    'TRANSFERENCIA': 'Transferencia',
    'CREDITO':       'Crédito',
  };

  @override
  void dispose() {
    _factura.dispose();
    _costoEnvio.dispose();
    _observ.dispose();
    for (final i in _items) i.dispose();
    super.dispose();
  }

  double get _subtotalItems => _items.fold<double>(
      0, (acc, i) => acc + (i.cantidad * i.precioUnitario));
  double get _costoEnvioNum => double.tryParse(_costoEnvio.text.trim()) ?? 0;
  double get _total         => _subtotalItems + _costoEnvioNum;

  Future<void> _elegirProveedor() async {
    final elegido = await showModalBottomSheet<Proveedor>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _BuscarProveedorSheet(),
    );
    if (elegido != null) setState(() => _proveedor = elegido);
  }

  Future<void> _elegirFecha() async {
    final hoy = DateTime.now();
    final d = await showDatePicker(
      context: context, initialDate: _fechaEntrega,
      firstDate: hoy.subtract(const Duration(days: 30)),
      lastDate:  DateTime(hoy.year + 2),
    );
    if (d != null) setState(() => _fechaEntrega = d);
  }

  Future<void> _agregarItemConInsumo() async {
    final elegido = await showModalBottomSheet<InsumoComprable>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _BuscarInsumoSheet(proyectoId: widget.proyecto.id),
    );
    if (elegido == null) return;
    if (_items.any((i) => i.insumoId == elegido.id)) {
      _snack('Ese insumo ya está en la lista. Edita su cantidad.', error: true);
      return;
    }
    setState(() => _items.add(_LineaOc.desdeInsumo(elegido)));
  }

  void _agregarItemLibre() {
    setState(() => _items.add(_LineaOc.libre()));
  }

  void _eliminarItem(int i) {
    _items[i].dispose();
    setState(() => _items.removeAt(i));
  }

  Future<void> _guardar() async {
    if (_proveedor == null) {
      _snack('Elige un proveedor.', error: true);
      return;
    }
    if (_items.isEmpty) {
      _snack('Agrega al menos un ítem.', error: true);
      return;
    }
    final items = <Map<String, dynamic>>[];
    for (final l in _items) {
      final desc = l.descripcion.trim();
      if (desc.isEmpty || l.cantidad <= 0) continue;
      items.add({
        if (l.insumoId != null) 'insumo_id': l.insumoId,
        'descripcion':     desc,
        'unidad':          l.unidad.trim(),
        'cantidad':        l.cantidad.toString(),
        'precio_unitario': l.precioUnitario.toString(),
      });
    }
    if (items.isEmpty) {
      _snack('Revisa cantidades y descripciones.', error: true);
      return;
    }
    setState(() => _guardando = true);
    try {
      final creada = await ApiService.crearOc(
        proyectoId:    widget.proyecto.id,
        proveedorId:   _proveedor!.id,
        fechaEntrega:  DateFormat('yyyy-MM-dd').format(_fechaEntrega),
        tipoPago:      _tipoPago,
        numeroFactura: _factura.text.trim(),
        costoEnvio:    _costoEnvio.text.trim().isEmpty ? '0' : _costoEnvio.text.trim(),
        observaciones: _observ.text.trim(),
        items:         items,
      );
      if (!mounted) return;
      Navigator.pop(context, creada);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      _snack('Error: $e', error: true);
    }
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? PolarisColors.critical : PolarisColors.success,
      behavior: SnackBarBehavior.floating,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final accent = colorPrimarioNotifier.value;
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva orden de compra')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
        children: [
          // ── Proveedor ─────────────────────────────────────────────────
          _secTitulo('Proveedor'),
          InkWell(
            onTap: _elegirProveedor,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: PolarisColors.surface,
                border: Border.all(
                    color: _proveedor == null ? PolarisColors.border : accent),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(children: [
                Icon(BootstrapIcons.building, size: 18,
                    color: _proveedor == null ? PolarisColors.subdued : accent),
                const SizedBox(width: 10),
                Expanded(child: _proveedor == null
                    ? const Text('Elegir proveedor…',
                        style: TextStyle(fontSize: 13,
                            color: PolarisColors.subdued))
                    : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_proveedor!.razonSocial,
                            style: const TextStyle(fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: PolarisColors.text),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        if (_proveedor!.ruc.isNotEmpty) Text('RUC ${_proveedor!.ruc}',
                            style: const TextStyle(fontSize: 11,
                                color: PolarisColors.subdued,
                                fontFamily: 'monospace')),
                      ]),
                ),
                const Icon(BootstrapIcons.chevron_right,
                    size: 12, color: PolarisColors.subdued),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          _secTitulo('Datos de la OC'),
          Row(children: [
            Expanded(child: InkWell(
              onTap: _elegirFecha,
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Fecha de entrega', border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                ),
                child: Text(DateFormat('dd/MM/yyyy').format(_fechaEntrega),
                    style: const TextStyle(fontSize: 13)),
              ),
            )),
            const SizedBox(width: 10),
            Expanded(child: DropdownButtonFormField<String>(
              value: _tipoPago,
              decoration: const InputDecoration(
                labelText: 'Tipo de pago', border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              ),
              items: _tiposPago.entries.map((e) =>
                  DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
              onChanged: (v) => setState(() => _tipoPago = v ?? 'EFECTIVO'),
            )),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(
              controller: _factura,
              decoration: const InputDecoration(
                labelText: 'N° factura', border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              ),
            )),
            const SizedBox(width: 10),
            Expanded(child: TextField(
              controller: _costoEnvio,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Costo de envío', border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                prefixText: 'S/ ',
              ),
            )),
          ]),
          const SizedBox(height: 10),
          TextField(
            controller: _observ, maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Observaciones', border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            ),
          ),
          const SizedBox(height: 16),
          _secTitulo('Ítems (${_items.length})'),
          if (_items.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: PolarisColors.subtle,
                border: Border.all(color: PolarisColors.divider),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Center(child: Text(
                'Agrega al menos un ítem desde el saldo comprable del proyecto\n'
                'o escribe uno libre.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: PolarisColors.subdued),
              )),
            )
          else for (var i = 0; i < _items.length; i++)
            _FilaItem(
              linea:  _items[i],
              onEliminar: () => _eliminarItem(i),
              onChanged:  () => setState(() {}),
            ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: _agregarItemConInsumo,
              icon: const Icon(BootstrapIcons.search, size: 14),
              label: const Text('Agregar insumo'),
            )),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton.icon(
              onPressed: _agregarItemLibre,
              icon: const Icon(BootstrapIcons.plus_lg, size: 14),
              label: const Text('Libre'),
            )),
          ]),
          const SizedBox(height: 18),
          _secTitulo('Totales'),
          _filaTotal('Subtotal ítems',  _subtotalItems),
          _filaTotal('Costo de envío',  _costoEnvioNum),
          const Divider(height: 18),
          _filaTotal('TOTAL',            _total, destacado: true),
        ],
      ),
      bottomNavigationBar: SafeArea(child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(child: OutlinedButton(
            onPressed: _guardando ? null : () => Navigator.pop(context, null),
            child: const Text('Cancelar'),
          )),
          const SizedBox(width: 10),
          Expanded(flex: 2, child: FilledButton.icon(
            onPressed: _guardando ? null : _guardar,
            icon: _guardando
                ? const SizedBox(width: 14, height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2,
                        color: Colors.white))
                : const Icon(BootstrapIcons.check_lg, size: 16),
            label: Text(_guardando ? 'Guardando…' : 'Crear OC'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          )),
        ]),
      )),
    );
  }

  Widget _secTitulo(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8, left: 2),
    child: Text(t.toUpperCase(),
        style: const TextStyle(fontSize: 10.5, letterSpacing: 0.5,
            fontWeight: FontWeight.w800, color: PolarisColors.subdued)),
  );

  Widget _filaTotal(String label, double v, {bool destacado = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Expanded(child: Text(label,
          style: TextStyle(fontSize: destacado ? 14 : 12,
              fontWeight: destacado ? FontWeight.w800 : FontWeight.w500,
              color: destacado ? PolarisColors.text : PolarisColors.subdued))),
      Text(formatearSoles(v),
          style: TextStyle(
              fontSize: destacado ? 16 : 13,
              fontWeight: destacado ? FontWeight.w800 : FontWeight.w600,
              color: destacado
                  ? colorPrimarioNotifier.value : PolarisColors.text)),
    ]),
  );
}

/// Estado de una fila de ítem — texto y controllers mutables.
class _LineaOc {
  int?    insumoId;
  final TextEditingController descripcionCtrl;
  final TextEditingController unidadCtrl;
  final TextEditingController cantidadCtrl;
  final TextEditingController precioCtrl;
  double saldoMax;  // 0 si libre

  _LineaOc({
    this.insumoId,
    required this.descripcionCtrl,
    required this.unidadCtrl,
    required this.cantidadCtrl,
    required this.precioCtrl,
    this.saldoMax = 0,
  });

  factory _LineaOc.libre() => _LineaOc(
        descripcionCtrl: TextEditingController(),
        unidadCtrl:      TextEditingController(),
        cantidadCtrl:    TextEditingController(text: '1'),
        precioCtrl:      TextEditingController(text: '0'),
      );

  factory _LineaOc.desdeInsumo(InsumoComprable i) => _LineaOc(
        insumoId:        i.id,
        descripcionCtrl: TextEditingController(text: i.descripcion),
        unidadCtrl:      TextEditingController(text: i.unidad),
        cantidadCtrl:    TextEditingController(
            text: i.saldoComprable.toStringAsFixed(
                i.saldoComprable == i.saldoComprable.roundToDouble() ? 0 : 2)),
        precioCtrl:      TextEditingController(text: '0'),
        saldoMax:        i.saldoComprable,
      );

  String get descripcion    => descripcionCtrl.text;
  String get unidad         => unidadCtrl.text;
  double get cantidad       => double.tryParse(cantidadCtrl.text.trim()) ?? 0;
  double get precioUnitario => double.tryParse(precioCtrl.text.trim()) ?? 0;

  void dispose() {
    descripcionCtrl.dispose();
    unidadCtrl.dispose();
    cantidadCtrl.dispose();
    precioCtrl.dispose();
  }
}

class _FilaItem extends StatelessWidget {
  final _LineaOc     linea;
  final VoidCallback onEliminar;
  final VoidCallback onChanged;
  const _FilaItem({
    required this.linea, required this.onEliminar, required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final esLibre = linea.insumoId == null;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(children: [
        Row(children: [
          if (!esLibre) const Padding(
            padding: EdgeInsets.only(right: 6),
            child: Icon(BootstrapIcons.box_seam, size: 13,
                color: PolarisColors.info),
          ),
          Expanded(child: TextField(
            controller: linea.descripcionCtrl,
            enabled: esLibre,
            onChanged: (_) => onChanged(),
            decoration: InputDecoration(
              labelText: esLibre ? 'Descripción *' : null,
              hintText:  esLibre ? 'Nombre del ítem' : null,
              border: esLibre ? const OutlineInputBorder() : InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            ),
            style: TextStyle(fontSize: 12.5,
                fontWeight: esLibre ? FontWeight.w500 : FontWeight.w700),
          )),
          IconButton(
            icon: const Icon(BootstrapIcons.trash,
                size: 15, color: PolarisColors.critical),
            tooltip: 'Quitar',
            onPressed: onEliminar,
          ),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          SizedBox(width: 70, child: TextField(
            controller: linea.unidadCtrl,
            enabled: esLibre,
            onChanged: (_) => onChanged(),
            decoration: const InputDecoration(
              labelText: 'Und', border: OutlineInputBorder(), isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            ),
            style: const TextStyle(fontSize: 11.5),
          )),
          const SizedBox(width: 6),
          Expanded(child: TextField(
            controller: linea.cantidadCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => onChanged(),
            decoration: InputDecoration(
              labelText: 'Cantidad',
              helperText: linea.saldoMax > 0
                  ? 'Máx. ${linea.saldoMax}' : null,
              helperStyle: const TextStyle(fontSize: 9.5,
                  color: PolarisColors.subdued),
              border: const OutlineInputBorder(), isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            ),
            style: const TextStyle(fontSize: 12),
          )),
          const SizedBox(width: 6),
          Expanded(child: TextField(
            controller: linea.precioCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => onChanged(),
            decoration: const InputDecoration(
              labelText: 'P. Unit.', border: OutlineInputBorder(), isDense: true,
              prefixText: 'S/ ',
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            ),
            style: const TextStyle(fontSize: 12),
          )),
          const SizedBox(width: 6),
          SizedBox(width: 80, child: Text(
            formatearSoles(linea.cantidad * linea.precioUnitario),
            textAlign: TextAlign.end,
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700,
                color: colorPrimarioNotifier.value),
          )),
        ]),
      ]),
    );
  }
}

// ═══════════════════════ BOTTOM SHEETS BUSCADORES ════════════════════════

class _BuscarProveedorSheet extends StatefulWidget {
  const _BuscarProveedorSheet();
  @override
  State<_BuscarProveedorSheet> createState() => _BuscarProveedorSheetState();
}

class _BuscarProveedorSheetState extends State<_BuscarProveedorSheet> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<Proveedor> _resultados = [];
  bool _cargando = false;

  @override
  void initState() {
    super.initState();
    _buscar();
  }

  @override
  void dispose() { _q.dispose(); _debounce?.cancel(); super.dispose(); }

  Future<void> _buscar() async {
    setState(() => _cargando = true);
    try {
      final r = await ApiService.buscarProveedores(query: _q.text.trim());
      if (!mounted) return;
      setState(() => _resultados = r);
    } finally { if (mounted) setState(() => _cargando = false); }
  }

  void _onTyped(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _buscar);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: PolarisColors.bg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        padding: const EdgeInsets.all(14),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            const Icon(BootstrapIcons.building, size: 16),
            const SizedBox(width: 6),
            const Expanded(child: Text('Elegir proveedor',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
            IconButton(icon: const Icon(Icons.close, size: 18),
                onPressed: () => Navigator.pop(context)),
          ]),
          TextField(
            controller: _q, onChanged: _onTyped,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Buscar por razón social o RUC',
              prefixIcon: Icon(BootstrapIcons.search, size: 14),
              border: OutlineInputBorder(), isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          Expanded(child: _cargando
              ? const Center(child: CircularProgressIndicator())
              : _resultados.isEmpty
                  ? const Center(child: Text('Sin resultados.',
                      style: TextStyle(color: PolarisColors.subdued)))
                  : ListView.separated(
                      itemCount: _resultados.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, color: PolarisColors.divider),
                      itemBuilder: (_, i) {
                        final p = _resultados[i];
                        return ListTile(
                          dense: true,
                          leading: const Icon(BootstrapIcons.building, size: 15),
                          title: Text(p.razonSocial,
                              style: const TextStyle(fontSize: 13,
                                  fontWeight: FontWeight.w600)),
                          subtitle: Text(p.ruc.isEmpty ? '—' : 'RUC ${p.ruc}',
                              style: const TextStyle(fontSize: 11.5,
                                  color: PolarisColors.subdued)),
                          onTap: () => Navigator.pop(context, p),
                        );
                      },
                    )),
        ]),
      ),
    );
  }
}

class _BuscarInsumoSheet extends StatefulWidget {
  final int proyectoId;
  const _BuscarInsumoSheet({required this.proyectoId});
  @override
  State<_BuscarInsumoSheet> createState() => _BuscarInsumoSheetState();
}

class _BuscarInsumoSheetState extends State<_BuscarInsumoSheet> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<InsumoComprable> _resultados = [];
  bool _cargando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _buscar();
  }

  @override
  void dispose() { _q.dispose(); _debounce?.cancel(); super.dispose(); }

  Future<void> _buscar() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final r = await ApiService.ocInsumosComprables(widget.proyectoId,
          query: _q.text.trim());
      if (!mounted) return;
      setState(() => _resultados = r);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally { if (mounted) setState(() => _cargando = false); }
  }

  void _onTyped(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _buscar);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: PolarisColors.bg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        padding: const EdgeInsets.all(14),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            const Icon(BootstrapIcons.box_seam, size: 16),
            const SizedBox(width: 6),
            const Expanded(child: Text('Elegir insumo (saldo > 0)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
            IconButton(icon: const Icon(Icons.close, size: 18),
                onPressed: () => Navigator.pop(context)),
          ]),
          TextField(
            controller: _q, onChanged: _onTyped,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Buscar por código o descripción',
              prefixIcon: Icon(BootstrapIcons.search, size: 14),
              border: OutlineInputBorder(), isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          Expanded(child: _cargando
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Padding(padding: const EdgeInsets.all(12),
                      child: Text(_error!,
                          style: const TextStyle(color: PolarisColors.critical)))
                  : _resultados.isEmpty
                      ? const Center(child: Text(
                          'Sin insumos con saldo por comprar.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: PolarisColors.subdued)))
                      : ListView.separated(
                          itemCount: _resultados.length,
                          separatorBuilder: (_, __) =>
                              const Divider(height: 1, color: PolarisColors.divider),
                          itemBuilder: (_, i) {
                            final x = _resultados[i];
                            return ListTile(
                              dense: true,
                              title: Text(x.descripcion,
                                  style: const TextStyle(fontSize: 12.5,
                                      fontWeight: FontWeight.w600)),
                              subtitle: Text(
                                  '${x.codigo}  ·  Saldo: ${x.saldoComprable} ${x.unidad}',
                                  style: const TextStyle(fontSize: 11,
                                      color: PolarisColors.subdued)),
                              onTap: () => Navigator.pop(context, x),
                            );
                          },
                        )),
        ]),
      ),
    );
  }
}
