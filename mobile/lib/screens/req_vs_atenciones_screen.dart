import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/app_drawer.dart';

/// "Req vs Atenciones" — matriz consolidada por insumo que muestra cuánto
/// se presupuestó, cuánto se solicitó (aprobado) y cuánto se atendió
/// (despachado en guías). Mismas reglas de dominio que la web.
class ReqVsAtencionesScreen extends StatefulWidget {
  final Proyecto proyecto;
  const ReqVsAtencionesScreen({super.key, required this.proyecto});

  @override
  State<ReqVsAtencionesScreen> createState() => _ReqVsAtencionesScreenState();
}

class _ReqVsAtencionesScreenState extends State<ReqVsAtencionesScreen> {
  late Future<List<VsAtencionFila>> _future;
  final _buscar = TextEditingController();
  String _filtro = '';

  @override
  void initState() {
    super.initState();
    _future = ApiService.reqVsAtenciones(widget.proyecto.id);
  }

  Future<void> _recargar() async {
    setState(() { _future = ApiService.reqVsAtenciones(widget.proyecto.id); });
    await _future;
  }

  List<VsAtencionFila> _aplicarFiltro(List<VsAtencionFila> filas) {
    if (_filtro.trim().isEmpty) return filas;
    final q = _filtro.toLowerCase();
    return filas.where((f) =>
        f.descripcion.toLowerCase().contains(q) ||
        f.codigo.toLowerCase().contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Req vs Atenciones'),
        actions: [
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _recargar,
        child: FutureBuilder<List<VsAtencionFila>>(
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
            final filas = snap.data ?? const <VsAtencionFila>[];
            final filtradas = _aplicarFiltro(filas);
            final totales = _totales(filas);
            return CustomScrollView(slivers: [
              SliverToBoxAdapter(child: _hero(totales, filas.length)),
              SliverToBoxAdapter(child: _buscador()),
              if (filtradas.isEmpty)
                SliverToBoxAdapter(child: _vacio())
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                  sliver: SliverList.separated(
                    itemCount: filtradas.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (_, i) => _fila(filtradas[i]),
                  ),
                ),
            ]);
          },
        ),
      ),
    );
  }

  // ── Hero con totales del proyecto ─────────────────────────────────────

  _Totales _totales(List<VsAtencionFila> fs) {
    double p = 0, s = 0, a = 0;
    int atendidosCompletos = 0;
    for (final f in fs) {
      p += f.presupuestado;
      s += f.solicitado;
      a += f.atendido;
      if (f.presupuestado > 0 && f.atendido >= f.presupuestado) {
        atendidosCompletos++;
      }
    }
    return _Totales(presupuestado: p, solicitado: s, atendido: a,
        completos: atendidosCompletos);
  }

  Widget _hero(_Totales t, int totalFilas) {
    final accent = colorPrimarioNotifier.value;
    final pctAtend = t.solicitado > 0
        ? ((t.atendido / t.solicitado) * 100).clamp(0, 100).toDouble()
        : 0.0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: PolarisColors.surface,
          border: Border.all(color: PolarisColors.divider),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(BootstrapIcons.bar_chart_steps,
                  size: 15, color: accent),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text('$totalFilas insumos consolidados',
                style: const TextStyle(fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: PolarisColors.text))),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text('${pctAtend.toStringAsFixed(0)}% atendido',
                  style: TextStyle(fontSize: 11, color: accent,
                      fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: pctAtend / 100,
              minHeight: 6,
              backgroundColor: PolarisColors.subtle,
              valueColor: AlwaysStoppedAnimation(accent),
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _miniKpi('Solicitado',
                _num(t.solicitado), PolarisColors.info)),
            Container(width: 1, height: 26, color: PolarisColors.divider),
            Expanded(child: _miniKpi('Atendido',
                _num(t.atendido), PolarisColors.success)),
            Container(width: 1, height: 26, color: PolarisColors.divider),
            Expanded(child: _miniKpi('Completos',
                '${t.completos}', accent)),
          ]),
        ]),
      ),
    );
  }

  Widget _miniKpi(String label, String valor, Color color) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label.toUpperCase(),
          style: const TextStyle(fontSize: 9, letterSpacing: 0.5,
              color: PolarisColors.subdued, fontWeight: FontWeight.w600)),
      const SizedBox(height: 2),
      Text(valor, style: TextStyle(fontSize: 14,
          fontWeight: FontWeight.w700, color: color)),
    ]),
  );

  // ── Buscador ──────────────────────────────────────────────────────────

  Widget _buscador() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
    child: TextField(
      controller: _buscar,
      onChanged: (v) => setState(() => _filtro = v),
      decoration: InputDecoration(
        hintText: 'Filtrar por insumo o código',
        prefixIcon: const Icon(BootstrapIcons.search, size: 14),
        prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 20),
        isDense: true,
        suffixIcon: _filtro.isEmpty ? null : IconButton(
          icon: const Icon(BootstrapIcons.x, size: 14),
          onPressed: () {
            _buscar.clear();
            setState(() => _filtro = '');
          },
        ),
      ),
    ),
  );

  // ── Fila consolidada por insumo ───────────────────────────────────────

  Widget _fila(VsAtencionFila f) {
    final referencia = f.presupuestado > 0 ? f.presupuestado : f.solicitado;
    final pctAtend = referencia > 0
        ? ((f.atendido / referencia) * 100).clamp(0, 100).toDouble()
        : 0.0;
    Color colorAvance;
    if (pctAtend >= 100) {
      colorAvance = PolarisColors.success;
    } else if (pctAtend >= 50) {
      colorAvance = colorPrimarioNotifier.value;
    } else if (pctAtend > 0) {
      colorAvance = PolarisColors.warning;
    } else {
      colorAvance = PolarisColors.disabled;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(f.descripcion,
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: PolarisColors.text))),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: PolarisColors.subtle,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(f.codigo,
                style: const TextStyle(fontSize: 10,
                    color: PolarisColors.subdued,
                    fontWeight: FontWeight.w600)),
          ),
        ]),
        if (f.tipo.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(f.tipo,
              style: const TextStyle(fontSize: 10.5,
                  color: PolarisColors.subdued)),
        ],
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _datoBreve('Presup.', _num(f.presupuestado),
              f.unidad, PolarisColors.subdued)),
          Expanded(child: _datoBreve('Solicit.', _num(f.solicitado),
              f.unidad, PolarisColors.info)),
          Expanded(child: _datoBreve('Atend.', _num(f.atendido),
              f.unidad, PolarisColors.success)),
          Expanded(child: _datoBreve('Saldo', _num(f.saldo),
              f.unidad, f.saldo < 0 ? PolarisColors.critical
                                    : PolarisColors.text)),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: (pctAtend / 100).clamp(0, 1).toDouble(),
            minHeight: 4,
            backgroundColor: PolarisColors.subtle,
            valueColor: AlwaysStoppedAnimation(colorAvance),
          ),
        ),
        const SizedBox(height: 3),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('${pctAtend.toStringAsFixed(0)}% atendido',
              style: TextStyle(fontSize: 10.5, color: colorAvance,
                  fontWeight: FontWeight.w600)),
          if (f.observaciones.isNotEmpty)
            Expanded(child: Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Text(f.observaciones,
                  textAlign: TextAlign.end,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.5,
                      color: PolarisColors.subdued,
                      fontStyle: FontStyle.italic)),
            )),
        ]),
      ]),
    );
  }

  Widget _datoBreve(String label, String valor, String unidad, Color color) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label.toUpperCase(),
                style: const TextStyle(fontSize: 8.5, letterSpacing: 0.3,
                    color: PolarisColors.subdued,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 1),
            Text(valor, style: TextStyle(fontSize: 12,
                fontWeight: FontWeight.w700, color: color),
                overflow: TextOverflow.ellipsis, maxLines: 1),
            if (unidad.isNotEmpty)
              Text(unidad.toLowerCase(),
                  style: const TextStyle(fontSize: 9.5,
                      color: PolarisColors.subdued),
                  overflow: TextOverflow.ellipsis, maxLines: 1),
          ],
        ),
      );

  // ── Vacío ─────────────────────────────────────────────────────────────

  Widget _vacio() => Padding(
    padding: const EdgeInsets.all(40),
    child: Column(children: [
      Container(width: 72, height: 72,
        decoration: BoxDecoration(
          color: PolarisColors.subtle, shape: BoxShape.circle,
          border: Border.all(color: PolarisColors.divider),
        ),
        child: const Icon(BootstrapIcons.inbox,
            size: 28, color: PolarisColors.subdued),
      ),
      const SizedBox(height: 14),
      Text(
        _filtro.isEmpty
            ? 'Sin requerimientos aprobados aún.'
            : 'Sin resultados para "$_filtro".',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: PolarisColors.subdued),
      ),
    ]),
  );

  // ── Helpers ───────────────────────────────────────────────────────────

  String _num(double n) {
    final f = NumberFormat('#,##0.##', 'es_PE');
    return f.format(n);
  }
}

class _Totales {
  final double presupuestado;
  final double solicitado;
  final double atendido;
  final int    completos;
  _Totales({
    required this.presupuestado, required this.solicitado,
    required this.atendido, required this.completos,
  });
}
