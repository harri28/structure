import 'dart:async';

import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_drawer.dart';

/// Catálogo global de proveedores — CRUD completo + lookup SUNAT.
class ProveedoresScreen extends StatefulWidget {
  final Proyecto proyecto;
  const ProveedoresScreen({super.key, required this.proyecto});

  @override
  State<ProveedoresScreen> createState() => _ProveedoresScreenState();
}

class _ProveedoresScreenState extends State<ProveedoresScreen> {
  late Future<List<Proveedor>> _future;
  final _buscar = TextEditingController();
  String _query  = '';
  String _estado = ''; // '' | activos | inactivos
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _future = ApiService.listarProveedores();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.listarProveedores(query: _query, estado: _estado);
    });
    await _future;
  }

  void _onQuery(String v) {
    _query = v;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _recargar);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Proveedores'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(BootstrapIcons.filter, size: 16),
            onSelected: (v) { setState(() => _estado = v); _recargar(); },
            itemBuilder: (_) => const [
              PopupMenuItem(value: '',          child: Text('Todos')),
              PopupMenuItem(value: 'activos',   child: Text('Activos')),
              PopupMenuItem(value: 'inactivos', child: Text('Inactivos')),
            ],
          ),
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _nuevo,
        icon: const Icon(BootstrapIcons.plus_lg, size: 16),
        label: const Text('Nuevo'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: TextField(
            controller: _buscar,
            onChanged: _onQuery,
            decoration: InputDecoration(
              hintText: 'Buscar por razón social, RUC o nombre comercial',
              prefixIcon: const Icon(BootstrapIcons.search, size: 14),
              prefixIconConstraints:
                  const BoxConstraints(minWidth: 40, minHeight: 20),
              isDense: true,
              suffixIcon: _query.isEmpty ? null : IconButton(
                icon: const Icon(BootstrapIcons.x, size: 14),
                onPressed: () {
                  _buscar.clear();
                  _query = '';
                  _recargar();
                },
              ),
            ),
          ),
        ),
        Expanded(child: RefreshIndicator(
          onRefresh: _recargar,
          child: FutureBuilder<List<Proveedor>>(
            future: _future,
            builder: (context, snap) {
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
              final provs = snap.data ?? const <Proveedor>[];
              if (provs.isEmpty) return _vacio();
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                itemCount: provs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (_, i) => _tarjeta(provs[i]),
              );
            },
          ),
        )),
      ]),
    );
  }

  Future<void> _nuevo() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ProveedorFormSheet(),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Proveedor creado.'),
        backgroundColor: PolarisColors.success,
        behavior: SnackBarBehavior.floating,
      ));
      _recargar();
    }
  }

  Future<void> _editar(Proveedor p) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ProveedorFormSheet(proveedor: p),
    );
    if (ok == true && mounted) _recargar();
  }

  Future<void> _toggle(Proveedor p) async {
    try {
      final activoNuevo = await ApiService.toggleProveedor(p.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(activoNuevo ? 'Proveedor activado.' : 'Proveedor desactivado.'),
        backgroundColor: PolarisColors.success,
        behavior: SnackBarBehavior.floating,
      ));
      _recargar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Error: $e'),
        backgroundColor: PolarisColors.critical,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  Future<void> _eliminar(Proveedor p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title:   const Text('Eliminar proveedor'),
        content: Text('¿Eliminar definitivamente "${p.razonSocial}"?\n\n'
            'Si tiene OC o cotizaciones asociadas, la eliminación puede fallar.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: PolarisColors.critical),
            onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService.eliminarProveedor(p.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Proveedor eliminado.'),
        backgroundColor: PolarisColors.success,
        behavior: SnackBarBehavior.floating,
      ));
      _recargar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Error: $e'),
        backgroundColor: PolarisColors.critical,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  Widget _tarjeta(Proveedor p) {
    final accent = colorPrimarioNotifier.value;
    return Material(
      color: PolarisColors.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => ProveedorDetailScreen(
            proyecto: widget.proyecto, proveedorId: p.id,
          ),
        )).then((_) => _recargar()),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: PolarisColors.divider),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(children: [
            Container(width: 40, height: 40,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(BootstrapIcons.building, size: 18, color: accent),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Text(p.razonSocial,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: PolarisColors.text))),
                  if (!p.activo)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: PolarisColors.subtle,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text('Inactivo',
                          style: TextStyle(fontSize: 9,
                              color: PolarisColors.subdued,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3)),
                    ),
                ]),
                const SizedBox(height: 3),
                Row(children: [
                  const Icon(BootstrapIcons.credit_card_2_front,
                      size: 11, color: PolarisColors.subdued),
                  const SizedBox(width: 4),
                  Text(p.ruc.isEmpty ? '—' : p.ruc,
                      style: const TextStyle(fontSize: 11,
                          color: PolarisColors.subdued,
                          fontFamily: 'monospace')),
                  if (p.telefono.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    const Icon(BootstrapIcons.telephone,
                        size: 11, color: PolarisColors.subdued),
                    const SizedBox(width: 4),
                    Text(p.telefono,
                        style: const TextStyle(fontSize: 11,
                            color: PolarisColors.subdued)),
                  ],
                ]),
              ],
            )),
            const SizedBox(width: 6),
            PopupMenuButton<String>(
              icon: const Icon(BootstrapIcons.three_dots_vertical,
                  size: 14, color: PolarisColors.subdued),
              tooltip: 'Acciones',
              onSelected: (v) {
                if      (v == 'editar')   _editar(p);
                else if (v == 'toggle')   _toggle(p);
                else if (v == 'eliminar') _eliminar(p);
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'editar',
                    child: ListTile(leading: Icon(BootstrapIcons.pencil, size: 14),
                        title: Text('Editar'), dense: true)),
                PopupMenuItem(value: 'toggle',
                    child: ListTile(
                      leading: Icon(p.activo
                          ? BootstrapIcons.slash_circle
                          : BootstrapIcons.check_circle, size: 14),
                      title: Text(p.activo ? 'Desactivar' : 'Activar'),
                      dense: true,
                    )),
                const PopupMenuItem(value: 'eliminar',
                    child: ListTile(leading: Icon(BootstrapIcons.trash,
                        size: 14, color: PolarisColors.critical),
                        title: Text('Eliminar',
                            style: TextStyle(color: PolarisColors.critical)),
                        dense: true)),
              ],
            ),
          ]),
        ),
      ),
    );
  }

  Widget _vacio() => ListView(children: [Padding(
    padding: const EdgeInsets.all(40),
    child: Column(children: [
      Container(width: 72, height: 72,
        decoration: BoxDecoration(
          color: PolarisColors.subtle, shape: BoxShape.circle,
          border: Border.all(color: PolarisColors.divider),
        ),
        child: const Icon(BootstrapIcons.building,
            size: 28, color: PolarisColors.subdued),
      ),
      const SizedBox(height: 14),
      Text(
        _query.isEmpty
            ? 'No hay proveedores registrados.'
            : 'Sin resultados para "$_query".',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: PolarisColors.subdued),
      ),
    ]),
  )]);
}

