import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../nucleo/texto.dart';

part 'base_local.g.dart';

/// Réplica genérica de las 27 tablas de `GET /sync/pull`: una fila por
/// (tabla, id) con su JSON tal cual llega del servidor. Las consultas del POS
/// leen los campos con `json_extract`, así un cambio de columnas en el backend
/// no exige migrar la base local.
@DataClassName('FilaSync')
class Filas extends Table {
  TextColumn get tabla => text()();
  TextColumn get id => text()();
  IntColumn get version => integer()();
  TextColumn get datos => text()();

  @override
  Set<Column> get primaryKey => {tabla, id};
}

/// Cola de operaciones offline (`docs/sync-offline.md` · cola_operaciones).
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

/// Catálogo listo para vender, derivado de la réplica tras cada pull.
@DataClassName('ItemCatalogo')
class Catalogo extends Table {
  TextColumn get varianteId => text()();
  TextColumn get nombre => text()();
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

/// Ventas emitidas desde este equipo (online u offline), para el turno y el historial.
@DataClassName('VentaLocal')
class VentasLocales extends Table {
  TextColumn get id => text()();
  TextColumn get numero => text()();
  IntColumn get total => integer()();
  TextColumn get turnoId => text().nullable()();
  TextColumn get pagos => text()(); // [{metodo_pago_id, nombre, monto}] en céntimos
  DateTimeColumn get fecha => dateTime()();
  BoolColumn get offline => boolean()();
  TextColumn get estado => text()(); // SINCRONIZADA · PENDIENTE · RECHAZADA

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

  static bool exitosa(String e) => e == aplicada || e == duplicada;
  static bool porEnviar(String e) => e == pendiente || e == omitida;
}

class MetodoPago {
  const MetodoPago({required this.id, required this.codigo, required this.nombre, required this.tipo,
      required this.requiereReferencia, required this.permiteVuelto});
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
  int get schemaVersion => 2;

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
          }
        },
      );

  // ------------------------------------------------------------ Ajustes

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

  /// Borra todo lo local (cerrar sesión en otro dispositivo o empresa).
  Future<void> vaciar() => transaction(() async {
        for (final t in allTables) {
          await delete(t).go();
        }
      });

  // ------------------------------------------------------------ Réplica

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
                  datos: jsonEncode(m)),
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

  Future<SerieLocal?> serie(String cajaId) async {
    final r = await customSelect(
      '''SELECT id, json_extract(datos, '\$.serie') AS serie, json_extract(datos, '\$.correlativo_actual') AS correlativo
           FROM filas WHERE tabla = 'series' AND json_extract(datos, '\$.caja_id') = ?
            AND json_extract(datos, '\$.activo') = 1
          LIMIT 1''',
      variables: [Variable.withString(cajaId)],
    ).getSingleOrNull();
    return r == null ? null : SerieLocal(r.read<String>('id'), r.read<String>('serie'), r.read<int>('correlativo'));
  }

  /// Siguiente número offline: el mayor entre el correlativo replicado y el
  /// último usado en este equipo, más uno. Cada caja tiene su serie, así que
  /// otro equipo no puede emitir el mismo número.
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

  // ------------------------------------------------------------ Catálogo

  /// Recalcula el catálogo vendible de la sucursal desde la réplica y vuelve a
  /// descontar las ventas que aún esperan sincronizarse.
  Future<void> reconstruirCatalogo(String sucursalId) async {
    final filasCatalogo = await customSelect(
      '''SELECT v.id AS variante_id,
                json_extract(p.datos, '\$.nombre') AS producto,
                json_extract(v.datos, '\$.nombre') AS variante,
                json_extract(v.datos, '\$.codigo') AS codigo,
                coalesce(json_extract(ps.datos, '\$.precio_venta'), json_extract(v.datos, '\$.precio_venta')) AS precio,
                json_extract(v.datos, '\$.sku_id') AS sku_id,
                json_extract(v.datos, '\$.factor_sku') AS factor,
                json_extract(s.datos, '\$.cantidad') AS stock,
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
            AND json_extract(p.datos, '\$.activo') = 1 AND json_extract(p.datos, '\$.deleted_at') IS NULL''',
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
          final variante = r.readNullable<String>('variante');
          final nombre = variante == null || variante.isEmpty ? producto : '$producto · $variante';
          final codigo = r.readNullable<String>('codigo');
          final codigos = r.readNullable<String>('codigos') ?? '';
          b.insert(
            catalogo,
            CatalogoCompanion.insert(
              varianteId: r.read<String>('variante_id'),
              nombre: nombre,
              codigo: Value(codigo),
              codigos: Value(' $codigos '),
              precio: (r.read<double>('precio') * 100).round(),
              skuId: Value(r.readNullable<String>('sku_id')),
              factor: Value(r.readNullable<double>('factor') ?? 1),
              stockSku: Value(r.readNullable<double>('stock') ?? (r.readNullable<String>('sku_id') == null ? null : 0)),
              busqueda: normalizar('$nombre ${codigo ?? ''} $codigos'),
            ),
          );
        }
      });
      for (final op in pendientes) {
        await descontarStock(jsonDecode(op.datos) as Map<String, dynamic>);
      }
    });
  }

  /// Descuenta del stock local las líneas de una venta (todas las variantes del mismo SKU).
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

  Future<List<ItemCatalogo>> buscar(String texto, {int limite = 60}) {
    final q = select(catalogo);
    final palabras = normalizar(texto).split(' ').where((p) => p.isNotEmpty);
    for (final p in palabras) {
      q.where((c) => c.busqueda.like('%$p%'));
    }
    q
      ..orderBy([(c) => OrderingTerm.asc(c.nombre)])
      ..limit(limite);
    return q.get();
  }

  /// Coincidencia exacta por código de barras o código interno (lector USB/BT o cámara).
  Future<ItemCatalogo?> porCodigo(String codigo) {
    final c = codigo.trim();
    return (select(catalogo)
          ..where((x) => x.codigos.like('% $c %') | x.codigo.equals(c))
          ..limit(1))
        .getSingleOrNull();
  }

  Stream<int> totalCatalogo() => catalogo.count().watchSingle();

  // ------------------------------------------------------------ Cola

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

  // ------------------------------------------------------------ Ventas locales

  Future<void> guardarVenta(VentasLocalesCompanion v) => into(ventasLocales).insertOnConflictUpdate(v);

  Future<void> marcarVenta(String id, String estado) =>
      (update(ventasLocales)..where((v) => v.id.equals(id))).write(VentasLocalesCompanion(estado: Value(estado)));

  Stream<List<VentaLocal>> ventasDelTurno(String? turnoId) => (select(ventasLocales)
        ..where((v) => turnoId == null ? const Constant(false) : v.turnoId.equals(turnoId))
        ..orderBy([(v) => OrderingTerm.desc(v.fecha)]))
      .watch();
}
