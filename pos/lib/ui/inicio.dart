import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../estado/sesion.dart';
import '../estado/sincronizacion.dart';
import '../estado/ventas.dart';
import 'buscador_global.dart';
import 'caja.dart';
import 'clientes.dart';
import 'componentes.dart';
import 'cotizaciones.dart';
import 'cuentas_por_pagar.dart';
import 'dashboard.dart';
import 'gestion.dart';
import 'inventario.dart';
import 'productos.dart';
import 'reportes.dart';
import 'sincronizar.dart';
import 'tema.dart';
import 'vender.dart';
import 'ventas.dart';

class _NavItem {
  const _NavItem(this.id, this.etiqueta, this.subtitulo, this.icono, {this.permiso});
  final String id, etiqueta, subtitulo;
  final IconData icono;
  final bool Function(Sesion s)? permiso;
}

class _GrupoNav {
  const _GrupoNav(this.id, this.etiqueta, this.items, {this.abiertoPorDefecto = false});
  final String id, etiqueta;
  final List<_NavItem> items;
  final bool abiertoPorDefecto;
}

// Misma estructura que el panel web (`web/src/lib/navegacion.ts`): accesos fijos + grupos en acordeón.
final _fijosNav = <_NavItem>[
  _NavItem('inicio', 'Inicio', 'Resumen operativo del día', Icons.dashboard_outlined, permiso: (s) => s.puede('dashboard.ver')),
  _NavItem('vender', 'Vender', 'Punto de venta offline-first', Icons.shopping_cart_outlined, permiso: (s) => s.puede('ventas.crear')),
  _NavItem('caja', 'Caja', 'Turnos, arqueos y movimientos', Icons.point_of_sale_outlined, permiso: (s) => s.puede('turnos.ver') || s.puede('jornadas.ver')),
];

final _gruposNav = <_GrupoNav>[
  _GrupoNav('comercial', 'Comercial', abiertoPorDefecto: true, [
    _NavItem('ventas', 'Ventas', 'Historial, abonos y anulaciones', Icons.receipt_long_outlined, permiso: (s) => s.puede('ventas.ver')),
    _NavItem('cotizaciones', 'Cotizaciones', 'Presupuestos y conversión a venta', Icons.request_quote_outlined, permiso: (s) => s.puede('cotizaciones.ver')),
    _NavItem('clientes', 'Clientes', 'Cartera y consulta RENIEC', Icons.people_outline, permiso: (s) => s.puede('clientes.ver')),
  ]),
  _GrupoNav('catalogo', 'Catálogo e inventario', abiertoPorDefecto: true, [
    _NavItem('productos', 'Productos', 'Catálogo maestro y variantes', Icons.category_outlined, permiso: (s) => s.puede('productos.ver')),
    _NavItem('inventario', 'Inventario', 'Stock, Kardex, compras y lotes', Icons.inventory_2_outlined, permiso: (s) => s.puede('inventario.ver')),
  ]),
  _GrupoNav('finanzas', 'Compras y finanzas', [
    _NavItem('proveedores', 'Proveedores', 'Directorio de compras', Icons.local_shipping_outlined, permiso: (s) => s.puede('proveedores.gestionar')),
    _NavItem('cuentas_por_pagar', 'Cuentas por pagar', 'Deudas con proveedores y pagos', Icons.account_balance_wallet_outlined, permiso: (s) => s.puede('cxp.ver')),
    _NavItem('reportes', 'Reportes', '11 reportes JSON y CSV', Icons.bar_chart_outlined, permiso: (s) => s.puede('reportes.financieros') || s.puede('reportes.operativos')),
  ]),
  _GrupoNav('ajustes', 'Ajustes', [
    _NavItem('equipo', 'Equipo y roles', 'Empleados, PIN y permisos', Icons.badge_outlined, permiso: (s) => s.puede('empleados.gestionar') || s.puede('roles.gestionar')),
    _NavItem(
      'configuracion',
      'Configuración',
      'Empresa, sucursales y pagos',
      Icons.settings_outlined,
      permiso: (s) =>
          s.puede('empresa.configurar') ||
          s.puede('empresa.integraciones') ||
          s.puede('sucursales.gestionar') ||
          s.puede('metodos_pago.gestionar') ||
          s.puede('series.gestionar') ||
          s.puede('impresoras.configurar') ||
          s.puede('suscripcion.gestionar'),
    ),
    const _NavItem('sincronizar', 'Sincronizar', 'Estado offline y cola local', Icons.cloud_sync_outlined),
    const _NavItem('perfil', 'Mi perfil', 'Tema, contraseña y PIN', Icons.person_outline),
  ]),
];

