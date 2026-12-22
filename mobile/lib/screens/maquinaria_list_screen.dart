import 'dart:async';

import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_drawer.dart';
import 'maquinaria_detail_screen.dart';

/// Catálogo de máquinas activas (compartido entre proyectos). Desde acá el
/// Jefe de Obra elige una para ver sus partes diarios del proyecto activo.
class MaquinariaListScreen extends StatefulWidget {
  final Proyecto proyecto;
  const MaquinariaListScreen({super.key, required this.proyecto});
  @override
  State<MaquinariaListScreen> createState() => _MaquinariaListScreenState();
}

class _MaquinariaListScreenState extends State<MaquinariaListScreen> {
  late Future<List<Maquinaria>> _future;
  final _buscar = TextEditingController();
  String _query = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _future = ApiService.listarMaquinarias();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _recargar() async {
    setState(() {
      _future = ApiService.listarMaquinarias(query: _query);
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
        title: const Text('Maquinaria'),
        actions: [
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: TextField(
            controller: _buscar,
            onChanged: _onQuery,
            decoration: InputDecoration(
              hintText: 'Buscar por código, nombre o placa',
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
          child: FutureBuilder<List<Maquinaria>>(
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
              final maqs = snap.data ?? const <Maquinaria>[];
              if (maqs.isEmpty) return _vacio();
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                itemCount: maqs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (_, i) => _tarjeta(maqs[i]),
              );
            },
          ),
        )),
      ]),
    );
  }

  Widget _tarjeta(Maquinaria m) {
    final accent = colorPrimarioNotifier.value;
    final icono = _iconoPorTipo(m.tipoEquipo);
    return Material(
      color: PolarisColors.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => MaquinariaDetailScreen(
            proyecto: widget.proyecto, maquinaria: m,
          ),
        )),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: PolarisColors.divider),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(icono, size: 20, color: accent),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Text(m.nombre,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: PolarisColors.text))),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: PolarisColors.subtle,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(m.codigo.isEmpty ? '—' : m.codigo,
                        style: const TextStyle(fontSize: 10,
                            color: PolarisColors.subdued,
                            fontWeight: FontWeight.w600)),
                  ),
                ]),
                const SizedBox(height: 4),
                Wrap(spacing: 10, runSpacing: 2, children: [
                  if (m.tipoEquipo.isNotEmpty)
                    _mini(BootstrapIcons.gear_wide_connected, m.tipoEquipo),
                  if (m.placa.isNotEmpty)
                    _mini(BootstrapIcons.credit_card_2_front, m.placa),
                  if (m.operador.isNotEmpty)
                    _mini(BootstrapIcons.person, m.operador),
                ]),
              ],
            )),
            const SizedBox(width: 6),
            const Icon(BootstrapIcons.chevron_right,
                size: 12, color: PolarisColors.subdued),
          ]),
        ),
      ),
    );
  }

  Widget _mini(IconData icon, String texto) => Row(mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 10, color: PolarisColors.subdued),
      const SizedBox(width: 3),
      Text(texto,
          style: const TextStyle(fontSize: 10.5,
              color: PolarisColors.subdued)),
    ]);

  Widget _vacio() => ListView(children: [Padding(
    padding: const EdgeInsets.all(40),
    child: Column(children: [
      Container(width: 72, height: 72,
        decoration: BoxDecoration(
          color: PolarisColors.subtle, shape: BoxShape.circle,
          border: Border.all(color: PolarisColors.divider),
        ),
        child: const Icon(BootstrapIcons.truck,
            size: 28, color: PolarisColors.subdued),
      ),
      const SizedBox(height: 14),
      Text(
        _query.isEmpty
            ? 'No hay máquinas registradas.'
            : 'Sin resultados para "$_query".',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: PolarisColors.subdued),
      ),
    ]),
  )]);

  IconData _iconoPorTipo(String tipo) {
    final t = tipo.toLowerCase();
    if (t.contains('camion') || t.contains('camión') || t.contains('volquete')) {
      return BootstrapIcons.truck;
    }
    if (t.contains('grua') || t.contains('grúa')) {
      return BootstrapIcons.arrow_up_square;
    }
    if (t.contains('retro') || t.contains('excav')) {
      return BootstrapIcons.tools;
    }
    if (t.contains('compact') || t.contains('rodillo') || t.contains('vibr')) {
      return BootstrapIcons.disc;
    }
    return BootstrapIcons.gear_wide_connected;
  }
}
