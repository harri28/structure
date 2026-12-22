import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_drawer.dart';

/// Formulario de proyecto. Dos modos:
///   • **Editar** (`existente` no nulo): precarga los campos y PATCH al guardar.
///   • **Crear**  (`existente` nulo): POST al guardar.
///
/// Los campos se corresponden 1:1 con el modelo `Proyecto` del backend.
class ProyectoFormScreen extends StatefulWidget {
  final Proyecto? drawerProyecto; // para el drawer: proyecto activo (puede ser el mismo que editamos)
  final int?      editarProyectoId;

  const ProyectoFormScreen({
    super.key, this.drawerProyecto, this.editarProyectoId,
  });

  @override
  State<ProyectoFormScreen> createState() => _ProyectoFormScreenState();
}

class _ProyectoFormScreenState extends State<ProyectoFormScreen> {
  final _codigo       = TextEditingController();
  final _nombre       = TextEditingController();
  final _empresaEjec  = TextEditingController();
  final _cliente      = TextEditingController();
  final _ubicacion    = TextEditingController();
  final _sector       = TextEditingController();
  final _responsable  = TextEditingController();
  final _cargoResp    = TextEditingController();
  final _plazoDias    = TextEditingController();
  final _descripcion  = TextEditingController();
  DateTime? _fechaInicio;
  DateTime? _fechaFin;
  String _estado = 'FORMULACION';

  late Future<void> _cargado;
  bool _guardando = false;

  static const _estados = {
    'FORMULACION': 'En Formulación',
    'EJECUCION':   'En Ejecución',
    'PAUSADO':     'Pausado',
    'TERMINADO':   'Terminado',
    'LIQUIDADO':   'Liquidado',
  };

  bool get _esEdicion => widget.editarProyectoId != null;

  @override
  void initState() {
    super.initState();
    _cargado = _cargar();
  }

  Future<void> _cargar() async {
    if (!_esEdicion) return;
    final data = await ApiService.detalleProyecto(widget.editarProyectoId!);
    _codigo.text       = data['codigo'] ?? '';
    _nombre.text       = data['nombre'] ?? '';
    _empresaEjec.text  = data['empresa_ejecutora'] ?? '';
    _cliente.text      = data['cliente'] ?? '';
    _ubicacion.text    = data['ubicacion'] ?? '';
    _sector.text       = data['sector'] ?? '';
    _responsable.text  = data['responsable'] ?? '';
    _cargoResp.text    = data['cargo_responsable'] ?? '';
    _plazoDias.text    = data['plazo_dias']?.toString() ?? '';
    _descripcion.text  = data['descripcion'] ?? '';
    _estado = (data['estado'] as String?) ?? 'FORMULACION';
    _fechaInicio = _parse(data['fecha_inicio']);
    _fechaFin    = _parse(data['fecha_fin']);
  }

  DateTime? _parse(dynamic s) {
    if (s == null || s.toString().isEmpty) return null;
    try { return DateTime.parse(s); } catch (_) { return null; }
  }

