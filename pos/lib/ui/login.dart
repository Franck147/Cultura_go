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
          ? servidorFijo
              ? 'No se pudo conectar con el servidor. Revisa tu conexión a internet.'
              : 'No se pudo conectar con ${_servidor.text}. Revisa la dirección del servidor y la red.'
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
                  TextField(controller: passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Contraseña nueva (mín. 8)')),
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

  InputDecoration _campo(BuildContext context, String etiqueta, IconData icono, {Widget? sufijo}) {
    final p = context.paleta;
    final borde = OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.borde));
    return InputDecoration(
      labelText: etiqueta,
      prefixIcon: Icon(icono, size: 20, color: p.tenue),
      suffixIcon: sufijo,
      filled: true,
      fillColor: p.superficieAlt.withValues(alpha: 0.6),
      border: borde,
      enabledBorder: borde,
      focusedBorder: borde.copyWith(borderSide: BorderSide(color: p.marca, width: 1.6)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final oscuro = ref.watch(temaProvider) == ThemeMode.dark;
    final ancho = MediaQuery.sizeOf(context).width;
    final escritorio = ancho >= 900;

    final formulario = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: EntradaAnimada(
            child: Form(
              key: _form,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.asset('assets/marca/logo-cultura-fit.webp', height: 64, semanticLabel: 'Cultura Fit'),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text('Bienvenido de nuevo',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: p.tinta, letterSpacing: -0.3)),
                    const SizedBox(height: 4),
                    Text('Ingresa tus credenciales para administrar la tienda',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: p.tenue)),
                    const SizedBox(height: 26),
                    if (_error != null) ...[
                      BannerAviso(texto: _error!, tono: TonoInsignia.rojo, icono: Icons.error_outline),
                      const SizedBox(height: 16),
                    ],
                    TextFormField(
                      controller: _email,
                      decoration: _campo(context, 'Correo electrónico', Icons.mail_outline),
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      validator: (v) => v == null || !v.contains('@') ? 'Ingresa tu correo' : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _clave,
                      obscureText: !_verClave,
                      decoration: _campo(
                        context,
                        'Contraseña',
                        Icons.lock_outline,
                        sufijo: IconButton(
                          tooltip: _verClave ? 'Ocultar' : 'Mostrar',
                          icon: Icon(_verClave ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                          onPressed: () => setState(() => _verClave = !_verClave),
                        ),
                      ),
                      autofillHints: const [AutofillHints.password],
                      onFieldSubmitted: (_) => _ingresar(),
                      validator: (v) => v == null || v.length < 8 ? 'Mínimo 8 caracteres' : null,
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _enviando ? null : _abrirRecuperarClave,
                        child: const Text('¿Olvidaste tu contraseña?', style: TextStyle(fontSize: 13)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    FilledButton(
                      onPressed: _enviando ? null : _ingresar,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      child: _enviando
                          ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                          : const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [Text('Ingresar al sistema'), SizedBox(width: 8), Icon(Icons.arrow_forward, size: 18)],
                            ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('¿Te invitaron al equipo?', style: TextStyle(fontSize: 13, color: p.tenue)),
                        TextButton(
                          onPressed: _enviando ? null : _abrirAceptarInvitacion,
                          child: const Text('Activa tu cuenta', style: TextStyle(fontSize: 13)),
                        ),
                      ],
                    ),
                    if (!servidorFijo)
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
                    const SizedBox(height: 18),
                    Text('© 2026 Cultura Fit · Todos los derechos reservados',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: p.tenue)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final foto = Stack(
      fit: StackFit.expand,
      children: [
        Image.asset('assets/marca/login-local.webp', fit: BoxFit.cover, semanticLabel: 'Equipo de Cultura Fit en la tienda'),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Color(0xB3000000), Color(0x1A000000), Color(0x00000000)],
              stops: [0, 0.45, 1],
            ),
          ),
        ),
        if (escritorio)
          const Positioned(
            left: 40,
            right: 40,
            bottom: 40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ventas, caja, inventario y recetas de tus sucursales en un solo lugar.',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600, color: Colors.white, height: 1.25),
                ),
                SizedBox(height: 8),
                Text('Nutrición deportiva & suplementos', style: TextStyle(fontSize: 14, color: Colors.white70)),
              ],
            ),
          ),
      ],
    );

    return Scaffold(
      backgroundColor: p.superficie,
      body: Stack(
        children: [
          if (escritorio)
            Row(
              children: [
                Expanded(flex: 11, child: foto),
                Expanded(flex: 10, child: formulario),
              ],
            )
          else
            Column(
              children: [
                SizedBox(height: ancho >= 600 ? 220 : 170, width: double.infinity, child: foto),
                Expanded(child: SafeArea(top: false, child: formulario)),
              ],
            ),
          Positioned(
            top: 14,
            right: 14,
            child: SafeArea(
              child: IconButton.filledTonal(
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
