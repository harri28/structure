import 'dart:async';

import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';

/// Pantalla "Nueva Atención" (= Salida de material) del Almacenero.
///
/// Replica el modal `atencion_crear` de la web (`apps/almacen/views.py`):
///  - Fecha / hora / responsable / trabajador (opcional) / destino / obs.
///  - Lista de materiales (ítems) con buscador de insumos con stock > 0.
///  - Validación por cantidad ≤ stock_almacen del insumo. No repetir.
///  - Al enviar: crea la Salida + sus DetalleSalida. Los signals del
///    backend descuentan `stock_almacen` de cada insumo automáticamente.
class NuevaAtencionScreen extends StatefulWidget {
  final Proyecto proyecto;
  const NuevaAtencionScreen({super.key, required this.proyecto});

  @override
  State<NuevaAtencionScreen> createState() => _NuevaAtencionScreenState();
}

class _NuevaAtencionScreenState extends State<NuevaAtencionScreen> {
  DateTime  _fecha = DateTime.now();
  TimeOfDay? _hora;
  final _destino     = TextEditingController();
  final _responsable = TextEditingController();
  final _observ      = TextEditingController();
  TrabajadorChip? _trabajador;
  final List<_LineaAtencion> _items = [];
  bool _guardando = false;

  @override
  void dispose() {
    _destino.dispose();
    _responsable.dispose();
    _observ.dispose();
    for (final i in _items) i.dispose();
    super.dispose();
  }

  Future<void> _elegirFecha() async {
    final hoy = DateTime.now();
    final d = await showDatePicker(
      context: context, initialDate: _fecha,
      firstDate: hoy.subtract(const Duration(days: 60)),
      lastDate:  hoy.add(const Duration(days: 1)),
    );
    if (d != null) setState(() => _fecha = d);
  }

  Future<void> _elegirHora() async {
    final h = await showTimePicker(
      context: context, initialTime: _hora ?? TimeOfDay.now(),
    );
    if (h != null) setState(() => _hora = h);
  }

