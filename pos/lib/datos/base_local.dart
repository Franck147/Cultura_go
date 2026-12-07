import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../nucleo/texto.dart';

part 'base_local.g.dart';

@DataClassName('FilaSync')
class Filas extends Table {
  TextColumn get tabla => text()();
  TextColumn get id => text()();
  IntColumn get version => integer()();
  TextColumn get datos => text()();

  @override
  Set<Column> get primaryKey => {tabla, id};
}

@DataClassName('OperacionLocal')
class Cola extends Table {
  TextColumn get id => text()();
  IntColumn get secuencia => integer()();
  TextColumn get tipo => text()();
  TextColumn get datos => text()();
  TextColumn get dependeDe => text().withDefault(const Constant('[]'))();
  DateTimeColumn get creadoEn => dateTime()();
  TextColumn get estado => text().withDefault(const Constant(EstadoOperacion.pendiente))();
  TextColumn get error => text().nullable()();
  TextColumn get entidadId => text().nullable()();
  IntColumn get intentos => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Ajuste')
class Ajustes extends Table {
  TextColumn get clave => text()();
  TextColumn get valor => text()();

  @override
  Set<Column> get primaryKey => {clave};
}

@DataClassName('ItemCatalogo')
class Catalogo extends Table {
  TextColumn get varianteId => text()();
  TextColumn get nombre => text()();
  TextColumn get nombreCorto => text().nullable()();
  TextColumn get categoriaId => text().nullable()();
  TextColumn get imagenUrl => text().nullable()();
  TextColumn get codigo => text().nullable()();
  TextColumn get codigos => text().withDefault(const Constant(' '))();
  IntColumn get precio => integer()();
  TextColumn get skuId => text().nullable()();
  RealColumn get factor => real().withDefault(const Constant(1))();
  RealColumn get stockSku => real().nullable()();
  TextColumn get busqueda => text()();

  @override
  Set<Column> get primaryKey => {varianteId};
}

@DataClassName('VentaLocal')
class VentasLocales extends Table {
  TextColumn get id => text()();
  TextColumn get numero => text()();
  IntColumn get total => integer()();
  TextColumn get turnoId => text().nullable()();
  TextColumn get pagos => text()();
  DateTimeColumn get fecha => dateTime()();
  BoolColumn get offline => boolean()();
  TextColumn get estado => text()();

  @override
  Set<Column> get primaryKey => {id};
}

abstract final class EstadoOperacion {
  static const pendiente = 'PENDIENTE';
  static const aplicada = 'APLICADA';
  static const duplicada = 'DUPLICADA';
  static const rechazada = 'RECHAZADA';
  static const conflicto = 'CONFLICTO';
  static const omitida = 'OMITIDA';
  /// Descartada a mano en Sincronizar (no se enviará): estado final solo local.
  static const descartada = 'DESCARTADA';

