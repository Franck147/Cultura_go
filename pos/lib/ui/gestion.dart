import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import '../nucleo/dinero.dart';
import '../nucleo/ticket_pdf.dart';
import 'componentes.dart';
import 'tema.dart';

// ---------------------------------------------------------------- Proveedores

class PantallaProveedores extends ConsumerStatefulWidget {
  const PantallaProveedores({super.key});

  @override
  ConsumerState<PantallaProveedores> createState() => _PantallaProveedoresState();
}

class _PantallaProveedoresState extends ConsumerState<PantallaProveedores> {
  List<Map<String, dynamic>> _items = const [];
  bool _cargando = true;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _offline = false;
    });
    try {
      final r = await ref.read(apiProvider).get('/proveedores', query: {'limit': 50});
      if (!mounted) return;
      setState(() {
        _items = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
        _cargando = false;
      });
    } on ErrorApi catch (e) {
      if (!mounted) return;
      setState(() {
        _offline = e.sinConexion;
        _cargando = false;
      });
    }
  }

  Future<void> _abrirForm([Map<String, dynamic>? prov]) async {
    final razon = TextEditingController(text: '${prov?['razon_social'] ?? ''}');
    final ruc = TextEditingController(text: '${prov?['numero_documento'] ?? ''}');
    final tel = TextEditingController(text: '${prov?['telefono'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(prov == null ? 'Nuevo proveedor' : 'Editar proveedor'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: ruc, decoration: const InputDecoration(labelText: 'RUC / Documento')),
          const SizedBox(height: 10),
          TextField(controller: razon, decoration: const InputDecoration(labelText: 'Razón social')),
          const SizedBox(height: 10),
          TextField(controller: tel, decoration: const InputDecoration(labelText: 'Teléfono')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () async {
              if (razon.text.trim().length < 2) return;
              try {
                final body = {
                  'tipo_documento': ruc.text.trim().length == 11 ? '6' : '0',
                  if (ruc.text.trim().isNotEmpty) 'numero_documento': ruc.text.trim(),
                  'razon_social': razon.text.trim(),
                  if (tel.text.trim().isNotEmpty) 'telefono': tel.text.trim(),
                };
                if (prov == null) {
                  await ref.read(apiProvider).post('/proveedores', body);
                } else {
                  await ref.read(apiProvider).patch('/proveedores/${prov['id']}', body);
                }
                if (c.mounted) Navigator.pop(c, true);
              } catch (e) {
                if (c.mounted) avisarError(c, e);
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    razon.dispose();
    ruc.dispose();
    tel.dispose();
    if (ok == true) _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    if (!s.puede('proveedores.gestionar')) return const Center(child: EstadoVacio(texto: 'Sin acceso a proveedores'));
    final p = context.paleta;
    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EncabezadoSeccion(
              titulo: 'Proveedores',
              descripcion: 'Distribuidores y laboratorios para compras',
              acciones: [
                FilledButton.icon(onPressed: _abrirForm, icon: const Icon(Icons.add, size: 17), label: const Text('Nuevo')),
              ],
            ),
            const SizedBox(height: 14),
            if (_offline)
              const BannerAviso(texto: 'Proveedores requiere conexión con la API.', tono: TonoInsignia.ambar)
            else
              TarjetaCultura(
                child: _cargando
                    ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                    : _items.isEmpty
                        ? const EstadoVacio(texto: 'Sin proveedores')
                        : Column(children: [
                            for (final it in _items) ...[
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                onTap: () => _abrirForm(it),
                                title: Text('${it['razon_social']}'),
                                subtitle: Text('${it['numero_documento'] ?? 'Sin doc.'} · ${it['telefono'] ?? '—'}'),
                                trailing: InsigniaCultura(
                                  texto: it['activo'] == false ? 'Inactivo' : 'Activo',
                                  tono: it['activo'] == false ? TonoInsignia.gris : TonoInsignia.verde,
                                ),
                              ),
                              Divider(height: 1, color: p.borde),
                            ],
                          ]),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Equipo y Roles

class PantallaEquipo extends ConsumerStatefulWidget {
  const PantallaEquipo({super.key});

  @override
  ConsumerState<PantallaEquipo> createState() => _PantallaEquipoState();
}

class _PantallaEquipoState extends ConsumerState<PantallaEquipo> {
  String _tab = 'empleados';
  List<Map<String, dynamic>> _empleados = const [];
  List<Map<String, dynamic>> _roles = const [];
  bool _cargando = true;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  Future<void> _cargar() async {
    final s = ref.read(sesionActivaProvider);
    setState(() {
      _cargando = true;
      _offline = false;
    });
    try {
      final api = ref.read(apiProvider);
      if (s.puede('empleados.gestionar')) {
        final e = await api.get('/empleados', query: {'limit': 50});
        _empleados = (e['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
      }
      if (s.puede('roles.gestionar') || s.puede('empleados.gestionar')) {
        final r = await api.get('/roles');
        _roles = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
      }
      if (mounted) setState(() => _cargando = false);
    } on ErrorApi catch (e) {
      if (mounted) {
        setState(() {
          _offline = e.sinConexion;
          _cargando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    final p = context.paleta;
    if (!s.puede('empleados.gestionar') && !s.puede('roles.gestionar')) {
      return const Center(child: EstadoVacio(texto: 'Sin acceso a equipo y roles'));
    }
    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const EncabezadoSeccion(titulo: 'Equipo y roles', descripcion: 'Personal, PIN rápido de cajero y permisos RBAC'),
            const SizedBox(height: 14),
            Wrap(spacing: 8, children: [
              if (s.puede('empleados.gestionar'))
                ChoiceChip(label: const Text('Empleados'), selected: _tab == 'empleados', onSelected: (_) => setState(() => _tab = 'empleados')),
              if (s.puede('roles.gestionar'))
                ChoiceChip(label: const Text('Roles'), selected: _tab == 'roles', onSelected: (_) => setState(() => _tab = 'roles')),
            ]),
            const SizedBox(height: 14),
            if (_offline)
              const BannerAviso(texto: 'Equipo y roles requiere conexión.', tono: TonoInsignia.ambar)
            else if (_cargando)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else if (_tab == 'empleados')
              TarjetaCultura(
                child: Column(children: [
                  for (final e in _empleados) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${(e['usuario'] as Map)['nombres']} ${(e['usuario'] as Map)['apellidos'] ?? ''}'),
                      subtitle: Text('${(e['usuario'] as Map)['email']} · ${(e['rol'] as Map)['nombre']}'),
                      trailing: InsigniaCultura(
                        texto: e['tiene_pin'] == true ? 'Con PIN' : 'Sin PIN',
                        tono: e['tiene_pin'] == true ? TonoInsignia.verde : TonoInsignia.gris,
                      ),
                    ),
                    Divider(height: 1, color: p.borde),
                  ],
                ]),
              )
            else
              TarjetaCultura(
                child: Column(children: [
                  for (final r in _roles) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${r['nombre']} (${r['codigo']})'),
                      subtitle: Text('${(r['permisos'] as List).length} permisos · ${r['empleados'] ?? 0} usuario(s)'),
                      trailing: InsigniaCultura(texto: r['activo'] == false ? 'Inactivo' : 'Activo', tono: r['activo'] == false ? TonoInsignia.gris : TonoInsignia.verde),
                    ),
                    Divider(height: 1, color: p.borde),
                  ],
                ]),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Configuración

class PantallaConfiguracion extends ConsumerStatefulWidget {
  const PantallaConfiguracion({super.key});

  @override
  ConsumerState<PantallaConfiguracion> createState() => _PantallaConfiguracionState();
}

class _PantallaConfiguracionState extends ConsumerState<PantallaConfiguracion> {
  String _sec = 'empresa';
  Map<String, dynamic>? _emp;
  Map<String, dynamic>? _sub;
  List<Map<String, dynamic>> _sucs = const [];
  List<Map<String, dynamic>> _metodos = const [];
  List<Map<String, dynamic>> _cuentas = const [];
  List<Map<String, dynamic>> _series = const [];
  List<Map<String, dynamic>> _impresoras = const [];
  List<Map<String, dynamic>> _integs = const [];
  bool _cargando = true;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  Future<void> _cargar() async {
    final s = ref.read(sesionActivaProvider);
    setState(() {
      _cargando = true;
      _offline = false;
    });
    final api = ref.read(apiProvider);
    try {
      _emp = await api.get('/empresa');
      if (s.puede('sucursales.gestionar')) _sucs = ((await api.get('/sucursales', query: {'todas': true}))['data'] as List).cast<Map<String, dynamic>>();
      if (s.puede('metodos_pago.gestionar')) {
        _metodos = ((await api.get('/metodos-pago'))['data'] as List).cast<Map<String, dynamic>>();
        _cuentas = ((await api.get('/cuentas-cobro'))['data'] as List).cast<Map<String, dynamic>>();
      }
      if (s.puede('series.gestionar')) _series = ((await api.get('/series'))['data'] as List).cast<Map<String, dynamic>>();
      if (s.puede('impresoras.configurar')) _impresoras = ((await api.get('/impresoras'))['data'] as List).cast<Map<String, dynamic>>();
      if (s.puede('empresa.integraciones')) _integs = ((await api.get('/empresa/integraciones'))['data'] as List).cast<Map<String, dynamic>>();
      if (s.puede('suscripcion.gestionar')) _sub = await api.get('/suscripcion');
      if (mounted) setState(() => _cargando = false);
    } on ErrorApi catch (e) {
      if (mounted) {
        setState(() {
          _offline = e.sinConexion;
          _cargando = false;
        });
      }
    }
  }

  Future<void> _alternarRegla(String campo, bool valor) async {
    try {
      await ref.read(apiProvider).patch('/empresa/configuracion', {campo: valor});
      await _cargar();
      if (mounted) avisar(context, 'Regla actualizada');
    } catch (e) {
      if (mounted) avisarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    final p = context.paleta;
    final secciones = [
      if (s.puede('empresa.configurar')) ('empresa', 'Empresa y reglas'),
      if (s.puede('sucursales.gestionar')) ('sucursales', 'Sucursales'),
      if (s.puede('metodos_pago.gestionar')) ('pagos', 'Pagos y cuentas'),
      if (s.puede('series.gestionar') || s.puede('impresoras.configurar')) ('operacion', 'Series e impresoras'),
      if (s.puede('empresa.integraciones')) ('integraciones', 'Integraciones'),
      if (s.puede('suscripcion.gestionar')) ('suscripcion', 'Suscripción'),
    ];
    if (secciones.isEmpty) return const Center(child: EstadoVacio(texto: 'Sin acceso a configuración'));
    if (!secciones.any((x) => x.$1 == _sec)) _sec = secciones.first.$1;

    final cfg = (_emp?['configuracion'] as Map<String, dynamic>?) ?? const {};

    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const EncabezadoSeccion(titulo: 'Configuración', descripcion: 'Empresa, reglas de negocio, sucursales, impresión y plan'),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final sec in secciones)
                ChoiceChip(
                  label: Text(sec.$2),
                  selected: _sec == sec.$1,
                  onSelected: (_) => setState(() => _sec = sec.$1),
                ),
            ]),
            const SizedBox(height: 14),
            if (_offline)
              const BannerAviso(texto: 'Configuración requiere conexión con el servidor.', tono: TonoInsignia.ambar)
            else if (_cargando)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else ...[
              if (_sec == 'empresa' && _emp != null) ...[
                TarjetaCultura(
                  titulo: 'Mi empresa',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${_emp!['nombre_comercial']} · ${_emp!['moneda']} (${_emp!['simbolo_moneda']})', style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (_emp!['ruc'] != null) Text('RUC: ${_emp!['ruc']}'),
                    if (_emp!['rubro'] != null) Text('Rubro: ${_emp!['rubro']}', style: TextStyle(color: p.tenue)),
                  ]),
                ),
                const SizedBox(height: 14),
                TarjetaCultura(
                  titulo: 'Reglas operativas',
                  child: Column(children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Requerir turno/caja abierta para vender'),
                      value: cfg['requiere_caja_abierta'] == true,
                      onChanged: (v) => _alternarRegla('requiere_caja_abierta', v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Permitir ventas con stock cero o negativo'),
                      value: cfg['permitir_stock_negativo'] == true,
                      onChanged: (v) => _alternarRegla('permitir_stock_negativo', v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Usar nombre corto en POS y tickets'),
                      value: cfg['usar_nombre_corto'] == true,
                      onChanged: (v) => _alternarRegla('usar_nombre_corto', v),
                    ),
                  ]),
                ),
              ],
              if (_sec == 'sucursales')
                TarjetaCultura(
                  titulo: 'Sucursales (${_sucs.length})',
                  child: Column(children: [
                    for (final su in _sucs) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${su['codigo']} · ${su['nombre']}'),
                        subtitle: Text('${su['direccion'] ?? 'Sin dirección'}'),
                        trailing: InsigniaCultura(texto: su['activo'] == true ? 'Activa' : 'Inactiva', tono: su['activo'] == true ? TonoInsignia.verde : TonoInsignia.gris),
                      ),
                      Divider(height: 1, color: p.borde),
                    ],
                  ]),
                ),
              if (_sec == 'pagos')
                TarjetaCultura(
                  titulo: 'Métodos (${_metodos.length}) y Cuentas (${_cuentas.length})',
                  child: Column(children: [
                    for (final m in _metodos)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${m['nombre']} (${m['codigo']})'),
                        subtitle: Text('${m['tipo']}'),
                        trailing: InsigniaCultura(texto: m['activo'] == false ? 'Inactivo' : 'Activo', tono: m['activo'] == false ? TonoInsignia.gris : TonoInsignia.verde),
                      ),
                    const Divider(),
                    for (final c in _cuentas)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${c['entidad']} · ${c['titular']}'),
                        subtitle: Text('${c['numero_cuenta'] ?? c['telefono'] ?? ''}'),
                      ),
                  ]),
                ),
              if (_sec == 'operacion')
                TarjetaCultura(
                  titulo: 'Series (${_series.length}) e Impresoras (${_impresoras.length})',
                  acciones: OutlinedButton.icon(
                    onPressed: () => imprimirTicketPdf(
                      {
                        'numero_completo': 'PRUEBA-0001',
                        'total': '25.00',
                        'lineas': [
                          {'cantidad': 1, 'descripcion': 'Prueba de impresión térmica', 'total': '25.00'},
                        ],
                        'pagos': [
                          {'metodo': 'Efectivo', 'monto': '25.00'},
                        ],
                      },
                      empresa: s.empresa,
                      notaPie: 'Impresora configurada correctamente',
                    ),
                    icon: const Icon(Icons.print_outlined, size: 17),
                    label: const Text('Prueba PDF'),
                  ),
                  child: Column(children: [
                    for (final sr in _series)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Serie ${sr['serie']}'),
                        trailing: Text('#${sr['correlativo_actual']}', style: const TextStyle(fontFamily: 'monospace')),
                      ),
                    const Divider(),
                    for (final imp in _impresoras)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${imp['nombre']} (${imp['ancho_papel_mm']}mm)'),
                        subtitle: Text('${imp['tipo_conexion']} ${imp['direccion'] ?? ''}'),
                        trailing: imp['es_predeterminada'] == true ? const InsigniaCultura(texto: 'Predeterminada', tono: TonoInsignia.azul) : null,
                      ),
                  ]),
                ),
              if (_sec == 'integraciones')
                TarjetaCultura(
                  titulo: 'Integraciones externas',
                  child: Column(children: [
                    for (final i in _integs)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${i['proveedor']}'),
                        trailing: InsigniaCultura(
                          texto: i['configurado'] == true ? (i['activo'] == true ? 'Activa' : 'Inactiva') : 'Sin configurar',
                          tono: i['activo'] == true && i['configurado'] == true ? TonoInsignia.verde : TonoInsignia.gris,
                        ),
                      ),
                  ]),
                ),
              if (_sec == 'suscripcion' && _sub != null)
                TarjetaCultura(
                  titulo: 'Plan ${(_sub!['plan'] as Map)['nombre']}',
                  acciones: InsigniaCultura(texto: '${_sub!['estado']}', tono: TonoInsignia.verde),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      Dinero.mostrar(Dinero.leer(_sub!['precio']) ?? 0),
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                    const SizedBox(height: 10),
                    Text('Sucursales: ${(_sub!['uso'] as Map)['sucursales']} / ${(_sub!['plan'] as Map)['max_sucursales'] ?? '∞'}'),
                    Text('Usuarios: ${(_sub!['uso'] as Map)['usuarios']} / ${(_sub!['plan'] as Map)['max_usuarios'] ?? '∞'}'),
                    Text('Productos: ${(_sub!['uso'] as Map)['productos']} / ${(_sub!['plan'] as Map)['max_productos'] ?? '∞'}'),
                  ]),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Perfil y PIN

Future<void> abrirCambioPinDialog(BuildContext context, WidgetRef ref) async {
  List<Map<String, dynamic>> emps = const [];
  try {
    final r = await ref.read(apiProvider).get('/empleados', query: {'limit': 50});
    emps = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>().where((e) => e['tiene_pin'] == true && e['activo'] == true).toList();
  } catch (_) {
    emps = await ref.read(baseLocalProvider).empleadosConPin();
  }
  if (!context.mounted) return;
  if (emps.isEmpty) {
    avisar(context, 'No hay empleados con PIN configurado', error: true);
    return;
  }
  var sel = '${emps.first['id']}';
  final pinCtrl = TextEditingController();
  await showDialog<void>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setSt) => AlertDialog(
        title: const Text('Cambiar cajero (PIN rápido)'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            initialValue: sel,
            decoration: const InputDecoration(labelText: 'Operador'),
            items: [
              for (final e in emps)
                DropdownMenuItem(
                  value: '${e['id']}',
                  child: Text('${(e['usuario'] as Map?)?['nombres'] ?? e['cargo'] ?? e['id']}'),
                ),
            ],
            onChanged: (v) => setSt(() => sel = v ?? sel),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: pinCtrl,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: const InputDecoration(labelText: 'PIN (4-6 dígitos)'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () async {
              try {
                await ref.read(sesionProvider.notifier).cambiarOperadorPin(empleadoId: sel, pin: pinCtrl.text.trim());
                if (c.mounted) {
                  Navigator.pop(c);
                  avisar(context, 'Operador cambiado');
                }
              } catch (e) {
                if (c.mounted) avisarError(c, e);
              }
            },
            child: const Text('Cambiar'),
          ),
        ],
      ),
    ),
  );
  pinCtrl.dispose();
}