final _itemsNav = <_NavItem>[..._fijosNav, for (final g in _gruposNav) ...g.items];

String? _grupoDe(String moduloId) => _gruposNav.where((g) => g.items.any((m) => m.id == moduloId)).firstOrNull?.id;

/// Grupos del acordeón abiertos/cerrados por el usuario, persistidos en el ajuste local `menu_grupos`.
class _MenuGruposNotifier extends Notifier<Map<String, bool>> {
  static const _clave = 'menu_grupos';

  @override
  Map<String, bool> build() {
    Future.microtask(_cargar);
    return const {};
  }

  Future<void> _cargar() async {
    try {
      final j = await ref.read(baseLocalProvider).ajusteJson(_clave);
      if (j == null) return;
      final guardado = {for (final e in j.entries) if (e.value is bool) e.key: e.value as bool};
      state = {...guardado, ...state};
    } catch (_) {
      // ajuste corrupto o ausente: se usan los valores por defecto
    }
  }

  bool abierto(_GrupoNav g) => state[g.id] ?? g.abiertoPorDefecto;

  /// Con [unico], abrir un grupo cierra los demás (drawer en móvil/tablet).
  void fijar(String id, bool abierto, {bool unico = false}) {
    final nuevo = {...state, id: abierto};
    if (unico && abierto) {
      for (final g in _gruposNav) {
        if (g.id != id) nuevo[g.id] = false;
      }
    }
    _guardar(nuevo);
  }

  /// Asegura que el grupo del módulo actual quede desplegado.
  void abrir(String id) {
    if (state[id] == true) return;
    final g = _gruposNav.where((x) => x.id == id).firstOrNull;
    if (state[id] == null && (g?.abiertoPorDefecto ?? false)) return;
    _guardar({...state, id: true});
  }

  void _guardar(Map<String, bool> nuevo) {
    state = nuevo;
    unawaited(_persistir(nuevo));
  }

  Future<void> _persistir(Map<String, bool> v) async {
    try {
      await ref.read(baseLocalProvider).guardarAjusteJson(_clave, v);
    } catch (_) {}
  }
}

final _menuGruposProvider = NotifierProvider<_MenuGruposNotifier, Map<String, bool>>(_MenuGruposNotifier.new);

class PantallaInicio extends ConsumerStatefulWidget {
  const PantallaInicio({super.key});

  @override
  ConsumerState<PantallaInicio> createState() => _PantallaInicioState();
}

