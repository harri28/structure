import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_drawer.dart';

/// Pantalla "Cuadrilla" del Jefe de Obra. Replica el hub de 5 tabs de la web
/// (`maquinaria:registro_lista`):
///   • Personal   — trabajadores activos + alta
///   • Cuadrilla  — frentes de trabajo + alta
///   • Asistencia — resumen mensual + registro masivo
///   • Cargos     — catálogo global de cargos (TipoPersonal)
///   • Inactivos  — trabajadores dados de baja + reactivar
///
/// Carga todo con `GET /cuadrilla-resumen/` en un solo request. El tab inicial
/// se puede fijar con [tabInicial] (0..4).
class CuadrillaScreen extends StatefulWidget {
  final Proyecto proyecto;
  final int      tabInicial;
  const CuadrillaScreen({super.key, required this.proyecto, this.tabInicial = 0});

  @override
  State<CuadrillaScreen> createState() => _CuadrillaScreenState();
}

class _CuadrillaScreenState extends State<CuadrillaScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  CuadrillaResumen? _data;
  bool   _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 5, vsync: this, initialIndex: widget.tabInicial);
    _cargar();
  }

  @override
  void dispose() { _tabs.dispose(); super.dispose(); }

  Future<void> _cargar() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final d = await ApiService.cuadrillaResumen(widget.proyecto.id);
      if (!mounted) return;
      setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _toast(String msg, {bool error = false}) {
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
      drawer: AppDrawer(proyecto: widget.proyecto),
      bottomNavigationBar: AppBottomNav(proyecto: widget.proyecto, activo: TabActivo.cuadrilla),
      appBar: AppBar(
        title: const Text('Cuadrilla'),
        bottom: TabBar(
          controller:  _tabs,
          isScrollable: true,
          labelColor:  colorPrimarioNotifier.value,
          unselectedLabelColor: PolarisColors.subdued,
          indicatorColor: colorPrimarioNotifier.value,
          labelStyle:  const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          unselectedLabelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
          tabs: const [
            Tab(icon: Icon(BootstrapIcons.person_badge, size: 16), text: 'Personal'),
            Tab(icon: Icon(BootstrapIcons.people_fill,  size: 16), text: 'Cuadrilla'),
            Tab(icon: Icon(BootstrapIcons.calendar_check, size: 16), text: 'Asistencia'),
            Tab(icon: Icon(BootstrapIcons.briefcase,    size: 16), text: 'Cargos'),
            Tab(icon: Icon(BootstrapIcons.person_dash,  size: 16), text: 'Inactivos'),
          ],
        ),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _ErrorBox(mensaje: _error!, onReintentar: _cargar)
              : RefreshIndicator(
                  onRefresh: _cargar,
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _TabPersonal(
                        trabajadores: _data!.activos,
                        cargos:       _data!.cargos,
                        onNuevo:      _abrirNuevoTrabajador,
                        onBaja:       _darBaja,
                        onVer:        _verDetalle,
                      ),
                      _TabCuadrillas(
                        cuadrillas:   _data!.cuadrillas,
                        trabajadores: _data!.activos,
                        onNueva:      _abrirNuevaCuadrilla,
                      ),
                      _TabAsistencia(
                        trabajadores: _data!.activos,
                        onRegistrar:  _abrirRegistrarAsistencia,
                      ),
                      _TabCargos(
                        cargos:    _data!.cargos,
                        onNuevo:   _abrirNuevoCargo,
                        onEliminar:_eliminarCargo,
                      ),
                      _TabInactivos(
                        trabajadores: _data!.inactivos,
                        onReactivar:  _reactivar,
                        onVer:        _verDetalle,
                      ),
                    ],
                  ),
                ),
    );
  }

  // ── Acciones trabajadores ──────────────────────────────────────────────

  Future<void> _abrirNuevoTrabajador() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NuevoTrabajadorSheet(
        proyectoId: widget.proyecto.id,
        cargos:     _data?.cargos ?? [],
      ),
    );
    if (ok == true) { _toast('Personal creado.'); _cargar(); }
  }

  Future<void> _darBaja(Trabajador t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title:   const Text('Dar de baja'),
        content: Text('¿Dar de baja a ${t.nombreCompleto}? Podrás reactivarlo desde Inactivos.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),  child: const Text('Dar de baja')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService.darBajaTrabajador(t.id);
      _toast('${t.nombreCompleto} dado de baja.');
      _cargar();
    } catch (e) { _toast('Error: $e', error: true); }
  }

  Future<void> _reactivar(Trabajador t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title:   const Text('Reactivar'),
        content: Text('¿Reactivar a ${t.nombreCompleto}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),  child: const Text('Reactivar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService.reactivarTrabajador(t.id);
      _toast('${t.nombreCompleto} reactivado.');
      _cargar();
    } catch (e) { _toast('Error: $e', error: true); }
  }

  void _verDetalle(Trabajador t) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DetalleTrabajadorSheet(trabajador: t),
    );
  }

  // ── Acciones cuadrillas ────────────────────────────────────────────────

  Future<void> _abrirNuevaCuadrilla() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NuevaCuadrillaSheet(
        proyectoId:   widget.proyecto.id,
        trabajadores: _data?.activos ?? [],
      ),
    );
    if (ok == true) { _toast('Cuadrilla creada.'); _cargar(); }
  }

  // ── Acciones cargos ────────────────────────────────────────────────────

  Future<void> _abrirNuevoCargo() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nuevo cargo'),
        content: TextField(
          controller: ctrl, autofocus: true, maxLength: 100,
          decoration: const InputDecoration(
            labelText: 'Nombre del cargo', hintText: 'Ej: Operario',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Crear')),
        ],
      ),
    );
    if (ok != true) return;
    final nombre = ctrl.text.trim();
    if (nombre.isEmpty) return;
    try {
      await ApiService.crearCargo(nombre);
      _toast('Cargo "$nombre" creado.');
      _cargar();
    } catch (e) { _toast('Error: $e', error: true); }
  }

  Future<void> _eliminarCargo(Cargo c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title:   const Text('Eliminar cargo'),
        content: Text('¿Eliminar el cargo "${c.nombre}"?'),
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
      await ApiService.eliminarCargo(c.id);
      _toast('Cargo eliminado.');
      _cargar();
    } catch (e) { _toast('Error: $e', error: true); }
  }

  // ── Acciones asistencia ────────────────────────────────────────────────

  Future<void> _abrirRegistrarAsistencia() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RegistrarAsistenciaSheet(
        proyectoId:   widget.proyecto.id,
        trabajadores: _data?.activos ?? [],
      ),
    );
    if (ok == true) { _toast('Asistencia guardada.'); _cargar(); }
  }
}

