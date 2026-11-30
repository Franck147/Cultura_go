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
import 'cuentas_por_pagar.dart';
import 'dashboard.dart';
import 'gestion.dart';
import 'inventario.dart';
import 'productos.dart';
import 'reportes.dart';
import 'sincronizar.dart';
import 'tema.dart';
import 'vender.dart';
import 'gastos.dart';
import 'preparados.dart';
import 'ventas.dart';

class _NavItem {
  const _NavItem(this.id, this.etiqueta, this.subtitulo, this.icono, {this.permiso});
  final String id, etiqueta, subtitulo;
  final IconData icono;
  final bool Function(Sesion s)? permiso;
}

class _SeccionNav {
  const _SeccionNav(this.id, this.etiqueta, this.items);
  final String id, etiqueta;
  final List<_NavItem> items;
}

// Misma estructura que el panel web (web/src/lib/navegacion.ts); en el POS cada sección es un acordeón.
final _seccionesNav = <_SeccionNav>[
  _SeccionNav('general', 'General', [
    _NavItem('inicio', 'Dashboard', 'Resumen operativo del día', Icons.dashboard_outlined, permiso: (s) => s.puede('dashboard.ver')),
  ]),
  _SeccionNav('comercial', 'Comercial & clientes', [
    _NavItem('clientes', 'Clientes', 'Cartera y consulta RENIEC', Icons.people_outline, permiso: (s) => s.puede('clientes.ver')),
  ]),
  _SeccionNav('caja', 'Caja & facturación', [
    _NavItem('caja', 'Control de caja', 'Turnos, arqueos y movimientos', Icons.point_of_sale_outlined, permiso: (s) => s.puede('turnos.ver') || s.puede('jornadas.ver')),
    _NavItem('vender', 'Punto de venta', 'Punto de venta offline-first', Icons.shopping_cart_outlined, permiso: (s) => s.puede('ventas.crear')),
    _NavItem('ventas', 'Historial de ventas', 'Historial, abonos y anulaciones', Icons.receipt_long_outlined, permiso: (s) => s.puede('ventas.ver')),
    _NavItem('gastos', 'Gastos y salidas', 'Egresos y descuentos a clientes', Icons.outbox_outlined, permiso: (s) => s.puede('turnos.ver')),
  ]),
  _SeccionNav('productos', 'Productos & preparados', [
    _NavItem('productos', 'Productos', 'Catálogo maestro y variantes', Icons.category_outlined, permiso: (s) => s.puede('productos.ver')),
    _NavItem('combos', 'Combos', 'Packs a precio especial', Icons.inventory_2_outlined, permiso: (s) => s.puede('productos.ver')),
    _NavItem('batidos', 'Batidos', 'Recetas que se descuentan al vender', Icons.local_drink_outlined, permiso: (s) => s.puede('productos.ver')),
    _NavItem('postres', 'Postres', 'Recetas por tanda y producción', Icons.cake_outlined, permiso: (s) => s.puede('productos.ver')),
    _NavItem('insumos', 'Insumos', 'Ingredientes en g, ml o scoops', Icons.grass_outlined, permiso: (s) => s.puede('productos.ver') && s.puede('inventario.ver')),
    _NavItem('inventario', 'Inventario', 'Stock, Kardex, compras y lotes', Icons.warehouse_outlined, permiso: (s) => s.puede('inventario.ver')),
  ]),
  _SeccionNav('administracion', 'Administración', [
    _NavItem('proveedores', 'Proveedores', 'Directorio de compras', Icons.local_shipping_outlined, permiso: (s) => s.puede('proveedores.gestionar')),
    _NavItem('cuentas_por_pagar', 'Cuentas por pagar', 'Deudas con proveedores y pagos', Icons.account_balance_wallet_outlined, permiso: (s) => s.puede('cxp.ver')),
    _NavItem('reportes', 'Reportes financieros', '19 reportes JSON, CSV y PDF', Icons.bar_chart_outlined, permiso: (s) => s.puede('reportes.financieros') || s.puede('reportes.operativos')),
    _NavItem('equipo', 'Usuarios y roles', 'Empleados, PIN y permisos', Icons.badge_outlined, permiso: (s) => s.puede('empleados.gestionar') || s.puede('roles.gestionar')),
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

final _itemsNav = <_NavItem>[for (final sec in _seccionesNav) ...sec.items];

/// Sección del menú que contiene el módulo (para abrir su acordeón).
String? _seccionDe(String modulo) {
  for (final sec in _seccionesNav) {
    if (sec.items.any((m) => m.id == modulo)) return sec.id;
  }
  return null;
}

/// Etiquetas cortas de la barra inferior móvil: una sola línea para que los íconos queden alineados.
const _etiquetaBarra = {'inicio': 'Dashboard', 'vender': 'Vender', 'ventas': 'Ventas', 'caja': 'Caja'};

class PantallaInicio extends ConsumerStatefulWidget {
  const PantallaInicio({super.key});

  @override
  ConsumerState<PantallaInicio> createState() => _PantallaInicioState();
}

class _PantallaInicioState extends ConsumerState<PantallaInicio> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  String _modulo = 'vender';
  // Acordeón del menú: una sección abierta a la vez (la del módulo activo al navegar)
  String? _seccionAbierta = _seccionDe('vender');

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
    setState(() {
      _modulo = id;
      _seccionAbierta = _seccionDe(id);
    });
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
        final aviso = ref.read(carritoProvider.notifier).agregar(item);
        if (aviso != null) {
          avisar(context, aviso, error: true);
          return;
        }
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
        'inventario' => const PantallaInventario(),
        'productos' => const PantallaProductos(),
        'caja' => const PantallaCaja(),
        'clientes' => const PantallaClientes(),
        'reportes' => const PantallaReportes(),
        'cuentas_por_pagar' => const PantallaCuentasPorPagar(),
        'proveedores' => const PantallaProveedores(),
        'gastos' => const PantallaGastos(),
        'combos' => const PantallaPreparados(linea: LineaPreparado.combo),
        'batidos' => const PantallaPreparados(linea: LineaPreparado.batido),
        'postres' => const PantallaPreparados(linea: LineaPreparado.postre),
        'insumos' => const PantallaPreparados(linea: LineaPreparado.insumo),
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
      _seccionAbierta = _seccionDe(_modulo);
    }

    final idsVisibles = {for (final m in visibles) m.id};
    final secciones = [
      for (final sec in _seccionesNav)
        if (sec.items.any((m) => idsVisibles.contains(m.id)))
          _SeccionNav(sec.id, sec.etiqueta, [for (final m in sec.items) if (idsVisibles.contains(m.id)) m]),
    ];
    final inicial = s.usuario.trim().isEmpty ? 'U' : s.usuario.trim()[0].toUpperCase();

    Widget sidebar = Container(
      width: 256,
      decoration: BoxDecoration(color: p.superficie, border: Border(right: BorderSide(color: p.borde))),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
              child: s.logoUrl != null && s.logoUrl!.isNotEmpty
                  ? Center(child: ImagenRed(api: api, url: s.logoUrl, tamano: 48))
                  : Container(
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF1C1C1E), Color(0xFF2C2C2E)]),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text('CULTURA FIT',
                          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: 4)),
                    ),
            ),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              padding: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.borde))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: p.marca,
                        child: Text(inicial, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.usuario, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.tinta)),
                            const SizedBox(height: 2),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(color: p.marcaSuave, borderRadius: BorderRadius.circular(6)),
                              child: Text(s.rol.toUpperCase(),
                                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 0.6, color: p.marca)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('SUCURSAL ACTIVA', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: p.tenue)),
                  const SizedBox(height: 2),
                  Row(children: [
                    Icon(Icons.storefront_outlined, size: 15, color: p.tenue),
                    const SizedBox(width: 6),
                    Expanded(child: Text(s.sucursal, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.tinta))),
                  ]),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 12, 10, 16),
                children: [
                  for (final sec in secciones)
                    _SeccionAcordeon(
                      seccion: sec,
                      abierta: _seccionAbierta == sec.id,
                      contieneActivo: sec.items.any((m) => m.id == _modulo),
                      alAlternar: () => setState(() => _seccionAbierta = _seccionAbierta == sec.id ? null : sec.id),
                      item: (m) => _BotonSidebar(item: m, activo: _modulo == m.id, onTap: () => _irA(m.id)),
                    ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.borde))),
              child: OutlinedButton.icon(
                onPressed: _cerrarSesion,
                icon: const Icon(Icons.logout, size: 16),
                label: const Text('Cerrar sesión'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: p.rojoTexto,
                  side: BorderSide(color: p.rojoTexto.withValues(alpha: 0.45)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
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
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 190),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    isExpanded: true,
                                    value: sucursalesDisp.any((x) => x['id'] == s.sucursalId) ? s.sucursalId : '${sucursalesDisp.first['id']}',
                                    items: [
                                      for (final suc in sucursalesDisp)
                                        DropdownMenuItem(
                                          value: '${suc['id']}',
                                          child: Text('${suc['nombre']}', style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis),
                                        ),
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
                    for (final m in navMovilItems)
                      NavigationDestination(icon: Icon(m.icono), label: _etiquetaBarra[m.id] ?? m.etiqueta, tooltip: m.etiqueta),
                    const NavigationDestination(icon: Icon(Icons.menu), label: 'Más'),
                  ],
                )
              : null,
        ),
      ),
    );
  }
}