// ─── Detalle de proveedor ────────────────────────────────────────────────

class ProveedorDetailScreen extends StatefulWidget {
  final Proyecto proyecto;
  final int      proveedorId;
  const ProveedorDetailScreen({
    super.key, required this.proyecto, required this.proveedorId,
  });

  @override
  State<ProveedorDetailScreen> createState() => _ProveedorDetailScreenState();
}

class _ProveedorDetailScreenState extends State<ProveedorDetailScreen> {
  late Future<Proveedor> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.detalleProveedor(widget.proveedorId);
  }

  void _recargar() => setState(() {
        _future = ApiService.detalleProveedor(widget.proveedorId);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Proveedor'),
        actions: [
          FutureBuilder<Proveedor>(
            future: _future,
            builder: (_, snap) {
              if (!snap.hasData) return const SizedBox.shrink();
              return IconButton(
                icon: const Icon(BootstrapIcons.pencil, size: 15),
                tooltip: 'Editar',
                onPressed: () async {
                  final ok = await showModalBottomSheet<bool>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => ProveedorFormSheet(proveedor: snap.data),
                  );
                  if (ok == true) _recargar();
                },
              );
            },
          ),
        ],
      ),
      body: FutureBuilder<Proveedor>(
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
          final p = snap.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              _hero(p),
              const SizedBox(height: 14),
              _seccionGeneral(p),
              const SizedBox(height: 14),
              _seccionContacto(p),
              const SizedBox(height: 14),
              _seccionSunat(p),
            ],
          );
        },
      ),
    );
  }

  Widget _hero(Proveedor p) {
    final accent = colorPrimarioNotifier.value;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(children: [
        Container(width: 64, height: 64,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Icon(BootstrapIcons.building, size: 30, color: accent),
        ),
        const SizedBox(height: 12),
        Text(p.razonSocial,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15,
                fontWeight: FontWeight.w700,
                color: PolarisColors.text)),
        if (p.nombreComercial.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(p.nombreComercial,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11.5,
                  color: PolarisColors.subdued,
                  fontStyle: FontStyle.italic)),
        ],
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: (p.activo ? PolarisColors.success : PolarisColors.subdued)
                .withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(p.activo ? 'Activo' : 'Inactivo',
              style: TextStyle(fontSize: 10, letterSpacing: 0.3,
                  fontWeight: FontWeight.w700,
                  color: p.activo
                      ? PolarisColors.success : PolarisColors.subdued)),
        ),
      ]),
    );
  }

  Widget _seccionGeneral(Proveedor p) => _card(
    titulo: 'Identificación', icono: BootstrapIcons.credit_card_2_front,
    hijos: [
      _row('RUC / DNI', p.ruc.isEmpty ? '—' : p.ruc),
      _row('RAZÓN SOCIAL', p.razonSocial),
      if (p.nombreComercial.isNotEmpty)
        _row('NOMBRE COMERCIAL', p.nombreComercial),
    ],
  );

  Widget _seccionContacto(Proveedor p) => _card(
    titulo: 'Contacto', icono: BootstrapIcons.envelope,
    hijos: [
      _row('TELÉFONO',    p.telefono.isEmpty    ? '—' : p.telefono),
      _row('E-MAIL',      p.email.isEmpty       ? '—' : p.email),
      _row('CONTACTO',    p.personaContacto.isEmpty ? '—' : p.personaContacto),
      _row('DIRECCIÓN',   p.direccion.isEmpty   ? '—' : p.direccion),
      if (p.referencia.isNotEmpty)
        _row('REFERENCIA',p.referencia),
    ],
  );

  Widget _seccionSunat(Proveedor p) {
    final tieneAlgo = p.estadoSunat.isNotEmpty || p.condicionSunat.isNotEmpty ||
                      p.tipoContribuyente.isNotEmpty ||
                      p.fechaInicioActividades.isNotEmpty;
    if (!tieneAlgo) return const SizedBox.shrink();
    return _card(
      titulo: 'SUNAT', icono: BootstrapIcons.shield_check,
      hijos: [
        if (p.estadoSunat.isNotEmpty)
          _row('ESTADO', p.estadoSunat),
        if (p.condicionSunat.isNotEmpty)
          _row('CONDICIÓN', p.condicionSunat),
        if (p.tipoContribuyente.isNotEmpty)
          _row('TIPO', p.tipoContribuyente),
        if (p.fechaInicioActividades.isNotEmpty)
          _row('INICIO ACT.', p.fechaInicioActividades),
      ],
    );
  }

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

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 125,
        child: Text(label,
            style: const TextStyle(fontSize: 10, letterSpacing: 0.3,
                color: PolarisColors.subdued,
                fontWeight: FontWeight.w600)),
      ),
      Expanded(child: Text(value,
          style: const TextStyle(fontSize: 12.5,
              color: PolarisColors.text,
              fontWeight: FontWeight.w500))),
    ]),
  );
}

