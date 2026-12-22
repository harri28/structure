import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../widgets/app_drawer.dart';

/// Pantalla genérica para sublinks del sidebar web que todavía no tienen
/// implementación en mobile (Avance Físico, Guías, Consumo, Req vs
/// Atenciones, etc.). Mantiene el desglose completo del sidebar para que
/// el usuario vea exactamente las mismas opciones que en la web, aunque
/// algunas aún no puedan operarse desde el celular.
class PantallaProximamente extends StatelessWidget {
  final Proyecto proyecto;
  final String   titulo;
  final String?  descripcion;

  const PantallaProximamente({
    super.key,
    required this.proyecto,
    required this.titulo,
    this.descripcion,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: proyecto),
      appBar: AppBar(title: Text(titulo)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72, height: 72,
                decoration: BoxDecoration(
                  color: PolarisColors.subtle,
                  shape: BoxShape.circle,
                  border: Border.all(color: PolarisColors.divider),
                ),
                child: const Icon(BootstrapIcons.hourglass_split,
                    size: 30, color: PolarisColors.subdued),
              ),
              const SizedBox(height: 16),
              Text(titulo,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600,
                    color: PolarisColors.text,
                  )),
              const SizedBox(height: 6),
              Text(
                descripcion ??
                    'Este módulo ya está en la web. '
                    'Pronto estará disponible desde la app móvil.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13, color: PolarisColors.subdued, height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: PolarisColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text('PRÓXIMAMENTE',
                    style: TextStyle(
                      fontSize: 10, color: PolarisColors.warning,
                      fontWeight: FontWeight.w700, letterSpacing: 0.6,
                    )),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