// ═══════════════════════════ TAB PERSONAL ═══════════════════════════════

class _TabPersonal extends StatelessWidget {
  final List<Trabajador> trabajadores;
  final List<Cargo>      cargos;
  final VoidCallback     onNuevo;
  final void Function(Trabajador) onBaja;
  final void Function(Trabajador) onVer;
  const _TabPersonal({
    required this.trabajadores, required this.cargos,
    required this.onNuevo, required this.onBaja, required this.onVer,
  });

  @override
  Widget build(BuildContext context) {
    if (trabajadores.isEmpty) {
      return _VacioConAccion(
        icon:        BootstrapIcons.people,
        titulo:      'No hay personal registrado todavía.',
        labelAccion: 'Registrar el primer personal',
        onAccion:    onNuevo,
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      children: [
        Row(children: [
          Expanded(child: Text('${trabajadores.length} registrado'
              '${trabajadores.length == 1 ? '' : 's'}',
              style: const TextStyle(color: PolarisColors.subdued, fontSize: 12.5))),
          FilledButton.icon(
            onPressed: onNuevo,
            icon: const Icon(BootstrapIcons.person_plus, size: 14),
            label: const Text('Nuevo personal'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        for (final t in trabajadores) _TrabajadorTile(
          t: t,
          onTap:  () => onVer(t),
          trailing: IconButton(
            tooltip: 'Dar de baja',
            icon:    const Icon(BootstrapIcons.slash_circle, size: 16),
            color:   PolarisColors.critical,
            onPressed: () => onBaja(t),
          ),
        ),
      ],
    );
  }
}

class _TrabajadorTile extends StatelessWidget {
  final Trabajador t;
  final VoidCallback onTap;
  final Widget? trailing;
  const _TrabajadorTile({required this.t, required this.onTap, this.trailing});

  @override
  Widget build(BuildContext context) {
    final accent = colorPrimarioNotifier.value;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(10),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(children: [
            Container(
              width: 38, height: 38,
              decoration: BoxDecoration(
                color: t.activo
                    ? accent.withValues(alpha: 0.12)
                    : PolarisColors.disabled.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(BootstrapIcons.person_fill,
                  size: 18, color: t.activo ? accent : PolarisColors.subdued),
            ),
            const SizedBox(width: 10),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${t.apellidos}, ${t.nombres}',
                  style: const TextStyle(fontSize: 13.5,
                      fontWeight: FontWeight.w700, color: PolarisColors.text),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Wrap(spacing: 10, runSpacing: 2, children: [
                  if (t.dni.isNotEmpty)
                    _MetaChip(icon: BootstrapIcons.credit_card, text: t.dni),
                  if (t.cargo.isNotEmpty)
                    _MetaChip(icon: BootstrapIcons.briefcase, text: t.cargo),
                  if (t.telefono.isNotEmpty)
                    _MetaChip(icon: BootstrapIcons.telephone, text: t.telefono),
                ]),
              ],
            )),
            if (trailing != null) trailing!,
          ]),
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String   text;
  const _MetaChip({required this.icon, required this.text});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 10, color: PolarisColors.subdued),
      const SizedBox(width: 3),
      Text(text, style: const TextStyle(fontSize: 11,
          color: PolarisColors.subdued)),
    ],
  );
}

// ═══════════════════════════ TAB CUADRILLAS ═════════════════════════════

class _TabCuadrillas extends StatelessWidget {
  final List<Cuadrilla>  cuadrillas;
  final List<Trabajador> trabajadores;
  final VoidCallback     onNueva;
  const _TabCuadrillas({
    required this.cuadrillas, required this.trabajadores,
    required this.onNueva,
  });

