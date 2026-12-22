import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../services/api_service.dart';
import '../services/navegacion.dart';
import '../services/storage.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _loading = false;
  bool _passVisible = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Si ya hay token, resolver a dónde ir (dashboard directo si hay 1 proyecto,
    // selector si hay varios) consultando /me y /proyectos.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final t = await Storage.getToken();
      if (t != null && mounted) {
        await irDespuesDeLogin(context);
      }
    });
  }

  Future<void> _submit() async {
    setState(() { _loading = true; _error = null; });
    try {
      await ApiService.login(_user.text.trim(), _pass.text);
      if (!mounted) return;
      await irDespuesDeLogin(context);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FutureBuilder<String>(
                    future: Storage.getLogoUrl(),
                    builder: (_, snap) {
                      final url = snap.data ?? '';
                      if (url.isEmpty) {
                        return Icon(Icons.business, size: 72,
                            color: colorPrimarioNotifier.value);
                      }
                      return SizedBox(
                        height: 96, width: 96,
                        child: Image.network(
                          url, fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => Icon(
                              Icons.business, size: 72,
                              color: colorPrimarioNotifier.value),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  FutureBuilder<String>(
                    future: Storage.getRazonSocial(),
                    builder: (_, snap) => Text(
                      snap.data ?? 'Inted',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _user,
                    decoration: const InputDecoration(
                        labelText: 'Usuario', border: OutlineInputBorder()),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _pass,
                    obscureText: !_passVisible,
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Contraseña',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(_passVisible
                            ? Icons.visibility_off
                            : Icons.visibility),
                        tooltip: _passVisible
                            ? 'Ocultar contraseña'
                            : 'Mostrar contraseña',
                        onPressed: () =>
                            setState(() => _passVisible = !_passVisible),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _loading ? null : _submit,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: _loading
                          ? const SizedBox(
                              height: 20, width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Ingresar', style: TextStyle(fontSize: 16)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