// ─── Form sheet: nuevo / editar proveedor con lookup SUNAT ─────────────

/// Bottom sheet reusable para crear (sin [proveedor]) o editar (con [proveedor])
/// un proveedor. Incluye lookup SUNAT por RUC/DNI contra `POST /api/consulta-doc/`
/// que autollena razón social, dirección, estado/condición SUNAT y tipo.
class ProveedorFormSheet extends StatefulWidget {
  final Proveedor? proveedor;
  const ProveedorFormSheet({super.key, this.proveedor});

  @override
  State<ProveedorFormSheet> createState() => _ProveedorFormSheetState();
}

class _ProveedorFormSheetState extends State<ProveedorFormSheet> {
  final _formKey  = GlobalKey<FormState>();
  late TextEditingController _ruc, _razon, _nombreCom, _telefono, _email,
      _contacto, _direccion, _referencia;
  String _estadoSunat    = '';
  String _condicionSunat = '';
  String _tipoContrib    = '';
  String _fechaInicio    = '';
  bool   _buscandoSunat  = false;
  bool   _guardando      = false;

  bool get _esEdicion => widget.proveedor != null;

  @override
  void initState() {
    super.initState();
    final p = widget.proveedor;
    _ruc        = TextEditingController(text: p?.ruc ?? '');
    _razon      = TextEditingController(text: p?.razonSocial ?? '');
    _nombreCom  = TextEditingController(text: p?.nombreComercial ?? '');
    _telefono   = TextEditingController(text: p?.telefono ?? '');
    _email      = TextEditingController(text: p?.email ?? '');
    _contacto   = TextEditingController(text: p?.personaContacto ?? '');
    _direccion  = TextEditingController(text: p?.direccion ?? '');
    _referencia = TextEditingController(text: p?.referencia ?? '');
    _estadoSunat    = p?.estadoSunat ?? '';
    _condicionSunat = p?.condicionSunat ?? '';
    _tipoContrib    = p?.tipoContribuyente ?? '';
    _fechaInicio    = p?.fechaInicioActividades ?? '';
  }

