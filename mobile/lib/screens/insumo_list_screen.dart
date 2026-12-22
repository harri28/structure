import 'dart:async';

import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../utils/format.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_drawer.dart';
import 'insumo_detail_screen.dart';

/// Pantalla de consulta de insumos del proyecto. Dos modos:
///   - `presupuesto`: muestra arriba un resumen financiero (CD / GG / Util /
///     IGV / Total + barra de avance) y abajo la lista con el saldo
///     disponible y una mini barra por insumo (ejecutado vs cupo).
///   - `almacen`: enfocado en stock físico actual. Mismo layout de lista
///     pero sin hero financiero.
enum InsumoModo { presupuesto, almacen }

class InsumoListScreen extends StatefulWidget {
  final Proyecto   proyecto;
  final InsumoModo modo;

  const InsumoListScreen({
    super.key, required this.proyecto, required this.modo,
  });

  @override
  State<InsumoListScreen> createState() => _InsumoListScreenState();
}

class _InsumoListScreenState extends State<InsumoListScreen> {
  late Future<List<Insumo>> _future;
  Future<PresupuestoResumen>? _resumen;
  String  _query = '';
  Timer?  _debounce;

  bool get _esPresup => widget.modo == InsumoModo.presupuesto;

  @override
  void initState() {
    super.initState();
    _future = _cargar('');
    if (_esPresup) {
      _resumen = ApiService.presupuestoResumen(widget.proyecto.id);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<List<Insumo>> _cargar(String q) {
    if (widget.modo == InsumoModo.almacen) {
      return ApiService.listarStock(widget.proyecto.id, query: q);
    }
    return ApiService.buscarInsumos(widget.proyecto.id, q);
  }

  void _onQuery(String v) {
    _query = v;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() { _future = _cargar(_query); });
    });
  }

  Future<void> _refrescar() async {
    setState(() {
      _future = _cargar(_query);
      if (_esPresup) {
        _resumen = ApiService.presupuestoResumen(widget.proyecto.id);
      }
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      bottomNavigationBar: AppBottomNav(
        proyecto: widget.proyecto,
        activo: _esPresup ? TabActivo.presupuesto : TabActivo.almacen,
      ),
      appBar: AppBar(
        title: Text(_esPresup ? 'Presupuesto' : 'Stock de almacén'),
      ),
      body: RefreshIndicator(
        onRefresh: _refrescar,
        child: CustomScrollView(
          slivers: [
            if (_esPresup && _resumen != null)
              SliverToBoxAdapter(child: _heroResumen()),
            SliverToBoxAdapter(child: _buscador()),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
              sliver: _listaInsumos(),
            ),
          ],
        ),
      ),
    );
  }

  // ── Hero financiero ───────────────────────────────────────────────────

  Widget _heroResumen() => FutureBuilder<PresupuestoResumen>(
    future: _resumen,
    builder: (_, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: SizedBox(
            height: 24, width: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          )),
        );
      }
      if (snap.hasError) return const SizedBox.shrink();
      final r = snap.data!;
      if (!r.tienePresupuesto) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: PolarisColors.warning.withValues(alpha: 0.08),
              border: Border.all(
                color: PolarisColors.warning.withValues(alpha: 0.3)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(children: [
              const Icon(BootstrapIcons.info_circle,
                  color: PolarisColors.warning, size: 18),
              const SizedBox(width: 10),
              Expanded(child: Text(
                'Este proyecto aún no tiene un presupuesto cargado. '
                '${r.totalInsumos == 0 ? "" : "(${r.totalInsumos} insumos)"}'
                    .trim(),
                style: const TextStyle(fontSize: 12, color: PolarisColors.text),
              )),
            ]),
          ),
        );
      }

      final accent = colorPrimarioNotifier.value;
      final pct = r.pctAvance.clamp(0, 100);
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Column(children: [
          // Card principal: Total + avance
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: PolarisColors.surface,
              border: Border.all(color: PolarisColors.divider),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(BootstrapIcons.cash_coin,
                        size: 15, color: accent),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(child: Text(
                    'Total del presupuesto',
                    style: TextStyle(fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: PolarisColors.subdued),
                  )),
                ]),
                const SizedBox(height: 10),
                Text(_soles(r.total),
                    style: const TextStyle(fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: PolarisColors.text, letterSpacing: -0.5)),
                const SizedBox(height: 12),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Avance ejecutado',
                        style: TextStyle(fontSize: 11,
                            color: PolarisColors.subdued)),
                    Text('${r.pctAvance.toStringAsFixed(1)}%',
                        style: TextStyle(fontSize: 12, color: accent,
                            fontWeight: FontWeight.w700)),
                  ]),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: pct / 100,
                    minHeight: 6,
                    backgroundColor: PolarisColors.subtle,
                    valueColor: AlwaysStoppedAnimation(accent),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_soles(r.costoEjecutado)} ejecutado de '
                  '${_soles(r.costoPresupuesto)}',
                  style: const TextStyle(
                      fontSize: 10.5, color: PolarisColors.subdued),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Grid 2×3 de descomposición financiera
          Row(children: [
            Expanded(child: _tileFinanciero('Costo directo',
                r.costoDirecto, null)),
            const SizedBox(width: 8),
            Expanded(child: _tileFinanciero('Gastos generales',
                r.gastosGenerales, r.pctGG)),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _tileFinanciero('Utilidad',
                r.utilidad, r.pctUtilidad)),
            const SizedBox(width: 8),
            Expanded(child: _tileFinanciero('IGV', r.igv, r.pctIGV)),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _tileFinanciero('Subtotal',
                r.subTotal, null, fuerte: true)),
            const SizedBox(width: 8),
            Expanded(child: _tileFinanciero('Costo de obra',
                r.costoObra, null, fuerte: true)),
          ]),
          if (r.supervision > 0) ...[
            const SizedBox(height: 8),
            _tileFinanciero('Supervisión', r.supervision, r.pctSupervision,
                full: true),
          ],
          const SizedBox(height: 14),
        ]),
      );
    },
  );

  Widget _tileFinanciero(String label, double valor, double? pct,
      {bool fuerte = false, bool full = false}) {
    final color = fuerte
        ? colorPrimarioNotifier.value
        : PolarisColors.text;
    return Container(
      width: full ? double.infinity : null,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text(label.toUpperCase(),
                style: const TextStyle(fontSize: 9, letterSpacing: 0.5,
                    color: PolarisColors.subdued,
                    fontWeight: FontWeight.w600))),
            if (pct != null && pct > 0)
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: PolarisColors.subtle,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text('${pct.toStringAsFixed(0)}%',
                    style: const TextStyle(fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: PolarisColors.subdued)),
              ),
          ]),
          const SizedBox(height: 6),
          Text(_soles(valor),
              style: TextStyle(fontSize: 13,
                  fontWeight: fuerte ? FontWeight.w800 : FontWeight.w600,
                  color: color)),
        ],
      ),
    );
  }

  // ── Buscador ──────────────────────────────────────────────────────────

  Widget _buscador() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
    child: TextField(
      onChanged: _onQuery,
      style: const TextStyle(fontSize: 13, color: PolarisColors.text),
      cursorColor: PolarisColors.text,
      decoration: const InputDecoration(
        hintText: 'Buscar por código o descripción',
        prefixIcon: Icon(BootstrapIcons.search, size: 16),
        prefixIconConstraints: BoxConstraints(minWidth: 40, minHeight: 20),
        isDense: true,
      ),
    ),
  );

  // ── Lista de insumos ──────────────────────────────────────────────────

  Widget _listaInsumos() => FutureBuilder<List<Insumo>>(
    future: _future,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const SliverToBoxAdapter(
          child: Padding(padding: EdgeInsets.all(28),
            child: Center(child: CircularProgressIndicator()),
          ),
        );
      }
      if (snap.hasError) {
        return SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Error: ${snap.error}',
              style: const TextStyle(color: PolarisColors.critical)),
        ));
      }
      final items = snap.data ?? const <Insumo>[];
      if (items.isEmpty) {
        return SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(children: [
            const Icon(BootstrapIcons.search,
                size: 28, color: PolarisColors.disabled),
            const SizedBox(height: 10),
            Text(_query.isEmpty
                ? (_esPresup
                    ? 'Sin insumos en el presupuesto.'
                    : 'Sin insumos en el almacén.')
                : 'Sin resultados para "$_query".',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 12, color: PolarisColors.subdued)),
          ]),
        ));
      }
      return SliverList.separated(
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 6),
        itemBuilder: (_, i) => _tarjetaInsumo(items[i]),
      );
    },
  );

  Widget _tarjetaInsumo(Insumo x) {
    final cupo  = double.tryParse(x.cantidadTotal)   ?? 0;
    final saldo = double.tryParse(x.saldoDisponible) ?? 0;
    final usado = ((cupo - saldo).clamp(0, cupo)).toDouble();
    final pctUsado = cupo > 0
        ? ((usado * 100 / cupo).clamp(0, 100)).toDouble()
        : 0.0;

    Color colorAvance;
    if (pctUsado >= 100) {
      colorAvance = PolarisColors.critical;
    } else if (pctUsado >= 80) {
      colorAvance = PolarisColors.warning;
    } else {
      colorAvance = colorPrimarioNotifier.value;
    }

    return Material(
      color: PolarisColors.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => InsumoDetailScreen(
            proyectoId: widget.proyecto.id, insumoId: x.id,
          ),
        )),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: PolarisColors.divider),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Text(x.descripcion,
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: PolarisColors.text))),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: PolarisColors.subtle,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(x.codigo.isEmpty ? '—' : x.codigo,
                      style: const TextStyle(fontSize: 10,
                          color: PolarisColors.subdued,
                          fontWeight: FontWeight.w600)),
                ),
              ]),
              const SizedBox(height: 10),
              if (_esPresup && cupo > 0) ...[
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${_num(saldo)} ${x.unidad} disponibles',
                      style: TextStyle(fontSize: 11.5,
                          color: colorAvance,
                          fontWeight: FontWeight.w700),
                    ),
                    Text('${pctUsado.toStringAsFixed(0)}% usado',
                        style: const TextStyle(fontSize: 10.5,
                            color: PolarisColors.subdued)),
                  ]),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: (pctUsado / 100).clamp(0, 1).toDouble(),
                    minHeight: 4,
                    backgroundColor: PolarisColors.subtle,
                    valueColor: AlwaysStoppedAnimation(colorAvance),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Cupo ${_num(cupo)} ${x.unidad} · '
                  'Usado ${_num(usado)} ${x.unidad}',
                  style: const TextStyle(fontSize: 10,
                      color: PolarisColors.subdued),
                ),
              ] else ...[
                Row(children: [
                  Icon(BootstrapIcons.box_seam,
                      size: 12, color: colorPrimarioNotifier.value),
                  const SizedBox(width: 6),
                  Text('${_num(saldo)} ${x.unidad}',
                      style: TextStyle(fontSize: 12.5,
                          color: colorPrimarioNotifier.value,
                          fontWeight: FontWeight.w700)),
                ]),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────

  String _soles(double n) => formatearSoles(n);

  String _num(double n) {
    final f = NumberFormat('#,##0.##', 'es_PE');
    return f.format(n);
  }
}
