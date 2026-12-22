import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../services/storage.dart';
import '../widgets/app_drawer.dart';

/// Catálogo global de productos. Cualquier usuario autenticado puede ver,
/// solo quien tenga `puede_editar_catalogo` puede crear o editar.
class CatalogoScreen extends StatefulWidget {
  final Proyecto proyecto;
  const CatalogoScreen({super.key, required this.proyecto});

  @override
  State<CatalogoScreen> createState() => _CatalogoScreenState();
}

class _CatalogoScreenState extends State<CatalogoScreen> {
  final _buscar = TextEditingController();
  List<Producto> _productos = const [];
  bool _cargando = true;
  bool _puedeEditar = false;
  String _categoria = '';

  static const _categorias = <String, String>{
    '':            'Todas',
    'MATERIAL':    'Material',
    'EQUIPO':      'Equipo',
    'EPP':         'EPP',
    'UTIL':        'Útil',
    'HERRAMIENTA': 'Herramienta',
    'OTRO':        'Otro',
  };

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _puedeEditar = await Storage.puede('puede_editar_catalogo');
    await _recargar();
  }

  Future<void> _recargar() async {
    setState(() => _cargando = true);
    try {
      final data = await ApiService.listarProductos(
        query:     _buscar.text.trim(),
        categoria: _categoria,
      );
      if (!mounted) return;
      setState(() { _productos = data; _cargando = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString()), backgroundColor: Colors.red,
      ));
    }
  }

  Future<void> _abrirForm({Producto? existente}) async {
    final guardado = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ProductoFormSheet(existente: existente),
    );
    if (guardado == true) _recargar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Catálogo', style: TextStyle(fontSize: 16)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _recargar),
        ],
      ),
      floatingActionButton: _puedeEditar
          ? FloatingActionButton(
              onPressed: () => _abrirForm(),
              child: const Icon(Icons.add),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _buscar,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _recargar(),
                  decoration: InputDecoration(
                    hintText: 'Buscar por código o descripción',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    isDense: true,
                    border: const OutlineInputBorder(),
                    suffixIcon: _buscar.text.isEmpty ? null : IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _buscar.clear();
                        _recargar();
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: _categoria,
                items: _categorias.entries.map((e) =>
                    DropdownMenuItem(value: e.key, child: Text(e.value,
                        style: const TextStyle(fontSize: 12)))).toList(),
                onChanged: (v) {
                  setState(() => _categoria = v ?? '');
                  _recargar();
                },
              ),
            ]),
          ),
          Expanded(
            child: _cargando
                ? const Center(child: CircularProgressIndicator())
                : _productos.isEmpty
                    ? const Center(child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('No hay productos.',
                            style: TextStyle(color: Colors.grey)),
                      ))
                    : RefreshIndicator(
                        onRefresh: _recargar,
                        child: ListView.separated(
                          itemCount: _productos.length,
                          separatorBuilder: (_, __) =>
                              const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final p = _productos[i];
                            return ListTile(
                              dense: true,
                              leading: CircleAvatar(
                                backgroundColor: Colors.indigo.shade50,
                                child: Text(p.codigo.isEmpty ? '?' : p.codigo[0],
                                    style: const TextStyle(
                                        fontSize: 12, fontWeight: FontWeight.bold)),
                              ),
                              title: Text(p.descripcion,
                                  maxLines: 2, overflow: TextOverflow.ellipsis),
                              subtitle: Text('${p.codigo} · ${p.unidad} · '
                                  '${_categorias[p.categoria] ?? p.categoria}'),
                              trailing: !p.activo
                                  ? const Icon(Icons.visibility_off,
                                      size: 16, color: Colors.grey)
                                  : (_puedeEditar
                                      ? const Icon(Icons.chevron_right)
                                      : null),
                              onTap: _puedeEditar
                                  ? () => _abrirForm(existente: p)
                                  : null,
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _ProductoFormSheet extends StatefulWidget {
  final Producto? existente;
  const _ProductoFormSheet({this.existente});

  @override
  State<_ProductoFormSheet> createState() => _ProductoFormSheetState();
}

class _ProductoFormSheetState extends State<_ProductoFormSheet> {
  final _codigo = TextEditingController();
  final _descripcion = TextEditingController();
  String _categoria = 'MATERIAL';
  String _unidad    = 'UND';
  bool   _activo    = true;
  bool   _guardando = false;

  static const _categorias = ['MATERIAL','EQUIPO','EPP','UTIL','HERRAMIENTA','OTRO'];
  static const _unidades   = [
    'UND','BLS','CAJ','GAL','GL','JGO','KG','L','M2','M3','ML','PLG','MT','TN','RLL','PAR','PZA','GR','SET',
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existente;
    if (e != null) {
      _codigo.text      = e.codigo;
      _descripcion.text = e.descripcion;
      _categoria        = e.categoria;
      _unidad           = e.unidad;
      _activo           = e.activo;
    }
  }

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    try {
      if (widget.existente == null) {
        await ApiService.crearProducto(
          codigo:      _codigo.text.trim(),
          descripcion: _descripcion.text.trim(),
          categoria:   _categoria,
          unidad:      _unidad,
          activo:      _activo,
        );
      } else {
        await ApiService.editarProducto(widget.existente!.id, {
          'codigo':      _codigo.text.trim(),
          'descripcion': _descripcion.text.trim(),
          'categoria':   _categoria,
          'unidad':      _unidad,
          'activo':      _activo,
        });
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString()), backgroundColor: Colors.red,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.existente == null ? 'Nuevo producto' : 'Editar producto',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            TextField(
              controller: _codigo,
              decoration: const InputDecoration(
                labelText: 'Código', border: OutlineInputBorder(), isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _descripcion,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Descripción', border: OutlineInputBorder(), isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _categoria,
                  decoration: const InputDecoration(
                    labelText: 'Categoría', border: OutlineInputBorder(), isDense: true,
                  ),
                  items: _categorias.map((c) =>
                      DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (v) => setState(() => _categoria = v ?? 'MATERIAL'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _unidad,
                  decoration: const InputDecoration(
                    labelText: 'Unidad', border: OutlineInputBorder(), isDense: true,
                  ),
                  items: _unidades.map((u) =>
                      DropdownMenuItem(value: u, child: Text(u))).toList(),
                  onChanged: (v) => setState(() => _unidad = v ?? 'UND'),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('Activo'),
              value: _activo,
              onChanged: (v) => setState(() => _activo = v),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _guardando ? null : _guardar,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: _guardando
                    ? const SizedBox(height: 18, width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(widget.existente == null ? 'Crear' : 'Guardar cambios',
                        style: const TextStyle(fontSize: 15)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
