import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import '../nucleo/dinero.dart';
import '../nucleo/escpos.dart';
import '../nucleo/escpos_transporte.dart';
import '../nucleo/ticket_pdf.dart';
import 'componentes.dart';
import 'sucursales.dart';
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
                    ? const EsqueletoLista()
                    : _items.isEmpty
                        ? EstadoVacio(
                            icono: Icons.local_shipping_outlined,
                            titulo: 'Agrega tu primer proveedor',
                            texto: 'Registra a tus distribuidores para cargar compras al inventario y controlar lo que les debes.',
                            accion: FilledButton.icon(onPressed: _abrirForm, icon: const Icon(Icons.add, size: 17), label: const Text('Nuevo proveedor')),
                          )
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
  List<Map<String, dynamic>> _invitaciones = const [];
  List<Map<String, dynamic>> _roles = const [];
  List<Map<String, dynamic>> _sucursales = const [];
  String? _ultimoEnlace;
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
        final res = await Future.wait([
          api.get('/empleados', query: {'limit': 50}),
          api.get('/empleados/invitaciones'),
        ]);
        _empleados = (res[0]['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
        _invitaciones = (res[1]['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
      }
      if (s.puede('sucursales.gestionar') || s.puede('empleados.gestionar')) {
        final sucs = await api.get('/sucursales', query: {'todas': true});
        _sucursales = (sucs['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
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

  Future<void> _abrirInvitar() async {
    final rolesActivos = _roles.where((r) => r['activo'] != false).toList();
    if (rolesActivos.isEmpty) {
      avisar(context, 'No hay roles activos disponibles', error: true);
      return;
    }
    final emailCtrl = TextEditingController();
    final nomCtrl = TextEditingController();
    final apeCtrl = TextEditingController();
    final cargoCtrl = TextEditingController();
    var rolSel = '${rolesActivos.first['id']}';
    var todas = true;
    final sucsSel = <String>{};

    final enlace = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: const Text('Invitar empleado por correo'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: emailCtrl, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Correo electrónico')),
                  const SizedBox(height: 10),
                  TextField(controller: nomCtrl, decoration: const InputDecoration(labelText: 'Nombres')),
                  const SizedBox(height: 10),
                  TextField(controller: apeCtrl, decoration: const InputDecoration(labelText: 'Apellidos (opcional)')),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: rolSel,
                    decoration: const InputDecoration(labelText: 'Rol'),
                    items: [for (final r in rolesActivos) DropdownMenuItem(value: '${r['id']}', child: Text('${r['nombre']}'))],
                    onChanged: (v) => setSt(() => rolSel = v ?? rolSel),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: cargoCtrl, decoration: const InputDecoration(labelText: 'Cargo (opcional)')),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Acceso a todas las sucursales'),
                    value: todas,
                    onChanged: (v) => setSt(() => todas = v),
                  ),
                  if (!todas && _sucursales.isNotEmpty)
                    for (final su in _sucursales)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${su['nombre']}'),
                        value: sucsSel.contains('${su['id']}'),
                        onChanged: (v) => setSt(() {
                          final id = '${su['id']}';
                          if (v == true) {
                            sucsSel.add(id);
                          } else {
                            sucsSel.remove(id);
                          }
                        }),
                      ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                if (!emailCtrl.text.contains('@') || nomCtrl.text.trim().length < 2) return;
                try {
                  final r = await ref.read(apiProvider).post('/empleados/invitar', {
                    'email': emailCtrl.text.trim(),
                    'nombres': nomCtrl.text.trim(),
                    if (apeCtrl.text.trim().isNotEmpty) 'apellidos': apeCtrl.text.trim(),
                    'rol_id': rolSel,
                    if (cargoCtrl.text.trim().isNotEmpty) 'cargo': cargoCtrl.text.trim(),
                    'todas_sucursales': todas,
                    if (!todas) 'sucursales': sucsSel.toList(),
                  });
                  if (c.mounted) Navigator.pop(c, '${r['enlace_dev'] ?? ''}');
                } catch (e) {
                  if (c.mounted) avisarError(c, e);
                }
              },
              child: const Text('Enviar invitación'),
            ),
          ],
        ),
      ),
    );
    emailCtrl.dispose();
    nomCtrl.dispose();
    apeCtrl.dispose();
    cargoCtrl.dispose();
    if (enlace != null && mounted) {
      setState(() {
        _ultimoEnlace = enlace.isNotEmpty ? enlace : null;
        _tab = 'invitaciones';
      });
      avisar(context, 'Invitación enviada');
      await _cargar();
    }
  }

  Future<void> _revocarInvitacion(String id) async {
    try {
      await ref.read(apiProvider).delete('/empleados/invitaciones/$id');
      if (mounted) avisar(context, 'Invitación revocada');
      await _cargar();
    } catch (e) {
      if (mounted) avisarError(context, e);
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
            EncabezadoSeccion(
              titulo: 'Equipo y roles',
              descripcion: 'Personal, invitaciones, PIN rápido de cajero y permisos RBAC',
              acciones: [
                if (s.puede('empleados.gestionar'))
                  FilledButton.icon(onPressed: _abrirInvitar, icon: const Icon(Icons.mail_outline, size: 17), label: const Text('Invitar')),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(spacing: 8, children: [
              if (s.puede('empleados.gestionar')) ...[
                ChoiceChip(label: const Text('Empleados'), selected: _tab == 'empleados', onSelected: (_) => setState(() => _tab = 'empleados')),
                ChoiceChip(label: const Text('Invitaciones'), selected: _tab == 'invitaciones', onSelected: (_) => setState(() => _tab = 'invitaciones')),
              ],
              if (s.puede('roles.gestionar'))
                ChoiceChip(label: const Text('Roles'), selected: _tab == 'roles', onSelected: (_) => setState(() => _tab = 'roles')),
            ]),
            if (_ultimoEnlace != null) ...[
              const SizedBox(height: 10),
              BannerAviso(
                texto: 'Enlace dev: $_ultimoEnlace',
                tono: TonoInsignia.azul,
                accion: TextButton(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: _ultimoEnlace!));
                    if (context.mounted) avisar(context, 'Enlace copiado');
                  },
                  child: const Text('Copiar'),
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (_offline)
              const BannerAviso(texto: 'Equipo y roles requiere conexión.', tono: TonoInsignia.ambar)
            else if (_cargando)
              const EsqueletoLista()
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
            else if (_tab == 'invitaciones')
              TarjetaCultura(
                child: _invitaciones.isEmpty
                    ? const EstadoVacio(texto: 'Sin invitaciones registradas')
                    : Column(children: [
                        for (final inv in _invitaciones) ...[
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('${inv['nombres']} ${inv['apellidos'] ?? ''} (${inv['email']})'),
                            subtitle: Text('Rol: ${(inv['rol'] as Map?)?['nombre'] ?? ''} · Estado: ${inv['estado']}'),
                            trailing: inv['estado'] == 'PENDIENTE'
                                ? TextButton(onPressed: () => _revocarInvitacion('${inv['id']}'), child: const Text('Revocar'))
                                : InsigniaCultura(
                                    texto: '${inv['estado']}',
                                    tono: inv['estado'] == 'ACEPTADA' ? TonoInsignia.verde : TonoInsignia.gris,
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

  Future<void> _nuevaImpresora() async {
    final s = ref.read(sesionActivaProvider);
    final nomCtrl = TextEditingController(text: 'Caja Principal');
    final dirCtrl = TextEditingController();
    var tipo = 'RED';
    var ancho = 80;
    var pred = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => DialogoCultura(
          maxAncho: 560,
          titulo: 'Nueva impresora',
          cuerpo: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilaResponsiva(
                hijos: [
                  TextField(controller: nomCtrl, decoration: const InputDecoration(labelText: 'Nombre')),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: tipo,
                    decoration: const InputDecoration(labelText: 'Tipo de conexión'),
                    items: const [
                      DropdownMenuItem(value: 'RED', child: Text('Red TCP/IP (ESC/POS)')),
                      DropdownMenuItem(value: 'BLUETOOTH_SERIAL', child: Text('Bluetooth SPP (Android)')),
                      DropdownMenuItem(value: 'BLUETOOTH_BLE', child: Text('Bluetooth BLE')),
                      DropdownMenuItem(value: 'SISTEMA', child: Text('Impresora del sistema (PDF)')),
                      DropdownMenuItem(value: 'USB', child: Text('USB')),
                    ],
                    onChanged: (v) => setSt(() => tipo = v ?? tipo),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: dirCtrl,
                decoration: InputDecoration(
                  labelText: (tipo == 'BLUETOOTH_SERIAL' || tipo == 'BLUETOOTH_BLE')
                      ? 'Dirección MAC (ej. AA:BB:CC:DD:EE:FF)'
                      : 'IP:puerto o ruta (ej. 192.168.1.50:9100)',
                ),
              ),
              if (tipo == 'BLUETOOTH_SERIAL' || tipo == 'BLUETOOTH_BLE') ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        final devs = await listarImpresorasBluetooth();
                        if (!c.mounted) return;
                        if (devs.isEmpty) {
                          avisar(c, 'No se hallaron impresoras Bluetooth emparejadas', error: true);
                          return;
                        }
                        final elegido = await showDialog<DispositivoBluetooth>(
                          context: c,
                          builder: (dCtx) => SimpleDialog(
                            title: const Text('Seleccionar Bluetooth'),
                            children: [
                              for (final d in devs)
                                SimpleDialogOption(
                                  onPressed: () => Navigator.pop(dCtx, d),
                                  child: Text('${d.nombre} (${d.mac})'),
                                ),
                            ],
                          ),
                        );
                        if (elegido != null) dirCtrl.text = elegido.mac;
                      } catch (e) {
                        if (c.mounted) avisarError(c, e);
                      }
                    },
                    icon: const Icon(Icons.bluetooth_searching, size: 17),
                    label: const Text('Buscar Bluetooth'),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: ancho,
                decoration: const InputDecoration(labelText: 'Ancho de papel'),
                items: const [
                  DropdownMenuItem(value: 80, child: Text('80 mm (48 columnas)')),
                  DropdownMenuItem(value: 58, child: Text('58 mm (32 columnas)')),
                ],
                onChanged: (v) => setSt(() => ancho = v ?? 80),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Predeterminada'),
                value: pred,
                onChanged: (v) => setSt(() => pred = v),
              ),
            ],
          ),
          acciones: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                if (nomCtrl.text.trim().length < 2) return;
                try {
                  await ref.read(apiProvider).post('/impresoras', {
                    'dispositivo_id': s.dispositivoId,
                    'nombre': nomCtrl.text.trim(),
                    'tipo_conexion': tipo,
                    if (dirCtrl.text.trim().isNotEmpty) 'direccion': dirCtrl.text.trim(),
                    'ancho_papel_mm': ancho,
                    'es_predeterminada': pred,
                  });
                  if (c.mounted) Navigator.pop(c, true);
                } catch (e) {
                  if (c.mounted) avisarError(c, e);
                }
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    nomCtrl.dispose();
    dirCtrl.dispose();
    if (ok == true) await _cargar();
  }

  Future<void> _probarImpresora(Map<String, dynamic> imp) async {
    final s = ref.read(sesionActivaProvider);
    final tipo = '${imp['tipo_conexion'] ?? 'SISTEMA'}'.toUpperCase();
    final dir = '${imp['direccion'] ?? ''}'.trim();
    final ancho = (imp['ancho_papel_mm'] as int?) ?? 80;
    try {
      if (tipo == 'RED' && dir.isNotEmpty) {
        final bytes = GeneradorEscPos(anchoMm: ancho).construirPrueba(empresa: s.empresa, nombreImpresora: '${imp['nombre']}');
        await enviarEscPosTcp(dir, bytes);
        if (mounted) avisar(context, 'Prueba ESC/POS enviada por TCP a $dir');
      } else if ((tipo == 'BLUETOOTH' || tipo == 'BLUETOOTH_SERIAL' || tipo == 'BLUETOOTH_BLE') && dir.isNotEmpty) {
        final bytes = GeneradorEscPos(anchoMm: ancho).construirPrueba(empresa: s.empresa, nombreImpresora: '${imp['nombre']}');
        try {
          await enviarEscPosBluetooth(dir, bytes);
          if (mounted) avisar(context, 'Prueba ESC/POS enviada por Bluetooth');
        } on UnsupportedError {
          await imprimirTicketPdf(
            {
              'numero_completo': 'PRUEBA-0001',
              'total': '25.00',
              'lineas': [{'cantidad': 1, 'descripcion': 'Prueba térmica', 'total': '25.00'}],
              'pagos': [{'metodo': 'Efectivo', 'monto': '25.00'}],
            },
            empresa: s.empresa,
            anchoMm: ancho,
            notaPie: 'Bluetooth no disponible en esta plataforma (vista PDF)',
          );
          if (mounted) avisar(context, 'Bluetooth no disponible en esta plataforma; se abrió vista PDF');
        }
      } else {
        await imprimirTicketPdf(
          {
            'numero_completo': 'PRUEBA-0001',
            'total': '25.00',
            'lineas': [{'cantidad': 1, 'descripcion': 'Prueba térmica', 'total': '25.00'}],
            'pagos': [{'metodo': 'Efectivo', 'monto': '25.00'}],
          },
          empresa: s.empresa,
          anchoMm: ancho,
          notaPie: 'Impresora configurada correctamente',
        );
      }
    } catch (e) {
      if (mounted) avisarError(context, e);
    }
  }

  Future<void> _editarSuscripcion() async {
    if (_sub == null) return;
    final planActual = '${(_sub!['plan'] as Map?)?['codigo'] ?? 'BASICO'}';
    final planNombreActual = '${(_sub!['plan'] as Map?)?['nombre'] ?? planActual}';
    final opcionesPlan = <MapEntry<String, String>>[
      const MapEntry('BASICO', 'Básico'),
      const MapEntry('EMPRESARIAL', 'Empresarial'),
      if (planActual != 'BASICO' && planActual != 'EMPRESARIAL') MapEntry(planActual, planNombreActual),
    ];
    var planSel = planActual;
    final estActual = '${_sub!['estado'] ?? 'ACTIVA'}';
    var estSel = ['PRUEBA', 'ACTIVA', 'SUSPENDIDA', 'CANCELADA'].contains(estActual) ? estActual : 'ACTIVA';
    var renov = _sub!['renovacion_automatica'] != false;
    final obsCtrl = TextEditingController(text: '${_sub!['observaciones'] ?? ''}');

    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: const Text('Actualizar suscripción'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: planSel,
                decoration: const InputDecoration(labelText: 'Plan'),
                items: [for (final op in opcionesPlan) DropdownMenuItem(value: op.key, child: Text(op.value))],
                onChanged: (v) => setSt(() => planSel = v ?? planSel),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: estSel,
                decoration: const InputDecoration(labelText: 'Estado'),
                items: const [
                  DropdownMenuItem(value: 'PRUEBA', child: Text('Prueba')),
                  DropdownMenuItem(value: 'ACTIVA', child: Text('Activa')),
                  DropdownMenuItem(value: 'SUSPENDIDA', child: Text('Suspendida')),
                  DropdownMenuItem(value: 'CANCELADA', child: Text('Cancelada')),
                ],
                onChanged: (v) => setSt(() => estSel = v ?? estSel),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Renovación automática'),
                value: renov,
                onChanged: (v) => setSt(() => renov = v),
              ),
              TextField(controller: obsCtrl, decoration: const InputDecoration(labelText: 'Observaciones (opcional)')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                try {
                  await ref.read(apiProvider).patch('/suscripcion', {
                    'plan_codigo': planSel,
                    'estado': estSel,
                    'renovacion_automatica': renov,
                    if (obsCtrl.text.trim().isNotEmpty) 'observaciones': obsCtrl.text.trim(),
                  });
                  if (c.mounted) Navigator.pop(c, true);
                } catch (e) {
                  if (c.mounted) avisarError(c, e);
                }
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    obsCtrl.dispose();
    if (ok == true) {
      if (mounted) avisar(context, 'Suscripción actualizada');
      await _cargar();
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
              const EsqueletoLista()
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
                  acciones: FilledButton.icon(
                    onPressed: () async {
                      if (await abrirFormularioSucursal(context)) _cargar();
                    },
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Nueva sucursal'),
                  ),
                  child: Column(children: [
                    for (final su in _sucs) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        onTap: () async {
                          if (await abrirFormularioSucursal(context, sucursal: su)) _cargar();
                        },
                        title: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          Text('${su['codigo']} · ${su['nombre']}'),
                          if (su['es_principal'] == true) const InsigniaCultura(texto: 'Principal', tono: TonoInsignia.azul),
                          InsigniaCultura(texto: su['activo'] == true ? 'Activa' : 'Inactiva', tono: su['activo'] == true ? TonoInsignia.verde : TonoInsignia.gris),
                        ]),
                        subtitle: Text([
                          '${su['direccion'] ?? 'Sin dirección'}',
                          if (su['localidad'] != null) '${su['localidad']}',
                          if (su['telefono'] != null) 'Tel: ${su['telefono']}',
                          if (su['email'] != null) '${su['email']}',
                        ].join(' · ')),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (s.puede('metodos_pago.gestionar'))
                            IconButton(
                              tooltip: 'Métodos de pago de la sucursal',
                              icon: const Icon(Icons.credit_card_outlined, size: 20),
                              onPressed: () => abrirMetodosSucursal(context, su),
                            ),
                          IconButton(
                            tooltip: 'Editar sucursal',
                            icon: const Icon(Icons.edit_outlined, size: 20),
                            onPressed: () async {
                              if (await abrirFormularioSucursal(context, sucursal: su)) _cargar();
                            },
                          ),
                        ]),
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
                  acciones: Wrap(
                    spacing: 8,
                    children: [
                      if (s.puede('impresoras.configurar'))
                        FilledButton.icon(
                          onPressed: _nuevaImpresora,
                          icon: const Icon(Icons.add, size: 17),
                          label: const Text('Impresora'),
                        ),
                      OutlinedButton.icon(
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
                    ],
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
                        trailing: Wrap(
                          spacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (imp['es_predeterminada'] == true) const InsigniaCultura(texto: 'Predeterminada', tono: TonoInsignia.azul),
                            IconButton(
                              tooltip: 'Probar ESC/POS',
                              icon: const Icon(Icons.print_outlined, size: 19),
                              onPressed: () => _probarImpresora(imp),
                            ),
                          ],
                        ),
                      ),
                  ]),
                ),
              if (_sec == 'integraciones') ...[
                _TarjetaConsultaDni(
                  key: ValueKey('dni-${_integs.where((i) => i['proveedor'] == 'CONSULTA_DNI').firstOrNull?['updated_at']}'),
                  integ: _integs.where((i) => i['proveedor'] == 'CONSULTA_DNI').firstOrNull,
                  alGuardar: _cargar,
                ),
                const SizedBox(height: 14),
              ],
              if (_sec == 'integraciones')
                TarjetaCultura(
                  titulo: 'Integraciones externas',
                  child: _integs.isEmpty
                      ? const EstadoVacio(texto: 'Sin integraciones configuradas', icono: Icons.extension_outlined)
                      : Column(children: [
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
                  acciones: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      InsigniaCultura(texto: '${_sub!['estado']}', tono: TonoInsignia.verde),
                      OutlinedButton.icon(
                        onPressed: _editarSuscripcion,
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Editar'),
                      ),
                    ],
                  ),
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

/// Consulta de DNI en RENIEC (apisperu o Decolecta). El token se guarda cifrado
/// en el servidor y nunca vuelve a la app; vacío conserva el actual.
class _TarjetaConsultaDni extends ConsumerStatefulWidget {
  const _TarjetaConsultaDni({super.key, required this.integ, required this.alGuardar});
  final Map<String, dynamic>? integ;
  final Future<void> Function() alGuardar;

  @override
  ConsumerState<_TarjetaConsultaDni> createState() => _TarjetaConsultaDniState();
}

class _TarjetaConsultaDniState extends ConsumerState<_TarjetaConsultaDni> {
  static const _urls = {'APISPERU': 'https://dniruc.apisperu.com/api/v1', 'DECOLECTA': 'https://api.decolecta.com/v1/reniec/dni'};
  late bool _activo;
  late String _proveedor;
  late final TextEditingController _url;
  final _token = TextEditingController();
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final cfg = (widget.integ?['configuracion'] as Map?) ?? const {};
    _activo = widget.integ?['activo'] == true;
    final p = '${cfg['proveedor'] ?? ''}';
    _proveedor = _urls.containsKey(p) ? p : ('${cfg['url'] ?? ''}'.contains('decolecta') ? 'DECOLECTA' : 'APISPERU');
    _url = TextEditingController(text: '${cfg['url'] ?? _urls[_proveedor]}');
  }

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    try {
      await ref.read(apiProvider).put('/empresa/integraciones/CONSULTA_DNI', {
        'activo': _activo,
        'configuracion': {'proveedor': _proveedor, 'url': _url.text.trim().isEmpty ? _urls[_proveedor] : _url.text.trim()},
        if (_token.text.trim().isNotEmpty) 'credenciales': {'token': _token.text.trim()},
      });
      _token.clear();
      if (!mounted) return;
      avisar(context, 'Consulta de DNI guardada');
      await widget.alGuardar();
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.integ;
    final configurado = i?['configurado'] == true;
    final apisperu = _proveedor == 'APISPERU';
    return TarjetaCultura(
      titulo: 'Consulta de DNI (RENIEC)',
      acciones: InsigniaCultura(
        texto: configurado ? (i?['activo'] == true ? 'Activa' : 'Inactiva') : 'Sin configurar',
        tono: configurado && i?['activo'] == true ? TonoInsignia.verde : TonoInsignia.gris,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Habilitar consulta automática por DNI'),
            subtitle: const Text('Al vender, un DNI que no está registrado se busca en RENIEC y se registra al cliente.'),
            value: _activo,
            onChanged: (v) => setState(() => _activo = v),
          ),
          const SizedBox(height: 8),
          FilaResponsiva(hijos: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _proveedor,
              decoration: const InputDecoration(labelText: 'Proveedor'),
              items: const [
                DropdownMenuItem(value: 'APISPERU', child: Text('apisperu (dniruc.apisperu.com)')),
                DropdownMenuItem(value: 'DECOLECTA', child: Text('Decolecta')),
              ],
              onChanged: (v) => setState(() {
                _proveedor = v ?? 'APISPERU';
                _url.text = _urls[_proveedor]!;
              }),
            ),
            TextField(controller: _url, decoration: const InputDecoration(labelText: 'Endpoint API')),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _token,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: configurado
                  ? 'Nuevo token ${apisperu ? 'de apisperu' : 'de Decolecta'} (vacío para conservar el actual)'
                  : (apisperu ? 'Token de apisperu' : 'Bearer Token de Decolecta'),
              helperText: apisperu ? 'Pega solo el token que te enviaron por correo, sin la URL.' : null,
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(onPressed: _guardando ? null : _guardar, child: Text(_guardando ? 'Guardando…' : 'Guardar credenciales')),
          ),
        ],
      ),
    );
  }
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
          const _DatosPersonales(),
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

/// Nombre, teléfono y correo (usuario de acceso). Cambiar el correo pide la
/// contraseña actual y cierra las demás sesiones de la cuenta.
class _DatosPersonales extends ConsumerStatefulWidget {
  const _DatosPersonales();

  @override
  ConsumerState<_DatosPersonales> createState() => _DatosPersonalesState();
}

class _DatosPersonalesState extends ConsumerState<_DatosPersonales> {
  final _nombres = TextEditingController();
  final _apellidos = TextEditingController();
  final _telefono = TextEditingController();
  final _email = TextEditingController();
  final _clave = TextEditingController();
  String _emailOriginal = '';
  bool _cargando = true, _guardando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final p = await ref.read(apiProvider).get('/auth/me');
      final u = (p['usuario'] as Map?) ?? const {};
      _nombres.text = '${u['nombres'] ?? ''}';
      _apellidos.text = '${u['apellidos'] ?? ''}';
      _telefono.text = '${u['telefono'] ?? ''}';
      _email.text = _emailOriginal = '${u['email'] ?? ''}';
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  void dispose() {
    for (final c in [_nombres, _apellidos, _telefono, _email, _clave]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _cambiaCorreo => _email.text.trim().toLowerCase() != _emailOriginal.toLowerCase();

  Future<void> _guardar() async {
    if (_nombres.text.trim().isEmpty) {
      avisar(context, 'Indica tu nombre', error: true);
      return;
    }
    final cambio = _cambiaCorreo;
    if (cambio && _clave.text.isEmpty) {
      avisar(context, 'Para cambiar el correo confirma tu contraseña actual', error: true);
      return;
    }
    setState(() => _guardando = true);
    try {
      await ref.read(sesionProvider.notifier).actualizarMisDatos(
            nombres: _nombres.text,
            apellidos: _apellidos.text,
            telefono: _telefono.text,
            email: _email.text,
            passwordActual: cambio ? _clave.text : null,
          );
      _emailOriginal = _email.text.trim().toLowerCase();
      _email.text = _emailOriginal;
      _clave.clear();
      if (mounted) avisar(context, cambio ? 'Datos guardados. Desde ahora ingresa con tu nuevo correo' : 'Datos guardados');
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return TarjetaCultura(
      titulo: 'Datos personales',
      child: _cargando
          ? const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(controller: _nombres, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Nombres')),
                const SizedBox(height: 10),
                TextField(controller: _apellidos, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Apellidos')),
                const SizedBox(height: 10),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Correo electrónico', helperText: 'Es tu usuario para ingresar'),
                ),
                const SizedBox(height: 10),
                TextField(controller: _telefono, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Teléfono')),
                if (_cambiaCorreo) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _clave,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Contraseña actual',
                      helperText: 'Necesaria para cambiar el correo. Se cerrarán tus otras sesiones.',
                      helperMaxLines: 2,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton(onPressed: _guardando ? null : _guardar, child: Text(_guardando ? 'Guardando…' : 'Guardar datos')),
              ],
            ),
    );
  }
}