  @override
  void dispose() {
    for (final c in [_ruc, _razon, _nombreCom, _telefono, _email,
        _contacto, _direccion, _referencia]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _buscarSunat() async {
    final num = _ruc.text.trim();
    if (num.isEmpty) {
      _snack('Ingresa un RUC (11) o DNI (8).', error: true);
      return;
    }
    if (!(num.length == 8 || num.length == 11) || !RegExp(r'^\d+$').hasMatch(num)) {
      _snack('RUC = 11 dígitos, DNI = 8.', error: true);
      return;
    }
    setState(() => _buscandoSunat = true);
    try {
      final info = await ApiService.consultaSunat(num);
      if (!mounted) return;
      setState(() {
        _razon.text          = info.razonSocial;
        if (info.nombreComercial.isNotEmpty) _nombreCom.text = info.nombreComercial;
        if (info.direccion.isNotEmpty)       _direccion.text = info.direccion;
        _estadoSunat    = info.estadoSunat;
        _condicionSunat = info.condicionSunat;
        _tipoContrib    = info.tipoContribuyente;
        _fechaInicio    = info.fechaInicioActividades;
      });
      _snack('Datos SUNAT cargados.');
    } catch (e) {
      _snack('Error: $e', error: true);
    } finally {
      if (mounted) setState(() => _buscandoSunat = false);
    }
  }

  Future<void> _guardar() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _guardando = true);
    try {
      await ApiService.guardarProveedor(
        id:                      widget.proveedor?.id,
        ruc:                     _ruc.text.trim(),
        razonSocial:             _razon.text.trim(),
        nombreComercial:         _nombreCom.text.trim(),
        telefono:                _telefono.text.trim(),
        email:                   _email.text.trim(),
        personaContacto:         _contacto.text.trim(),
        direccion:               _direccion.text.trim(),
        referencia:              _referencia.text.trim(),
        estadoSunat:             _estadoSunat,
        condicionSunat:          _condicionSunat,
        tipoContribuyente:       _tipoContrib,
        fechaInicioActividades:  _fechaInicio,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
      _snack(_esEdicion ? 'Proveedor actualizado.' : 'Proveedor creado.');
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
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final accent = colorPrimarioNotifier.value;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: PolarisColors.bg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(child: Form(key: _formKey,
          child: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(BootstrapIcons.building, size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(child: Text(_esEdicion ? 'Editar proveedor' : 'Nuevo proveedor',
                  style: const TextStyle(fontSize: 14,
                      fontWeight: FontWeight.w800, color: PolarisColors.text))),
              IconButton(icon: const Icon(Icons.close, size: 18),
                  onPressed: () => Navigator.pop(context)),
            ]),
            const Divider(height: 14, color: PolarisColors.divider),
            // ── RUC/DNI + botón buscar ───────────────────────────────────
            Row(children: [
              Expanded(child: TextFormField(
                controller: _ruc,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'RUC / DNI',
                  hintText: '11 dígitos (RUC) u 8 (DNI)',
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                ),
                validator: (v) {
                  final s = (v ?? '').trim();
                  if (s.isEmpty) return null;
                  if (!(s.length == 8 || s.length == 11) ||
                      !RegExp(r'^\d+$').hasMatch(s)) {
                    return 'RUC = 11, DNI = 8';
                  }
                  return null;
                },
              )),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _buscandoSunat ? null : _buscarSunat,
                icon: _buscandoSunat
                    ? const SizedBox(width: 12, height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2,
                            color: Colors.white))
                    : const Icon(BootstrapIcons.search, size: 14),
                label: Text(_buscandoSunat ? 'Buscando…' : 'SUNAT'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            TextFormField(
              controller: _razon,
              decoration: const InputDecoration(
                labelText: 'Razón social *',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Requerido' : null,
            ),
            const SizedBox(height: 10),
            TextFormField(controller: _nombreCom, decoration: const InputDecoration(
                labelText: 'Nombre comercial', border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10))),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextFormField(controller: _telefono,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                      labelText: 'Teléfono', border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10)))),
              const SizedBox(width: 10),
              Expanded(child: TextFormField(controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                      labelText: 'Email', border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10)))),
            ]),
            const SizedBox(height: 10),
            TextFormField(controller: _contacto, decoration: const InputDecoration(
                labelText: 'Persona de contacto', border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10))),
            const SizedBox(height: 10),
            TextFormField(controller: _direccion, maxLines: 2, decoration: const InputDecoration(
                labelText: 'Dirección', border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10))),
            const SizedBox(height: 10),
            TextFormField(controller: _referencia, decoration: const InputDecoration(
                labelText: 'Referencia', border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10))),
            if (_estadoSunat.isNotEmpty || _condicionSunat.isNotEmpty ||
                _tipoContrib.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: PolarisColors.subtle,
                  border: Border.all(color: PolarisColors.divider),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [
                    Icon(BootstrapIcons.shield_check, size: 12,
                        color: PolarisColors.subdued),
                    SizedBox(width: 4),
                    Text('SUNAT', style: TextStyle(fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4, color: PolarisColors.subdued)),
                  ]),
                  const SizedBox(height: 6),
                  if (_estadoSunat.isNotEmpty)
                    Text('Estado: $_estadoSunat',
                        style: const TextStyle(fontSize: 11.5)),
                  if (_condicionSunat.isNotEmpty)
                    Text('Condición: $_condicionSunat',
                        style: const TextStyle(fontSize: 11.5)),
                  if (_tipoContrib.isNotEmpty)
                    Text('Tipo: $_tipoContrib',
                        style: const TextStyle(fontSize: 11.5)),
                  if (_fechaInicio.isNotEmpty)
                    Text('Inicio: $_fechaInicio',
                        style: const TextStyle(fontSize: 11.5)),
                ]),
              ),
            ],
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: OutlinedButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              )),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(
                onPressed: _guardando ? null : _guardar,
                child: Text(_guardando
                    ? 'Guardando…'
                    : (_esEdicion ? 'Actualizar' : 'Crear')),
              )),
            ]),
          ]),
        )),
      ),
    );
  }
}
