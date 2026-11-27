import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';

class PantallaLogin extends ConsumerStatefulWidget {
  const PantallaLogin({super.key});

  @override
  ConsumerState<PantallaLogin> createState() => _PantallaLoginState();
}

class _PantallaLoginState extends ConsumerState<PantallaLogin> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _clave = TextEditingController();
  final _servidor = TextEditingController();
  bool _enviando = false, _verClave = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ref.read(sesionProvider.notifier).servidorActual().then((s) {
      if (mounted) _servidor.text = s;
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _clave.dispose();
    _servidor.dispose();
    super.dispose();
  }

  Future<void> _ingresar() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      await ref.read(sesionProvider.notifier).iniciar(email: _email.text, password: _clave.text, servidor: _servidor.text);
    } catch (e) {
      final err = ErrorApi.de(e);
      setState(() => _error = err.sinConexion
          ? 'No se pudo conectar con ${_servidor.text}. Revisa la dirección del servidor y la red.'
          : err.status == 401
              ? 'Correo o contraseña incorrectos'
              : err.toString());
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(Icons.point_of_sale, size: 56, color: t.colorScheme.primary),
                      const SizedBox(height: 12),
                      Text('Cultura Fit POS', textAlign: TextAlign.center, style: t.textTheme.headlineSmall),
                      const SizedBox(height: 4),
                      Text('Inicia sesión para registrar este equipo en tu caja',
                          textAlign: TextAlign.center, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                      const SizedBox(height: 28),
                      TextFormField(
                        controller: _email,
                        decoration: const InputDecoration(labelText: 'Correo', prefixIcon: Icon(Icons.mail_outline)),
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        validator: (v) => v == null || !v.contains('@') ? 'Ingresa tu correo' : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _clave,
                        obscureText: !_verClave,
                        decoration: InputDecoration(
                          labelText: 'Contraseña',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _verClave ? 'Ocultar' : 'Mostrar',
                            icon: Icon(_verClave ? Icons.visibility_off : Icons.visibility),
                            onPressed: () => setState(() => _verClave = !_verClave),
                          ),
                        ),
                        autofillHints: const [AutofillHints.password],
                        onFieldSubmitted: (_) => _ingresar(),
                        validator: (v) => v == null || v.length < 8 ? 'Mínimo 8 caracteres' : null,
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        Text(_error!, style: TextStyle(color: t.colorScheme.error)),
                      ],
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _enviando ? null : _ingresar,
                        child: _enviando
                            ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                            : const Text('Ingresar'),
                      ),
                      const SizedBox(height: 16),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text('Servidor'),
                        subtitle: Text(_servidor.text, maxLines: 1, overflow: TextOverflow.ellipsis),
                        children: [
                          TextFormField(
                            controller: _servidor,
                            keyboardType: TextInputType.url,
                            inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
                            decoration: const InputDecoration(
                              labelText: 'Dirección de la API',
                              helperText: 'Emulador: http://10.0.2.2:8080/api/v1 · Celular: http://IP-de-la-PC:8080/api/v1',
                              helperMaxLines: 2,
                            ),
                            onChanged: (_) => setState(() {}),
                            validator: (v) => v == null || !v.startsWith('http') ? 'Debe empezar con http:// o https://' : null,
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