  Future<void> _elegirTrabajador() async {
    final elegido = await showModalBottomSheet<TrabajadorChip?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _BuscarTrabajadorSheet(proyectoId: widget.proyecto.id),
    );
    if (elegido != null) {
      setState(() {
        _trabajador = elegido;
        // Prellenar responsable con el nombre si estaba vacío
        if (_responsable.text.trim().isEmpty) {
          _responsable.text = elegido.nombre;
        }
      });
    }
  }

  Future<void> _agregarItem() async {
    final insumo = await showModalBottomSheet<InsumoConStock>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _BuscarInsumoSheet(proyectoId: widget.proyecto.id),
    );
    if (insumo == null) return;
    if (_items.any((i) => i.insumoId == insumo.id)) {
      _snack('Ese insumo ya está en la atención.', error: true);
      return;
    }
    setState(() => _items.add(_LineaAtencion.desdeInsumo(insumo)));
  }

  void _quitarItem(int i) {
    _items[i].dispose();
    setState(() => _items.removeAt(i));
  }

  Future<void> _registrar() async {
    if (_items.isEmpty) {
      _snack('Agrega al menos un material.', error: true);
      return;
    }
    // Validación local: cantidad > 0 y ≤ stock
    final itemsPayload = <Map<String, dynamic>>[];
    for (final l in _items) {
      final cant = l.cantidad;
      if (cant <= 0) {
        _snack('${l.codigo}: cantidad debe ser mayor a 0.', error: true);
        return;
      }
      if (cant > l.stockMax) {
        _snack('${l.codigo}: ${cant} supera el stock disponible '
            '(${l.stockMax}).', error: true);
        return;
      }
      itemsPayload.add({
        'insumo_id': l.insumoId,
        'cantidad':  cant.toString(),
      });
    }

    setState(() => _guardando = true);
    try {
      final creada = await ApiService.crearAtencion(
        proyectoId:   widget.proyecto.id,
        fecha:        DateFormat('yyyy-MM-dd').format(_fecha),
        hora:         _hora == null
            ? null
            : '${_hora!.hour.toString().padLeft(2, '0')}:${_hora!.minute.toString().padLeft(2, '0')}',
        destino:      _destino.text.trim(),
        responsable:  _responsable.text.trim(),
        trabajadorId: _trabajador?.id,
        observaciones: _observ.text.trim(),
        items:        itemsPayload,
      );
      if (!mounted) return;
      _snack('Atención ${creada.numeroCompleto} registrada. Stock actualizado.');
      Navigator.pop(context, creada);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      _snack('Error: $e', error: true);
    }
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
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
      appBar: AppBar(title: const Text('Nueva atención')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
        children: [
          _secTitulo('Fecha y hora'),
          Row(children: [
            Expanded(child: InkWell(
              onTap: _elegirFecha,
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Fecha', border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                ),
                child: Text(DateFormat('dd/MM/yyyy').format(_fecha),
                    style: const TextStyle(fontSize: 13,
                        color: PolarisColors.text)),
              ),
            )),
            const SizedBox(width: 10),
            Expanded(child: InkWell(
              onTap: _elegirHora,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Hora', border: const OutlineInputBorder(),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  suffixIcon: _hora == null
                      ? const Icon(BootstrapIcons.clock, size: 15)
                      : IconButton(icon: const Icon(Icons.close, size: 16),
                          onPressed: () => setState(() => _hora = null)),
                ),
                child: Text(
                  _hora == null
                      ? '—'
                      : '${_hora!.hour.toString().padLeft(2, '0')}:${_hora!.minute.toString().padLeft(2, '0')}',
                  style: TextStyle(fontSize: 13,
                      color: _hora == null
                          ? PolarisColors.disabled : PolarisColors.text),
                ),
              ),
            )),
          ]),
          const SizedBox(height: 14),
          _secTitulo('Responsable'),
          InkWell(
            onTap: _elegirTrabajador,
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'Trabajador (de cuadrilla)',
                border: const OutlineInputBorder(),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 12),
                suffixIcon: _trabajador == null
                    ? const Icon(BootstrapIcons.search, size: 14)
                    : IconButton(icon: const Icon(Icons.close, size: 16),
                        onPressed: () => setState(() => _trabajador = null)),
              ),
              child: Text(
                _trabajador?.nombre ?? '—',
                style: TextStyle(fontSize: 13,
                    color: _trabajador == null
                        ? PolarisColors.disabled : PolarisColors.text),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _responsable,
            style: const TextStyle(fontSize: 13, color: PolarisColors.text),
            decoration: const InputDecoration(
              labelText: 'Responsable (texto libre)',
              hintText: 'Nombre o apodo de quien retira',
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _destino,
            style: const TextStyle(fontSize: 13, color: PolarisColors.text),
            decoration: const InputDecoration(
              labelText: 'Destino',
              hintText: 'Frente, área, zona de obra',
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            ),
          ),
          const SizedBox(height: 14),
          _secTitulo('Materiales (${_items.length})'),
          if (_items.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: PolarisColors.subtle,
                border: Border.all(color: PolarisColors.divider),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Center(child: Text(
                'Agrega al menos un material con stock disponible.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: PolarisColors.subdued),
              )),
            )
          else for (var i = 0; i < _items.length; i++)
            _FilaItem(
              linea:       _items[i],
              onEliminar:  () => _quitarItem(i),
              onChanged:   () => setState(() {}),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _agregarItem,
            icon: const Icon(BootstrapIcons.plus_lg, size: 14),
            label: const Text('Agregar material'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
          const SizedBox(height: 18),
          _secTitulo('Observaciones'),
          TextField(
            controller: _observ, maxLines: 3,
            style: const TextStyle(fontSize: 13, color: PolarisColors.text),
            decoration: const InputDecoration(
              hintText: 'Comentarios sobre la salida (opcional)',
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(children: [
              Icon(BootstrapIcons.info_circle, size: 14, color: accent),
              const SizedBox(width: 8),
              const Expanded(child: Text(
                'Al registrar, el stock del almacén de cada material se '
                'descuenta automáticamente.',
                style: TextStyle(fontSize: 11, color: PolarisColors.subdued),
              )),
            ]),
          ),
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
            onPressed: _guardando ? null : _registrar,
            icon: _guardando
                ? const SizedBox(width: 14, height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2,
                        color: Colors.white))
                : const Icon(BootstrapIcons.check_lg, size: 16),
            label: Text(_guardando ? 'Registrando…' : 'Registrar atención'),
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
}

// ─── Estado de cada línea del formulario ─────────────────────────────────

class _LineaAtencion {
  final int    insumoId;
  final String codigo;
  final String descripcion;
  final String unidad;
  final double stockMax;
  final TextEditingController cantidadCtrl;

  _LineaAtencion({
    required this.insumoId,
    required this.codigo,
    required this.descripcion,
    required this.unidad,
    required this.stockMax,
    required this.cantidadCtrl,
  });

  factory _LineaAtencion.desdeInsumo(InsumoConStock i) => _LineaAtencion(
        insumoId:     i.id,
        codigo:       i.codigo,
        descripcion:  i.descripcion,
        unidad:       i.unidad,
        stockMax:     i.stockAlmacen,
        // default = stock disponible (como la web)
        cantidadCtrl: TextEditingController(
            text: i.stockAlmacen == i.stockAlmacen.roundToDouble()
                ? i.stockAlmacen.toInt().toString()
                : i.stockAlmacen.toString()),
      );

  double get cantidad => double.tryParse(cantidadCtrl.text.trim()) ?? 0;

  void dispose() { cantidadCtrl.dispose(); }
}

class _FilaItem extends StatelessWidget {
  final _LineaAtencion linea;
  final VoidCallback   onEliminar;
  final VoidCallback   onChanged;
  const _FilaItem({
    required this.linea, required this.onEliminar, required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cant = linea.cantidad;
    final supera = cant > linea.stockMax;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(
            color: supera
                ? PolarisColors.critical : PolarisColors.divider),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(children: [
        Row(children: [
          const Icon(BootstrapIcons.box_seam, size: 14,
              color: PolarisColors.info),
          const SizedBox(width: 6),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(linea.descripcion,
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: PolarisColors.text)),
              const SizedBox(height: 2),
              Text(
                  '${linea.codigo}  ·  Stock: ${_fmt(linea.stockMax)} ${linea.unidad}',
                  style: const TextStyle(fontSize: 11,
                      color: PolarisColors.subdued)),
            ],
          )),
          IconButton(
            icon: const Icon(BootstrapIcons.trash, size: 15,
                color: PolarisColors.critical),
            tooltip: 'Quitar',
            onPressed: onEliminar,
          ),
        ]),
        const SizedBox(height: 6),
        TextField(
          controller: linea.cantidadCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => onChanged(),
          style: const TextStyle(fontSize: 13, color: PolarisColors.text),
          decoration: InputDecoration(
            labelText: 'Cantidad a despachar',
            suffixText: linea.unidad,
            border: const OutlineInputBorder(),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
                horizontal: 10, vertical: 10),
            helperText: supera
                ? 'Supera el stock (${_fmt(linea.stockMax)}).'
                : 'Máx: ${_fmt(linea.stockMax)}',
            helperStyle: TextStyle(fontSize: 10,
                color: supera ? PolarisColors.critical : PolarisColors.subdued),
          ),
        ),
      ]),
    );
  }

  static String _fmt(double n) {
    if (n == n.roundToDouble()) return n.toInt().toString();
    return n.toStringAsFixed(2);
  }
}

