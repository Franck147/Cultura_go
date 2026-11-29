import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../datos/api.dart';
import '../estado/sesion.dart';
import '../estado/ventas.dart';
import '../nucleo/dinero.dart';
import 'componentes.dart';
import 'tema.dart';

class PantallaClientes extends ConsumerStatefulWidget {
  const PantallaClientes({super.key});

  @override
  ConsumerState<PantallaClientes> createState() => _PantallaClientesState();
}

class _PantallaClientesState extends ConsumerState<PantallaClientes> {
  final _buscar = TextEditingController();
  String _q = '';
  bool _soloDeuda = false;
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
          if (_soloDeuda) 'con_deuda': true,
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
      final locales = await db.clientesLocales(_q, soloConDeuda: _soloDeuda);
      if (!mounted) return;
      setState(() {
        _offline = true;
        _clientes = locales;
        _cargando = false;
      });
    }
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
              descripcion: 'Cartera compartida, consulta RENIEC y saldos al crédito',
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
                    SizedBox(width: w, child: KpiCultura(etiqueta: 'Con deuda', valor: '${_kpis!['con_deuda'] ?? 0}', icono: Icons.account_balance_wallet_outlined)),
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
                      FilterChip(
                        label: const Text('Solo con deuda'),
                        selected: _soloDeuda,
                        onSelected: (v) {
                          setState(() => _soloDeuda = v);
                          _cargar();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_cargando)
                    const EsqueletoLista()
                  else if (_clientes.isEmpty)
                    _q.isEmpty && !_soloDeuda
                        ? EstadoVacio(
                            icono: Icons.people_outline,
                            titulo: 'Registra tu primer cliente',
                            texto: 'Guarda sus datos para emitir comprobantes, vender a crédito y ver su historial de compras.',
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
                        final deuda = Dinero.leer(metricas?['deuda'] ?? c['deuda_actual']) ?? 0;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          onTap: s.puede('clientes.editar') && !_offline
                              ? () async {
                                  final guardado = await showDialog<bool>(context: context, builder: (_) => _DialogoCliente(cliente: c));
                                  if (guardado == true) _cargar();
                                }
                              : null,
                          title: Row(children: [
                            Flexible(child: Text('${c['nombre_razon_social'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w500))),
                            if (metricas?['es_recurrente'] == true) ...[const SizedBox(width: 8), const InsigniaCultura(texto: 'Recurrente', tono: TonoInsignia.verde)],
                          ]),
                          subtitle: Text([
                            if (c['numero_documento'] != null) '${c['numero_documento']}',
                            if (c['telefono'] != null) '${c['telefono']}',
                            if (metricas != null) '${metricas['compras'] ?? 0} compras',
                          ].join(' · ')),
                          trailing: deuda > 0
                              ? Text(Dinero.mostrar(deuda), style: TextStyle(fontWeight: FontWeight.w700, color: p.rojoTexto, fontFeatures: const [FontFeature.tabularFigures()]))
                              : Text(Dinero.mostrar(Dinero.leer(metricas?['total_comprado']) ?? 0), style: TextStyle(color: p.tenue, fontFeatures: const [FontFeature.tabularFigures()])),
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
        _nombre.text = '${r['nombre_razon_social'] ?? _nombre.text}';
        if (r['direccion'] != null) _dir.text = '${r['direccion']}';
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
    return AlertDialog(
      title: Text(editando ? 'Editar cliente' : 'Nuevo cliente'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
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
                const SizedBox(height: 12),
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
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nombre,
                  decoration: InputDecoration(labelText: _tipo == '6' ? 'Razón social' : 'Nombre completo'),
                  validator: (v) => v == null || v.trim().length < 2 ? 'Requerido' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(controller: _tel, decoration: const InputDecoration(labelText: 'Teléfono / WhatsApp'), keyboardType: TextInputType.phone),
                const SizedBox(height: 12),
                TextFormField(controller: _email, decoration: const InputDecoration(labelText: 'Correo'), keyboardType: TextInputType.emailAddress),
                const SizedBox(height: 12),
                TextFormField(controller: _dir, decoration: const InputDecoration(labelText: 'Dirección')),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _limite,
                  decoration: const InputDecoration(labelText: 'Límite de crédito (S/)', prefixText: 'S/ '),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(onPressed: _guardando ? null : _guardar, child: const Text('Guardar')),
      ],
    );
  }
}