  @override
  Widget build(BuildContext context) {
    if (cuadrillas.isEmpty) {
      return _VacioConAccion(
        icon:        BootstrapIcons.diagram_3,
        titulo:      'Aún no hay cuadrillas en este proyecto.',
        labelAccion: 'Crear la primera cuadrilla',
        onAccion:    onNueva,
      );
    }
    final accent = colorPrimarioNotifier.value;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      children: [
        Row(children: [
          Expanded(child: Text('${cuadrillas.length} cuadrilla'
              '${cuadrillas.length == 1 ? '' : 's'} / frente'
              '${cuadrillas.length == 1 ? '' : 's'} de trabajo',
              style: const TextStyle(color: PolarisColors.subdued, fontSize: 12.5))),
          FilledButton.icon(
            onPressed: onNueva,
            icon: const Icon(BootstrapIcons.plus_lg, size: 14),
            label: const Text('Nueva cuadrilla'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        for (final c in cuadrillas) Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: PolarisColors.surface,
            border: Border.all(color: PolarisColors.divider),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(BootstrapIcons.diagram_3, size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(child: Text(c.nombre,
                  style: const TextStyle(fontSize: 14.5,
                      fontWeight: FontWeight.w700, color: PolarisColors.text))),
              if (!c.activo) Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: PolarisColors.disabled.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text('Inactiva', style: TextStyle(fontSize: 10,
                    color: PolarisColors.subdued, fontWeight: FontWeight.w600)),
              ),
            ]),
            if (c.ubicacion.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(children: [
                const Icon(BootstrapIcons.geo_alt, size: 11, color: PolarisColors.subdued),
                const SizedBox(width: 4),
                Expanded(child: Text(c.ubicacion,
                    style: const TextStyle(fontSize: 12, color: PolarisColors.subdued),
                    maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
            ],
            if (c.capatazNombre.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(children: [
                const Icon(BootstrapIcons.person_check, size: 11, color: PolarisColors.subdued),
                const SizedBox(width: 4),
                Expanded(child: Text(c.capatazNombre,
                    style: const TextStyle(fontSize: 12, color: PolarisColors.subdued),
                    maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
            ],
            const SizedBox(height: 8),
            Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(BootstrapIcons.people, size: 11, color: accent),
                  const SizedBox(width: 4),
                  Text('${c.nIntegrantes} personal',
                      style: TextStyle(fontSize: 11, color: accent,
                          fontWeight: FontWeight.w600)),
                ]),
              ),
              const Spacer(),
              if (c.fechaInicio.isNotEmpty || c.fechaFin.isNotEmpty) Text(
                '${_fmtFecha(c.fechaInicio) ?? '…'} → ${_fmtFecha(c.fechaFin) ?? '…'}',
                style: const TextStyle(fontSize: 10.5, color: PolarisColors.subdued),
              ),
            ]),
          ]),
        ),
      ],
    );
  }
}

String? _fmtFecha(String iso) {
  if (iso.isEmpty) return null;
  try {
    final d = DateTime.parse(iso);
    return DateFormat('dd/MM/yy').format(d);
  } catch (_) { return iso; }
}

// ═══════════════════════════ TAB ASISTENCIA ═════════════════════════════

class _TabAsistencia extends StatelessWidget {
  final List<Trabajador> trabajadores;
  final VoidCallback     onRegistrar;
  const _TabAsistencia({required this.trabajadores, required this.onRegistrar});