// ═══════════════════════ BOTTOM SHEETS: AUTOCOMPLETES ════════════════════

class _BuscarInsumoSheet extends StatefulWidget {
  final int proyectoId;
  const _BuscarInsumoSheet({required this.proyectoId});
  @override
  State<_BuscarInsumoSheet> createState() => _BuscarInsumoSheetState();
}

class _BuscarInsumoSheetState extends State<_BuscarInsumoSheet> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<InsumoConStock> _resultados = [];
  bool _cargando = false;
  String? _error;

  @override
  void initState() { super.initState(); _buscar(); }
  @override
  void dispose() { _q.dispose(); _debounce?.cancel(); super.dispose(); }

  Future<void> _buscar() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final r = await ApiService.salidaInsumosBuscar(widget.proyectoId,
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
            const Expanded(child: Text('Elegir material (stock > 0)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
            IconButton(icon: const Icon(Icons.close, size: 18),
                onPressed: () => Navigator.pop(context)),
          ]),
          TextField(
            controller: _q, onChanged: _onTyped, autofocus: true,
            style: const TextStyle(fontSize: 13, color: PolarisColors.text),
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
                          'Sin materiales con stock disponible.',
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
                              leading: const Icon(BootstrapIcons.box_seam, size: 15,
                                  color: PolarisColors.info),
                              title: Text(x.descripcion,
                                  style: const TextStyle(fontSize: 12.5,
                                      fontWeight: FontWeight.w600)),
                              subtitle: Text(
                                  '${x.codigo}  ·  Stock: ${_fmtN(x.stockAlmacen)} ${x.unidad}',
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

  static String _fmtN(double n) =>
      n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(2);
}

class _BuscarTrabajadorSheet extends StatefulWidget {
  final int proyectoId;
  const _BuscarTrabajadorSheet({required this.proyectoId});
  @override
  State<_BuscarTrabajadorSheet> createState() => _BuscarTrabajadorSheetState();
}

class _BuscarTrabajadorSheetState extends State<_BuscarTrabajadorSheet> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<TrabajadorChip> _resultados = [];
  bool _cargando = false;

  @override
  void initState() { super.initState(); _buscar(); }
  @override
  void dispose() { _q.dispose(); _debounce?.cancel(); super.dispose(); }

  Future<void> _buscar() async {
    setState(() => _cargando = true);
    try {
      final r = await ApiService.salidaTrabajadoresBuscar(widget.proyectoId,
          query: _q.text.trim());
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
            const Icon(BootstrapIcons.person_badge, size: 16),
            const SizedBox(width: 6),
            const Expanded(child: Text('Elegir trabajador',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
            IconButton(icon: const Icon(Icons.close, size: 18),
                onPressed: () => Navigator.pop(context)),
          ]),
          TextField(
            controller: _q, onChanged: _onTyped, autofocus: true,
            style: const TextStyle(fontSize: 13, color: PolarisColors.text),
            decoration: const InputDecoration(
              hintText: 'Buscar por nombre, apellido o DNI',
              prefixIcon: Icon(BootstrapIcons.search, size: 14),
              border: OutlineInputBorder(), isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          Expanded(child: _cargando
              ? const Center(child: CircularProgressIndicator())
              : _resultados.isEmpty
                  ? const Center(child: Text(
                      'Sin trabajadores asignados a cuadrillas.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: PolarisColors.subdued)))
                  : ListView.separated(
                      itemCount: _resultados.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, color: PolarisColors.divider),
                      itemBuilder: (_, i) {
                        final t = _resultados[i];
                        return ListTile(
                          dense: true,
                          leading: const Icon(BootstrapIcons.person_circle,
                              size: 16),
                          title: Text(t.nombre,
                              style: const TextStyle(fontSize: 12.5,
                                  fontWeight: FontWeight.w600)),
                          subtitle: t.dni.isEmpty ? null : Text('DNI ${t.dni}',
                              style: const TextStyle(fontSize: 11,
                                  color: PolarisColors.subdued)),
                          onTap: () => Navigator.pop(context, t),
                        );
                      },
                    )),
        ]),
      ),
    );
  }
}
