import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_drawer.dart';

/// Lista paginada del log de actividad del sistema (`RegistroAccion`).
/// Carga más al final con scroll infinito.
class ActividadScreen extends StatefulWidget {
  final Proyecto proyecto;
  const ActividadScreen({super.key, required this.proyecto});

  @override
  State<ActividadScreen> createState() => _ActividadScreenState();
}

class _ActividadScreenState extends State<ActividadScreen> {
  final _items = <RegistroActividad>[];
  final _scroll = ScrollController();
  int  _page = 1;
  bool _cargando = false;
  bool _hayMas   = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargarMas();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 200) {
        _cargarMas();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _cargarMas() async {
    if (_cargando || !_hayMas) return;
    setState(() { _cargando = true; _error = null; });
    try {
      final lote = await ApiService.listarActividad(page: _page);
      if (!mounted) return;
      setState(() {
        _items.addAll(lote);
        _hayMas = lote.isNotEmpty;
        if (lote.isNotEmpty) _page += 1;
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _items.clear();
      _page = 1;
      _hayMas = true;
    });
    await _cargarMas();
  }

  Color _color(String accion) {
    switch (accion) {
      case 'CREAR':   return Colors.green;
      case 'EDITAR':  return Colors.blue;
      case 'ELIMINAR':return Colors.red;
      case 'APROBAR': return Colors.teal;
      case 'LOGIN':   return Colors.indigo;
      default:        return Colors.grey;
    }
  }

  String _fechaFmt(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      return DateFormat('dd/MM HH:mm').format(dt);
    } catch (_) {
      return iso;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Registro de actividad', style: TextStyle(fontSize: 16)),
      ),
      body: _items.isEmpty && _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _items.isEmpty
              ? Padding(padding: const EdgeInsets.all(24),
                  child: Text('Error: $_error'))
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView.separated(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: _items.length + (_cargando ? 1 : 0),
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (_, i) {
                      if (i >= _items.length) {
                        return const Center(child: Padding(
                          padding: EdgeInsets.all(16),
                          child: CircularProgressIndicator(),
                        ));
                      }
                      final r = _items[i];
                      final c = _color(r.accion);
                      return Card(
                        child: ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            backgroundColor: c.withValues(alpha: 0.15),
                            child: Text(r.accion.isNotEmpty ? r.accion[0] : '?',
                                style: TextStyle(color: c, fontSize: 13, fontWeight: FontWeight.bold)),
                          ),
                          title: Text(r.descripcion,
                              style: const TextStyle(fontSize: 12.5)),
                          subtitle: Text(
                            '${r.usuario} · ${r.modulo} · ${_fechaFmt(r.fecha)}',
                            style: const TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