  static bool exitosa(String e) => e == aplicada || e == duplicada;
  static bool porEnviar(String e) => e == pendiente || e == omitida;
}

class MetodoPago {
  const MetodoPago({
    required this.id,
    required this.codigo,
    required this.nombre,
    required this.tipo,
    required this.requiereReferencia,
    required this.permiteVuelto,
  });
  final String id, codigo, nombre, tipo;
  final bool requiereReferencia, permiteVuelto;
  bool get esEfectivo => tipo == 'EFECTIVO';
}

class SerieLocal {
  const SerieLocal(this.id, this.serie, this.correlativo);
  final String id, serie;
  final int correlativo;
}

@DriftDatabase(tables: [Filas, Cola, Ajustes, Catalogo, VentasLocales])
class BaseLocal extends _$BaseLocal {
  BaseLocal([QueryExecutor? ejecutor])
      : super(ejecutor ??
            driftDatabase(
              name: 'cultura_pos',
              web: DriftWebOptions(sqlite3Wasm: Uri.parse('sqlite3.wasm'), driftWorker: Uri.parse('drift_worker.js')),
            ));

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await customStatement('CREATE INDEX ix_filas_tabla ON filas (tabla)');
          await customStatement('CREATE INDEX ix_cola_estado ON cola (estado, secuencia)');
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            final pend = await customSelect(
              "SELECT count(*) AS c FROM cola WHERE estado IN ('PENDIENTE', 'OMITIDA')",
            ).getSingle();
            if (pend.read<int>('c') > 0) {
              await customStatement('DROP TABLE IF EXISTS catalogo');
              await m.createTable(catalogo);
              return;
            }
            for (final t in allTables) {
              await m.deleteTable(t.actualTableName);
            }
            await m.createAll();
            await customStatement('CREATE INDEX ix_filas_tabla ON filas (tabla)');
            await customStatement('CREATE INDEX ix_cola_estado ON cola (estado, secuencia)');
            return;
          }
          if (from < 3) {
            await customStatement('DROP TABLE IF EXISTS catalogo');
            await m.createTable(catalogo);
          }
        },
      );

  Future<String?> ajuste(String clave) async =>
      (await (select(ajustes)..where((a) => a.clave.equals(clave))).getSingleOrNull())?.valor;

  Future<void> guardarAjuste(String clave, String valor) =>
      into(ajustes).insertOnConflictUpdate(AjustesCompanion.insert(clave: clave, valor: valor));

  Future<void> borrarAjuste(String clave) => (delete(ajustes)..where((a) => a.clave.equals(clave))).go();

  Future<Map<String, dynamic>?> ajusteJson(String clave) async {
    final v = await ajuste(clave);
    return v == null ? null : jsonDecode(v) as Map<String, dynamic>;
  }

  Future<void> guardarAjusteJson(String clave, Object valor) => guardarAjuste(clave, jsonEncode(valor));

  Future<void> vaciar() => transaction(() async {
        for (final t in allTables) {
          await delete(t).go();
        }
      });

  Future<void> aplicarPull(Map<String, dynamic> cambios, List<dynamic> eliminaciones) => batch((b) {
        cambios.forEach((tabla, filasTabla) {
          for (final f in filasTabla as List<dynamic>) {
            final m = f as Map<String, dynamic>;
            b.insert(
              filas,
              FilasCompanion.insert(
                tabla: tabla,
                id: m['id'] as String,
                version: int.parse('${m['version_sync']}'),
                datos: jsonEncode(m),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
        for (final e in eliminaciones) {
          final m = e as Map<String, dynamic>;
          b.deleteWhere(filas, (f) => f.tabla.equals(m['tabla'] as String) & f.id.equals(m['id'] as String));
        }
      });

  Future<Map<String, dynamic>?> filaDe(String tabla, String id) async {
    final f = await (select(filas)..where((x) => x.tabla.equals(tabla) & x.id.equals(id))).getSingleOrNull();
    return f == null ? null : jsonDecode(f.datos) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>?> configuracion() async {
    final f = await (select(filas)..where((x) => x.tabla.equals('empresa_configuracion'))).getSingleOrNull();
    return f == null ? null : jsonDecode(f.datos) as Map<String, dynamic>;
  }

  Future<List<({String id, String nombre})>> categoriasLocales() async {
    final rows = await customSelect(
      '''SELECT id, json_extract(datos, '\$.nombre') AS nombre
           FROM filas
          WHERE tabla = 'categorias'
            AND coalesce(json_extract(datos, '\$.activo'), 1) = 1
            AND json_extract(datos, '\$.deleted_at') IS NULL
          ORDER BY coalesce(json_extract(datos, '\$.orden'), 0), nombre''',
    ).get();
    return [for (final r in rows) (id: r.read<String>('id'), nombre: r.read<String>('nombre'))];
  }

  /// Clientes replicados localmente. La deuda no viaja en la réplica (se
  /// calcula en el servidor), así que offline no se filtra por deuda.
  Future<List<Map<String, dynamic>>> clientesLocales(String q, {int limite = 80}) async {
    final rows = await (select(filas)..where((f) => f.tabla.equals('clientes'))).get();
    final filtro = normalizar(q);
    final salida = <Map<String, dynamic>>[];
    for (final r in rows) {
      final m = jsonDecode(r.datos) as Map<String, dynamic>;
      if (m['deleted_at'] != null || m['activo'] == false) continue;
      if (filtro.isNotEmpty) {
        final texto = normalizar('${m['nombre_razon_social'] ?? ''} ${m['numero_documento'] ?? ''} ${m['telefono'] ?? ''}');
        if (!filtro.split(' ').where((p) => p.isNotEmpty).every(texto.contains)) continue;
      }
      salida.add(m);
      if (salida.length >= limite) break;
    }
    salida.sort((a, b) => '${a['nombre_razon_social'] ?? ''}'.compareTo('${b['nombre_razon_social'] ?? ''}'));
    return salida;
  }

  Future<List<({String id, String codigo, String nombre})>> conceptosCajaLocales(String tipo) async {
    final rows = await customSelect(
      '''SELECT id, json_extract(datos, '\$.codigo') AS codigo, json_extract(datos, '\$.nombre') AS nombre
           FROM filas
          WHERE tabla = 'conceptos_caja'
            AND json_extract(datos, '\$.tipo') = ?
            AND coalesce(json_extract(datos, '\$.activo'), 1) = 1
            AND coalesce(json_extract(datos, '\$.codigo'), '') NOT IN ('DEVOLUCION_CLIENTE', 'DESCUENTO_CLIENTE')
          ORDER BY nombre''',
      variables: [Variable.withString(tipo)],
    ).get();
    return [
      for (final r in rows)
        (id: r.read<String>('id'), codigo: r.readNullable<String>('codigo') ?? '', nombre: r.read<String>('nombre')),
    ];
  }

  /// Concepto de sistema con el que se registra en Gastos un descuento a cliente.
  Future<String?> conceptoDescuentoId() async {
    final r = await customSelect(
      '''SELECT id FROM filas
          WHERE tabla = 'conceptos_caja' AND json_extract(datos, '\$.codigo') = 'DESCUENTO_CLIENTE'
          LIMIT 1''',
    ).getSingleOrNull();
    return r?.read<String>('id');
  }

  Future<List<Map<String, dynamic>>> sucursalesLocales() async {
    final rows = await (select(filas)..where((f) => f.tabla.equals('sucursales'))).get();
    final lista = <Map<String, dynamic>>[];
    for (final r in rows) {
      final m = jsonDecode(r.datos) as Map<String, dynamic>;
      if (m['deleted_at'] == null && m['activo'] != false) lista.add(m);
    }
    lista.sort((a, b) => '${a['codigo'] ?? ''}'.compareTo('${b['codigo'] ?? ''}'));
    return lista;
  }

  Future<List<Map<String, dynamic>>> empleadosConPin() async {
    final rows = await (select(filas)..where((f) => f.tabla.equals('empleados'))).get();
    return [
      for (final r in rows) jsonDecode(r.datos) as Map<String, dynamic>,
    ].where((m) => m['activo'] != false).toList();
  }

  Future<Map<String, dynamic>?> impresoraPredeterminada({String? dispositivoId, String? sucursalId}) async {
    final rows = await (select(filas)..where((f) => f.tabla.equals('impresoras'))).get();
    final activas = <Map<String, dynamic>>[];
    for (final r in rows) {
      final m = jsonDecode(r.datos) as Map<String, dynamic>;
      if (m['activo'] == false) continue;
      activas.add(m);
    }
    if (activas.isEmpty) return null;
    if (dispositivoId != null && dispositivoId.isNotEmpty) {
      final predDisp = activas.where((m) => m['dispositivo_id'] == dispositivoId && m['es_predeterminada'] == true);
      if (predDisp.isNotEmpty) return predDisp.first;
      final deDisp = activas.where((m) => m['dispositivo_id'] == dispositivoId);
      if (deDisp.isNotEmpty) return deDisp.first;
    }
    if (sucursalId != null && sucursalId.isNotEmpty) {
      final predSuc = activas.where((m) => m['sucursal_id'] == sucursalId && m['es_predeterminada'] == true);
      if (predSuc.isNotEmpty) return predSuc.first;
      final deSuc = activas.where((m) => m['sucursal_id'] == sucursalId);
      if (deSuc.isNotEmpty) return deSuc.first;
    }
    for (final m in activas) {
      if (m['es_predeterminada'] == true) return m;
    }
    return activas.first;
  }

  Future<List<MetodoPago>> metodosPago(String sucursalId) async {
    final filasMetodos = await customSelect(
      '''SELECT m.id, json_extract(m.datos, '\$.codigo') AS codigo, json_extract(m.datos, '\$.nombre') AS nombre,
                json_extract(m.datos, '\$.tipo') AS tipo,
                json_extract(m.datos, '\$.requiere_referencia') AS requiere_referencia,
                json_extract(m.datos, '\$.permite_vuelto') AS permite_vuelto
           FROM filas m
           LEFT JOIN filas sm ON sm.tabla = 'sucursal_metodos_pago'
                             AND json_extract(sm.datos, '\$.metodo_pago_id') = m.id
                             AND json_extract(sm.datos, '\$.sucursal_id') = ?
          WHERE m.tabla = 'metodos_pago'
            AND json_extract(m.datos, '\$.activo') = 1
            AND json_extract(m.datos, '\$.deleted_at') IS NULL
            AND coalesce(json_extract(sm.datos, '\$.habilitado'), 1) = 1
          ORDER BY json_extract(m.datos, '\$.orden'), nombre''',
      variables: [Variable.withString(sucursalId)],
    ).get();
    return [
      for (final r in filasMetodos)
        MetodoPago(
          id: r.read<String>('id'),
          codigo: r.read<String>('codigo'),
          nombre: r.read<String>('nombre'),
          tipo: r.read<String>('tipo'),
          requiereReferencia: r.read<int>('requiere_referencia') == 1,
          permiteVuelto: r.read<int>('permite_vuelto') == 1,
        ),
    ];
  }

  /// Serie de tickets de la caja; si la caja no tiene una propia, la serie
  /// general de la sucursal (sin caja), igual que elige el servidor.
  Future<SerieLocal?> serie(String cajaId, {String? sucursalId}) async {
    final r = await customSelect(
      '''SELECT id, json_extract(datos, '\$.serie') AS serie, json_extract(datos, '\$.correlativo_actual') AS correlativo
           FROM filas
          WHERE tabla = 'series' AND json_extract(datos, '\$.activo') = 1
            AND (json_extract(datos, '\$.caja_id') = ?1
                 OR (json_extract(datos, '\$.caja_id') IS NULL AND json_extract(datos, '\$.sucursal_id') = ?2))
          ORDER BY CASE WHEN json_extract(datos, '\$.caja_id') = ?1 THEN 0 ELSE 1 END, json_extract(datos, '\$.serie')
          LIMIT 1''',
      variables: [Variable.withString(cajaId), Variable.withString(sucursalId ?? '')],
    ).getSingleOrNull();
    return r == null ? null : SerieLocal(r.read<String>('id'), r.read<String>('serie'), r.read<int>('correlativo'));
  }

  Future<int> siguienteNumero(SerieLocal s) => transaction(() async {
        final usado = int.tryParse(await ajuste('numero:${s.id}') ?? '') ?? 0;
        final n = (usado > s.correlativo ? usado : s.correlativo) + 1;
        await guardarAjuste('numero:${s.id}', '$n');
        return n;
      });

  Future<void> registrarNumeroUsado(String serieId, int numero) => transaction(() async {
        final usado = int.tryParse(await ajuste('numero:$serieId') ?? '') ?? 0;
        if (numero > usado) await guardarAjuste('numero:$serieId', '$numero');
      });

  Future<void> reconstruirCatalogo(String sucursalId) async {
    final cfg = await configuracion();
    final usarCorto = cfg?['usar_nombre_corto'] == true;
    final filasCatalogo = await customSelect(
      '''SELECT v.id AS variante_id,
                json_extract(p.datos, '\$.nombre') AS producto,
                json_extract(p.datos, '\$.nombre_corto') AS nombre_corto,
                json_extract(p.datos, '\$.categoria_id') AS categoria_id,
                json_extract(v.datos, '\$.nombre') AS variante,
                json_extract(v.datos, '\$.codigo') AS codigo,
                coalesce(json_extract(ps.datos, '\$.precio_venta'), json_extract(v.datos, '\$.precio_venta')) AS precio,
                json_extract(v.datos, '\$.sku_id') AS sku_id,
                json_extract(v.datos, '\$.factor_sku') AS factor,
                json_extract(s.datos, '\$.cantidad') AS stock,
                (SELECT json_extract(img.datos, '\$.url') FROM filas img
                  WHERE img.tabla = 'producto_imagenes' AND json_extract(img.datos, '\$.producto_id') = p.id
                  ORDER BY coalesce(json_extract(img.datos, '\$.orden'), 99) LIMIT 1) AS imagen_url,
                (SELECT group_concat(json_extract(c.datos, '\$.codigo'), ' ') FROM filas c
                  WHERE c.tabla = 'codigos_barra' AND json_extract(c.datos, '\$.variante_id') = v.id) AS codigos
           FROM filas v
           JOIN filas p ON p.tabla = 'productos' AND p.id = json_extract(v.datos, '\$.producto_id')
           LEFT JOIN filas ps ON ps.tabla = 'variante_precios_sucursal' AND json_extract(ps.datos, '\$.variante_id') = v.id
                             AND json_extract(ps.datos, '\$.sucursal_id') = ?1
           LEFT JOIN filas s ON s.tabla = 'stock' AND json_extract(s.datos, '\$.sku_id') = json_extract(v.datos, '\$.sku_id')
                            AND json_extract(s.datos, '\$.sucursal_id') = ?1
          WHERE v.tabla = 'producto_variantes'
            AND json_extract(v.datos, '\$.activo') = 1 AND json_extract(v.datos, '\$.deleted_at') IS NULL
            AND json_extract(p.datos, '\$.activo') = 1 AND json_extract(p.datos, '\$.deleted_at') IS NULL
            AND coalesce(json_extract(p.datos, '\$.linea'), 'GENERAL') <> 'INSUMO' ''',
      variables: [Variable.withString(sucursalId)],
    ).get();

    final pendientes = await (select(cola)
          ..where((o) => o.tipo.equals('venta.crear') & o.estado.isIn([EstadoOperacion.pendiente, EstadoOperacion.omitida])))
        .get();

    await transaction(() async {
      await delete(catalogo).go();
      await batch((b) {
        for (final r in filasCatalogo) {
          final producto = r.read<String>('producto');
          final corto = r.readNullable<String>('nombre_corto');
          final base = usarCorto && corto != null && corto.isNotEmpty ? corto : producto;
          final variante = r.readNullable<String>('variante');
          final nombre = variante == null || variante.isEmpty ? base : '$base · $variante';
          final codigo = r.readNullable<String>('codigo');
          final codigos = r.readNullable<String>('codigos') ?? '';
          b.insert(
            catalogo,
            CatalogoCompanion.insert(
              varianteId: r.read<String>('variante_id'),
              nombre: nombre,
              nombreCorto: Value(corto),
              categoriaId: Value(r.readNullable<String>('categoria_id')),
              imagenUrl: Value(r.readNullable<String>('imagen_url')),
              codigo: Value(codigo),
              codigos: Value(' $codigos '),
              precio: (r.read<double>('precio') * 100).round(),
              skuId: Value(r.readNullable<String>('sku_id')),
              factor: Value(r.readNullable<double>('factor') ?? 1),
              stockSku: Value(r.readNullable<double>('stock') ?? (r.readNullable<String>('sku_id') == null ? null : 0)),
              busqueda: normalizar('$producto ${corto ?? ''} ${variante ?? ''} ${codigo ?? ''} $codigos'),
            ),
          );
        }
      });
      for (final op in pendientes) {
        await descontarStock(jsonDecode(op.datos) as Map<String, dynamic>);
      }
    });
  }

  Future<void> descontarStock(Map<String, dynamic> venta) async {
    for (final l in venta['lineas'] as List<dynamic>) {
      final varianteId = l['variante_id'] as String?;
      if (varianteId == null) continue;
      final item = await (select(catalogo)..where((c) => c.varianteId.equals(varianteId))).getSingleOrNull();
      if (item?.skuId == null) continue;
      final unidades = double.parse(l['cantidad'] as String) * item!.factor;
      await customUpdate('UPDATE catalogo SET stock_sku = coalesce(stock_sku, 0) - ? WHERE sku_id = ?',
          variables: [Variable.withReal(unidades), Variable.withString(item.skuId!)], updates: {catalogo});
    }
  }

  Future<List<ItemCatalogo>> buscar(String texto, {String? categoriaId, int limite = 60}) {
    final q = select(catalogo);
    if (categoriaId != null && categoriaId.isNotEmpty) {
      q.where((c) => c.categoriaId.equals(categoriaId));
    }
    final palabras = normalizar(texto).split(' ').where((p) => p.isNotEmpty);
    for (final p in palabras) {
      q.where((c) => c.busqueda.like('%$p%'));
    }
    q
      ..orderBy([(c) => OrderingTerm.asc(c.nombre)])
      ..limit(limite);
    return q.get();
  }

  Future<ItemCatalogo?> porCodigo(String codigo) {
    final c = codigo.trim();
    return (select(catalogo)
          ..where((x) => x.codigos.like('% $c %') | x.codigo.equals(c))
          ..limit(1))
        .getSingleOrNull();
  }

  Stream<int> totalCatalogo() => catalogo.count().watchSingle();

  Future<String> encolar(String id, String tipo, Map<String, dynamic> datos, {List<String> dependeDe = const []}) =>
      transaction(() async {
        final sec = (int.tryParse(await ajuste('secuencia') ?? '') ?? 0) + 1;
        await guardarAjuste('secuencia', '$sec');
        await into(cola).insert(ColaCompanion.insert(
          id: id,
          secuencia: sec,
          tipo: tipo,
          datos: jsonEncode(datos),
          dependeDe: Value(jsonEncode(dependeDe)),
          creadoEn: DateTime.now().toUtc(),
        ));
        return id;
      });

  /// Operaciones que aún no llegaron al servidor (pendientes, omitidas,
  /// rechazadas o en conflicto): no se pueden perder al cambiar de cuenta.
  Future<int> operacionesSinResolver() async {
    final n = cola.id.count();
    final q = selectOnly(cola)
      ..addColumns([n])
      ..where(cola.estado.isIn([EstadoOperacion.pendiente, EstadoOperacion.omitida, EstadoOperacion.rechazada, EstadoOperacion.conflicto]));
    return (await q.getSingle()).read(n) ?? 0;
  }

  static const _prefijoDependencia = 'DEPENDENCIA: ';

  /// Operaciones por enviar cuya dependencia fue rechazada, quedó en conflicto
  /// o se descartó: el servidor las dejaría OMITIDA para siempre y frenarían la
  /// cola. Pasan a CONFLICTO local para que el cajero las reintente o descarte.
  Future<int> bloquearDependientes() => transaction(() async {
        var total = 0;
        for (var vuelta = 0; vuelta < 20; vuelta++) {
          final fallidas = {
            for (final o in await (select(cola)
                  ..where((o) => o.estado.isIn([EstadoOperacion.rechazada, EstadoOperacion.conflicto, EstadoOperacion.descartada])))
                .get())
              o.id: o,
          };
          var cambios = 0;
          for (final o in await porEnviar(limite: 100000)) {
            final deps = (jsonDecode(o.dependeDe) as List<dynamic>).cast<String>();
            final rota = deps.where(fallidas.containsKey).firstOrNull;
            if (rota == null) continue;
            await marcarResultado(o.id, EstadoOperacion.conflicto,
                error: '$_prefijoDependencia${fallidas[rota]!.tipo} ${rota.length > 8 ? rota.substring(rota.length - 8) : rota} no se envió (${fallidas[rota]!.estado})');
            cambios++;
          }
          total += cambios;
          if (cambios == 0) break;
        }
        return total;
      });

  /// Alta de cliente aún en cola (para que la venta offline dependa de ella).
  Future<String?> operacionPendienteCliente(String clienteId) async {
    final r = await customSelect(
      '''SELECT id FROM cola
          WHERE tipo = 'cliente.guardar' AND json_extract(datos, '\$.id') = ?
            AND estado IN ('${EstadoOperacion.pendiente}', '${EstadoOperacion.omitida}')
          LIMIT 1''',
      variables: [Variable.withString(clienteId)],
    ).getSingleOrNull();
    return r?.read<String>('id');
  }

  /// El servidor guardó el cliente con otro id (ya existía su documento):
  /// las operaciones aún no aplicadas que lo usan pasan a apuntar al real.
  Future<int> reasignarCliente(String idLocal, String idReal) => customUpdate(
        '''UPDATE cola SET datos = json_set(datos, '\$.cliente_id', ?2)
            WHERE json_extract(datos, '\$.cliente_id') = ?1
              AND estado IN ('${EstadoOperacion.pendiente}', '${EstadoOperacion.omitida}', '${EstadoOperacion.rechazada}', '${EstadoOperacion.conflicto}')''',
        variables: [Variable.withString(idLocal), Variable.withString(idReal)],
        updates: {cola},
        updateKind: UpdateKind.update,
      );

  /// Vuelve a enviar una operación rechazada o en conflicto (y las que esperaban por ella).
  Future<void> reintentarOperacion(String id) => transaction(() async {
        await (update(cola)..where((o) => o.id.equals(id)))
            .write(const ColaCompanion(estado: Value(EstadoOperacion.pendiente), error: Value(null)));
        for (final o in await (select(cola)..where((o) => o.estado.equals(EstadoOperacion.conflicto))).get()) {
          final deps = (jsonDecode(o.dependeDe) as List<dynamic>).cast<String>();
          if ((o.error ?? '').startsWith(_prefijoDependencia) && deps.contains(id)) await reintentarOperacion(o.id);
        }
      });

  /// Descarta una operación que no se enviará (queda en el historial como DESCARTADA).
  Future<void> descartarOperacion(String id) async {
    final op = await operacion(id);
    if (op == null) return;
    await marcarResultado(id, EstadoOperacion.descartada, error: op.error);
    if (op.tipo == 'venta.crear') {
      final datos = jsonDecode(op.datos) as Map<String, dynamic>;
      await marcarVenta('${datos['id']}', 'DESCARTADA');
    }
  }

  Future<List<OperacionLocal>> porEnviar({int limite = 500}) => (select(cola)
        ..where((o) => o.estado.isIn([EstadoOperacion.pendiente, EstadoOperacion.omitida]))
        ..orderBy([(o) => OrderingTerm.asc(o.secuencia)])
        ..limit(limite))
      .get();

  Future<void> marcarResultado(String id, String estado, {String? error, String? entidadId}) =>
      (update(cola)..where((o) => o.id.equals(id))).write(ColaCompanion(
        estado: Value(estado),
        error: Value(error),
        entidadId: Value(entidadId),
        intentos: const Value.absent(),
      ));

  Stream<int> pendientes() => (selectOnly(cola)
        ..addColumns([cola.id.count()])
        ..where(cola.estado.isIn([EstadoOperacion.pendiente, EstadoOperacion.omitida])))
      .map((r) => r.read(cola.id.count()) ?? 0)
      .watchSingle();

  Stream<List<OperacionLocal>> ultimasOperaciones({int limite = 50}) => (select(cola)
        ..orderBy([(o) => OrderingTerm.desc(o.secuencia)])
        ..limit(limite))
      .watch();

  Future<OperacionLocal?> operacion(String id) => (select(cola)..where((o) => o.id.equals(id))).getSingleOrNull();

  Future<void> guardarVenta(VentasLocalesCompanion v) => into(ventasLocales).insertOnConflictUpdate(v);

  Future<void> marcarVenta(String id, String estado) =>
      (update(ventasLocales)..where((v) => v.id.equals(id))).write(VentasLocalesCompanion(estado: Value(estado)));

  Stream<List<VentaLocal>> ventasDelTurno(String? turnoId) => (select(ventasLocales)
        ..where((v) => turnoId == null ? const Constant(false) : v.turnoId.equals(turnoId))
        ..orderBy([(v) => OrderingTerm.desc(v.fecha)]))
      .watch();
}
