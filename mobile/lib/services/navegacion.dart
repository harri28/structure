import 'package:flutter/material.dart';

import '../models/models.dart';
import '../screens/home_shell_screen.dart';
import '../screens/login_screen.dart';
import '../screens/proyecto_selector_screen.dart';
import 'api_service.dart';
import 'storage.dart';

/// Decide a qué pantalla ir después de autenticar.
///
/// - Sin proyectos asignados → vuelve a Login con mensaje.
/// - Un solo proyecto → salta directo al HomeShell (igual que la web).
/// - Varios proyectos → muestra el selector.
///
/// Reemplaza la ruta actual, no apila.
Future<void> irDespuesDeLogin(BuildContext context) async {
  try {
    // Refresca permisos (por si cambiaron desde el último login) y trae la
    // lista de proyectos ya filtrada por el backend (`proyectos_visibles`).
    // Las dos consultas pueden ir en paralelo.
    final resultados = await Future.wait([
      ApiService.me(),
      ApiService.listarProyectos(),
      ApiService.getEmpresa(),  // refresca color y razón social en vivo
    ]);
    final proyectos = resultados[1] as List<Proyecto>;
    await Storage.setTieneVariosProyectos(proyectos.length > 1);
    if (!context.mounted) return;

    if (proyectos.isEmpty) {
      await Storage.clear();
      if (!context.mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No tienes proyectos asignados.'),
        backgroundColor: Colors.red,
      ));
      return;
    }

    if (proyectos.length == 1) {
      final p = proyectos.first;
      await Storage.setProyecto(p.id, p.nombre);
      if (!context.mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => HomeShellScreen(proyecto: p)),
      );
      return;
    }

    // Más de uno → selector
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const ProyectoSelectorScreen()),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Error cargando sesión: $e'),
      backgroundColor: Colors.red,
    ));
  }
}
