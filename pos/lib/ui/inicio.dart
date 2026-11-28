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
  const _NavItem(this.id, this.etiqueta, this.subtitulo, this.icono, {this.permiso, this.secundario = false});
  final String id, etiqueta, subtitulo;
  final IconData icono;
  final bool Function(Sesion s)? permiso;
  final bool secundario;
}

final _itemsNav = <_NavItem>[
  _NavItem('inicio', 'Inicio', 'Resumen operativo del día', Icons.dashboard_outlined, permiso: (s) => s.puede('dashboard.ver')),
  _NavItem('vender', 'Vender', 'Punto de venta offline-first', Icons.shopping_cart_outlined, permiso: (s) => s.puede('ventas.crear')),
  _NavItem('ventas', 'Ventas', 'Historial, abonos y anulaciones', Icons.receipt_long_outlined, permiso: (s) => s.puede('ventas.ver')),
  _NavItem('cotizaciones', 'Cotizaciones', 'Presupuestos y conversión a venta', Icons.request_quote_outlined, permiso: (s) => s.puede('cotizaciones.ver')),
  _NavItem('inventario', 'Inventario', 'Stock, Kardex, compras y lotes', Icons.inventory_2_outlined, permiso: (s) => s.puede('inventario.ver')),
  _NavItem('productos', 'Productos', 'Catálogo maestro y variantes', Icons.category_outlined, permiso: (s) => s.puede('productos.ver')),
  _NavItem('caja', 'Caja', 'Turnos, arqueos y movimientos', Icons.point_of_sale_outlined, permiso: (s) => s.puede('turnos.ver') || s.puede('jornadas.ver')),
  _NavItem('clientes', 'Clientes', 'Cartera y consulta RENIEC', Icons.people_outline, permiso: (s) => s.puede('clientes.ver')),
  _NavItem('reportes', 'Reportes', '11 reportes JSON y CSV', Icons.bar_chart_outlined, permiso: (s) => s.puede('reportes.financieros') || s.puede('reportes.operativos')),
  _NavItem('cuentas_por_pagar', 'Cuentas por pagar', 'Deudas con proveedores y pagos', Icons.account_balance_wallet_outlined, permiso: (s) => s.puede('cxp.ver'), secundario: true),
  _NavItem('proveedores', 'Proveedores', 'Directorio de compras', Icons.local_shipping_outlined, permiso: (s) => s.puede('proveedores.gestionar'), secundario: true),
  _NavItem('equipo', 'Equipo y roles', 'Empleados, PIN y permisos', Icons.badge_outlined, permiso: (s) => s.puede('empleados.gestionar') || s.puede('roles.gestionar'), secundario: true),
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
    secundario: true,
  ),
  const _NavItem('sincronizar', 'Sincronizar', 'Estado offline y cola local', Icons.cloud_sync_outlined, secundario: true),
  const _NavItem('perfil', 'Mi perfil', 'Tema, contraseña y PIN', Icons.person_outline, secundario: true),
];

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

    final principales = visibles.where((m) => !m.secundario).toList();
    final secundarios = visibles.where((m) => m.secundario).toList();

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
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  for (final m in principales) _BotonSidebar(item: m, activo: _modulo == m.id, onTap: () => _irA(m.id)),
                  if (secundarios.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.fromLTRB(12, 16, 12, 6),
                      child: Text('MÁS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white38, letterSpacing: 0.8)),
                    ),
                    for (final m in secundarios) _BotonSidebar(item: m, activo: _modulo == m.id, onTap: () => _irA(m.id)),
                  ],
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
