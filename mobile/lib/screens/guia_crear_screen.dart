import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_drawer.dart';
import 'guias_screen.dart';

/// Pantalla para generar una Guía de Remisión. El flujo es idéntico a la web
/// (`logistica:guia_crear_ajax`): el usuario elige una o varias Órdenes de
/// Compra disponibles (no están en guía activa), llena los datos del
/// traslado, y al confirmar se crea la guía en estado EN_TRANSITO.
class GuiaCrearScreen extends StatefulWidget {
  final Proyecto proyecto;
  const GuiaCrearScreen({super.key, required this.proyecto});

  @override
  State<GuiaCrearScreen> createState() => _GuiaCrearScreenState();
}

class _GuiaCrearScreenState extends State<GuiaCrearScreen> {
  late Future<OcsDisponiblesSnap> _future;
  final Set<int> _elegidas = <int>{};

  final _fechaTraslado = TextEditingController();
  final _origen        = TextEditingController();
  final _destino       = TextEditingController();
  final _conductor     = TextEditingController();
  final _placa         = TextEditingController();
  final _licencia      = TextEditingController();
  final _peso          = TextEditingController();
  final _obs           = TextEditingController();
  final _motivoOtro    = TextEditingController();
  String   _motivo = 'TRASLADO_OBRA';
  DateTime? _fecha;
  bool _unirDuplicados = false;
  bool _guardando = false;

  static const _motivos = <String, String>{
    'TRASLADO_OBRA':    'Traslado a obra',
    'TRASLADO_ENTRE_ESTABL': 'Entre establecimientos',
    'DEVOLUCION':       'Devolución',
    'OTRO':             'Otro',
  };

  @override
  void initState() {
    super.initState();
    _future = ApiService.ocsDisponiblesGuia(widget.proyecto.id);
    _fecha = DateTime.now();
    _fechaTraslado.text = DateFormat('yyyy-MM-dd').format(_fecha!);
  }

  Future<void> _elegirFecha() async {
    final hoy = DateTime.now();
    final f = await showDatePicker(
      context: context, initialDate: _fecha ?? hoy,
      firstDate: DateTime(hoy.year - 1), lastDate: DateTime(hoy.year + 1),
    );
    if (f == null) return;
    setState(() {
      _fecha = f;
      _fechaTraslado.text = DateFormat('yyyy-MM-dd').format(f);
    });
  }

  String? _primerError() {
    if (_elegidas.isEmpty) return 'Elegí al menos una orden de compra.';
    if (_fechaTraslado.text.isEmpty) return 'La fecha de traslado es obligatoria.';
    if (_origen.text.trim().isEmpty) return 'El punto de partida es obligatorio.';
    if (_destino.text.trim().isEmpty) return 'El punto de llegada es obligatorio.';
    if (_motivo == 'OTRO' && _motivoOtro.text.trim().isEmpty) {
      return 'Indicá el motivo si seleccionaste "Otro".';
    }
    return null;
  }

