import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_drawer.dart';

/// Pantalla "Mi perfil". Muestra los datos del usuario autenticado y permite
/// editar algunos campos (nombre, email, cargo, teléfono). El rol y el
/// username no son editables desde la app — los asigna un administrador.
class PerfilScreen extends StatefulWidget {
  final Proyecto proyecto;
  const PerfilScreen({super.key, required this.proyecto});

  @override
  State<PerfilScreen> createState() => _PerfilScreenState();
}

class _PerfilScreenState extends State<PerfilScreen> {
  late Future<Map<String, dynamic>> _future;

  final _firstName  = TextEditingController();
  final _lastName   = TextEditingController();
  final _email      = TextEditingController();
  final _cargo      = TextEditingController();
  final _telefono   = TextEditingController();

  String _username = '';
  String _rol      = '';
  bool   _modoEditar = false;
  bool   _guardando  = false;

  @override
  void initState() {
    super.initState();
    _future = _cargar();
  }

  Future<Map<String, dynamic>> _cargar() async {
    final data = await ApiService.miPerfil();
    _firstName.text = data['first_name'] ?? '';
    _lastName.text  = data['last_name'] ?? '';
    _email.text     = data['email'] ?? '';
    _cargo.text     = data['cargo'] ?? '';
    _telefono.text  = data['telefono'] ?? '';
    _username = data['username'] ?? '';
    _rol      = data['rol'] ?? '';
    return data;
  }

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    try {
      await ApiService.editarMiPerfil({
        'first_name': _firstName.text.trim(),
        'last_name':  _lastName.text.trim(),
        'email':      _email.text.trim(),
        'cargo':      _cargo.text.trim(),
        'telefono':   _telefono.text.trim(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Perfil actualizado.'),
      ));
      setState(() => _modoEditar = false);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString()),
        backgroundColor: Colors.red,
      ));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Mi perfil'),
        actions: [
          if (!_modoEditar)
            IconButton(
              icon: const Icon(BootstrapIcons.pencil_square, size: 18),
              tooltip: 'Editar',
              onPressed: () => setState(() => _modoEditar = true),
            ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(padding: const EdgeInsets.all(24),
                child: Text('Error: ${snap.error}'));
          }
          final nombreCompleto =
              '${_firstName.text} ${_lastName.text}'.trim();
          final inicial = nombreCompleto.isEmpty
              ? '?' : nombreCompleto[0].toUpperCase();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // ── Cabecera ────────────────────────────────────────────
              Center(
                child: Column(children: [
                  Container(
                    width: 84, height: 84,
                    decoration: BoxDecoration(
                      color: colorPrimarioNotifier.value.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(inicial,
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                          color: colorPrimarioNotifier.value,
                        )),
                  ),
                  const SizedBox(height: 12),
                  Text(nombreCompleto.isEmpty ? _username : nombreCompleto,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600,
                          color: PolarisColors.text)),
                  const SizedBox(height: 2),
                  if (_rol.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: PolarisColors.info.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(_rol,
                          style: const TextStyle(
                            fontSize: 11, color: PolarisColors.info,
                            fontWeight: FontWeight.w600, letterSpacing: 0.3,
                          )),
                    ),
                  const SizedBox(height: 4),
                  Text('@$_username',
                      style: const TextStyle(
                          fontSize: 12, color: PolarisColors.subdued)),
                ]),
              ),
              const SizedBox(height: 22),

              // ── Datos personales ────────────────────────────────────
              _label('Datos personales'),
              Card(child: Column(children: [
                _campo('Nombres',   _firstName, editable: _modoEditar),
                const Divider(height: 1),
                _campo('Apellidos', _lastName,  editable: _modoEditar),
                const Divider(height: 1),
                _campo('E-mail',    _email,
                    editable: _modoEditar,
                    keyboard: TextInputType.emailAddress,
                    icono: BootstrapIcons.envelope),
                const Divider(height: 1),
                _campo('Teléfono',  _telefono,
                    editable: _modoEditar,
                    keyboard: TextInputType.phone,
                    icono: BootstrapIcons.telephone),
              ])),

              const SizedBox(height: 14),
              _label('Rol y cargo'),
              Card(child: Column(children: [
                _infoFijo('Rol asignado', _rol.isEmpty ? '—' : _rol,
                    icono: BootstrapIcons.shield_check),
                const Divider(height: 1),
                _campo('Cargo', _cargo,
                    editable: _modoEditar, icono: BootstrapIcons.briefcase),
                const Divider(height: 1),
                _infoFijo('Usuario', _username,
                    icono: BootstrapIcons.at),
              ])),

              // ── Botones ─────────────────────────────────────────────
              if (_modoEditar) ...[
                const SizedBox(height: 20),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _guardando
                          ? null
                          : () async {
                              // Revertir cambios no guardados
                              await _cargar();
                              if (!mounted) return;
                              setState(() => _modoEditar = false);
                            },
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _guardando ? null : _guardar,
                      child: _guardando
                          ? const SizedBox(
                              height: 18, width: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Text('Guardar'),
                    ),
                  ),
                ]),
              ],

              const SizedBox(height: 30),
            ],
          );
        },
      ),
    );
  }

  Widget _label(String texto) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
    child: Text(texto.toUpperCase(),
        style: const TextStyle(
            fontSize: 11, color: PolarisColors.subdued,
            fontWeight: FontWeight.w600, letterSpacing: 0.5)),
  );

  Widget _campo(String etiqueta, TextEditingController c, {
    required bool editable,
    TextInputType? keyboard,
    IconData? icono,
  }) => ListTile(
    leading: icono == null
        ? null
        : Icon(icono, size: 16, color: PolarisColors.subdued),
    title: Text(etiqueta,
        style: const TextStyle(
            fontSize: 11, color: PolarisColors.subdued,
            fontWeight: FontWeight.w500, letterSpacing: 0.3)),
    subtitle: editable
        ? TextField(
            controller: c,
            keyboardType: keyboard,
            decoration: const InputDecoration(
              isDense: true, border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
            style: const TextStyle(
                fontSize: 14, color: PolarisColors.text,
                fontWeight: FontWeight.w500),
          )
        : Text(c.text.isEmpty ? '—' : c.text,
            style: const TextStyle(
                fontSize: 14, color: PolarisColors.text,
                fontWeight: FontWeight.w500)),
  );

  Widget _infoFijo(String etiqueta, String valor, {IconData? icono}) =>
      ListTile(
        leading: icono == null
            ? null
            : Icon(icono, size: 16, color: PolarisColors.subdued),
        title: Text(etiqueta,
            style: const TextStyle(
                fontSize: 11, color: PolarisColors.subdued,
                fontWeight: FontWeight.w500, letterSpacing: 0.3)),
        subtitle: Text(valor,
            style: const TextStyle(
                fontSize: 14, color: PolarisColors.text,
                fontWeight: FontWeight.w500)),
      );
}
