import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_drawer.dart';

/// Pantalla del Almacenero: lista de guías EN_TRANSITO / ENTREGADO que
/// Logística despachó al proyecto. Las guías ANULADAS no aparecen.
///
/// Las guías aún no vistas por Almacén (`vista_por_almacen=false`) se
/// resaltan con un badge. Al tocar una guía se abre la pantalla de
/// recepción, donde se confirman cantidades y se crea la Entrada.
class GuiasAlmacenScreen extends StatefulWidget {
  final Proyecto proyecto;
  const GuiasAlmacenScreen({super.key, required this.proyecto});

  @override
  State<GuiasAlmacenScreen> createState() => _GuiasAlmacenScreenState();
}

class _GuiasAlmacenScreenState extends State<GuiasAlmacenScreen> {
  late Future<List<GuiaAlmacen>> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.almacenGuias(widget.proyecto.id);
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.almacenGuias(widget.proyecto.id);
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Guías por recibir'),
        actions: [
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _recargar,
        child: FutureBuilder<List<GuiaAlmacen>>(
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
            final guias = snap.data ?? const <GuiaAlmacen>[];
            if (guias.isEmpty) return _vacio();

            final pendientes = guias.where((g) => !g.yaRecepcionada).toList();
            final recibidas  = guias.where((g) =>  g.yaRecepcionada).toList();

            return ListView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
              children: [
                if (pendientes.isNotEmpty) ...[
                  _tituloSeccion('Por recibir', pendientes.length,
                      color: PolarisColors.warning),
                  for (final g in pendientes) _tarjeta(g),
                  const SizedBox(height: 10),
                ],
                if (recibidas.isNotEmpty) ...[
                  _tituloSeccion('Recibidas', recibidas.length,
                      color: PolarisColors.success),
                  for (final g in recibidas) _tarjeta(g),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _tituloSeccion(String texto, int n, {required Color color}) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
    child: Row(children: [
      Text(texto.toUpperCase(),
          style: const TextStyle(fontSize: 10.5, letterSpacing: 0.5,
              fontWeight: FontWeight.w800,
              color: PolarisColors.subdued)),
      const SizedBox(width: 8),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text('$n',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                color: color)),
      ),
    ]),
  );

  Widget _tarjeta(GuiaAlmacen g) {
    final accent = colorPrimarioNotifier.value;
    final nueva = !g.vistaPorAlmacen;
    final badgeColor = g.yaRecepcionada
        ? PolarisColors.success : PolarisColors.warning;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: nueva
            ? PolarisColors.success.withValues(alpha: 0.05)
            : PolarisColors.surface,
        border: Border.all(
          color: nueva ? PolarisColors.success : PolarisColors.divider,
          width: nueva ? 1.5 : 1,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => RecepcionGuiaScreen(
            proyecto: widget.proyecto, guiaId: g.id,
          ),
        )).then((_) => _recargar()),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(BootstrapIcons.truck, size: 14, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(child: Text(g.numero,
                        style: const TextStyle(fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: PolarisColors.text))),
                    if (nueva) Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: PolarisColors.success,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text('NUEVA',
                          style: TextStyle(fontSize: 9,
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4)),
                    ),
                  ]),
                  const SizedBox(height: 2),
                  Text(_fecha(g.fechaTraslado.isEmpty
                              ? g.fechaEmision : g.fechaTraslado),
                      style: const TextStyle(fontSize: 11,
                          color: PolarisColors.subdued)),
                ],
              )),
            ]),
            const SizedBox(height: 6),
            if (g.origen.isNotEmpty || g.destino.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [
                  const Icon(BootstrapIcons.arrow_right_short,
                      size: 13, color: PolarisColors.subdued),
                  const SizedBox(width: 2),
                  Expanded(child: Text(
                      g.destino.isEmpty ? g.origen : g.destino,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5,
                          color: PolarisColors.text))),
                ]),
              ),
            Row(children: [
              const Icon(BootstrapIcons.person, size: 11,
                  color: PolarisColors.subdued),
              const SizedBox(width: 3),
              Expanded(child: Text(
                  g.conductor.isEmpty
                      ? (g.transportista.isEmpty ? '—' : g.transportista)
                      : g.conductor,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11,
                      color: PolarisColors.subdued))),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(g.yaRecepcionada ? 'Recibida' : 'En tránsito',
                    style: TextStyle(fontSize: 10, color: badgeColor,
                        fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 8),
              Text('${g.itemsN} ítems',
                  style: const TextStyle(fontSize: 11,
                      color: PolarisColors.subdued)),
            ]),
          ]),
        ),
      ),
    );
  }

  String _fecha(String iso) {
    if (iso.isEmpty) return '—';
    try {
      final d = DateTime.parse(iso);
      return DateFormat('dd/MM/yyyy').format(d);
    } catch (_) { return iso; }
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
      const Text('No hay guías por recibir.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: PolarisColors.subdued)),
    ]),
  )]);
}

