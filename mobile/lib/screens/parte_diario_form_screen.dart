import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import '../services/api_service.dart';

/// Formulario de nuevo parte diario (RegistroMaquinaria).
///
/// El backend auto-asigna N° de parte y N° de turno al guardar, y valida que
/// el horómetro no retroceda respecto al último turno de la misma máquina.
class ParteDiarioFormScreen extends StatefulWidget {
  final Proyecto   proyecto;
  final Maquinaria maquinaria;

  const ParteDiarioFormScreen({
    super.key, required this.proyecto, required this.maquinaria,
  });

  @override
  State<ParteDiarioFormScreen> createState() => _ParteDiarioFormScreenState();
}

class _ParteDiarioFormScreenState extends State<ParteDiarioFormScreen> {
  final _horaInicio  = TextEditingController();
  final _horaFin     = TextEditingController();
  final _operador    = TextEditingController();
  final _combustible = TextEditingController();
  final _observ      = TextEditingController();

  DateTime _fecha = DateTime.now();
  bool     _guardando = false;
  String?  _error;
  String?  _horasCalc;  // vista previa del cálculo

  // Datos para validación cliente: horómetro final del turno anterior.
  String? _horaFinUltimo;
  int?    _siguienteTurno;

  @override
  void initState() {
    super.initState();
    _operador.text = widget.maquinaria.operador;
    _cargarUltimoTurno();
  }

  Future<void> _cargarUltimoTurno() async {
    try {
      final lista = await ApiService.listarPartesMaquinaria(
        widget.proyecto.id,
        maquinariaId: widget.maquinaria.id,
      );
      if (!mounted) return;
      if (lista.isNotEmpty) {
        final ultimo = lista.first; // ordenado desc en backend
        setState(() {
          _horaFinUltimo  = ultimo.horaFin;
          _siguienteTurno = (ultimo.numeroTurno ?? 0) + 1;
          if (_horaFinUltimo != null) _horaInicio.text = _horaFinUltimo!;
        });
      } else {
        setState(() => _siguienteTurno = 1);
      }
    } catch (_) {
      // Silencioso: si falla la precarga, el backend validará al guardar.
    }
  }

  void _recalcularHoras() {
    final ini = double.tryParse(_horaInicio.text.trim());
    final fin = double.tryParse(_horaFin.text.trim());
    if (ini != null && fin != null && fin >= ini) {
      setState(() => _horasCalc = (fin - ini).toStringAsFixed(2));
    } else {
      setState(() => _horasCalc = null);
    }
  }

  Future<void> _elegirFecha() async {
    final hoy = DateTime.now();
    final f = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime(hoy.year - 1),
      lastDate: DateTime(hoy.year + 1),
    );
    if (f != null) setState(() => _fecha = f);
  }

  Future<void> _guardar() async {
    final ini = double.tryParse(_horaInicio.text.trim());
    final fin = double.tryParse(_horaFin.text.trim());
    if (ini == null || fin == null) {
      setState(() => _error = 'Completa el horómetro inicial y final.');
      return;
    }
    if (fin < ini) {
      setState(() => _error = 'El horómetro final no puede ser menor al inicial.');
      return;
    }
    if (_horaFinUltimo != null) {
      final ult = double.tryParse(_horaFinUltimo!);
      if (ult != null && ini < ult) {
        setState(() => _error =
            'El horómetro inicial ($ini) no puede ser menor que el final del '
            'turno anterior ($ult). El horómetro de una máquina nunca retrocede.');
        return;
      }
    }

    setState(() { _guardando = true; _error = null; });
    try {
      final res = await ApiService.crearParteMaquinariaOffline(
        proyectoId:    widget.proyecto.id,
        clientUuid:    const Uuid().v4(),
        maquinariaId:  widget.maquinaria.id,
        fecha:         DateFormat('yyyy-MM-dd').format(_fecha),
        horaInicio:    _horaInicio.text.trim(),
        horaFin:       _horaFin.text.trim(),
        operador:      _operador.text.trim(),
        combustible:   _combustible.text.trim().isEmpty ? null : _combustible.text.trim(),
        observacion:   _observ.text.trim(),
      );
      if (!mounted) return;
      if (res == ResultadoSync.encolado) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Sin conexión — turno guardado en cola.'),
          backgroundColor: Colors.orange,
        ));
      }
      Navigator.pop(context, true);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tituloTurno = _siguienteTurno != null
        ? 'Turno $_siguienteTurno'
        : 'Nuevo turno';
    return Scaffold(
      appBar: AppBar(title: Text('$tituloTurno — ${widget.maquinaria.codigo}')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.precision_manufacturing, color: Color(0xFF2563eb)),
              title: Text(widget.maquinaria.titulo,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              subtitle: widget.maquinaria.placa.isNotEmpty
                  ? Text('Placa ${widget.maquinaria.placa}',
                      style: const TextStyle(fontSize: 11))
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                InkWell(
                  onTap: _elegirFecha,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Fecha', border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.calendar_today, size: 18),
                    ),
                    child: Text(DateFormat('dd/MM/yyyy').format(_fecha)),
                  ),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: TextField(
                    controller: _horaInicio,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => _recalcularHoras(),
                    decoration: InputDecoration(
                      labelText: 'Horómetro inicial',
                      helperText: _horaFinUltimo != null
                          ? 'Anterior: $_horaFinUltimo'
                          : null,
                      border: const OutlineInputBorder(),
                    ),
                  )),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(
                    controller: _horaFin,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => _recalcularHoras(),
                    decoration: const InputDecoration(
                      labelText: 'Horómetro final',
                      border: OutlineInputBorder(),
                    ),
                  )),
                ]),
                const SizedBox(height: 8),
                if (_horasCalc != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text('Horas: $_horasCalc',
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600,
                            color: Color(0xFF2563eb))),
                  ),
                const SizedBox(height: 12),
                TextField(
                  controller: _operador,
                  decoration: const InputDecoration(
                    labelText: 'Operador',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _combustible,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Combustible (gal) — opcional',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _observ,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Observación — opcional',
                    border: OutlineInputBorder(),
                  ),
                ),
              ]),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                border: Border.all(color: Colors.red.shade200),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _guardando ? null : _guardar,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: _guardando
                  ? const SizedBox(
                      height: 18, width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Guardar turno', style: TextStyle(fontSize: 15)),
            ),
          ),
        ],
      ),
    );
  }
}
