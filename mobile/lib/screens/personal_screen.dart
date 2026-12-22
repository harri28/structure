import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_drawer.dart';

/// Pantalla de personal del proyecto. Muestra la lista de trabajadores
/// activos y permite marcar la asistencia del día con un chip tappable:
/// P (presente), F (falta), T (tardanza), PM (permiso), D (descanso), FE
/// (feriado). Upsert por (trabajador, fecha) — tap de nuevo cambia el estado.
class PersonalScreen extends StatefulWidget {
  final Proyecto proyecto;
  const PersonalScreen({super.key, required this.proyecto});

  @override
  State<PersonalScreen> createState() => _PersonalScreenState();
}

class _PersonalScreenState extends State<PersonalScreen> {
  DateTime _fecha = DateTime.now();
  List<Trabajador> _trabajadores = [];
  Map<int, String> _asistenciaPorTrab = {}; // trabajador_id → estado
  bool _cargando = true;
  String? _error;
  final Set<int> _guardandoIds = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final f = DateFormat('yyyy-MM-dd').format(_fecha);
      final results = await Future.wait([
        ApiService.listarTrabajadores(widget.proyecto.id),
        ApiService.asistenciasDelDia(widget.proyecto.id, fecha: f),
      ]);
      final trabs = results[0] as List<Trabajador>;
      final mapa  = results[1] as Map<String, dynamic>;
      final asists = (mapa['asistencias'] as List).cast<Asistencia>();
      if (!mounted) return;
      setState(() {
        _trabajadores = trabs;
        _asistenciaPorTrab = { for (final a in asists) a.trabajadorId: a.estado };
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _cargando = false);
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
    if (f != null) {
      setState(() => _fecha = f);
      _cargar();
    }
  }

  Future<void> _marcar(Trabajador t, String estado) async {
    setState(() => _guardandoIds.add(t.id));
    try {
      await ApiService.marcarAsistencia(
        proyectoId:   widget.proyecto.id,
        trabajadorId: t.id,
        fecha:        DateFormat('yyyy-MM-dd').format(_fecha),
        estado:       estado,
      );
      if (!mounted) return;
      setState(() => _asistenciaPorTrab[t.id] = estado);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString()), backgroundColor: Colors.red,
      ));
    } finally {
      if (mounted) setState(() => _guardandoIds.remove(t.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      bottomNavigationBar: AppBottomNav(
        proyecto: widget.proyecto, activo: TabActivo.cuadrilla),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Personal', style: TextStyle(fontSize: 16)),
            Text(widget.proyecto.nombre,
                style: const TextStyle(fontSize: 11, color: Colors.white70)),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _cargar),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: InkWell(
              onTap: _elegirFecha,
              child: Container(
                height: 38, padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(children: [
                  const Icon(Icons.calendar_today, color: Colors.white, size: 16),
                  const SizedBox(width: 10),
                  Text('Asistencia del ${DateFormat('dd/MM/yyyy').format(_fecha)}',
                      style: const TextStyle(color: Colors.white, fontSize: 13)),
                  const Spacer(),
                  const Icon(Icons.edit_calendar, color: Colors.white70, size: 16),
                ]),
              ),
            ),
          ),
        ),
      ),
      body: _cargando && _trabajadores.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(padding: const EdgeInsets.all(24),
                  child: Text('Error: $_error'))
              : _trabajadores.isEmpty
                  ? const Center(child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Text(
                        'Este proyecto no tiene trabajadores activos.',
                        textAlign: TextAlign.center,
                      ),
                    ))
                  : RefreshIndicator(
                      onRefresh: _cargar,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: _trabajadores.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (_, i) {
                          final t = _trabajadores[i];
                          final estado = _asistenciaPorTrab[t.id];
                          return _TrabajadorCard(
                            trab:        t,
                            estadoActual: estado,
                            guardando:   _guardandoIds.contains(t.id),
                            onMarcar:    (e) => _marcar(t, e),
                          );
                        },
                      ),
                    ),
    );
  }
}

const _ESTADOS = <String, _EstadoCfg>{
  'P':  _EstadoCfg('P',  'Presente', Colors.green),
  'F':  _EstadoCfg('F',  'Falta',    Colors.red),
  'T':  _EstadoCfg('T',  'Tardanza', Colors.amber),
  'PM': _EstadoCfg('PM', 'Permiso',  Colors.blue),
  'D':  _EstadoCfg('D',  'Descanso', Colors.grey),
  'FE': _EstadoCfg('FE', 'Feriado',  Colors.purple),
};

class _EstadoCfg {
  final String letra;
  final String nombre;
  final Color  color;
  const _EstadoCfg(this.letra, this.nombre, this.color);
}

class _TrabajadorCard extends StatelessWidget {
  final Trabajador trab;
  final String? estadoActual;
  final bool guardando;
  final void Function(String) onMarcar;
  const _TrabajadorCard({
    required this.trab, required this.estadoActual,
    required this.guardando, required this.onMarcar,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: estadoActual != null
                    ? _ESTADOS[estadoActual]!.color
                    : Colors.grey.shade400,
                child: Text(estadoActual ?? '—',
                    style: const TextStyle(color: Colors.white,
                        fontSize: 11, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 10),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(trab.nombreCompleto,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  Text(
                    [if (trab.cargo.isNotEmpty) trab.cargo,
                     if (trab.dni.isNotEmpty) 'DNI ${trab.dni}'].join(' · '),
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              )),
              if (guardando)
                const SizedBox(width: 16, height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2)),
            ]),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6, runSpacing: 6,
              children: [
                for (final cfg in _ESTADOS.values)
                  _ChipEstado(
                    cfg: cfg,
                    activo: estadoActual == cfg.letra,
                    onTap: guardando ? null : () => onMarcar(cfg.letra),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipEstado extends StatelessWidget {
  final _EstadoCfg cfg;
  final bool activo;
  final VoidCallback? onTap;
  const _ChipEstado({required this.cfg, required this.activo, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color:  activo ? cfg.color : Colors.transparent,
          border: Border.all(color: cfg.color),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text('${cfg.letra} · ${cfg.nombre}',
            style: TextStyle(
                fontSize: 11,
                color: activo ? Colors.white : cfg.color,
                fontWeight: FontWeight.w600)),
      ),
    );
  }
}