  @override
  Widget build(BuildContext context) {
    final nombreMes = DateFormat('MMMM yyyy', 'es').format(DateTime.now());
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Resumen del mes',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            Text(nombreMes[0].toUpperCase() + nombreMes.substring(1),
                style: const TextStyle(fontSize: 11, color: PolarisColors.subdued)),
          ])),
          FilledButton.icon(
            onPressed: trabajadores.isEmpty ? null : onRegistrar,
            icon: const Icon(BootstrapIcons.calendar_check, size: 14),
            label: const Text('Registrar'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        if (trabajadores.isEmpty)
          const _Vacio(icon: BootstrapIcons.people, mensaje: 'Sin personal activo.')
        else Container(
          decoration: BoxDecoration(
            color: PolarisColors.surface,
            border: Border.all(color: PolarisColors.divider),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(children: [
            for (var i = 0; i < trabajadores.length; i++) ...[
              _FilaAsistencia(t: trabajadores[i]),
              if (i != trabajadores.length - 1)
                const Divider(height: 1, color: PolarisColors.divider),
            ],
          ]),
        ),
      ],
    );
  }
}

class _FilaAsistencia extends StatelessWidget {
  final Trabajador t;
  const _FilaAsistencia({required this.t});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${t.apellidos}, ${t.nombres}',
              style: const TextStyle(fontSize: 13,
                  fontWeight: FontWeight.w600, color: PolarisColors.text),
              maxLines: 1, overflow: TextOverflow.ellipsis),
          if (t.cuadrillaNombre.isNotEmpty) Text(t.cuadrillaNombre,
              style: const TextStyle(fontSize: 11, color: PolarisColors.subdued)),
        ])),
        _Pill(valor: t.asistidasMes, color: PolarisColors.success, label: 'P'),
        const SizedBox(width: 6),
        _Pill(valor: t.faltasMes,    color: PolarisColors.critical, label: 'F'),
      ]),
    );
  }
}

class _Pill extends StatelessWidget {
  final int    valor;
  final String label;
  final Color  color;
  const _Pill({required this.valor, required this.label, required this.color});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text('$label $valor', style: TextStyle(
        fontSize: 11, fontWeight: FontWeight.w700, color: color)),
  );
}

// ═══════════════════════════ TAB CARGOS ═════════════════════════════════

class _TabCargos extends StatelessWidget {
  final List<Cargo>   cargos;
  final VoidCallback  onNuevo;
  final void Function(Cargo) onEliminar;
  const _TabCargos({required this.cargos, required this.onNuevo, required this.onEliminar});

  @override
  Widget build(BuildContext context) {
    if (cargos.isEmpty) {
      return _VacioConAccion(
        icon:        BootstrapIcons.briefcase,
        titulo:      'Sin cargos registrados.',
        labelAccion: 'Nuevo cargo',
        onAccion:    onNuevo,
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      children: [
        Row(children: [
          Expanded(child: Text(
            '${cargos.length} cargo${cargos.length == 1 ? '' : 's'} '
            'registrado${cargos.length == 1 ? '' : 's'}',
            style: const TextStyle(color: PolarisColors.subdued, fontSize: 12.5))),
          FilledButton.icon(
            onPressed: onNuevo,
            icon: const Icon(BootstrapIcons.plus_lg, size: 14),
            label: const Text('Nuevo cargo'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: PolarisColors.surface,
            border: Border.all(color: PolarisColors.divider),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(children: [
            for (var i = 0; i < cargos.length; i++) ...[
              _FilaCargo(c: cargos[i], onEliminar: onEliminar),
              if (i != cargos.length - 1)
                const Divider(height: 1, color: PolarisColors.divider),
            ],
          ]),
        ),
      ],
    );
  }
}

class _FilaCargo extends StatelessWidget {
  final Cargo c;
  final void Function(Cargo) onEliminar;
  const _FilaCargo({required this.c, required this.onEliminar});
  @override
  Widget build(BuildContext context) {
    final puedeEliminar = c.nTrabajadores == 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c.nombre, style: const TextStyle(fontSize: 13,
              fontWeight: FontWeight.w600, color: PolarisColors.text)),
          Text('${c.nTrabajadores} trabajador${c.nTrabajadores == 1 ? '' : 'es'}'
              '${c.activo ? '' : '  ·  inactivo'}',
              style: const TextStyle(fontSize: 11, color: PolarisColors.subdued)),
        ])),
        if (puedeEliminar)
          IconButton(
            icon: const Icon(BootstrapIcons.trash, size: 15),
            color: PolarisColors.critical,
            tooltip: 'Eliminar',
            onPressed: () => onEliminar(c),
          )
        else const Padding(
          padding: EdgeInsets.all(8),
          child: Icon(BootstrapIcons.lock, size: 13, color: PolarisColors.disabled),
        ),
      ]),
    );
  }
}

// ═══════════════════════════ TAB INACTIVOS ══════════════════════════════

class _TabInactivos extends StatelessWidget {
  final List<Trabajador>  trabajadores;
  final void Function(Trabajador) onReactivar;
  final void Function(Trabajador) onVer;
  const _TabInactivos({
    required this.trabajadores, required this.onReactivar, required this.onVer,
  });

