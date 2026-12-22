import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/storage.dart';
import '../widgets/app_drawer.dart';
import 'config_empresa_screen.dart';
import 'login_screen.dart';
import 'perfil_screen.dart';
import 'proyecto_form_screen.dart';

/// Pantalla de configuración tipo "Settings". Agrupa en secciones:
///   - Cuenta: perfil, cerrar sesión.
///   - Proyecto: configurar proyecto actual, cambiar de proyecto.
///   - Empresa: config global (branding, datos fiscales).
///   - Avanzado: crear proyecto nuevo.
/// Cada entrada se muestra solo si el usuario tiene el permiso de backend
/// correspondiente — mismas reglas que el drawer y la web.
class ConfigHubScreen extends StatefulWidget {
  final Proyecto proyecto;
  const ConfigHubScreen({super.key, required this.proyecto});

  @override
  State<ConfigHubScreen> createState() => _ConfigHubScreenState();
}

class _ConfigHubScreenState extends State<ConfigHubScreen> {
  Map<String, bool> _permisos = const {};
  bool _variosProyectos = false;
  String _rol = '';
  String _nombre = '';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final permisos  = await Storage.getPermisosSnapshot();
    final varios    = await Storage.tieneVariosProyectos();
    final rol       = await Storage.getUserRol();
    final nombre    = await Storage.getUserFull();
    if (!mounted) return;
    setState(() {
      _permisos = permisos;
      _variosProyectos = varios;
      _rol = rol ?? '';
      _nombre = nombre ?? '';
    });
  }

  bool _p(String k) => _permisos[k] == true;

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cerrar sesión'),
        content: const Text('¿Cerrar la sesión en este dispositivo?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Cerrar sesión')),
        ],
      ),
    );
    if (ok != true) return;
    await Storage.clear();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(title: const Text('Configuración')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          _heroUsuario(),
          const SizedBox(height: 16),
          _seccion('Cuenta', [
            _item(
              icon:  BootstrapIcons.person_circle,
              label: 'Mi perfil',
              sub:   'Datos personales, email, cargo',
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => PerfilScreen(proyecto: widget.proyecto),
              )),
            ),
            if (_variosProyectos) _item(
              icon:  BootstrapIcons.arrow_left_right,
              label: 'Cambiar de proyecto',
              sub:   'Volver al selector de proyectos',
              onTap: () => Navigator.popUntil(context,
                  (route) => route.isFirst == false
                      ? false
                      : true), // vuelve a HomeShell → selector
            ),
          ]),
          if (_p('puede_configurar_proyecto') || _p('puede_crear_proyectos'))
            _seccion('Proyecto', [
              if (_p('puede_configurar_proyecto')) _item(
                icon:  BootstrapIcons.folder2_open,
                label: 'Configurar proyecto',
                sub:   'Datos del proyecto actual (${widget.proyecto.codigo})',
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => ProyectoFormScreen(
                    drawerProyecto: widget.proyecto,
                    editarProyectoId: widget.proyecto.id,
                  ),
                )),
              ),
              if (_p('puede_crear_proyectos')) _item(
                icon:  BootstrapIcons.folder_plus,
                label: 'Crear proyecto',
                sub:   'Dar de alta un nuevo proyecto',
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => ProyectoFormScreen(
                    drawerProyecto: widget.proyecto,
                  ),
                )),
              ),
            ]),
          _seccion('Empresa', [
            _item(
              icon:  BootstrapIcons.building_gear,
              label: 'Datos de la empresa',
              sub:   'Solo lectura · se edita desde la web',
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => ConfigEmpresaScreen(proyecto: widget.proyecto),
              )),
            ),
          ]),
          _seccion('Sistema', [
            _itemDanger(
              icon:  BootstrapIcons.box_arrow_right,
              label: 'Cerrar sesión',
              sub:   'Borra el token de este dispositivo',
              onTap: _logout,
            ),
          ]),
          const SizedBox(height: 20),
          Center(child: Text(
            'Inted · v0.1.0',
            style: TextStyle(fontSize: 10,
                color: PolarisColors.disabled, letterSpacing: 0.5),
          )),
        ],
      ),
    );
  }

  // ── Hero usuario ──────────────────────────────────────────────────────

  Widget _heroUsuario() {
    final accent = colorPrimarioNotifier.value;
    final inicial = _nombre.trim().isEmpty
        ? '?' : _nombre.trim()[0].toUpperCase();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Container(
          width: 52, height: 52,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(inicial,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700,
                  color: accent)),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_nombre.isEmpty ? 'Usuario' : _nombre,
                style: const TextStyle(fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: PolarisColors.text),
                maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            if (_rol.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: PolarisColors.info.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(_rol,
                    style: const TextStyle(fontSize: 10.5,
                        color: PolarisColors.info,
                        fontWeight: FontWeight.w700, letterSpacing: 0.3)),
              ),
          ],
        )),
      ]),
    );
  }

  // ── Building blocks ───────────────────────────────────────────────────

  Widget _seccion(String titulo, List<Widget> items) {
    final visibles = items.whereType<Widget>().where((w) =>
        w is! SizedBox).toList();
    if (visibles.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(titulo.toUpperCase(),
              style: const TextStyle(fontSize: 10,
                  color: PolarisColors.subdued,
                  fontWeight: FontWeight.w700, letterSpacing: 0.5)),
        ),
        Container(
          decoration: BoxDecoration(
            color: PolarisColors.surface,
            border: Border.all(color: PolarisColors.divider),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(children: [
            for (var i = 0; i < items.length; i++) ...[
              items[i],
              if (i != items.length - 1)
                const Padding(padding: EdgeInsets.only(left: 52),
                    child: Divider(height: 1)),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _item({
    required IconData icon, required String label,
    required String sub, required VoidCallback onTap,
    Color? colorIcono,
  }) {
    final accent = colorPrimarioNotifier.value;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(children: [
          Container(width: 32, height: 32,
            decoration: BoxDecoration(
              color: (colorIcono ?? accent).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 14, color: colorIcono ?? accent),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: PolarisColors.text)),
              const SizedBox(height: 1),
              Text(sub,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11,
                      color: PolarisColors.subdued)),
            ],
          )),
          const Icon(BootstrapIcons.chevron_right,
              size: 12, color: PolarisColors.subdued),
        ]),
      ),
    );
  }

  Widget _itemDanger({
    required IconData icon, required String label,
    required String sub, required VoidCallback onTap,
  }) => _item(
    icon: icon, label: label, sub: sub, onTap: onTap,
    colorIcono: PolarisColors.critical,
  );
}
