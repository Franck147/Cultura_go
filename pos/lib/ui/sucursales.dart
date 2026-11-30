import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import 'componentes.dart';
import 'tema.dart';

/// Crea o edita una sucursal con todos sus datos. Nombre, dirección, distrito,
/// teléfono y correo salen en el ticket de esa sede. Devuelve true si guardó.
Future<bool> abrirFormularioSucursal(BuildContext context, {Map<String, dynamic>? sucursal}) async {
  final guardo = await showDialog<bool>(context: context, builder: (_) => _FormSucursal(sucursal: sucursal));
  return guardo == true;
}

/// Métodos de pago que acepta el POS en una sucursal.
Future<void> abrirMetodosSucursal(BuildContext context, Map<String, dynamic> sucursal) =>
    showDialog<void>(context: context, builder: (_) => _MetodosSucursal(sucursal: sucursal));

String _localidad(Map<String, dynamic> u) => '${u['distrito']} - ${u['provincia']} - ${u['departamento']}';

class _FormSucursal extends ConsumerStatefulWidget {
  const _FormSucursal({this.sucursal});
  final Map<String, dynamic>? sucursal;

  @override
  ConsumerState<_FormSucursal> createState() => _FormSucursalState();
}

class _FormSucursalState extends ConsumerState<_FormSucursal> {
  final _form = GlobalKey<FormState>();
  late final _codigo = TextEditingController(text: '${widget.sucursal?['codigo'] ?? ''}');
  late final _nombre = TextEditingController(text: '${widget.sucursal?['nombre'] ?? ''}');
  late final _direccion = TextEditingController(text: '${widget.sucursal?['direccion'] ?? ''}');
  late final _telefono = TextEditingController(text: '${widget.sucursal?['telefono'] ?? ''}');
  late final _email = TextEditingController(text: '${widget.sucursal?['email'] ?? ''}');
  late String _ubigeo = '${widget.sucursal?['ubigeo'] ?? ''}';
  late String _localidadTxt = '${widget.sucursal?['localidad'] ?? ''}';
  late bool _principal = widget.sucursal?['es_principal'] == true;
  late bool _activa = widget.sucursal?['activo'] != false;
  bool _guardando = false;

  bool get _editando => widget.sucursal != null;
  bool get _eraPrincipal => widget.sucursal?['es_principal'] == true;