  @override
  Widget build(BuildContext context) {
    if (trabajadores.isEmpty) {
      return const _Vacio(
        icon: BootstrapIcons.person_dash,
        mensaje: 'No hay personal inactivo.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      children: [
        Text('${trabajadores.length} inactivo'
            '${trabajadores.length == 1 ? '' : 's'}',
            style: const TextStyle(color: PolarisColors.subdued, fontSize: 12.5)),
        const SizedBox(height: 10),
        for (final t in trabajadores) _TrabajadorTile(
          t: t,
          onTap:  () => onVer(t),
          trailing: IconButton(
            tooltip: 'Reactivar',
            icon:    const Icon(BootstrapIcons.arrow_counterclockwise, size: 16),
            color:   PolarisColors.success,
            onPressed: () => onReactivar(t),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════ BOTTOM SHEET: Nuevo trabajador ══════════════════

class _NuevoTrabajadorSheet extends StatefulWidget {
  final int         proyectoId;
  final List<Cargo> cargos;
  const _NuevoTrabajadorSheet({required this.proyectoId, required this.cargos});

  @override
  State<_NuevoTrabajadorSheet> createState() => _NuevoTrabajadorSheetState();
}

class _NuevoTrabajadorSheetState extends State<_NuevoTrabajadorSheet> {
  final _formKey   = GlobalKey<FormState>();
  final _nombres   = TextEditingController();
  final _apellidos = TextEditingController();
  final _dni       = TextEditingController();
  final _telefono  = TextEditingController();
  final _email     = TextEditingController();
  int?    _cargoId;
  int?    _anios;
  DateTime? _fechaIngreso;
  bool    _guardando = false;

  @override
  Widget build(BuildContext context) {
    final cargosActivos = widget.cargos.where((c) => c.activo).toList();
    return _SheetWrapper(
      titulo: 'Nuevo personal',
      icono:  BootstrapIcons.person_plus,
      child: Form(
        key: _formKey,
        child: Column(children: [
          _Row2(
            left:  _TxtField(ctrl: _nombres,
                label: 'Nombres *', requerido: true),
            right: _TxtField(ctrl: _apellidos,
                label: 'Apellidos *', requerido: true),
          ),
          _Row2(
            left:  _TxtField(ctrl: _dni, label: 'DNI', keyboard: TextInputType.number),
            right: _TxtField(ctrl: _telefono,
                label: 'Teléfono', keyboard: TextInputType.phone),
          ),
          _TxtField(ctrl: _email,
              label: 'Email', keyboard: TextInputType.emailAddress),
          _CargoDropdown(
            cargos: cargosActivos,
            value:  _cargoId,
            onChanged: (v) => setState(() => _cargoId = v),
          ),
          _Row2(
            left: _TxtField(
              ctrl: TextEditingController(text: _anios?.toString() ?? ''),
              label: 'Años de experiencia',
              keyboard: TextInputType.number,
              onChanged: (v) => _anios = int.tryParse(v),
            ),
            right: _FechaField(
              label: 'Fecha de ingreso',
              valor: _fechaIngreso,
              onChanged: (d) => setState(() => _fechaIngreso = d),
            ),
          ),
          const SizedBox(height: 10),
          _SheetButtons(
            onCancelar: () => Navigator.pop(context, false),
            onAceptar:  _guardando ? null : _guardar,
            labelAceptar: _guardando ? 'Guardando…' : 'Crear',
          ),
        ]),
      ),
    );
  }

  Future<void> _guardar() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _guardando = true);
    try {
      await ApiService.crearTrabajador(
        proyectoId:       widget.proyectoId,
        nombres:          _nombres.text.trim(),
        apellidos:        _apellidos.text.trim(),
        dni:              _dni.text.trim(),
        telefono:         _telefono.text.trim(),
        email:            _email.text.trim(),
        cargoId:          _cargoId,
        aniosExperiencia: _anios,
        fechaIngreso:     _fechaIngreso == null
            ? null : DateFormat('yyyy-MM-dd').format(_fechaIngreso!),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Error: $e'),
        backgroundColor: PolarisColors.critical,
      ));
    }
  }
}

// ═══════════════════════ BOTTOM SHEET: Nueva cuadrilla ═══════════════════

class _NuevaCuadrillaSheet extends StatefulWidget {
  final int               proyectoId;
  final List<Trabajador>  trabajadores;
  const _NuevaCuadrillaSheet({
    required this.proyectoId, required this.trabajadores,
  });

  @override
  State<_NuevaCuadrillaSheet> createState() => _NuevaCuadrillaSheetState();
}

class _NuevaCuadrillaSheetState extends State<_NuevaCuadrillaSheet> {
  final _formKey    = GlobalKey<FormState>();
  final _nombre     = TextEditingController();
  final _descripcion= TextEditingController();
  final _ubicacion  = TextEditingController();
  int?  _capatazId;
  DateTime? _inicio, _fin;
  bool  _activo = true;
  bool  _guardando = false;

  @override
  Widget build(BuildContext context) => _SheetWrapper(
    titulo: 'Nueva cuadrilla / frente',
    icono:  BootstrapIcons.diagram_3,
    child: Form(key: _formKey, child: Column(children: [
      _TxtField(ctrl: _nombre, label: 'Nombre del frente *', requerido: true,
          hint: 'Ej: Frente A - Movimiento de tierras'),
      _TxtField(ctrl: _descripcion, label: 'Descripción', maxLines: 2),
      DropdownButtonFormField<int?>(
        value: _capatazId,
        decoration: const InputDecoration(
          labelText: 'Capataz / Responsable',
          border: OutlineInputBorder(),
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        ),
        items: [
          const DropdownMenuItem<int?>(value: null, child: Text('— Sin capataz —')),
          for (final t in widget.trabajadores)
            DropdownMenuItem<int?>(value: t.id,
                child: Text(t.nombreCompleto,
                    overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => setState(() => _capatazId = v),
      ),
      const SizedBox(height: 10),
      _TxtField(ctrl: _ubicacion, label: 'Ubicación / Zona de obra',
          hint: 'Ej: Torre A nivel 3'),
      _Row2(
        left:  _FechaField(label: 'Fecha de inicio', valor: _inicio,
            onChanged: (d) => setState(() => _inicio = d)),
        right: _FechaField(label: 'Fecha de fin', valor: _fin,
            onChanged: (d) => setState(() => _fin = d)),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Cuadrilla activa', style: TextStyle(fontSize: 13)),
        value: _activo,
        onChanged: (v) => setState(() => _activo = v),
      ),
      const SizedBox(height: 10),
      _SheetButtons(
        onCancelar:   () => Navigator.pop(context, false),
        onAceptar:    _guardando ? null : _guardar,
        labelAceptar: _guardando ? 'Guardando…' : 'Crear cuadrilla',
      ),
    ])),
  );

  Future<void> _guardar() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _guardando = true);
    try {
      await ApiService.crearCuadrilla(
        proyectoId:  widget.proyectoId,
        nombre:      _nombre.text.trim(),
        descripcion: _descripcion.text.trim(),
        ubicacion:   _ubicacion.text.trim(),
        capatazId:   _capatazId,
        fechaInicio: _inicio == null ? null : DateFormat('yyyy-MM-dd').format(_inicio!),
        fechaFin:    _fin    == null ? null : DateFormat('yyyy-MM-dd').format(_fin!),
        activo:      _activo,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Error: $e'),
        backgroundColor: PolarisColors.critical,
      ));
    }
  }
}

// ═══════════════ BOTTOM SHEET: Registrar asistencia masiva ═══════════════

class _RegistrarAsistenciaSheet extends StatefulWidget {
  final int               proyectoId;
  final List<Trabajador>  trabajadores;
  const _RegistrarAsistenciaSheet({
    required this.proyectoId, required this.trabajadores,
  });

  @override
  State<_RegistrarAsistenciaSheet> createState() => _RegistrarAsistenciaSheetState();
}

class _RegistrarAsistenciaSheetState extends State<_RegistrarAsistenciaSheet> {
  late DateTime _fecha;
  final _obs = TextEditingController();
  late Set<int> _presentes;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _fecha = DateTime.now();
    _presentes = { for (final t in widget.trabajadores) t.id };
  }

  @override
  Widget build(BuildContext context) => _SheetWrapper(
    titulo: 'Registrar asistencia',
    icono:  BootstrapIcons.calendar_check,
    child: Column(children: [
      Row(children: [
        Expanded(child: _FechaField(
          label: 'Fecha',
          valor: _fecha,
          onChanged: (d) => setState(() => _fecha = d ?? _fecha),
        )),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${_presentes.length}/${widget.trabajadores.length}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800,
                  color: PolarisColors.success)),
          const Text('presentes',
              style: TextStyle(fontSize: 10, color: PolarisColors.subdued)),
        ]),
      ]),
      const SizedBox(height: 4),
      const Text(
        'Marca los presentes. Los no marcados se guardan como FALTA.',
        style: TextStyle(fontSize: 11, color: PolarisColors.subdued),
      ),
      const SizedBox(height: 8),
      Container(
        constraints: const BoxConstraints(maxHeight: 320),
        decoration: BoxDecoration(
          color: PolarisColors.surface,
          border: Border.all(color: PolarisColors.divider),
          borderRadius: BorderRadius.circular(8),
        ),
        child: widget.trabajadores.isEmpty
            ? const Padding(padding: EdgeInsets.all(20),
                child: Center(child: Text('Sin personal activo.',
                    style: TextStyle(color: PolarisColors.subdued))))
            : ListView.separated(
                shrinkWrap: true,
                itemCount: widget.trabajadores.length,
                separatorBuilder: (_, __) => const Divider(height: 1,
                    color: PolarisColors.divider),
                itemBuilder: (_, i) {
                  final t = widget.trabajadores[i];
                  final marcado = _presentes.contains(t.id);
                  return CheckboxListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text('${t.apellidos}, ${t.nombres}',
                        style: const TextStyle(fontSize: 12.5)),
                    subtitle: t.cuadrillaNombre.isEmpty
                        ? null
                        : Text(t.cuadrillaNombre,
                            style: const TextStyle(fontSize: 10.5,
                                color: PolarisColors.subdued)),
                    value: marcado,
                    onChanged: (v) {
                      setState(() {
                        if (v == true) _presentes.add(t.id);
                        else           _presentes.remove(t.id);
                      });
                    },
                  );
                },
              ),
      ),
      const SizedBox(height: 10),
      _TxtField(ctrl: _obs,
          label: 'Observaciones generales', maxLines: 2, maxLength: 200),
      const SizedBox(height: 10),
      _SheetButtons(
        onCancelar:   () => Navigator.pop(context, false),
        onAceptar:    _guardando || widget.trabajadores.isEmpty
            ? null : _guardar,
        labelAceptar: _guardando ? 'Guardando…' : 'Guardar asistencia',
      ),
    ]),
  );

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    try {
      await ApiService.asistenciaMasivo(
        proyectoId:    widget.proyectoId,
        fecha:         DateFormat('yyyy-MM-dd').format(_fecha),
        presentes:     _presentes.toList(),
        observaciones: _obs.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Error: $e'),
        backgroundColor: PolarisColors.critical,
      ));
    }
  }
}

