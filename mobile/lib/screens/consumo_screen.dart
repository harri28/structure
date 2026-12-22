import 'package:bootstrap_icons/bootstrap_icons.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/models.dart';
import '../utils/format.dart';
import '../services/api_service.dart';
import '../widgets/app_drawer.dart';

/// Consumo de Almacén — agregado por insumo con filtros de tipo y rango de
/// fechas. Réplica de `almacen:consumo`.
class ConsumoScreen extends StatefulWidget {
  final Proyecto proyecto;
  const ConsumoScreen({super.key, required this.proyecto});

  @override
  State<ConsumoScreen> createState() => _ConsumoScreenState();
}

class _ConsumoScreenState extends State<ConsumoScreen> {
  late Future<ConsumoAlmacen> _future;
  String    _tipo = '';
  DateTime? _desde;
  DateTime? _hasta;

  // Mismos tipos que `presupuesto.models.TIPOS_RECURSO`.
  static const _tipos = <String, String>{
    '':            'Todos',
    'MATERIAL':    'Material',
    'MANO_OBRA':   'Mano de Obra',
    'EQUIPO':      'Equipo',
    'MAQUINARIA':  'Maquinaria',
    'SUBCONTRATO': 'Subcontrato',
    'OTRO':        'Otro',
  };

  @override
  void initState() {
    super.initState();
    _future = _cargar();
  }

  Future<ConsumoAlmacen> _cargar() => ApiService.consumoAlmacen(
    widget.proyecto.id,
    tipo:  _tipo,
    desde: _desde == null ? '' : DateFormat('yyyy-MM-dd').format(_desde!),
    hasta: _hasta == null ? '' : DateFormat('yyyy-MM-dd').format(_hasta!),
  );

  Future<void> _recargar() async {
    setState(() { _future = _cargar(); });
    await _future;
  }

  Future<void> _elegirFecha(bool esDesde) async {
    final hoy = DateTime.now();
    final inicial = esDesde ? (_desde ?? hoy) : (_hasta ?? hoy);
    final f = await showDatePicker(
      context: context, initialDate: inicial,
      firstDate: DateTime(hoy.year - 5), lastDate: DateTime(hoy.year + 1),
    );
    if (f == null) return;
    setState(() {
      if (esDesde) { _desde = f; } else { _hasta = f; }
    });
    _recargar();
  }