  @override
  void initState() {
    super.initState();
    // La vista previa del ticket se actualiza al escribir
    for (final c in [_nombre, _direccion, _telefono, _email]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_codigo, _nombre, _direccion, _telefono, _email]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _elegirUbigeo() async {
    final u = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _BuscadorUbigeo());
    if (u == null || !mounted) return;
    setState(() {
      _ubigeo = '${u['codigo']}';
      _localidadTxt = _localidad(u);
    });
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    final api = ref.read(apiProvider);
    String? opcional(String v) => v.trim().isEmpty ? null : v.trim();
    try {
      if (_editando) {
        // Vacío ("") quita el dato: así el ticket deja de mostrarlo
        await api.patch('/sucursales/${widget.sucursal!['id']}', {
          'codigo': _codigo.text.trim().toUpperCase(),
          'nombre': _nombre.text.trim(),
          'direccion': _direccion.text.trim(),
          'ubigeo': _ubigeo,
          'telefono': _telefono.text.trim(),
          'email': _email.text.trim(),
          'es_principal': _principal,
          'activo': _activa,
        });
      } else {
        await api.post('/sucursales', {
          'codigo': _codigo.text.trim().toUpperCase(),
          'nombre': _nombre.text.trim(),
          if (opcional(_direccion.text) != null) 'direccion': opcional(_direccion.text),
          if (_ubigeo.isNotEmpty) 'ubigeo': _ubigeo,
          if (opcional(_telefono.text) != null) 'telefono': opcional(_telefono.text),
          if (opcional(_email.text) != null) 'email': opcional(_email.text),
          'es_principal': _principal,
        });
      }
      // Encabezado y tickets offline usan los datos de la sesión
      await ref.read(sesionProvider.notifier).refrescarPerfil();
      if (!mounted) return;
      avisar(context, _editando ? 'Sucursal actualizada: los tickets ya muestran los nuevos datos' : 'Sucursal creada con caja y serie inicial');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      avisarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final lineasTicket = [
      if (_direccion.text.trim().isNotEmpty) _direccion.text.trim(),
      if (_localidadTxt.isNotEmpty) _localidadTxt,
      if (_telefono.text.trim().isNotEmpty) 'Tel: ${_telefono.text.trim()}',
      if (_email.text.trim().isNotEmpty) _email.text.trim(),
    ];
    return AlertDialog(
      title: Text(_editando ? 'Editar · ${widget.sucursal!['nombre']}' : 'Nueva sucursal'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Nombre, dirección, teléfono y correo salen en el ticket de esta sede',
                    style: TextStyle(fontSize: 12.5, color: p.tenue)),
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: 110,
                    child: TextFormField(
                      controller: _codigo,
                      textCapitalization: TextCapitalization.characters,
                      maxLength: 10,
                      decoration: const InputDecoration(labelText: 'Código', counterText: ''),
                      validator: (v) => RegExp(r'^[A-Z0-9]{1,10}$').hasMatch((v ?? '').trim().toUpperCase()) ? null : 'Letras y números',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _nombre,
                      maxLength: 100,
                      decoration: const InputDecoration(labelText: 'Nombre', counterText: ''),
                      validator: (v) => (v ?? '').trim().length < 2 ? 'Mínimo 2 letras' : null,
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _direccion,
                  maxLength: 300,
                  decoration: const InputDecoration(labelText: 'Dirección', hintText: 'Jr. Lima 123', counterText: ''),
                ),
                const SizedBox(height: 10),
                InputDecorator(
                  decoration: const InputDecoration(labelText: 'Distrito (ubigeo)'),
                  child: Row(children: [
                    Icon(Icons.place_outlined, size: 18, color: _ubigeo.isEmpty ? p.tenue : p.marca),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _ubigeo.isEmpty ? 'Sin distrito' : '${_localidadTxt.isEmpty ? 'Distrito' : _localidadTxt} · $_ubigeo',
                        style: TextStyle(color: _ubigeo.isEmpty ? p.tenue : p.tinta),
                      ),
                    ),
                    TextButton(onPressed: _elegirUbigeo, child: Text(_ubigeo.isEmpty ? 'Elegir' : 'Cambiar')),
                    if (_ubigeo.isNotEmpty)
                      IconButton(
                        tooltip: 'Quitar distrito',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() {
                          _ubigeo = '';
                          _localidadTxt = '';
                        }),
                      ),
                  ]),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _telefono,
                  keyboardType: TextInputType.phone,
                  maxLength: 20,
                  decoration: const InputDecoration(labelText: 'Teléfono', counterText: ''),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  maxLength: 254,
                  decoration: const InputDecoration(labelText: 'Correo', counterText: ''),
                  validator: (v) {
                    final t = (v ?? '').trim();
                    return t.isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t) ? null : 'Correo no válido';
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sucursal principal'),
                  subtitle: _eraPrincipal ? const Text('Marca otra como principal para cambiarla') : null,
                  value: _principal,
                  onChanged: _eraPrincipal ? null : (v) => setState(() => _principal = v),
                ),
                if (_editando)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Sucursal activa'),
                    value: _activa,
                    onChanged: _eraPrincipal ? null : (v) => setState(() => _activa = v),
                  ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: p.superficieAlt,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.borde),
                  ),
                  child: Column(children: [
                    Text('ASÍ SALE EN EL TICKET', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: p.tenue)),
                    const SizedBox(height: 6),
                    Text(
                      (_nombre.text.trim().isEmpty ? 'Nombre de la sucursal' : _nombre.text.trim()).toUpperCase(),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 12.5, color: p.tinta),
                    ),
                    for (final l in lineasTicket)
                      Text(l, textAlign: TextAlign.center, style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: p.tinta)),
                  ]),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _guardando ? null : () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(
          onPressed: _guardando ? null : _guardar,
          child: Text(_guardando ? 'Guardando…' : 'Guardar'),
        ),
      ],
    );
  }
}

/// Busca un distrito del catálogo INEI (el catálogo completo no cabe en una lista).
class _BuscadorUbigeo extends ConsumerStatefulWidget {
  const _BuscadorUbigeo();

  @override
  ConsumerState<_BuscadorUbigeo> createState() => _BuscadorUbigeoState();
}

class _BuscadorUbigeoState extends ConsumerState<_BuscadorUbigeo> {
  final _buscar = TextEditingController();
  Timer? _espera;
  List<Map<String, dynamic>> _items = const [];
  bool _cargando = false;
  String? _error;

  @override
  void dispose() {
    _espera?.cancel();
    _buscar.dispose();
    super.dispose();
  }