// ═══════════════════ BOTTOM SHEET: Detalle trabajador ════════════════════

class _DetalleTrabajadorSheet extends StatelessWidget {
  final Trabajador trabajador;
  const _DetalleTrabajadorSheet({required this.trabajador});
  @override
  Widget build(BuildContext context) {
    final t = trabajador;
    return _SheetWrapper(
      titulo: t.nombreCompleto,
      icono:  BootstrapIcons.person_circle,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Info(label: 'DNI',                valor: t.dni.isEmpty ? '—' : t.dni),
        _Info(label: 'Cargo',              valor: t.cargo.isEmpty ? '—' : t.cargo),
        _Info(label: 'Teléfono',           valor: t.telefono.isEmpty ? '—' : t.telefono),
        _Info(label: 'Email',              valor: t.email.isEmpty ? '—' : t.email),
        _Info(label: 'Años de experiencia',
              valor: t.aniosExperiencia == null ? '—' : '${t.aniosExperiencia}'),
        _Info(label: 'Fecha de ingreso',
              valor: _fmtFecha(t.fechaIngreso) ?? '—'),
        _Info(label: 'Cuadrilla',
              valor: t.cuadrillaNombre.isEmpty ? '—' : t.cuadrillaNombre),
        _Info(label: 'Estado',
              valor: t.activo ? 'Activo' : 'Inactivo'),
        const SizedBox(height: 10),
        Align(alignment: Alignment.centerRight, child: TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        )),
      ]),
    );
  }
}

