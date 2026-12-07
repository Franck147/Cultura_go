import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import '../estado/ventas.dart';
import '../nucleo/dinero.dart';
import 'componentes.dart';
import 'tema.dart';
import '../nucleo/fechas.dart';

class PantallaClientes extends ConsumerStatefulWidget {
  const PantallaClientes({super.key});

  @override
  ConsumerState<PantallaClientes> createState() => _PantallaClientesState();
}

class _PantallaClientesState extends ConsumerState<PantallaClientes> {
  final _buscar = TextEditingController();
  String _q = '';
  bool _cargando = true;
  bool _offline = false;
  List<Map<String, dynamic>> _clientes = const [];
  Map<String, dynamic>? _kpis;
  String? _sucursalCargada;

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  @override
  void dispose() {
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    _sucursalCargada = ref.read(sesionActivaProvider).sucursalId;
    setState(() {
      _cargando = true;
      _offline = false;
    });
    final db = ref.read(baseLocalProvider);
    final api = ref.read(apiProvider);
    try {
      final res = await Future.wait([
        api.get('/clientes/kpis'),
        api.get('/clientes', query: {
          if (_q.isNotEmpty) 'q': _q,
          'limit': 50,
        }),
      ]);
      if (!mounted) return;
      setState(() {
        _kpis = res[0];
        _clientes = (res[1]['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
        _cargando = false;
      });
    } on ErrorApi catch (e) {
      if (!e.sinConexion) {
        if (mounted) {
          setState(() => _cargando = false);
          avisarError(context, e);
        }
        return;
      }
      final locales = await db.clientesLocales(_q);
      if (!mounted) return;
      setState(() {
        _offline = true;
        _clientes = locales;
        _cargando = false;
      });
    }
  }

  Future<void> _editar(Map<String, dynamic> c) async {
    final guardado = await showDialog<bool>(context: context, builder: (_) => _DialogoCliente(cliente: c));
    if (guardado == true) _cargar();
  }

  Future<void> _eliminar(Map<String, dynamic> c) async {
    final deuda = Dinero.leer((c['metricas'] as Map?)?['deuda']) ?? 0;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (d) => DialogoCultura(
        maxAncho: 460,
        titulo: 'Eliminar «${c['nombre_razon_social']}»',
        subtitulo: 'Deja de aparecer en la lista y al vender. Sus compras pasadas se conservan.',
        cuerpo: Text(deuda > 0
            ? 'Tiene una deuda de ${Dinero.mostrar(deuda)}: cóbrala antes de eliminarlo.'
            : 'Si solo quieres ocultarlo por un tiempo, edítalo y márcalo como inactivo.'),
        acciones: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: d.paleta.rojoTexto),
            onPressed: deuda > 0 ? null : () => Navigator.pop(d, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    try {
      await ref.read(apiProvider).delete('/clientes/${c['id']}');
      if (!mounted) return;
      avisar(context, 'Cliente «${c['nombre_razon_social']}» eliminado');
      _cargar();
    } catch (e) {
      if (mounted) avisarError(context, e);
    }
  }

  Future<void> _verDetalle(Map<String, dynamic> c, {required bool puedeEditar}) async {
    final accion = await showDialog<String>(context: context, builder: (_) => _DetalleCliente(cliente: c, puedeEditar: puedeEditar));
    if (!mounted) return;
    if (accion == 'editar') _editar(c);
    if (accion == 'eliminar') _eliminar(c);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    if (_sucursalCargada != null && _sucursalCargada != s.sucursalId) {
      _sucursalCargada = s.sucursalId;
      Future.microtask(_cargar);
    }
    if (!s.puede('clientes.ver')) {
      return const Center(child: EstadoVacio(texto: 'Tu rol no tiene acceso a clientes'));
    }

    final p = context.paleta;
    final ancho = MediaQuery.sizeOf(context).width;
    final cols = ancho >= 1024 ? 4 : ancho >= 640 ? 2 : 1;

    return RefreshIndicator(
      onRefresh: _cargar,
      child: EntradaAnimada(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EncabezadoSeccion(
              titulo: 'Clientes',
              descripcion: 'Cartera compartida, consulta RENIEC e historial de compras',
              acciones: [
                if (s.puede('clientes.crear'))
                  FilledButton.icon(
                    onPressed: () async {
                      final guardado = await showDialog<bool>(context: context, builder: (_) => const _DialogoCliente());
                      if (guardado == true) _cargar();
                    },
                    icon: const Icon(Icons.person_add_outlined, size: 17),
                    label: const Text('Nuevo cliente'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (_offline) ...[
              const BannerAviso(texto: 'Mostrando clientes replicados localmente.', tono: TonoInsignia.azul, icono: Icons.cloud_off_outlined),
              const SizedBox(height: 12),
            ],
            if (_kpis != null) ...[
              LayoutBuilder(builder: (_, box) {
                final w = cols == 1 ? box.maxWidth : (box.maxWidth - (cols - 1) * 12) / cols;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(width: w, child: KpiCultura(etiqueta: 'Total clientes', valor: '${_kpis!['total'] ?? 0}', icono: Icons.people_outline)),
                    SizedBox(width: w, child: KpiCultura(etiqueta: 'Nuevos mes', valor: '${_kpis!['nuevos_mes'] ?? 0}', icono: Icons.person_add_alt)),
                    SizedBox(width: w, child: KpiCultura(etiqueta: 'Recurrentes', valor: '${_kpis!['recurrentes'] ?? 0}', icono: Icons.repeat)),
                  ],
                );
              }),
              const SizedBox(height: 16),
            ],
            TarjetaCultura(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 220, maxWidth: 360),
                        child: TextField(
                          controller: _buscar,
                          onSubmitted: (v) {
                            _q = v.trim();
                            _cargar();
                          },
                          decoration: InputDecoration(
                            hintText: 'Nombre, DNI/RUC o teléfono…',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: IconButton(
                              icon: const Icon(Icons.arrow_forward),
                              onPressed: () {
                                _q = _buscar.text.trim();
                                _cargar();
                              },
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_cargando)
                    const EsqueletoLista()
                  else if (_clientes.isEmpty)
                    _q.isEmpty
                        ? EstadoVacio(
                            icono: Icons.people_outline,
                            titulo: 'Registra tu primer cliente',
                            texto: 'Guarda sus datos para emitir comprobantes, enviarles el ticket y ver su historial de compras.',
                            accion: s.puede('clientes.crear')
                                ? FilledButton.icon(
                                    onPressed: () async {
                                      final guardado = await showDialog<bool>(context: context, builder: (_) => const _DialogoCliente());
                                      if (guardado == true) _cargar();
                                    },
                                    icon: const Icon(Icons.person_add_alt, size: 17),
                                    label: const Text('Nuevo cliente'),
                                  )
                                : null,
                          )
                        : const EstadoVacio(texto: 'Sin clientes con esos filtros')
                  else
                    for (final c in _clientes) ...[
                      Builder(builder: (_) {
                        final metricas = c['metricas'] as Map<String, dynamic>?;
                        // La deuda y lo comprado salen de las métricas del servidor; offline no se conocen
                        final deuda = Dinero.leer(metricas?['deuda']) ?? 0;
                        final puedeEditar = s.puede('clientes.editar') && !_offline;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          onTap: _offline ? null : () => _verDetalle(c, puedeEditar: puedeEditar),
                          title: Row(children: [
                            Flexible(child: Text('${c['nombre_razon_social'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w500))),
                            if (metricas?['es_recurrente'] == true) ...[const SizedBox(width: 8), const InsigniaCultura(texto: 'Recurrente', tono: TonoInsignia.verde)],
                          ]),
                          subtitle: Text([
                            if (c['numero_documento'] != null) '${c['numero_documento']}',
                            if (c['telefono'] != null) '${c['telefono']}',
                            if (metricas != null) '${metricas['compras'] ?? 0} compras',
                          ].join(' · ')),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (metricas == null)
                                Tooltip(message: 'Deuda y compras se ven con conexión', child: Text('—', style: TextStyle(color: p.tenue)))
                              else if (deuda > 0)
                                Text(Dinero.mostrar(deuda), style: TextStyle(fontWeight: FontWeight.w700, color: p.rojoTexto, fontFeatures: const [FontFeature.tabularFigures()]))
                              else
                                Text(Dinero.mostrar(Dinero.leer(metricas['total_comprado']) ?? 0), style: TextStyle(color: p.tenue, fontFeatures: const [FontFeature.tabularFigures()])),
                              if (puedeEditar)
                                PopupMenuButton<String>(
                                  tooltip: 'Acciones',
                                  icon: const Icon(Icons.more_vert, size: 20),
                                  onSelected: (accion) => accion == 'editar' ? _editar(c) : _eliminar(c),
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(value: 'editar', child: ListTile(dense: true, leading: Icon(Icons.edit_outlined), title: Text('Editar'))),
                                    PopupMenuItem(value: 'eliminar', child: ListTile(dense: true, leading: Icon(Icons.delete_outline), title: Text('Eliminar'))),
                                  ],
                                ),
                            ],
                          ),
                        );
                      }),
                      Divider(height: 1, color: p.borde),
                    ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ficha del cliente con sus compras en todas las sucursales del usuario.
/// Devuelve 'editar' o 'eliminar' si el usuario elige esa acción.
class _DetalleCliente extends ConsumerStatefulWidget {
  const _DetalleCliente({required this.cliente, required this.puedeEditar});
  final Map<String, dynamic> cliente;
  final bool puedeEditar;

  @override
  ConsumerState<_DetalleCliente> createState() => _DetalleClienteState();
}

class _DetalleClienteState extends ConsumerState<_DetalleCliente> {
  bool _cargando = true;
  List<Map<String, dynamic>> _compras = const [];
  String? _cursor;
  final Map<String, Future<Map<String, dynamic>>> _detalles = {};

  @override
  void initState() {
    super.initState();
    Future.microtask(_cargar);
  }

  Future<void> _cargar({bool mas = false}) async {
    setState(() => _cargando = true);
    try {
      final r = await ref.read(apiProvider).get('/clientes/${widget.cliente['id']}/compras',
          query: {'limit': 20, if (mas && _cursor != null) 'cursor': _cursor}, sinSucursal: true);
      if (!mounted) return;
      final nuevas = (r['data'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
      setState(() {
        _compras = mas ? [..._compras, ...nuevas] : nuevas;
        _cursor = r['next_cursor'] as String?;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      avisarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final c = widget.cliente;
    final m = c['metricas'] as Map<String, dynamic>?;
    final fecha = DateFormat('dd/MM/yyyy HH:mm', 'es_PE');
    final tab = const [FontFeature.tabularFigures()];

    Widget dato(String etiqueta, Object? valor) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 90, child: Text(etiqueta, style: TextStyle(color: p.tenue, fontSize: 13))),
            Expanded(child: Text(valor == null || '$valor'.isEmpty ? '—' : '$valor', style: TextStyle(color: p.tinta, fontSize: 13))),
          ]),
        );

    return DialogoCultura(
      maxAncho: 680,
      desplazable: true,
      titulo: '${c['nombre_razon_social'] ?? 'Cliente'}',
      subtitulo: 'Datos del cliente y sus compras en todas tus sucursales',
      cuerpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          dato('Documento', c['numero_documento']),
          dato('Teléfono', c['telefono']),
          dato('Correo', c['email']),
          dato('Dirección', c['direccion']),
          const SizedBox(height: 8),
          Wrap(spacing: 10, runSpacing: 10, children: [
            SizedBox(width: 190, child: KpiCultura(etiqueta: 'Compras', valor: '${m?['compras'] ?? 0}', icono: Icons.receipt_long_outlined)),
            SizedBox(width: 190, child: KpiCultura(etiqueta: 'Total comprado', valor: Dinero.mostrar(Dinero.leer(m?['total_comprado']) ?? 0), icono: Icons.payments_outlined)),
            SizedBox(width: 190, child: KpiCultura(etiqueta: 'Deuda', valor: Dinero.mostrar(Dinero.leer(m?['deuda']) ?? 0), icono: Icons.account_balance_wallet_outlined)),
          ]),
          const SizedBox(height: 16),
          Text('Historial de compras', style: TextStyle(fontWeight: FontWeight.w700, color: p.tinta)),
          const SizedBox(height: 6),
          if (_cargando && _compras.isEmpty)
            const EsqueletoLista()
          else if (_compras.isEmpty)
            const EstadoVacio(icono: Icons.receipt_long_outlined, texto: 'Este cliente aún no tiene compras registradas')
          else
            for (final v in _compras)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(border: Border.all(color: p.borde), borderRadius: BorderRadius.circular(10)),
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                  title: Text('${v['numero_completo']} · ${fecha.format(DateTime.parse('${v['fecha_emision']}').enLima)}',
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    '${v['sucursal'] ?? '—'} · ${v['cantidad_items'] ?? 0} producto(s)${v['estado'] == 'ANULADA' ? ' · ANULADA' : ''}',
                    style: TextStyle(fontSize: 12, color: v['estado'] == 'ANULADA' ? p.rojoTexto : p.tenue),
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(Dinero.mostrar(Dinero.leer(v['total']) ?? 0), style: TextStyle(fontWeight: FontWeight.w700, fontFeatures: tab)),
                      if ((Dinero.leer(v['saldo_pendiente']) ?? 0) > 0)
                        Text('Debe ${Dinero.mostrar(Dinero.leer(v['saldo_pendiente']) ?? 0)}', style: TextStyle(fontSize: 11.5, color: p.rojoTexto)),
                    ],
                  ),
                  children: [
                    FutureBuilder<Map<String, dynamic>>(
                      future: _detalles.putIfAbsent(
                          '${v['id']}', () => ref.read(apiProvider).get('/ventas/${v['id']}', sucursal: v['sucursal_id'] as String?)),
                      builder: (_, snap) {
                        if (snap.hasError) {
                          return Padding(padding: const EdgeInsets.all(12), child: Text('No se pudo cargar el detalle', style: TextStyle(color: p.rojoTexto)));
                        }
                        if (!snap.hasData) {
                          return const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator());
                        }
                        final lineas = (snap.data!['lineas'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Column(children: [
                            for (final l in lineas)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Row(children: [
                                  Expanded(child: Text('${l['cantidad']} × ${l['descripcion']}', style: const TextStyle(fontSize: 13))),
                                  Text(Dinero.mostrar(Dinero.leer(l['total']) ?? 0), style: TextStyle(fontSize: 13, color: p.tenue, fontFeatures: tab)),
                                ]),
                              ),
                          ]),
                        );
                      },
                    ),
                  ],
                ),
              ),
          if (_cursor != null)
            Center(
              child: TextButton(onPressed: _cargando ? null : () => _cargar(mas: true), child: const Text('Cargar más')),
            ),
        ],
      ),
      acciones: [
        if (widget.puedeEditar) ...[
          TextButton.icon(
            onPressed: () => Navigator.pop(context, 'eliminar'),
            icon: Icon(Icons.delete_outline, size: 18, color: p.rojoTexto),
            label: Text('Eliminar', style: TextStyle(color: p.rojoTexto)),
          ),
          OutlinedButton.icon(onPressed: () => Navigator.pop(context, 'editar'), icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Editar')),
        ],
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
      ],
    );
  }
}

/// Escribe en mayúsculas mientras se teclea (los datos del cliente se guardan así).
class MayusculasFormatter extends TextInputFormatter {
  const MayusculasFormatter();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue anterior, TextEditingValue nuevo) =>
      nuevo.copyWith(text: nuevo.text.toUpperCase());
}

Future<Map<String, dynamic>?> abrirDialogoClienteRapido(BuildContext context) async {
  Map<String, dynamic>? resultado;
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _DialogoCliente(onCreado: (m) => resultado = m),
  );
  return ok == true ? resultado : null;
}

class _DialogoCliente extends ConsumerStatefulWidget {
  const _DialogoCliente({this.cliente, this.onCreado});
  final Map<String, dynamic>? cliente;
  final void Function(Map<String, dynamic>)? onCreado;

  @override
  ConsumerState<_DialogoCliente> createState() => _DialogoClienteState();
}

class _DialogoClienteState extends ConsumerState<_DialogoCliente> {
  final _form = GlobalKey<FormState>();
  late String _tipo;
  late final TextEditingController _num;
  late final TextEditingController _nombre;
  late final TextEditingController _tel;
  late final TextEditingController _email;
  late final TextEditingController _dir;
  late final TextEditingController _limite;
  String _fuente = 'MANUAL';
  bool _consultando = false;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final c = widget.cliente;
    _tipo = '${c?['tipo_documento'] ?? '1'}';
    _num = TextEditingController(text: '${c?['numero_documento'] ?? ''}');
    _nombre = TextEditingController(text: '${c?['nombre_razon_social'] ?? ''}');
    _tel = TextEditingController(text: '${c?['telefono'] ?? ''}');
    _email = TextEditingController(text: '${c?['email'] ?? ''}');
    _dir = TextEditingController(text: '${c?['direccion'] ?? ''}');
    _limite = TextEditingController(text: '${c?['limite_credito'] ?? '0.00'}');
    _fuente = '${c?['fuente_datos'] ?? 'MANUAL'}';
  }

  @override
  void dispose() {
    _num.dispose();
    _nombre.dispose();
    _tel.dispose();
    _email.dispose();
    _dir.dispose();
    _limite.dispose();
    super.dispose();
  }

  Future<void> _consultarDni() async {
    final dni = _num.text.trim();
    if (!RegExp(r'^\d{8}$').hasMatch(dni)) return;
    setState(() => _consultando = true);
    try {
      final r = await ref.read(apiProvider).get('/consultas/dni/$dni');
      if (!mounted) return;
      setState(() {
        _nombre.text = '${r['nombre_razon_social'] ?? _nombre.text}'.toUpperCase();
        if (r['direccion'] != null) _dir.text = '${r['direccion']}'.toUpperCase();
        _fuente = '${r['fuente'] ?? 'RENIEC'}';
      });
      avisar(context, 'Datos cargados de $_fuente');
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _consultando = false);
    }
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    try {
      final enCola = await ref.read(ventasProvider).guardarCliente(
            existenteId: widget.cliente?['id'] as String?,
            tipoDocumento: _tipo,
            numeroDocumento: _num.text,
            nombreRazonSocial: _nombre.text,
            telefono: _tel.text,
            email: _email.text,
            direccion: _dir.text,
            limiteCredito: _limite.text,
            fuenteDatos: _fuente,
          );
      widget.onCreado?.call({'nombre_razon_social': _nombre.text.trim(), 'numero_documento': _num.text.trim()});
      if (!mounted) return;
      avisar(context, enCola ? 'Cliente en cola offline' : 'Cliente guardado');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editando = widget.cliente != null;
    return DialogoCultura(
      maxAncho: 620,
      titulo: editando ? 'Editar cliente' : 'Nuevo cliente',
      cuerpo: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilaResponsiva(
              hijos: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _tipo,
                  decoration: const InputDecoration(labelText: 'Documento'),
                  items: const [
                    DropdownMenuItem(value: '1', child: Text('DNI')),
                    DropdownMenuItem(value: '6', child: Text('RUC')),
                    DropdownMenuItem(value: '4', child: Text('Carné de extranjería')),
                    DropdownMenuItem(value: '7', child: Text('Pasaporte')),
                    DropdownMenuItem(value: '0', child: Text('Sin documento')),
                  ],
                  onChanged: (v) => setState(() => _tipo = v ?? '1'),
                ),
                Row(children: [
                  Expanded(
                    child: TextFormField(
                      controller: _num,
                      enabled: _tipo != '0',
                      keyboardType: _tipo == '1' || _tipo == '6' ? TextInputType.number : TextInputType.text,
                      inputFormatters: [LengthLimitingTextInputFormatter(15)],
                      decoration: const InputDecoration(labelText: 'Número'),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  if (_tipo == '1') ...[
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: _consultando || !RegExp(r'^\d{8}$').hasMatch(_num.text.trim()) ? null : _consultarDni,
                      child: _consultando
                          ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('RENIEC'),
                    ),
                  ],
                ]),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
                      controller: _nombre,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: const [MayusculasFormatter()],
              decoration: InputDecoration(labelText: _tipo == '6' ? 'Razón social' : 'Nombre completo'),
              validator: (v) => v == null || v.trim().length < 2 ? 'Requerido' : null,
            ),
            const SizedBox(height: 12),
            FilaResponsiva(
              hijos: [
                TextFormField(controller: _tel, decoration: const InputDecoration(labelText: 'Teléfono / WhatsApp'), keyboardType: TextInputType.phone),
                TextFormField(controller: _email, decoration: const InputDecoration(labelText: 'Correo'), keyboardType: TextInputType.emailAddress),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _dir,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: const [MayusculasFormatter()],
              decoration: const InputDecoration(labelText: 'Dirección'),
            ),
          ],
        ),
      ),
      acciones: [
        TextButton(onPressed: _guardando ? null : () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(onPressed: _guardando ? null : _guardar, child: const Text('Guardar')),
      ],
    );
  }
}