  void _alEscribir(String _) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 280), _cargar);
  }

  Future<void> _cargar() async {
    final q = _buscar.text.trim();
    if (q.length < 2) {
      setState(() => _items = const []);
      return;
    }
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await ref.read(apiProvider).get('/ubigeos', query: {'q': q, 'limit': 30});
      if (!mounted || q != _buscar.text.trim()) return;
      setState(() {
        _items = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ErrorApi.de(e).toString();
        _cargando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final q = _buscar.text.trim();
    return AlertDialog(
      title: const Text('Elegir distrito'),
      content: SizedBox(
        width: 440,
        height: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _buscar,
              autofocus: true,
              onChanged: _alEscribir,
              onSubmitted: (_) {
                if (_items.isNotEmpty) Navigator.pop(context, _items.first);
              },
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Distrito, provincia o código (ej.: Huamanga)'),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _error != null
                  ? BannerAviso(texto: _error!, tono: TonoInsignia.rojo)
                  : _cargando
                      ? const EsqueletoLista(filas: 4)
                      : q.length < 2
                          ? Center(child: Text('Escribe al menos 2 letras', style: TextStyle(color: p.tenue)))
                          : _items.isEmpty
                              ? const EstadoVacio(texto: 'Sin distritos con esa búsqueda', icono: Icons.place_outlined)
                              : ListView.separated(
                                  itemCount: _items.length,
                                  separatorBuilder: (_, _) => Divider(height: 1, color: p.borde),
                                  itemBuilder: (_, i) {
                                    final u = _items[i];
                                    return ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      leading: Icon(Icons.place_outlined, color: p.marca),
                                      title: Text(_localidad(u)),
                                      trailing: Text('${u['codigo']}', style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: p.tenue)),
                                      onTap: () => Navigator.pop(context, u),
                                    );
                                  },
                                ),
            ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar'))],
    );
  }
}

class _MetodosSucursal extends ConsumerStatefulWidget {
  const _MetodosSucursal({required this.sucursal});
  final Map<String, dynamic> sucursal;

  @override
  ConsumerState<_MetodosSucursal> createState() => _MetodosSucursalState();
}

class _MetodosSucursalState extends ConsumerState<_MetodosSucursal> {
  List<Map<String, dynamic>> _metodos = const [];
  final Map<String, bool> _habilitado = {};
  bool _cargando = true;
  bool _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  Future<void> _cargar() async {
    try {
      final r = await ref.read(apiProvider).get('/sucursales/${widget.sucursal['id']}/metodos-pago');
      if (!mounted) return;
      setState(() {
        _metodos = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
        for (final m in _metodos) {
          _habilitado['${m['id']}'] = m['habilitado'] == true;
        }
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ErrorApi.de(e).toString();
        _cargando = false;
      });
    }
  }

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    try {
      await ref.read(apiProvider).put('/sucursales/${widget.sucursal['id']}/metodos-pago', {
        'metodos': [
          for (final m in _metodos) {'metodo_pago_id': m['id'], 'habilitado': _habilitado['${m['id']}'] ?? false},
        ],
      });
      if (!mounted) return;
      avisar(context, 'Métodos actualizados en ${widget.sucursal['nombre']}');
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      avisarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    return AlertDialog(
      title: Text('Métodos de pago · ${widget.sucursal['nombre']}'),
      content: SizedBox(
        width: 420,
        child: _cargando
            ? const EsqueletoLista(filas: 4)
            : _error != null
                ? BannerAviso(texto: _error!, tono: TonoInsignia.rojo)
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Elige qué métodos acepta el POS en esta sede', style: TextStyle(fontSize: 12.5, color: p.tenue)),
                        for (final m in _metodos)
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('${m['nombre']}'),
                            subtitle: Text(m['tipo'] == 'EFECTIVO' ? 'Obligatorio del sistema' : '${m['tipo']}'),
                            value: _habilitado['${m['id']}'] ?? false,
                            onChanged: m['tipo'] == 'EFECTIVO' ? null : (v) => setState(() => _habilitado['${m['id']}'] = v),
                          ),
                      ],
                    ),
                  ),
      ),
      actions: [
        TextButton(onPressed: _guardando ? null : () => Navigator.pop(context), child: const Text('Cancelar')),
        if (!_cargando && _error == null)
          FilledButton(onPressed: _guardando ? null : _guardar, child: Text(_guardando ? 'Guardando…' : 'Guardar selección')),
      ],
    );
  }
}
