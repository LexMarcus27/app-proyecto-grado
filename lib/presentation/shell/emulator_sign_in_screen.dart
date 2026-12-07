import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/session_controller.dart';
import '../../domain/auth/auth_service.dart';

/// Visible only when the developer starts a debug build with local Auth.
class EmulatorSignInScreen extends ConsumerStatefulWidget {
  const EmulatorSignInScreen({super.key, required this.auth});

  final EmulatorPasswordAuth auth;

  @override
  ConsumerState<EmulatorSignInScreen> createState() =>
      _EmulatorSignInScreenState();
}

class _EmulatorSignInScreenState extends ConsumerState<EmulatorSignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _loading = false;

  Future<void> _signIn() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final session = await widget.auth.signIn(_email.text, _password.text);
      if (!mounted) return;
      _password.clear();
      ref.read(sessionControllerProvider.notifier).setSession(session);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'No se pudo iniciar sesión. Revisa la cuenta ficticia y el emulador.';
      });
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Acceso al emulador')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('Usa una cuenta ficticia del entorno local.'),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            enabled: !_loading,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Correo de prueba'),
          ),
          TextField(
            controller: _password,
            enabled: !_loading,
            obscureText: true,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Contraseña de prueba',
            ),
            onSubmitted: (_) => _signIn(),
          ),
          const SizedBox(height: 16),
          if (_error != null) Semantics(liveRegion: true, child: Text(_error!)),
          FilledButton(
            onPressed: _loading ? null : _signIn,
            child: Text(_loading ? 'Ingresando…' : 'Entrar'),
          ),
        ],
      ),
    ),
  );
}