  void _limpiarFiltros() {
    setState(() {
      _tipo = '';
      _desde = null;
      _hasta = null;
    });
    _recargar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: AppDrawer(proyecto: widget.proyecto),
      appBar: AppBar(
        title: const Text('Consumo de almacén'),
        actions: [
          IconButton(icon: const Icon(BootstrapIcons.arrow_clockwise, size: 16),
              onPressed: _recargar),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _recargar,
        child: FutureBuilder<ConsumoAlmacen>(
          future: _future,
          builder: (_, snap) {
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
            final c = snap.data!;
            return ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                _hero(c),
                const SizedBox(height: 10),
                _filtros(),
                const SizedBox(height: 14),
                if (c.items.isEmpty)
                  _vacio()
                else
                  for (final f in c.items) ...[
                    _fila(f),
                    const SizedBox(height: 6),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }

  // ── Hero ──────────────────────────────────────────────────────────────

  Widget _hero(ConsumoAlmacen c) {
    final accent = colorPrimarioNotifier.value;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Container(width: 48, height: 48,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Icon(BootstrapIcons.graph_up_arrow,
              size: 22, color: accent),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_soles(c.totalCosto),
                style: TextStyle(fontSize: 20, color: accent,
                    fontWeight: FontWeight.w800)),
            const Text('TOTAL CONSUMIDO',
                style: TextStyle(fontSize: 10, letterSpacing: 0.5,
                    color: PolarisColors.subdued,
                    fontWeight: FontWeight.w600)),
          ],
        )),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${c.totalInsumos}',
              style: const TextStyle(fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: PolarisColors.text)),
          const Text('Insumos',
              style: TextStyle(fontSize: 10, color: PolarisColors.subdued)),
        ]),
      ]),
    );
  }

  // ── Filtros ───────────────────────────────────────────────────────────

  Widget _filtros() {
    final hayFiltro = _tipo.isNotEmpty || _desde != null || _hasta != null;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(children: [
        Row(children: [
          Expanded(child: _tileFiltro(
            icon: BootstrapIcons.tag,
            label: 'Tipo',
            valor: _tipos[_tipo] ?? 'Todos',
            onTap: _menuTipo,
          )),
          const SizedBox(width: 8),
          Expanded(child: _tileFiltro(
            icon: BootstrapIcons.calendar_event,
            label: 'Desde',
            valor: _desde == null ? '—' : DateFormat('dd/MM/yy').format(_desde!),
            onTap: () => _elegirFecha(true),
          )),
          const SizedBox(width: 8),
          Expanded(child: _tileFiltro(
            icon: BootstrapIcons.calendar_event,
            label: 'Hasta',
            valor: _hasta == null ? '—' : DateFormat('dd/MM/yy').format(_hasta!),
            onTap: () => _elegirFecha(false),
          )),
        ]),
        if (hayFiltro) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _limpiarFiltros,
              icon: const Icon(BootstrapIcons.x_circle, size: 12),
              label: const Text('Limpiar',
                  style: TextStyle(fontSize: 11)),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _tileFiltro({
    required IconData icon, required String label,
    required String valor, required VoidCallback onTap,
  }) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: PolarisColors.subtle,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 10, color: PolarisColors.subdued),
          const SizedBox(width: 4),
          Text(label.toUpperCase(),
              style: const TextStyle(fontSize: 9, letterSpacing: 0.3,
                  color: PolarisColors.subdued,
                  fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 2),
        Text(valor,
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5,
                color: PolarisColors.text,
                fontWeight: FontWeight.w600)),
      ]),
    ),
  );

  Future<void> _menuTipo() async {
    final elegido = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: const BoxDecoration(
          color: PolarisColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: SafeArea(top: false, child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(width: 40, height: 4,
              decoration: BoxDecoration(
                color: PolarisColors.disabled,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 10),
            for (final e in _tipos.entries)
              ListTile(
                title: Text(e.value),
                trailing: _tipo == e.key
                    ? Icon(BootstrapIcons.check_lg, size: 16,
                        color: colorPrimarioNotifier.value)
                    : null,
                onTap: () => Navigator.pop(context, e.key),
              ),
          ],
        )),
      ),
    );
    if (elegido != null) {
      setState(() => _tipo = elegido);
      _recargar();
    }
  }

  // ── Fila ──────────────────────────────────────────────────────────────

  Widget _fila(ConsumoFila f) {
    final accent = colorPrimarioNotifier.value;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PolarisColors.surface,
        border: Border.all(color: PolarisColors.divider),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(f.descripcion,
                maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: PolarisColors.text)),
            const SizedBox(height: 4),
            Wrap(spacing: 8, runSpacing: 2, children: [
              if (f.tipoDisplay.isNotEmpty)
                _chipMini(f.tipoDisplay, PolarisColors.subdued),
              Text('${_num(f.totalCantidad)} ${f.unidad}',
                  style: const TextStyle(fontSize: 11,
                      color: PolarisColors.text,
                      fontWeight: FontWeight.w600)),
              Text('${f.numRegistros} '
                   '${f.numRegistros == 1 ? "salida" : "salidas"}',
                  style: const TextStyle(fontSize: 10.5,
                      color: PolarisColors.subdued)),
            ]),
          ],
        )),
        const SizedBox(width: 10),
        Text(_soles(f.totalCosto),
            style: TextStyle(fontSize: 13, color: accent,
                fontWeight: FontWeight.w800)),
      ]),
    );
  }

  Widget _chipMini(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: PolarisColors.subtle,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(label,
        style: TextStyle(fontSize: 9.5, color: color,
            fontWeight: FontWeight.w600, letterSpacing: 0.2)),
  );

  Widget _vacio() => Padding(
    padding: const EdgeInsets.all(40),
    child: Column(children: [
      Container(width: 72, height: 72,
        decoration: BoxDecoration(
          color: PolarisColors.subtle, shape: BoxShape.circle,
          border: Border.all(color: PolarisColors.divider),
        ),
        child: const Icon(BootstrapIcons.graph_up_arrow,
            size: 28, color: PolarisColors.subdued),
      ),
      const SizedBox(height: 14),
      const Text('Sin salidas registradas en el rango.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: PolarisColors.subdued)),
    ]),
  );

  // ── Helpers ───────────────────────────────────────────────────────────

  String _soles(double n) => formatearSoles(n);

  String _num(double n) {
    final f = NumberFormat('#,##0.##', 'es_PE');
    return f.format(n);
  }
}