// ═══════════════════════════════════════════════════════════════════════
// PANTALLA DE RECEPCIÓN DE UNA GUÍA
// ═══════════════════════════════════════════════════════════════════════

/// Form de recepción: muestra los datos readonly de la guía + lista de
/// ítems con checkbox "Aplicar" y campo de cantidad recibida (default =
/// cantidad despachada). Al guardar, crea la `Entrada` y pasa la guía a
/// `ENTREGADO` — el stock físico se actualiza automáticamente.
class RecepcionGuiaScreen extends StatefulWidget {
  final Proyecto proyecto;
  final int      guiaId;
  const RecepcionGuiaScreen({
    super.key, required this.proyecto, required this.guiaId,
  });

  @override
  State<RecepcionGuiaScreen> createState() => _RecepcionGuiaScreenState();
}

class _RecepcionGuiaScreenState extends State<RecepcionGuiaScreen> {
  GuiaRecepcion? _guia;
  bool   _cargando  = true;
  String? _error;
  bool   _guardando = false;

  /// Por `detalle_guia_pk`: si el ítem se aceptará o no.
  final Map<int, bool> _aplicar = {};
  final Map<int, TextEditingController> _cantCtrl = {};
  final Map<int, TextEditingController> _obsCtrl  = {};
  final _observacionesGlobal = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    for (final c in _cantCtrl.values) c.dispose();
    for (final c in _obsCtrl.values)  c.dispose();
    _observacionesGlobal.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final g = await ApiService.almacenGuiaRecepcion(widget.guiaId);
      if (!mounted) return;
      setState(() {
        _guia = g;
        for (final it in g.items) {
          _aplicar[it.detalleGuiaPk] = !g.yaRecepcionada;
          _cantCtrl[it.detalleGuiaPk] = TextEditingController(
              text: _numero(it.cantidadGuia));
          _obsCtrl[it.detalleGuiaPk] = TextEditingController();
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  String _numero(double n) {
    if (n == n.roundToDouble()) return n.toInt().toString();
    return n.toString();
  }

  Future<void> _registrar() async {
    final g = _guia;
    if (g == null) return;

    // Validación idéntica a la web: los ítems aplicados no pueden quedar
    // en estado "mayor" o "inválida", y si quedan en "menor" la
    // observación es obligatoria.
    final items    = <Map<String, dynamic>>[];
    final errores  = <String>[];
    for (final it in g.items) {
      if (_aplicar[it.detalleGuiaPk] != true) continue;
      final estado = _validarCantidad(it);
      final obs = _obsCtrl[it.detalleGuiaPk]?.text.trim() ?? '';
      switch (estado) {
        case _EstadoCant.mayor:
          errores.add('"${it.descripcion}": no puedes recibir más de lo despachado.');
          continue;
        case _EstadoCant.invalida:
        case _EstadoCant.vacia:
          errores.add('"${it.descripcion}": cantidad inválida.');
          continue;
        case _EstadoCant.menor:
          if (obs.isEmpty) {
            errores.add('"${it.descripcion}": justifica el faltante.');
            continue;
          }
          break;
        case _EstadoCant.ok:
          break;
      }
      final cantStr = _cantCtrl[it.detalleGuiaPk]?.text.trim() ?? '';
      items.add({
        'detalle_guia_pk':   it.detalleGuiaPk,
        'cantidad_recibida': cantStr,
        'observaciones':     obs,
      });
    }

    if (errores.isNotEmpty) {
      _snack(errores.first, error: true);
      return;
    }
    if (items.isEmpty) {
      _snack('Marca al menos un ítem para recepcionar.', error: true);
      return;
    }

    setState(() => _guardando = true);
    try {
      await ApiService.almacenGuiaRecepcionar(
        pk:            widget.guiaId,
        items:         items,
        observaciones: _observacionesGlobal.text.trim(),
      );
      if (!mounted) return;
      _snack('Guía ${g.numero} recepcionada. Stock actualizado.');
      Navigator.pop(context);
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
    return Scaffold(
      appBar: AppBar(title: const Text('Recepcionar guía')),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(padding: const EdgeInsets.all(24),
                  child: Text(_error!,
                      style: const TextStyle(color: PolarisColors.critical)))
              : _construirBody(),
      bottomNavigationBar: _guia == null
          ? null
          : SafeArea(child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(child: OutlinedButton(
                  onPressed: _guardando ? null : () => Navigator.pop(context),
                  child: const Text('Volver'),
                )),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: _guia!.yaRecepcionada
                    // Guía ya recepcionada: botón visible pero deshabilitado
                    // para dejar claro que la acción está hecha.
                    ? FilledButton.icon(
                        onPressed: null,
                        icon: const Icon(BootstrapIcons.check_circle_fill,
                            size: 16),
                        label: const Text('Guía ya recibida'),
                        style: FilledButton.styleFrom(
                          backgroundColor: PolarisColors.success,
                          disabledBackgroundColor: PolarisColors.success
                              .withValues(alpha: 0.6),
                          disabledForegroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      )
                    : FilledButton.icon(
                        onPressed: _guardando ? null : _registrar,
                        icon: _guardando
                            ? const SizedBox(width: 14, height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2,
                                    color: Colors.white))
                            : const Icon(BootstrapIcons.box_arrow_in_down,
                                size: 16),
                        label: Text(_guardando
                            ? 'Registrando…' : 'Confirmar ingreso de material'),
                        style: FilledButton.styleFrom(
                          backgroundColor: PolarisColors.success,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      )),
              ]),
            )),
    );
  }

  Widget _construirBody() {
    final g = _guia!;
    final accent = colorPrimarioNotifier.value;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
      children: [
        // ── Hero ─────────────────────────────────────────────────────
        Container(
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
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Icon(BootstrapIcons.truck, size: 26, color: accent),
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
                Text(g.motivo,
                    style: const TextStyle(fontSize: 11.5,
                        color: PolarisColors.subdued)),
              ],
            )),
            if (g.yaRecepcionada)
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: PolarisColors.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text('RECIBIDA',
                    style: TextStyle(fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: PolarisColors.success)),
              ),
          ]),
        ),
        const SizedBox(height: 14),
        _seccion('Datos del traslado'),
        _fila('Fecha emisión',   g.fechaEmision),
        _fila('Fecha traslado',  g.fechaTraslado),
        if (g.origen.isNotEmpty)  _fila('Origen', g.origen),
        if (g.destino.isNotEmpty) _fila('Destino', g.destino),
        const SizedBox(height: 14),
        _seccion('Transporte'),
        if (g.transportista.isNotEmpty) _fila('Transportista', g.transportista),
        if (g.conductor.isNotEmpty)     _fila('Conductor',     g.conductor),
        if (g.placa.isNotEmpty)         _fila('Placa',         g.placa),
        if (g.licencia.isNotEmpty)      _fila('Licencia',      g.licencia),
        const SizedBox(height: 14),
        _seccion('Ítems de la guía (${g.items.length})'),
        if (g.items.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Sin ítems.', style: TextStyle(
                color: PolarisColors.subdued)),
          )
        else for (final it in g.items) _filaItem(it),
        const SizedBox(height: 14),
        _seccion('Observaciones'),
        TextField(
          controller: _observacionesGlobal,
          maxLines: 2,
          enabled: !g.yaRecepcionada,
          style: const TextStyle(fontSize: 13, color: PolarisColors.text),
          decoration: const InputDecoration(
            hintText: 'Comentarios de la recepción (opcional)',
            border: OutlineInputBorder(),
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          ),
        ),
      ],
    );
  }

  Widget _seccion(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8, left: 2),
    child: Text(t.toUpperCase(),
        style: const TextStyle(fontSize: 10.5, letterSpacing: 0.5,
            fontWeight: FontWeight.w800, color: PolarisColors.subdued)),
  );

  Widget _fila(String label, String valor) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 120, child: Text(label.toUpperCase(),
          style: const TextStyle(fontSize: 10, letterSpacing: 0.3,
              color: PolarisColors.subdued, fontWeight: FontWeight.w600))),
      Expanded(child: Text(valor,
          style: const TextStyle(fontSize: 12.5, color: PolarisColors.text))),
    ]),
  );

  /// Estados de la cantidad recibida vs la despachada por la guía (misma
  /// lógica que el JS del template web `entrada_form.html`).
  _EstadoCant _validarCantidad(ItemRecepcion it) {
    final raw = _cantCtrl[it.detalleGuiaPk]?.text.trim() ?? '';
    if (raw.isEmpty) return _EstadoCant.vacia;
    final v = double.tryParse(raw);
    if (v == null || v <= 0) return _EstadoCant.invalida;
    const eps = 0.0001;
    if (v > it.cantidadGuia + eps) return _EstadoCant.mayor;
    if (v < it.cantidadGuia - eps) return _EstadoCant.menor;
    return _EstadoCant.ok;
  }

  Widget _filaItem(ItemRecepcion it) {
    final aplicar  = _aplicar[it.detalleGuiaPk] ?? false;
    final g        = _guia!;
    final disabled = g.yaRecepcionada;
    final estado   = _validarCantidad(it);
    final cant     = double.tryParse(
        _cantCtrl[it.detalleGuiaPk]?.text.trim() ?? '') ?? 0;

    Color borde;
    if (!aplicar) {
      borde = PolarisColors.divider;
    } else if (estado == _EstadoCant.mayor || estado == _EstadoCant.invalida) {
      borde = PolarisColors.critical;
    } else if (estado == _EstadoCant.menor) {
      borde = PolarisColors.warning;
    } else {
      borde = colorPrimarioNotifier.value.withValues(alpha: 0.5);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: aplicar ? PolarisColors.surface
                       : PolarisColors.subtle,
        border: Border.all(color: borde,
            width: (aplicar && estado == _EstadoCant.mayor) ? 1.5 : 1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(children: [
        // ── Header tappable con nombre + checkbox "incluir" ───────────────
        InkWell(
          onTap: disabled ? null : () {
            setState(() {
              _aplicar[it.detalleGuiaPk] = !aplicar;
            });
          },
          borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Checkbox grande, con tap que también se propaga al InkWell.
              SizedBox(
                width: 24, height: 24,
                child: Checkbox(
                  value: aplicar,
                  onChanged: disabled ? null : (v) {
                    setState(() =>
                        _aplicar[it.detalleGuiaPk] = v ?? false);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(it.descripcion,
                      style: TextStyle(fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: aplicar
                              ? PolarisColors.text
                              : PolarisColors.subdued)),
                  const SizedBox(height: 2),
                  Text('Despachado: ${_numero(it.cantidadGuia)} ${it.unidad}',
                      style: const TextStyle(fontSize: 11,
                          color: PolarisColors.subdued)),
                  if (it.stockActual != null)
                    _stockTexto(it, aplicar, estado, cant),
                  if (it.insumoId == null)
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Text(
                        '⚠ Sin insumo asociado — no actualizará stock físico',
                        style: TextStyle(fontSize: 10.5,
                            color: PolarisColors.warning,
                            fontStyle: FontStyle.italic),
                      ),
                    ),
                ],
              )),
            ]),
          ),
        ),
        // ── Cantidad + observación SIEMPRE visibles (editables solo si
        //    el checkbox está marcado). Default = cantidad despachada. ────
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: Column(children: [
            TextField(
              controller: _cantCtrl[it.detalleGuiaPk],
              enabled: !disabled && aplicar,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              style: TextStyle(fontSize: 13,
                  color: aplicar
                      ? PolarisColors.text : PolarisColors.subdued),
              decoration: InputDecoration(
                labelText: 'Cantidad recibida',
                suffixText: it.unidad,
                border: const OutlineInputBorder(),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 10),
                helperText: aplicar
                    ? _helperCantidad(it, estado)
                    : 'Marca el ítem para editar',
                helperStyle: TextStyle(fontSize: 10,
                    color: aplicar
                        ? (_colorEstado(estado) ?? PolarisColors.subdued)
                        : PolarisColors.subdued),
                errorText: (aplicar && (estado == _EstadoCant.mayor ||
                            estado == _EstadoCant.invalida))
                    ? _errorCantidad(it, estado)
                    : null,
                errorStyle: const TextStyle(fontSize: 10),
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _obsCtrl[it.detalleGuiaPk],
              enabled: !disabled && aplicar,
              maxLength: 300,
              onChanged: (_) => setState(() {}),
              style: TextStyle(fontSize: 12,
                  color: aplicar
                      ? PolarisColors.text : PolarisColors.subdued),
              decoration: InputDecoration(
                labelText: estado == _EstadoCant.menor && aplicar
                    ? 'Justificación del faltante *'
                    : 'Observación del ítem',
                hintText: estado == _EstadoCant.menor && aplicar
                    ? 'Motivo del faltante (obligatorio)'
                    : 'Faltante / avería / detalle (opcional)',
                border: const OutlineInputBorder(),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 8),
                counterText: '',
                helperText: estado == _EstadoCant.menor && aplicar
                    ? 'Justifica la diferencia antes de registrar.'
                    : null,
                helperStyle: const TextStyle(fontSize: 10,
                    color: PolarisColors.warning),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  /// Muestra "Stock actual: X" o "Stock: X → Y" (proyectado) según el estado.
  Widget _stockTexto(ItemRecepcion it, bool aplicar,
      _EstadoCant estado, double cant) {
    final actual = it.stockActual!;
    final proyecta = aplicar && (estado == _EstadoCant.ok ||
                                 estado == _EstadoCant.menor);
    if (!proyecta) {
      return Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Text('Stock actual: ${_numero(actual)} ${it.unidad}',
            style: const TextStyle(fontSize: 11,
                color: PolarisColors.subdued)),
      );
    }
    final nuevo = actual + cant;
    return Padding(
      padding: const EdgeInsets.only(top: 1),
      child: RichText(text: TextSpan(
        style: const TextStyle(fontSize: 11, color: PolarisColors.subdued),
        children: [
          const TextSpan(text: 'Stock: '),
          TextSpan(text: '${_numero(actual)}',
              style: const TextStyle(decoration: TextDecoration.lineThrough)),
          const TextSpan(text: '  →  '),
          TextSpan(text: '${_numero(nuevo)} ${it.unidad}',
              style: const TextStyle(color: PolarisColors.success,
                  fontWeight: FontWeight.w700)),
        ],
      )),
    );
  }

  String? _helperCantidad(ItemRecepcion it, _EstadoCant estado) {
    switch (estado) {
      case _EstadoCant.ok:      return 'Coincide con lo despachado ✓';
      case _EstadoCant.menor:   return 'Menor a lo despachado — justifica abajo';
      case _EstadoCant.mayor:   return null; // va en errorText
      case _EstadoCant.invalida:return null;
      case _EstadoCant.vacia:   return 'Máx despachado: ${_numero(it.cantidadGuia)}';
    }
  }

  String? _errorCantidad(ItemRecepcion it, _EstadoCant estado) {
    switch (estado) {
      case _EstadoCant.mayor:
        return 'No puede recibir más de ${_numero(it.cantidadGuia)} ${it.unidad}.';
      case _EstadoCant.invalida:
        return 'Ingresa una cantidad válida (> 0).';
      default: return null;
    }
  }

  Color? _colorEstado(_EstadoCant e) => switch (e) {
    _EstadoCant.ok    => PolarisColors.success,
    _EstadoCant.menor => PolarisColors.warning,
    _ => null,
  };
}

/// Estado derivado de la cantidad recibida vs la despachada.
enum _EstadoCant { ok, menor, mayor, invalida, vacia }