class _Info extends StatelessWidget {
  final String label, valor;
  const _Info({required this.label, required this.valor});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(children: [
      SizedBox(width: 140, child: Text(label,
          style: const TextStyle(fontSize: 11.5,
              color: PolarisColors.subdued, fontWeight: FontWeight.w600))),
      Expanded(child: Text(valor,
          style: const TextStyle(fontSize: 12.5, color: PolarisColors.text))),
    ]),
  );
}

// ═════════════════════════ COMMON WIDGETS ════════════════════════════════

class _SheetWrapper extends StatelessWidget {
  final String   titulo;
  final IconData icono;
  final Widget   child;
  const _SheetWrapper({required this.titulo, required this.icono, required this.child});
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
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(icono, size: 16, color: colorPrimarioNotifier.value),
              const SizedBox(width: 6),
              Expanded(child: Text(titulo,
                  style: const TextStyle(fontSize: 14,
                      fontWeight: FontWeight.w800, color: PolarisColors.text))),
              IconButton(icon: const Icon(Icons.close, size: 18),
                  onPressed: () => Navigator.pop(context)),
            ]),
            const Divider(height: 14, color: PolarisColors.divider),
            child,
          ],
        )),
      ),
    );
  }
}

class _SheetButtons extends StatelessWidget {
  final VoidCallback? onAceptar;
  final VoidCallback  onCancelar;
  final String        labelAceptar;
  const _SheetButtons({
    required this.onCancelar, required this.onAceptar, required this.labelAceptar,
  });
  @override
  Widget build(BuildContext context) => Row(children: [
    Expanded(child: OutlinedButton(
      onPressed: onCancelar, child: const Text('Cancelar'),
    )),
    const SizedBox(width: 10),
    Expanded(child: FilledButton(
      onPressed: onAceptar, child: Text(labelAceptar),
    )),
  ]);
}

