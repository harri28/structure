import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'config/theme.dart';
import 'screens/login_screen.dart';
import 'services/storage.dart';
import 'services/sync_worker.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Fechas en español (DateFormat('EEEE d MMM', 'es')).
  await initializeDateFormatting('es');

  // Carga del color de branding guardado para que la app arranque con el
  // último color conocido. Se refresca después via /api/empresa/.
  final hex = await Storage.getColorPrimario();
  colorPrimarioNotifier.value = colorDesdeHex(hex);

  // Arranca el watcher de conectividad y hace un primer intento de drenar
  // la cola si quedaron acciones de sesiones anteriores.
  SyncWorker.bootstrap();

  runApp(const SsGestionApp());
}

class SsGestionApp extends StatelessWidget {
  const SsGestionApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Color>(
      valueListenable: colorPrimarioNotifier,
      builder: (_, color, __) => MaterialApp(
        title: 'Inted',
        debugShowCheckedModeBanner: false,
        theme: construirTema(color),
        home: const LoginScreen(),
      ),
    );
  }
}