class PantallaPerfil extends ConsumerStatefulWidget {
  const PantallaPerfil({super.key});

  @override
  ConsumerState<PantallaPerfil> createState() => _PantallaPerfilState();
}

class _PantallaPerfilState extends ConsumerState<PantallaPerfil> {
  final _actual = TextEditingController();
  final _nueva = TextEditingController();
  bool _cambiando = false;

  @override
  void dispose() {
    _actual.dispose();
    _nueva.dispose();
    super.dispose();
  }

  Future<void> _cambiarClave() async {
    if (_nueva.text.length < 8) {
      avisar(context, 'La nueva contraseña debe tener mínimo 8 caracteres', error: true);
      return;
    }
    setState(() => _cambiando = true);
    try {
      await ref.read(apiProvider).post('/auth/password', {
        'password_actual': _actual.text,
        'password_nueva': _nueva.text,
      });
      _actual.clear();
      _nueva.clear();
      if (mounted) avisar(context, 'Contraseña actualizada');
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _cambiando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    final oscuro = ref.watch(temaProvider) == ThemeMode.dark;
    final p = context.paleta;

    return EntradaAnimada(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const EncabezadoSeccion(titulo: 'Mi perfil', descripcion: 'Cuenta, cambio rápido de cajero y apariencia'),
          const SizedBox(height: 16),
          TarjetaCultura(
            titulo: 'Usuario actual',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.usuario, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.tinta)),
                if (s.email.isNotEmpty) Text(s.email, style: TextStyle(color: p.tenue)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  InsigniaCultura(texto: s.rol, tono: TonoInsignia.verde),
                  InsigniaCultura(texto: s.sucursal, tono: TonoInsignia.azul),
                ]),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => abrirCambioPinDialog(context, ref),
                  icon: const Icon(Icons.pin_outlined, size: 17),
                  label: const Text('Cambiar cajero con PIN'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TarjetaCultura(
            titulo: 'Apariencia',
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Modo oscuro'),
              subtitle: const Text('Se sincroniza con tu cuenta y el panel web'),
              value: oscuro,
              onChanged: (v) => ref.read(temaProvider.notifier).definir(v),
            ),
          ),
          const SizedBox(height: 14),
          TarjetaCultura(
            titulo: 'Cambiar contraseña',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(controller: _actual, obscureText: true, decoration: const InputDecoration(labelText: 'Contraseña actual')),
                const SizedBox(height: 10),
                TextField(controller: _nueva, obscureText: true, decoration: const InputDecoration(labelText: 'Nueva contraseña (mín. 8 caracteres)')),
                const SizedBox(height: 14),
                FilledButton(onPressed: _cambiando ? null : _cambiarClave, child: const Text('Actualizar contraseña')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