/// Grupo del menú lateral que se pliega y despliega al tocar su título.
class _SeccionAcordeon extends StatelessWidget {
  const _SeccionAcordeon({
    required this.seccion,
    required this.abierta,
    required this.contieneActivo,
    required this.alAlternar,
    required this.item,
  });
  final _SeccionNav seccion;
  final bool abierta, contieneActivo;
  final VoidCallback alAlternar;
  final Widget Function(_NavItem m) item;

  @override
  Widget build(BuildContext context) {
    final p = context.paleta;
    final duracion = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220);
    final color = contieneActivo ? p.marca : p.tenue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: abierta,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: alAlternar,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 13, 10, 13),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      seccion.etiqueta.toUpperCase(),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: color),
                    ),
                  ),
                  // Punto: el módulo abierto está dentro de esta sección plegada
                  if (!abierta && contieneActivo)
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(color: p.marca, shape: BoxShape.circle),
                    ),
                  AnimatedRotation(
                    turns: abierta ? 0.5 : 0,
                    duration: duracion,
                    curve: curvaCultura,
                    child: Icon(Icons.expand_more, size: 18, color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
        ClipRect(
          child: AnimatedSize(
            duration: duracion,
            curve: curvaCultura,
            alignment: Alignment.topCenter,
            child: abierta
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final m in seccion.items) item(m)]),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ),
      ],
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
    final p = context.paleta;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: activo ? p.marca : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(item.icono, size: 18, color: activo ? Colors.white : p.tenue),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.etiqueta,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: activo ? FontWeight.w600 : FontWeight.w400,
                      color: activo ? Colors.white : p.tinta.withValues(alpha: 0.8),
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