class _PantallaInicioState extends ConsumerState<PantallaInicio> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  String _modulo = 'vender';

  @override
  void initState() {
    super.initState();
    final sync = ref.read(syncProvider.notifier);
    Future.microtask(() {
      sync.sincronizar();
      sync.iniciarAutomatico();
    });
  }

  void _irA(String id) {
    final grupo = _grupoDe(id);
    if (grupo != null) ref.read(_menuGruposProvider.notifier).abrir(grupo);
    setState(() => _modulo = id);
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _abrirBuscador(List<_NavItem> visibles) async {
    await abrirBuscadorGlobal(
      context,
      ref,
      modulos: [for (final m in visibles) ModuloDestino(m.id, m.etiqueta, m.subtitulo, m.icono)],
      alElegirModulo: _irA,
      alElegirProducto: (item) {
        ref.read(carritoProvider.notifier).agregar(item);
        _irA('vender');
      },
    );
  }

  Future<void> _cerrarSesion() async {
    final pendientes = ref.read(pendientesProvider).value ?? 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Cerrar sesión?'),
        content: Text(pendientes > 0
            ? 'Hay $pendientes operaciones offline sin enviar. Quedan guardadas en el equipo.'
            : 'El catálogo y tus ajustes locales permanecen en el equipo.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cerrar sesión')),
        ],
      ),
    );
    if (ok == true) {
      ref.read(syncProvider.notifier).detener();
      await ref.read(sesionProvider.notifier).cerrar();
    }
  }

  Widget _vistaActual() => switch (_modulo) {
        'inicio' => PantallaDashboard(
            irAVender: () => _irA('vender'),
            irACaja: () => _irA('caja'),
            irAVentas: () => _irA('ventas'),
            abrirMovimiento: (t) => abrirDialogoMovimientoCaja(context, tipoInicial: t),
          ),
        'vender' => PantallaVender(irASincronizar: () => _irA('sincronizar'), irACaja: () => _irA('caja')),
        'ventas' => PantallaVentas(irAVender: () => _irA('vender')),
        'cotizaciones' => PantallaCotizaciones(irAVentas: () => _irA('ventas')),
        'inventario' => const PantallaInventario(),
        'productos' => const PantallaProductos(),
        'caja' => const PantallaCaja(),
        'clientes' => const PantallaClientes(),
        'reportes' => const PantallaReportes(),
        'cuentas_por_pagar' => const PantallaCuentasPorPagar(),
        'proveedores' => const PantallaProveedores(),
        'equipo' => const PantallaEquipo(),
        'configuracion' => const PantallaConfiguracion(),
        'sincronizar' => const PantallaSincronizar(),
        'perfil' => const PantallaPerfil(),
        _ => PantallaVender(irASincronizar: () => _irA('sincronizar'), irACaja: () => _irA('caja')),
      };

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sesionActivaProvider);
    final p = context.paleta;
    final oscuro = ref.watch(temaProvider) == ThemeMode.dark;
    final api = ref.watch(apiProvider);
    final ancho = MediaQuery.sizeOf(context).width;
    final escritorio = ancho >= 1024;
    final movil = ancho < 640;

    final visibles = _itemsNav.where((m) => m.permiso == null || m.permiso!(s)).toList();
    if (!visibles.any((m) => m.id == _modulo) && visibles.isNotEmpty) {
      _modulo = visibles.first.id;
    }

    final idsVisibles = {for (final m in visibles) m.id};
    ref.watch(_menuGruposProvider);
    final menuGrupos = ref.read(_menuGruposProvider.notifier);
    final gruposVisibles = [
      for (final g in _gruposNav)
        if (g.items.any((m) => idsVisibles.contains(m.id)))
          _GrupoNav(g.id, g.etiqueta, [for (final m in g.items) if (idsVisibles.contains(m.id)) m], abiertoPorDefecto: g.abiertoPorDefecto),
    ];
    // Un grupo con un solo módulo visible no necesita acordeón: se muestra como acceso directo.
    final fijos = [
      for (final m in _fijosNav) if (idsVisibles.contains(m.id)) m,
      for (final g in gruposVisibles) if (g.items.length == 1) g.items.first,
    ];
    final acordeon = gruposVisibles.where((g) => g.items.length > 1).toList();

    Widget sidebar = Container(
      width: 240,
      color: p.barra,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 16, 14),
              child: Row(
                children: [
                  ImagenRed(api: api, url: s.logoUrl, tamano: 32),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.empresa, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                        const Text('PEN · S/', style: TextStyle(fontSize: 11, color: Colors.white54)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 16),
                children: [
                  for (final m in fijos) _BotonSidebar(item: m, activo: _modulo == m.id, onTap: () => _irA(m.id)),
                  for (final (i, g) in acordeon.indexed)
                    _GrupoSidebar(
                      grupo: g,
                      abierto: menuGrupos.abierto(g),
                      moduloActivo: _modulo,
                      separado: i == 0 && fijos.isNotEmpty,
                      alAlternar: () => menuGrupos.fijar(g.id, !menuGrupos.abierto(g), unico: !escritorio),
                      alElegir: _irA,
                    ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Colors.white12))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.usuario, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(s.rol, style: const TextStyle(color: Colors.white54, fontSize: 11)),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: _cerrarSesion,
                    child: const Row(
                      children: [
                        Icon(Icons.logout, size: 15, color: Colors.white70),
                        SizedBox(width: 6),
                        Text('Cerrar sesión', style: TextStyle(fontSize: 12, color: Colors.white70)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final sucursalesDisp = s.sucursales.isNotEmpty
        ? s.sucursales
        : [
            {'id': s.sucursalId, 'nombre': s.sucursal},
          ];

    final navMovilItems = [
      for (final id in ['inicio', 'vender', 'ventas', 'caja'])
        if (visibles.any((m) => m.id == id)) visibles.firstWhere((m) => m.id == id),
    ];
    final idxMovil = navMovilItems.indexWhere((m) => m.id == _modulo);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () => _abrirBuscador(visibles),
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () => _abrirBuscador(visibles),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          key: _scaffoldKey,
          drawer: escritorio ? null : Drawer(child: sidebar),
          body: Row(
            children: [
              if (escritorio) sidebar,
              Expanded(
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: p.superficie, border: Border(bottom: BorderSide(color: p.borde))),
                      child: SafeArea(
                        bottom: false,
                        child: Row(
                          children: [
                            if (!escritorio)
                              IconButton(
                                tooltip: 'Menú',
                                icon: const Icon(Icons.menu),
                                onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                              ),
                            Expanded(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 320),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () => _abrirBuscador(visibles),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: p.superficieAlt,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: p.borde),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(Icons.search, size: 17, color: p.tenue),
                                        const SizedBox(width: 8),
                                        Expanded(child: Text('Buscar módulo, producto…', style: TextStyle(fontSize: 13, color: p.tenue), overflow: TextOverflow.ellipsis)),
                                        if (escritorio)
                                          Text('Ctrl+K', style: TextStyle(fontSize: 11, color: p.tenue)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (sucursalesDisp.length > 1)
                              DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: sucursalesDisp.any((x) => x['id'] == s.sucursalId) ? s.sucursalId : '${sucursalesDisp.first['id']}',
                                  items: [
                                    for (final suc in sucursalesDisp)
                                      DropdownMenuItem(value: '${suc['id']}', child: Text('${suc['nombre']}', style: const TextStyle(fontSize: 13))),
                                  ],
                                  onChanged: (nuevoId) async {
                                    if (nuevoId == null || nuevoId == s.sucursalId) return;
                                    try {
                                      await ref.read(sesionProvider.notifier).cambiarSucursal(nuevoId);
                                      await ref.read(syncProvider.notifier).sincronizar();
                                    } catch (e) {
                                      if (context.mounted) avisarError(context, e);
                                    }
                                  },
                                ),
                              )
                            else if (!movil)
                              Text(s.sucursal, style: TextStyle(fontSize: 13, color: p.tenue)),
                            IndicadorConexion(alTocar: () => _irA('sincronizar')),
                            if (!movil)
                              IconButton(
                                tooltip: 'Cambiar cajero con PIN',
                                icon: const Icon(Icons.pin_outlined, size: 20),
                                onPressed: () => abrirCambioPinDialog(context, ref),
                              ),
                            PopupMenuButton<String>(
                              tooltip: s.usuario,
                              child: CircleAvatar(
                                radius: 15,
                                backgroundColor: p.marcaSuave,
                                child: Text((s.usuario.isNotEmpty ? s.usuario[0] : 'U').toUpperCase(), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.marca)),
                              ),
                              onSelected: (v) async {
                                switch (v) {
                                  case 'perfil':
                                    _irA('perfil');
                                  case 'config':
                                    _irA('configuracion');
                                  case 'tema':
                                    await ref.read(temaProvider.notifier).alternar();
                                  case 'pin':
                                    await abrirCambioPinDialog(context, ref);
                                  case 'salir':
                                    await _cerrarSesion();
                                }
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(value: 'perfil', child: Text('Mi perfil')),
                                if (s.puede('empresa.configurar')) const PopupMenuItem(value: 'config', child: Text('Configuración')),
                                const PopupMenuItem(value: 'pin', child: Text('Cambiar cajero (PIN)')),
                                PopupMenuItem(value: 'tema', child: Text(oscuro ? 'Modo claro' : 'Modo oscuro')),
                                const PopupMenuDivider(),
                                const PopupMenuItem(value: 'salir', child: Text('Cerrar sesión')),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        switchInCurve: curvaCultura,
                        child: KeyedSubtree(key: ValueKey(_modulo), child: _vistaActual()),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: movil && navMovilItems.isNotEmpty
              ? NavigationBar(
                  selectedIndex: idxMovil >= 0 ? idxMovil : navMovilItems.length,
                  onDestinationSelected: (i) {
                    if (i < navMovilItems.length) {
                      _irA(navMovilItems[i].id);
                    } else {
                      _scaffoldKey.currentState?.openDrawer();
                    }
                  },
                  destinations: [
                    for (final m in navMovilItems) NavigationDestination(icon: Icon(m.icono), label: m.etiqueta),
                    const NavigationDestination(icon: Icon(Icons.menu), label: 'Más'),
                  ],
                )
              : null,
        ),
      ),
    );
  }
}

class _BotonSidebar extends StatelessWidget {
  const _BotonSidebar({required this.item, required this.activo, required this.onTap});
  final _NavItem item;
  final bool activo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: activo ? Colors.white12 : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(item.icono, size: 18, color: activo ? Colors.white : Colors.white70),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.etiqueta,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: activo ? FontWeight.w600 : FontWeight.w400,
                      color: activo ? Colors.white : Colors.white70,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GrupoSidebar extends StatelessWidget {
  const _GrupoSidebar({
    required this.grupo,
    required this.abierto,
    required this.moduloActivo,
    required this.alAlternar,
    required this.alElegir,
    this.separado = false,
  });
  final _GrupoNav grupo;
  final bool abierto, separado;
  final String moduloActivo;
  final VoidCallback alAlternar;
  final ValueChanged<String> alElegir;

  @override
  Widget build(BuildContext context) {
    final duracion = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200);
    final contieneActivo = grupo.items.any((m) => m.id == moduloActivo);
    return Container(
      margin: EdgeInsets.only(top: separado ? 12 : 4),
      padding: EdgeInsets.only(top: separado ? 10 : 0),
      decoration: separado ? const BoxDecoration(border: Border(top: BorderSide(color: Colors.white12))) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: abierto,
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                hoverColor: Colors.white10,
                onTap: alAlternar,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          grupo.etiqueta.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white60, letterSpacing: 0.8),
                        ),
                      ),
                      if (!abierto && contieneActivo)
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: const BoxDecoration(color: Color(0xFF34D399), shape: BoxShape.circle),
                        ),
                      AnimatedRotation(
                        turns: abierto ? 0 : -0.25,
                        duration: duracion,
                        curve: curvaCultura,
                        child: const Icon(Icons.expand_more, size: 16, color: Colors.white60),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          ClipRect(
            child: AnimatedSize(
              duration: duracion,
              curve: curvaCultura,
              alignment: Alignment.topCenter,
              child: abierto
                  ? Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final m in grupo.items) _BotonSidebar(item: m, activo: moduloActivo == m.id, onTap: () => alElegir(m.id)),
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ),
        ],
      ),
    );
  }
}

class IndicadorConexion extends ConsumerWidget {
  const IndicadorConexion({super.key, this.alTocar});
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(syncProvider);
    final pendientes = ref.watch(pendientesProvider).value ?? 0;
    final p = context.paleta;
    final (icono, color, texto) = switch (s) {
      EstadoSync(sincronizando: true) => (Icons.sync, p.marca, 'Sincronizando…'),
      EstadoSync(enLinea: false) => (Icons.cloud_off, p.rojoTexto, 'Sin conexión: modo offline'),
      EstadoSync(enLinea: true) => (Icons.cloud_done, p.marca, 'En línea'),
      _ => (Icons.cloud_queue, p.tenue, 'Conectando…'),
    };
    return IconButton(
      tooltip: pendientes > 0 ? '$texto · $pendientes por enviar' : texto,
      onPressed: alTocar,
      icon: Badge(isLabelVisible: pendientes > 0, label: Text('$pendientes'), child: Icon(icono, color: color, size: 20)),
    );
  }
}
