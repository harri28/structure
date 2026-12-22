import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/sync_queue.dart';
import '../services/sync_worker.dart';

/// Pantalla de cola de sincronización: muestra todas las acciones pendientes
/// y con error; permite reintentar o descartar manualmente.
class ColaSyncScreen extends StatefulWidget {
  const ColaSyncScreen({super.key});
  @override
  State<ColaSyncScreen> createState() => _ColaSyncScreenState();
}

class _ColaSyncScreenState extends State<ColaSyncScreen> {
  late Future<List<PendingAction>> _future;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _refresh();
    _sub = SyncWorker.cambios.listen((_) {
      if (mounted) _refresh();
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _refresh() {
    setState(() { _future = SyncQueue.todas(); });
  }

  Future<void> _sincronizarTodo() async {
    await SyncWorker.procesarCola();
    _refresh();
  }

  Future<void> _reintentar(PendingAction a) async {
    await SyncQueue.reintentarYa(a.id);
    await SyncWorker.procesarCola();
    _refresh();
  }

  Future<void> _descartar(PendingAction a) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Descartar'),
        content: Text(
          'Descartar "${a.etiqueta}" (${a.resumen})? '
          'Los datos se pierden y no se enviarán al servidor.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    if (confirmar == true) {
      await SyncQueue.descartar(a.id);
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cola de sincronización'),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync),
            tooltip: 'Sincronizar ahora',
            onPressed: _sincronizarTodo,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async { await _sincronizarTodo(); },
        child: FutureBuilder<List<PendingAction>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final items = snap.data ?? [];
            if (items.isEmpty) {
              return ListView(children: const [Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: Text(
                  'Sin acciones pendientes.\n\nTodo lo que hagas offline\n'
                  'aparecerá acá mientras no haya red.',
                  textAlign: TextAlign.center,
                )),
              )]);
            }
            return ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final a = items[i];
                final esError = a.estado == 'ERROR';
                final fmt = DateFormat('dd/MM HH:mm');
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Icon(esError ? Icons.error_outline : Icons.cloud_upload_outlined,
                              color: esError ? Colors.red : Colors.orange, size: 20),
                          const SizedBox(width: 8),
                          Text(a.etiqueta,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: (esError ? Colors.red : Colors.orange).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(a.estado,
                                style: TextStyle(
                                    fontSize: 10,
                                    color: esError ? Colors.red : Colors.orange.shade800,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ]),
                        const SizedBox(height: 6),
                        Text(a.resumen, style: const TextStyle(fontSize: 12)),
                        const SizedBox(height: 4),
                        Text('Creado ${fmt.format(DateTime.fromMillisecondsSinceEpoch(a.createdAt))}'
                            ' · Intentos: ${a.intentos}',
                            style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        if (a.ultimoError != null && a.ultimoError!.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(a.ultimoError!,
                                style: const TextStyle(color: Colors.red, fontSize: 11)),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                          TextButton.icon(
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text('Reintentar'),
                            onPressed: () => _reintentar(a),
                          ),
                          TextButton.icon(
                            icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
                            label: const Text('Descartar', style: TextStyle(color: Colors.red)),
                            onPressed: () => _descartar(a),
                          ),
                        ]),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