class _TxtField extends StatelessWidget {
  final TextEditingController? ctrl;
  final String  label;
  final String? hint;
  final bool    requerido;
  final int     maxLines;
  final int?    maxLength;
  final TextInputType? keyboard;
  final void Function(String)? onChanged;
  const _TxtField({
    this.ctrl, required this.label, this.hint,
    this.requerido = false, this.maxLines = 1,
    this.maxLength, this.keyboard, this.onChanged,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      controller:  ctrl,
      maxLines:    maxLines,
      maxLength:   maxLength,
      keyboardType:keyboard,
      onChanged:   onChanged,
      decoration: InputDecoration(
        labelText: label, hintText: hint,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        counterText: '',
      ),
      validator: requerido
          ? (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null
          : null,
    ),
  );
}

class _Row2 extends StatelessWidget {
  final Widget left, right;
  const _Row2({required this.left, required this.right});
  @override
  Widget build(BuildContext context) => Row(children: [
    Expanded(child: left),
    const SizedBox(width: 10),
    Expanded(child: right),
  ]);
}

class _CargoDropdown extends StatelessWidget {
  final List<Cargo> cargos;
  final int? value;
  final void Function(int?) onChanged;
  const _CargoDropdown({required this.cargos, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: DropdownButtonFormField<int?>(
      value: value,
      decoration: const InputDecoration(
        labelText: 'Cargo',
        border: OutlineInputBorder(),
        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      ),
      items: [
        const DropdownMenuItem<int?>(value: null, child: Text('— Sin cargo —')),
        for (final c in cargos)
          DropdownMenuItem<int?>(value: c.id, child: Text(c.nombre)),
      ],
      onChanged: onChanged,
    ),
  );
}

class _FechaField extends StatelessWidget {
  final String label;
  final DateTime? valor;
  final void Function(DateTime?) onChanged;
  const _FechaField({required this.label, required this.valor, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final texto = valor == null ? '' : DateFormat('dd/MM/yyyy').format(valor!);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () async {
          final hoy = DateTime.now();
          final d = await showDatePicker(
            context: context,
            initialDate: valor ?? hoy,
            firstDate: DateTime(hoy.year - 10),
            lastDate:  DateTime(hoy.year + 10),
          );
          onChanged(d);
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            suffixIcon: valor == null
                ? const Icon(BootstrapIcons.calendar, size: 15)
                : IconButton(icon: const Icon(Icons.close, size: 16),
                    onPressed: () => onChanged(null)),
          ),
          child: Text(texto.isEmpty ? '—' : texto,
              style: TextStyle(fontSize: 13,
                  color: texto.isEmpty ? PolarisColors.disabled : PolarisColors.text)),
        ),
      ),
    );
  }
}

class _Vacio extends StatelessWidget {
  final IconData icon;
  final String   mensaje;
  const _Vacio({required this.icon, required this.mensaje});
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 42, color: PolarisColors.disabled),
        const SizedBox(height: 10),
        Text(mensaje, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: PolarisColors.subdued)),
      ]),
    ),
  );
}

class _VacioConAccion extends StatelessWidget {
  final IconData     icon;
  final String       titulo;
  final String       labelAccion;
  final VoidCallback onAccion;
  const _VacioConAccion({
    required this.icon, required this.titulo,
    required this.labelAccion, required this.onAccion,
  });
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 42, color: PolarisColors.disabled),
        const SizedBox(height: 10),
        Text(titulo, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: PolarisColors.subdued)),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: onAccion,
          icon: const Icon(BootstrapIcons.plus_lg, size: 14),
          label: Text(labelAccion),
        ),
      ]),
    ),
  );
}

class _ErrorBox extends StatelessWidget {
  final String       mensaje;
  final VoidCallback onReintentar;
  const _ErrorBox({required this.mensaje, required this.onReintentar});
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.error_outline, size: 40, color: PolarisColors.critical),
        const SizedBox(height: 8),
        Text(mensaje, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: PolarisColors.critical)),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: onReintentar,
          icon: const Icon(Icons.refresh), label: const Text('Reintentar'),
        ),
      ]),
    ),
  );
}