  Future<void> _elegirFecha(DateTime? inicial, void Function(DateTime) set) async {
    final hoy = DateTime.now();
    final f = await showDatePicker(
      context: context,
      initialDate: inicial ?? hoy,
      firstDate:   DateTime(hoy.year - 10),
      lastDate:    DateTime(hoy.year + 10),
    );
    if (f != null) setState(() => set(f));
  }

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    try {
      final payload = <String, dynamic>{
        'codigo':            _codigo.text.trim(),
        'nombre':            _nombre.text.trim(),
        'empresa_ejecutora': _empresaEjec.text.trim(),
        'cliente':           _cliente.text.trim(),
        'ubicacion':         _ubicacion.text.trim(),
        'sector':            _sector.text.trim(),
        'responsable':       _responsable.text.trim(),
        'cargo_responsable': _cargoResp.text.trim(),
        'estado':            _estado,
        'descripcion':       _descripcion.text.trim(),
      };
      if (_plazoDias.text.trim().isNotEmpty) {
        payload['plazo_dias'] = int.tryParse(_plazoDias.text.trim());
      }
      if (_fechaInicio != null) {
        payload['fecha_inicio'] = DateFormat('yyyy-MM-dd').format(_fechaInicio!);
      }
      if (_fechaFin != null) {
        payload['fecha_fin'] = DateFormat('yyyy-MM-dd').format(_fechaFin!);
      }
      if (_esEdicion) {
        await ApiService.editarProyecto(widget.editarProyectoId!, payload);
      } else {
        await ApiService.crearProyecto(payload);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_esEdicion ? 'Proyecto actualizado.' : 'Proyecto creado.'),
        backgroundColor: Colors.green,
      ));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString()), backgroundColor: Colors.red,
      ));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final titulo = _esEdicion ? 'Configurar Proyecto' : 'Nuevo Proyecto';
    return Scaffold(
      drawer: widget.drawerProyecto != null
          ? AppDrawer(proyecto: widget.drawerProyecto!) : null,
      appBar: AppBar(title: Text(titulo)),
      body: FutureBuilder<void>(
        future: _cargado,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(padding: const EdgeInsets.all(24),
                child: Text('Error: ${snap.error}',
                    style: const TextStyle(color: PolarisColors.critical)));
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              _seccion('Identificación', BootstrapIcons.hash, [
                Row(children: [
                  Expanded(flex: 2, child: _campo('Código', _codigo)),
                  const SizedBox(width: 10),
                  Expanded(flex: 3, child: _dropdownEstado()),
                ]),
                _campo('Nombre del proyecto', _nombre),
                _campo('Sector', _sector),
              ]),
              const SizedBox(height: 14),
              _seccion('Partes', BootstrapIcons.building, [
                _campo('Empresa ejecutora', _empresaEjec),
                _campo('Cliente', _cliente),
                _campo('Ubicación', _ubicacion),
              ]),
              const SizedBox(height: 14),
              _seccion('Responsable', BootstrapIcons.person_badge, [
                _campo('Responsable', _responsable),
                _campo('Cargo del responsable', _cargoResp),
              ]),
              const SizedBox(height: 14),
              _seccion('Plazos', BootstrapIcons.calendar3, [
                Row(children: [
                  Expanded(child: _fecha('Fecha inicio', _fechaInicio,
                      (f) => _fechaInicio = f)),
                  const SizedBox(width: 10),
                  Expanded(child: _fecha('Fecha fin', _fechaFin,
                      (f) => _fechaFin = f)),
                ]),
                _campo('Plazo (días)', _plazoDias,
                    keyboard: TextInputType.number),
              ]),
              const SizedBox(height: 14),
              _seccion('Notas', BootstrapIcons.card_text, [
                TextField(
                  controller: _descripcion,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Descripción',
                    hintText: 'Detalles o notas del proyecto',
                  ),
                ),
              ]),
              const SizedBox(height: 22),
              FilledButton(
                onPressed: _guardando ? null : _guardar,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: _guardando
                      ? const SizedBox(height: 18, width: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : Text(_esEdicion ? 'Guardar cambios' : 'Crear proyecto',
                          style: const TextStyle(fontSize: 14)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ── Building blocks ───────────────────────────────────────────────────

  Widget _seccion(String titulo, IconData icono, List<Widget> hijos) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(icono, size: 14, color: PolarisColors.subdued),
            const SizedBox(width: 8),
            Text(titulo,
                style: const TextStyle(fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: PolarisColors.text)),
          ]),
          const SizedBox(height: 10),
          ...hijos,
        ],
      ),
    );
  }

  Widget _campo(String label, TextEditingController c,
      {TextInputType? keyboard}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c, keyboardType: keyboard,
        decoration: InputDecoration(labelText: label),
      ),
    );
  }

  Widget _dropdownEstado() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DropdownButtonFormField<String>(
        initialValue: _estado,
        decoration: const InputDecoration(labelText: 'Estado'),
        items: _estados.entries.map((e) =>
            DropdownMenuItem(value: e.key, child: Text(e.value,
                style: const TextStyle(fontSize: 13)))).toList(),
        onChanged: (v) => setState(() => _estado = v ?? 'FORMULACION'),
      ),
    );
  }

  Widget _fecha(String label, DateTime? value, void Function(DateTime) set) {
    return InkWell(
      onTap: () => _elegirFecha(value, set),
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(BootstrapIcons.calendar3,
              size: 14, color: PolarisColors.subdued),
        ),
        child: Text(
          value == null ? '—' : DateFormat('dd/MM/yyyy').format(value),
          style: const TextStyle(fontSize: 13.5,
              color: PolarisColors.text, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }
}