  Future<void> _guardar() async {
    final err = _primerError();
    if (err != null) {
      _snack(err, PolarisColors.critical);
      return;
    }
    setState(() => _guardando = true);
    try {
      final g = await ApiService.crearGuia(
        proyectoId:     widget.proyecto.id,
        ocsIds:         _elegidas.toList(),
        fechaTraslado:  _fechaTraslado.text,
        motivo:         _motivo,
        motivoOtro:     _motivoOtro.text.trim(),
        origen:         _origen.text.trim(),
        destino:        _destino.text.trim(),
        conductor:      _conductor.text.trim(),
        placa:          _placa.text.trim(),
        licencia:       _licencia.text.trim(),
        pesoKg:         _peso.text.trim(),
        observaciones:  _obs.text.trim(),
        unirDuplicados: _unirDuplicados,
      );
      if (!mounted) return;
      _snack('Guía ${g.numero} generada.', PolarisColors.success);
      // Vuelve a la lista y abre el detalle.
      Navigator.pop(context, true);
      Navigator.push(context, MaterialPageRoute(
        builder: (_) => GuiaDetailScreen(
          proyecto: widget.proyecto, guiaId: g.id,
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: bg),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(title: const Text('Nueva guía de remisión')),
      body: FutureBuilder<OcsDisponiblesSnap>(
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
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
            children: [
              _heroSiguiente(s.siguienteNumero),
              const SizedBox(height: 14),
              _seccionOCs(s.ocs),
              const SizedBox(height: 14),
              _seccionDatos(),
              const SizedBox(height: 14),
              _seccionVehiculo(),
              const SizedBox(height: 14),
              _seccionExtras(),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _guardando ? null : _guardar,
                icon: _guardando
                    ? const SizedBox(height: 14, width: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(BootstrapIcons.send, size: 14),
                label: Text(_guardando ? 'Generando...' : 'Generar guía'),
                style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14)),
              ),
            ],
          );
        },
      ),
    );
  }

  // ── Secciones ─────────────────────────────────────────────────────────

  Widget _heroSiguiente(String num) {
    final accent = colorPrimarioNotifier.value;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Container(width: 44, height: 44,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Icon(BootstrapIcons.truck, size: 22, color: accent),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(num.isEmpty ? 'Nueva guía' : num,
                style: const TextStyle(fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: PolarisColors.text)),
            const SizedBox(height: 2),
            const Text('N° asignado automáticamente al guardar',
                style: TextStyle(fontSize: 11,
                    color: PolarisColors.subdued)),
          ],
        )),
      ]),
    );
  }

  Widget _seccionOCs(List<OCDisponibleGuia> ocs) {
    return _card(
      titulo: 'Órdenes de compra · ${_elegidas.length}/${ocs.length} '
              'elegida${_elegidas.length == 1 ? "" : "s"}',
      icono: BootstrapIcons.cart_check,
      hijos: ocs.isEmpty
          ? [Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: PolarisColors.warning.withValues(alpha: 0.08),
                border: Border.all(
                    color: PolarisColors.warning.withValues(alpha: 0.3)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(children: [
                Icon(BootstrapIcons.info_circle,
                    size: 14, color: PolarisColors.warning),
                SizedBox(width: 8),
                Expanded(child: Text(
                  'No hay órdenes de compra disponibles para generar guía.',
                  style: TextStyle(fontSize: 12, color: PolarisColors.text),
                )),
              ]),
            )]
          : [Column(children: [
              for (final oc in ocs) ...[
                _tileOC(oc),
                if (oc != ocs.last) const Divider(height: 1),
              ],
            ])],
    );
  }

  Widget _tileOC(OCDisponibleGuia oc) {
    final elegida = _elegidas.contains(oc.id);
    final accent  = colorPrimarioNotifier.value;
    return InkWell(
      onTap: () => setState(() {
        if (elegida) {
          _elegidas.remove(oc.id);
        } else {
          _elegidas.add(oc.id);
        }
      }),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2),
            child: Container(
              width: 20, height: 20,
              decoration: BoxDecoration(
                color: elegida ? accent : Colors.transparent,
                border: Border.all(
                    color: elegida ? accent : PolarisColors.border, width: 1.5),
                borderRadius: BorderRadius.circular(4),
              ),
              alignment: Alignment.center,
              child: elegida
                  ? const Icon(BootstrapIcons.check_lg,
                      size: 12, color: Colors.white)
                  : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Text(oc.numero,
                    style: const TextStyle(fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: PolarisColors.text))),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: PolarisColors.subtle,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text('${oc.items.length} ítems',
                      style: const TextStyle(fontSize: 9.5,
                          color: PolarisColors.subdued,
                          fontWeight: FontWeight.w700)),
                ),
              ]),
              const SizedBox(height: 2),
              Text(oc.proveedor.isEmpty ? '—' : oc.proveedor,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5,
                      color: PolarisColors.text,
                      fontWeight: FontWeight.w500)),
              if (oc.proveedorRuc.isNotEmpty) ...[
                const SizedBox(height: 1),
                Text('RUC ${oc.proveedorRuc}',
                    style: const TextStyle(fontSize: 10.5,
                        color: PolarisColors.subdued,
                        fontFamily: 'monospace')),
              ],
              if (elegida && oc.items.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: PolarisColors.subtle,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final it in oc.items) Padding(
                        padding: const EdgeInsets.symmetric(vertical: 1),
                        child: Text(
                          '• ${it.descripcion} — ${it.cantidad} ${it.unidad}',
                          maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11,
                              color: PolarisColors.text),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          )),
        ]),
      ),
    );
  }

  Widget _seccionDatos() => _card(
    titulo: 'Traslado', icono: BootstrapIcons.signpost_2,
    hijos: [
      _campoFecha(),
      Row(children: [
        Expanded(flex: 2, child: _dropdownMotivo()),
        if (_motivo == 'OTRO') ...[
          const SizedBox(width: 10),
          Expanded(flex: 3, child: _campo('Motivo (otro)', _motivoOtro)),
        ],
      ]),
      _campo('Punto de partida', _origen),
      _campo('Punto de llegada', _destino),
    ],
  );

  Widget _seccionVehiculo() => _card(
    titulo: 'Vehículo y conductor', icono: BootstrapIcons.truck,
    hijos: [
      Row(children: [
        Expanded(child: _campo('Placa', _placa)),
        const SizedBox(width: 10),
        Expanded(child: _campo('Peso (kg)', _peso,
            keyboard: const TextInputType.numberWithOptions(decimal: true))),
      ]),
      _campo('Conductor', _conductor),
      _campo('N° Licencia', _licencia),
    ],
  );

  Widget _seccionExtras() => _card(
    titulo: 'Otros', icono: BootstrapIcons.card_text,
    hijos: [
      TextField(controller: _obs, maxLines: 3,
        decoration: const InputDecoration(labelText: 'Observaciones')),
      const SizedBox(height: 10),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: const Text('Unir ítems duplicados',
            style: TextStyle(fontSize: 12.5)),
        subtitle: const Text(
            'Suma cantidades de ítems repetidos entre varias OCs.',
            style: TextStyle(fontSize: 10.5,
                color: PolarisColors.subdued)),
        value: _unirDuplicados,
        onChanged: (v) => setState(() => _unirDuplicados = v),
      ),
    ],
  );

  // ── Building blocks ───────────────────────────────────────────────────

  Widget _campo(String label, TextEditingController c,
      {TextInputType? keyboard}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: c, keyboardType: keyboard,
      decoration: InputDecoration(labelText: label),
    ),
  );

  Widget _campoFecha() => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: InkWell(
      onTap: _elegirFecha,
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Fecha de traslado',
          suffixIcon: Icon(BootstrapIcons.calendar3,
              size: 14, color: PolarisColors.subdued),
        ),
        child: Text(
          _fecha == null ? '—' : DateFormat('dd/MM/yyyy').format(_fecha!),
          style: const TextStyle(fontSize: 13.5,
              color: PolarisColors.text, fontWeight: FontWeight.w500),
        ),
      ),
    ),
  );

  Widget _dropdownMotivo() => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: DropdownButtonFormField<String>(
      initialValue: _motivo,
      decoration: const InputDecoration(labelText: 'Motivo'),
      items: _motivos.entries.map((e) =>
          DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
      onChanged: (v) => setState(() => _motivo = v ?? 'TRASLADO_OBRA'),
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
