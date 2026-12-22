import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_drawer.dart';

/// Pantalla de Empresa en mobile — **solo lectura**.
///
/// Por diseño, toda la configuración de la empresa (razón social, RUC,
/// dirección, contacto, moneda, IGV, color primario y **logo**) se
/// administra desde la web. La app móvil sólo la muestra para consulta.
/// Así se evita que dos lados puedan editar en paralelo y se pisen.
class ConfigEmpresaScreen extends StatefulWidget {
  final Proyecto proyecto;
  const ConfigEmpresaScreen({super.key, required this.proyecto});

  @override
  State<ConfigEmpresaScreen> createState() => _ConfigEmpresaScreenState();
}

class _ConfigEmpresaScreenState extends State<ConfigEmpresaScreen> {
  late Future<ConfigEmpresa> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.getEmpresa();
  }

  Future<void> _recargar() async {
    setState(() { _future = ApiService.getEmpresa(); });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Empresa'),
        actions: [
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      body: FutureBuilder<ConfigEmpresa>(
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
          final e = snap.data!;
          return RefreshIndicator(
            onRefresh: _recargar,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                _hero(e),
                const SizedBox(height: 14),
                _nota(),
                const SizedBox(height: 14),
                _seccion('Identidad', BootstrapIcons.building, [
                  _info('Razón social', e.razonSocial),
                  _info('RUC', e.ruc.isEmpty ? '—' : e.ruc),
                ]),
                const SizedBox(height: 14),
                _seccion('Contacto', BootstrapIcons.envelope, [
                  _info('Dirección', e.direccion.isEmpty ? '—' : e.direccion),
                  _info('Teléfono',  e.telefono.isEmpty  ? '—' : e.telefono),
                  _info('E-mail',    e.email.isEmpty     ? '—' : e.email),
                  _info('Sitio web', e.web.isEmpty       ? '—' : e.web),
                ]),
                const SizedBox(height: 14),
                _seccion('Fiscal', BootstrapIcons.receipt, [
                  _info('Moneda', e.moneda),
                  _info('IGV', '${e.igv}%'),
                ]),
                const SizedBox(height: 14),
                _seccion('Color primario', BootstrapIcons.palette, [
                  Row(children: [
                    Container(width: 32, height: 32,
                      decoration: BoxDecoration(
                        color: colorDesdeHex(e.colorPrimario),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: PolarisColors.divider),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(e.colorPrimario.toUpperCase(),
                        style: const TextStyle(fontSize: 13,
                            color: PolarisColors.text,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w600))),
                  ]),
                ]),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── Hero con el logo + razón social ───────────────────────────────────

  Widget _hero(ConfigEmpresa e) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(children: [
        Container(
          width: 120, height: 120,
          decoration: BoxDecoration(
            color: PolarisColors.subtle,
            border: Border.all(color: PolarisColors.divider),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: e.logoUrl.isEmpty
              ? const Icon(BootstrapIcons.image,
                  size: 40, color: PolarisColors.disabled)
              : ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Image.network(
                    e.logoUrl, fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                        BootstrapIcons.image_alt,
                        size: 32, color: PolarisColors.disabled),
                  ),
                ),
        ),
        const SizedBox(height: 12),
        Text(e.razonSocial.isEmpty ? '—' : e.razonSocial,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15,
                fontWeight: FontWeight.w700,
                color: PolarisColors.text)),
        if (e.ruc.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text('RUC ${e.ruc}',
              style: const TextStyle(fontSize: 11.5,
                  color: PolarisColors.subdued)),
        ],
      ]),
    );
  }

  // ── Nota explicativa ──────────────────────────────────────────────────

  Widget _nota() => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: PolarisColors.info.withValues(alpha: 0.08),
      border: Border.all(color: PolarisColors.info.withValues(alpha: 0.25)),
      borderRadius: BorderRadius.circular(10),
    ),
    child: const Row(children: [
      Icon(BootstrapIcons.info_circle,
          size: 16, color: PolarisColors.info),
      SizedBox(width: 10),
      Expanded(child: Text(
        'La configuración de la empresa se administra desde la web — '
        'esta pantalla es solo de consulta.',
        style: TextStyle(fontSize: 11.5,
            color: PolarisColors.text, height: 1.4),
      )),
    ]),
  );

  // ── Building blocks ───────────────────────────────────────────────────

  Widget _seccion(String titulo, IconData icono, List<Widget> hijos) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(icono, size: 14, color: PolarisColors.subdued),
            const SizedBox(width: 8),
            Text(titulo,
                style: const TextStyle(fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: PolarisColors.text)),
          ]),
          const SizedBox(height: 10),
          ...hijos,
        ],
      ),
    );
  }

  Widget _info(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 110,
        child: Text(label.toUpperCase(),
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
