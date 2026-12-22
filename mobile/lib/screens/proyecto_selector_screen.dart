import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/api_service.dart';
import '../services/storage.dart';
import 'home_shell_screen.dart';
import 'login_screen.dart';

class ProyectoSelectorScreen extends StatefulWidget {
  const ProyectoSelectorScreen({super.key});
  @override
  State<ProyectoSelectorScreen> createState() => _ProyectoSelectorScreenState();
}

class _ProyectoSelectorScreenState extends State<ProyectoSelectorScreen> {
  late Future<List<Proyecto>> _future;
  bool _redireccionando = false;

  @override
  void initState() {
    super.initState();
    _future = _cargarYDecidir();
  }

  /// Carga los proyectos y, si el usuario solo tiene UNO (caso típico del
  /// Jefe de Obra), salta directo al HomeShell sin mostrar la lista.
  Future<List<Proyecto>> _cargarYDecidir() async {
    final proyectos = await ApiService.listarProyectos();
    await Storage.setTieneVariosProyectos(proyectos.length > 1);
    if (!mounted) return proyectos;
    if (proyectos.length == 1 && !_redireccionando) {
      _redireccionando = true;
      final p = proyectos.first;
      await Storage.setProyecto(p.id, p.nombre);
      if (!mounted) return proyectos;
      Navigator.pushReplacement(context, MaterialPageRoute(
        builder: (_) => HomeShellScreen(proyecto: p),
      ));
    }
    return proyectos;
  }

  Future<void> _logout() async {
    await Storage.clear();
    if (!mounted) return;
    Navigator.pushReplacement(context,
        MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Seleccionar proyecto'),
        actions: [
          IconButton(icon: const Icon(Icons.logout), onPressed: _logout),
        ],
      ),
      body: FutureBuilder<List<Proyecto>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('No se pudo cargar: ${snap.error}'),
            ));
          }
          final proyectos = snap.data ?? [];
          if (_redireccionando || proyectos.length == 1) {
            // Mientras se dispara la navegación directa al home.
            return const Center(child: CircularProgressIndicator());
          }
          if (proyectos.isEmpty) {
            return const Center(child: Text('No tienes proyectos asignados.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: proyectos.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final p = proyectos[i];
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.construction)),
                  title: Text(p.nombre, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${p.codigo} · ${p.estado}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Storage.setProyecto(p.id, p.nombre);
                    if (!mounted) return;
                    Navigator.push(context, MaterialPageRoute(
                      builder: (_) => HomeShellScreen(proyecto: p),
                    ));
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
