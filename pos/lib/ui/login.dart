import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import 'componentes.dart';
import 'tema.dart';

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

  Future<void> _abrirRecuperarClave() async {
    final correoCtrl = TextEditingController(text: _email.text.trim());
    final tokenCtrl = TextEditingController();
    final nuevaCtrl = TextEditingController();
    var paso = 1;
    var enviando = false;
    String? mensaje;
    String? err;

    final listo = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: Text(paso == 1 ? 'Recuperar contraseña' : 'Restablecer contraseña'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (err != null) ...[
                    BannerAviso(texto: err!, tono: TonoInsignia.rojo),
                    const SizedBox(height: 10),
                  ],
                  if (mensaje != null) ...[
                    BannerAviso(texto: mensaje!, tono: TonoInsignia.verde),
                    const SizedBox(height: 10),
                  ],
                  if (paso == 1) ...[
                    TextField(
                      controller: correoCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Correo registrado'),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => setSt(() {
                          err = null;
                          paso = 2;
                        }),
                        child: const Text('Ya tengo un código'),
                      ),
                    ),
                  ] else ...[
                    TextField(
                      controller: tokenCtrl,
                      decoration: const InputDecoration(labelText: 'Código / token de recuperación'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: nuevaCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Nueva contraseña (mín. 8 caracteres)'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: enviando
                  ? null
                  : () async {
                      final api = ref.read(apiProvider)..servidor = _servidor.text.trim();
                      setSt(() {
                        enviando = true;
                        err = null;
                      });
                      try {
                        if (paso == 1) {
                          final r = await api.post('/auth/recuperar-clave', {'email': correoCtrl.text.trim()}, publica: true);
                          if (r['token_dev'] != null) tokenCtrl.text = '${r['token_dev']}';
                          setSt(() {
                            mensaje = '${r['mensaje'] ?? 'Revisa tu correo.'}';
                            paso = 2;
                          });
                        } else {
                          await api.post(
                            '/auth/restablecer-clave',
                            {'token': tokenCtrl.text.trim(), 'password_nueva': nuevaCtrl.text},
                            publica: true,
                          );
                          if (c.mounted) Navigator.pop(c, true);
                        }
                      } catch (e) {
                        setSt(() => err = ErrorApi.de(e).toString());
                      } finally {
                        if (c.mounted) setSt(() => enviando = false);
                      }
                    },
              child: Text(enviando ? 'Enviando…' : (paso == 1 ? 'Enviar instrucciones' : 'Cambiar contraseña')),
            ),
          ],
        ),
      ),
    );
    correoCtrl.dispose();
    tokenCtrl.dispose();
    nuevaCtrl.dispose();
    if (listo == true && mounted) {
      avisar(context, 'Contraseña actualizada. Ya puedes iniciar sesión.');
    }
  }

  Future<void> _abrirAceptarInvitacion() async {
    final tokenCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final telCtrl = TextEditingController();
    var enviando = false;
    String? err;

    final activado = await showDialog<Map<String, String>>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: const Text('Aceptar invitación'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (err != null) ...[
                    BannerAviso(texto: err!, tono: TonoInsignia.rojo),
                    const SizedBox(height: 10),
                  ],
                  TextField(controller: tokenCtrl, decoration: const InputDecoration(labelText: 'Código de invitación')),
                  const SizedBox(height: 10),
                  TextField(controller: passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Contraseña nueva (mín. 8 caracteres)')),
                  const SizedBox(height: 10),
                  TextField(controller: telCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Teléfono (opcional)')),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
            FilledButton(
              onPressed: enviando
                  ? null
                  : () async {
                      if (tokenCtrl.text.trim().length < 16 || passCtrl.text.length < 8) {
                        setSt(() => err = 'Verifica el código de invitación y una contraseña de mínimo 8 caracteres.');
                        return;
                      }
                      setSt(() {
                        enviando = true;
                        err = null;
                      });
                      try {
                        final api = ref.read(apiProvider)..servidor = _servidor.text.trim();
                        final r = await api.post('/auth/aceptar-invitacion', {
                          'token': tokenCtrl.text.trim(),
                          'password': passCtrl.text,
                          if (telCtrl.text.trim().isNotEmpty) 'telefono': telCtrl.text.trim(),
                        }, publica: true);
                        final mail = ((r['perfil'] as Map?)?['usuario'] as Map?)?['email']?.toString() ?? '';
                        if (c.mounted) Navigator.pop(c, {'email': mail, 'password': passCtrl.text});
                      } catch (e) {
                        setSt(() => err = ErrorApi.de(e).toString());
                      } finally {
                        if (c.mounted) setSt(() => enviando = false);
                      }
                    },
              child: Text(enviando ? 'Activando…' : 'Activar cuenta'),
            ),
          ],
        ),
      ),
    );
    tokenCtrl.dispose();
    passCtrl.dispose();
    telCtrl.dispose();
    if (activado != null && mounted) {
      if ((activado['email'] ?? '').isNotEmpty) {
        _email.text = activado['email']!;
        _clave.text = activado['password']!;
        await _ingresar();
      } else {
        avisar(context, 'Cuenta activada. Inicia sesión con tu correo y contraseña.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final oscuro = ref.watch(temaProvider) == ThemeMode.dark;
    final ancho = MediaQuery.sizeOf(context).width;
    final escritorio = ancho >= 900;

    final formulario = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: EntradaAnimada(
            child: Form(
              key: _form,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!escritorio) ...[
                      Row(children: [
                        Icon(Icons.fitness_center, color: p.marca, size: 24),
                        const SizedBox(width: 8),
                        Text('Cultura Fit', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: p.tinta)),
                      ]),
                      const SizedBox(height: 20),
                    ],
                    Text('Iniciar sesión', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600, color: p.tinta, letterSpacing: -0.4)),
                    const SizedBox(height: 4),
                    Text('Ingresa con tu cuenta de empleado.', style: TextStyle(fontSize: 14, color: p.tenue)),
                    const SizedBox(height: 24),
                    if (_error != null) ...[
                      BannerAviso(texto: _error!, tono: TonoInsignia.rojo, icono: Icons.error_outline),
                      const SizedBox(height: 16),
                    ],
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
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: _enviando ? null : _ingresar,
                      child: _enviando
                          ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                          : const Text('Entrar'),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: _enviando ? null : _abrirRecuperarClave,
                          child: const Text('¿Olvidaste tu contraseña?'),
                        ),
                        TextButton(
                          onPressed: _enviando ? null : _abrirAceptarInvitacion,
                          child: const Text('Tengo invitación'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text('Servidor API', style: TextStyle(fontSize: 13, color: p.tenue)),
                      subtitle: Text(_servidor.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.tinta)),
                      children: [
                        TextFormField(
                          controller: _servidor,
                          keyboardType: TextInputType.url,
                          inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
                          decoration: const InputDecoration(
                            labelText: 'URL base de la API',
                            helperText: 'PC/Web: http://localhost:8080/api/v1 · Android: http://10.0.2.2:8080/api/v1',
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
    );

    return Scaffold(
      body: Stack(
        children: [
          if (escritorio)
            Row(
              children: [
                Expanded(
                  child: Container(
                    color: p.barra,
                    padding: const EdgeInsets.all(40),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(children: [
                          Icon(Icons.fitness_center, color: Color(0xFF34D399), size: 24),
                          SizedBox(width: 10),
                          Text('Cultura Fit', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white)),
                        ]),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Ventas, caja, inventario y reportes de tus sucursales en un solo lugar.',
                              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600, color: Colors.white, height: 1.2),
                            ),
                            SizedBox(height: 12),
                            Text('Suplementos deportivos · Ayacucho · PEN (S/)', style: TextStyle(fontSize: 14, color: Colors.white60)),
                          ],
                        ),
                        const Text('POS Multi-Sucursal Offline-First', style: TextStyle(fontSize: 12, color: Colors.white38)),
                      ],
                    ),
                  ),
                ),
                Expanded(child: formulario),
              ],
            )
          else
            SafeArea(child: formulario),
          Positioned(
            top: 14,
            right: 14,
            child: SafeArea(
              child: IconButton.outlined(
                tooltip: oscuro ? 'Cambiar a modo claro' : 'Cambiar a modo oscuro',
                icon: Icon(oscuro ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 18),
                onPressed: () => ref.read(temaProvider.notifier).alternar(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
