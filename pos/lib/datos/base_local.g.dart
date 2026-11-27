// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'base_local.dart';

// ignore_for_file: type=lint
class $FilasTable extends Filas with TableInfo<$FilasTable, FilaSync> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $FilasTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _tablaMeta = const VerificationMeta('tabla');
  @override
  late final GeneratedColumn<String> tabla = GeneratedColumn<String>(
    'tabla',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _datosMeta = const VerificationMeta('datos');
  @override
  late final GeneratedColumn<String> datos = GeneratedColumn<String>(
    'datos',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [tabla, id, version, datos];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'filas';
  @override
  VerificationContext validateIntegrity(
    Insertable<FilaSync> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('tabla')) {
      context.handle(
        _tablaMeta,
        tabla.isAcceptableOrUnknown(data['tabla']!, _tablaMeta),
      );
    } else if (isInserting) {
      context.missing(_tablaMeta);
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    } else if (isInserting) {
      context.missing(_versionMeta);
    }
    if (data.containsKey('datos')) {
      context.handle(
        _datosMeta,
        datos.isAcceptableOrUnknown(data['datos']!, _datosMeta),
      );
    } else if (isInserting) {
      context.missing(_datosMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {tabla, id};
  @override
  FilaSync map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FilaSync(
      tabla: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tabla'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
      datos: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}datos'],
      )!,
    );
  }

  @override
  $FilasTable createAlias(String alias) {
    return $FilasTable(attachedDatabase, alias);
  }
}

class FilaSync extends DataClass implements Insertable<FilaSync> {
  final String tabla;
  final String id;
  final int version;
  final String datos;
  const FilaSync({
    required this.tabla,
    required this.id,
    required this.version,
    required this.datos,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['tabla'] = Variable<String>(tabla);
    map['id'] = Variable<String>(id);
    map['version'] = Variable<int>(version);
    map['datos'] = Variable<String>(datos);
    return map;
  }

  FilasCompanion toCompanion(bool nullToAbsent) {
    return FilasCompanion(
      tabla: Value(tabla),
      id: Value(id),
      version: Value(version),
      datos: Value(datos),
    );
  }

  factory FilaSync.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FilaSync(
      tabla: serializer.fromJson<String>(json['tabla']),
      id: serializer.fromJson<String>(json['id']),
      version: serializer.fromJson<int>(json['version']),
      datos: serializer.fromJson<String>(json['datos']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'tabla': serializer.toJson<String>(tabla),
      'id': serializer.toJson<String>(id),
      'version': serializer.toJson<int>(version),
      'datos': serializer.toJson<String>(datos),
    };
  }

  FilaSync copyWith({String? tabla, String? id, int? version, String? datos}) =>
      FilaSync(
        tabla: tabla ?? this.tabla,
        id: id ?? this.id,
        version: version ?? this.version,
        datos: datos ?? this.datos,
      );
  FilaSync copyWithCompanion(FilasCompanion data) {
    return FilaSync(
      tabla: data.tabla.present ? data.tabla.value : this.tabla,
      id: data.id.present ? data.id.value : this.id,
      version: data.version.present ? data.version.value : this.version,
      datos: data.datos.present ? data.datos.value : this.datos,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FilaSync(')
          ..write('tabla: $tabla, ')
          ..write('id: $id, ')
          ..write('version: $version, ')
          ..write('datos: $datos')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(tabla, id, version, datos);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FilaSync &&
          other.tabla == this.tabla &&
          other.id == this.id &&
          other.version == this.version &&
          other.datos == this.datos);
}

class FilasCompanion extends UpdateCompanion<FilaSync> {
  final Value<String> tabla;
  final Value<String> id;
  final Value<int> version;
  final Value<String> datos;
  final Value<int> rowid;
  const FilasCompanion({
    this.tabla = const Value.absent(),
    this.id = const Value.absent(),
    this.version = const Value.absent(),
    this.datos = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  FilasCompanion.insert({
    required String tabla,
    required String id,
    required int version,
    required String datos,
    this.rowid = const Value.absent(),
  }) : tabla = Value(tabla),
       id = Value(id),
       version = Value(version),
       datos = Value(datos);
  static Insertable<FilaSync> custom({
    Expression<String>? tabla,
    Expression<String>? id,
    Expression<int>? version,
    Expression<String>? datos,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (tabla != null) 'tabla': tabla,
      if (id != null) 'id': id,
      if (version != null) 'version': version,
      if (datos != null) 'datos': datos,
      if (rowid != null) 'rowid': rowid,
    });
  }

  FilasCompanion copyWith({
    Value<String>? tabla,
    Value<String>? id,
    Value<int>? version,
    Value<String>? datos,
    Value<int>? rowid,
  }) {
    return FilasCompanion(
      tabla: tabla ?? this.tabla,
      id: id ?? this.id,
      version: version ?? this.version,
      datos: datos ?? this.datos,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (tabla.present) {
      map['tabla'] = Variable<String>(tabla.value);
    }
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (datos.present) {
      map['datos'] = Variable<String>(datos.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FilasCompanion(')
          ..write('tabla: $tabla, ')
          ..write('id: $id, ')
          ..write('version: $version, ')
          ..write('datos: $datos, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ColaTable extends Cola with TableInfo<$ColaTable, OperacionLocal> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ColaTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _secuenciaMeta = const VerificationMeta(
    'secuencia',
  );
  @override
  late final GeneratedColumn<int> secuencia = GeneratedColumn<int>(
    'secuencia',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tipoMeta = const VerificationMeta('tipo');
  @override
  late final GeneratedColumn<String> tipo = GeneratedColumn<String>(
    'tipo',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _datosMeta = const VerificationMeta('datos');
  @override
  late final GeneratedColumn<String> datos = GeneratedColumn<String>(
    'datos',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dependeDeMeta = const VerificationMeta(
    'dependeDe',
  );
  @override
  late final GeneratedColumn<String> dependeDe = GeneratedColumn<String>(
    'depende_de',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _creadoEnMeta = const VerificationMeta(
    'creadoEn',
  );
  @override
  late final GeneratedColumn<DateTime> creadoEn = GeneratedColumn<DateTime>(
    'creado_en',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _estadoMeta = const VerificationMeta('estado');
  @override
  late final GeneratedColumn<String> estado = GeneratedColumn<String>(
    'estado',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(EstadoOperacion.pendiente),
  );
  static const VerificationMeta _errorMeta = const VerificationMeta('error');
  @override
  late final GeneratedColumn<String> error = GeneratedColumn<String>(
    'error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _entidadIdMeta = const VerificationMeta(
    'entidadId',
  );
  @override
  late final GeneratedColumn<String> entidadId = GeneratedColumn<String>(
    'entidad_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _intentosMeta = const VerificationMeta(
    'intentos',
  );
  @override
  late final GeneratedColumn<int> intentos = GeneratedColumn<int>(
    'intentos',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    secuencia,
    tipo,
    datos,
    dependeDe,
    creadoEn,
    estado,
    error,
    entidadId,
    intentos,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'cola';
  @override
  VerificationContext validateIntegrity(
    Insertable<OperacionLocal> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('secuencia')) {
      context.handle(
        _secuenciaMeta,
        secuencia.isAcceptableOrUnknown(data['secuencia']!, _secuenciaMeta),
      );
    } else if (isInserting) {
      context.missing(_secuenciaMeta);
    }
    if (data.containsKey('tipo')) {
      context.handle(
        _tipoMeta,
        tipo.isAcceptableOrUnknown(data['tipo']!, _tipoMeta),
      );
    } else if (isInserting) {
      context.missing(_tipoMeta);
    }
    if (data.containsKey('datos')) {
      context.handle(
        _datosMeta,
        datos.isAcceptableOrUnknown(data['datos']!, _datosMeta),
      );
    } else if (isInserting) {
      context.missing(_datosMeta);
    }
    if (data.containsKey('depende_de')) {
      context.handle(
        _dependeDeMeta,
        dependeDe.isAcceptableOrUnknown(data['depende_de']!, _dependeDeMeta),
      );
    }
    if (data.containsKey('creado_en')) {
      context.handle(
        _creadoEnMeta,
        creadoEn.isAcceptableOrUnknown(data['creado_en']!, _creadoEnMeta),
      );
    } else if (isInserting) {
      context.missing(_creadoEnMeta);
    }
    if (data.containsKey('estado')) {
      context.handle(
        _estadoMeta,
        estado.isAcceptableOrUnknown(data['estado']!, _estadoMeta),
      );
    }
    if (data.containsKey('error')) {
      context.handle(
        _errorMeta,
        error.isAcceptableOrUnknown(data['error']!, _errorMeta),
      );
    }
    if (data.containsKey('entidad_id')) {
      context.handle(
        _entidadIdMeta,
        entidadId.isAcceptableOrUnknown(data['entidad_id']!, _entidadIdMeta),
      );
    }
    if (data.containsKey('intentos')) {
      context.handle(
        _intentosMeta,
        intentos.isAcceptableOrUnknown(data['intentos']!, _intentosMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  OperacionLocal map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OperacionLocal(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      secuencia: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}secuencia'],
      )!,
      tipo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tipo'],
      )!,
      datos: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}datos'],
      )!,
      dependeDe: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}depende_de'],
      )!,
      creadoEn: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}creado_en'],
      )!,
      estado: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}estado'],
      )!,
      error: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error'],
      ),
      entidadId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entidad_id'],
      ),
      intentos: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}intentos'],
      )!,
    );
  }

  @override
  $ColaTable createAlias(String alias) {
    return $ColaTable(attachedDatabase, alias);
  }
}

class OperacionLocal extends DataClass implements Insertable<OperacionLocal> {
  final String id;
  final int secuencia;
  final String tipo;
  final String datos;
  final String dependeDe;
  final DateTime creadoEn;
  final String estado;
  final String? error;
  final String? entidadId;
  final int intentos;
  const OperacionLocal({
    required this.id,
    required this.secuencia,
    required this.tipo,
    required this.datos,
    required this.dependeDe,
    required this.creadoEn,
    required this.estado,
    this.error,
    this.entidadId,
    required this.intentos,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['secuencia'] = Variable<int>(secuencia);
    map['tipo'] = Variable<String>(tipo);
    map['datos'] = Variable<String>(datos);
    map['depende_de'] = Variable<String>(dependeDe);
    map['creado_en'] = Variable<DateTime>(creadoEn);
    map['estado'] = Variable<String>(estado);
    if (!nullToAbsent || error != null) {
      map['error'] = Variable<String>(error);
    }
    if (!nullToAbsent || entidadId != null) {
      map['entidad_id'] = Variable<String>(entidadId);
    }
    map['intentos'] = Variable<int>(intentos);
    return map;
  }

  ColaCompanion toCompanion(bool nullToAbsent) {
    return ColaCompanion(
      id: Value(id),
      secuencia: Value(secuencia),
      tipo: Value(tipo),
      datos: Value(datos),
      dependeDe: Value(dependeDe),
      creadoEn: Value(creadoEn),
      estado: Value(estado),
      error: error == null && nullToAbsent
          ? const Value.absent()
          : Value(error),
      entidadId: entidadId == null && nullToAbsent
          ? const Value.absent()
          : Value(entidadId),
      intentos: Value(intentos),
    );
  }

  factory OperacionLocal.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OperacionLocal(
      id: serializer.fromJson<String>(json['id']),
      secuencia: serializer.fromJson<int>(json['secuencia']),
      tipo: serializer.fromJson<String>(json['tipo']),
      datos: serializer.fromJson<String>(json['datos']),
      dependeDe: serializer.fromJson<String>(json['dependeDe']),
      creadoEn: serializer.fromJson<DateTime>(json['creadoEn']),
      estado: serializer.fromJson<String>(json['estado']),
      error: serializer.fromJson<String?>(json['error']),
      entidadId: serializer.fromJson<String?>(json['entidadId']),
      intentos: serializer.fromJson<int>(json['intentos']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'secuencia': serializer.toJson<int>(secuencia),
      'tipo': serializer.toJson<String>(tipo),
      'datos': serializer.toJson<String>(datos),
      'dependeDe': serializer.toJson<String>(dependeDe),
      'creadoEn': serializer.toJson<DateTime>(creadoEn),
      'estado': serializer.toJson<String>(estado),
      'error': serializer.toJson<String?>(error),
      'entidadId': serializer.toJson<String?>(entidadId),
      'intentos': serializer.toJson<int>(intentos),
    };
  }

  OperacionLocal copyWith({
    String? id,
    int? secuencia,
    String? tipo,
    String? datos,
    String? dependeDe,
    DateTime? creadoEn,
    String? estado,
    Value<String?> error = const Value.absent(),
    Value<String?> entidadId = const Value.absent(),
    int? intentos,
  }) => OperacionLocal(
    id: id ?? this.id,
    secuencia: secuencia ?? this.secuencia,
    tipo: tipo ?? this.tipo,
    datos: datos ?? this.datos,
    dependeDe: dependeDe ?? this.dependeDe,
    creadoEn: creadoEn ?? this.creadoEn,
    estado: estado ?? this.estado,
    error: error.present ? error.value : this.error,
    entidadId: entidadId.present ? entidadId.value : this.entidadId,
    intentos: intentos ?? this.intentos,
  );
  OperacionLocal copyWithCompanion(ColaCompanion data) {
    return OperacionLocal(
      id: data.id.present ? data.id.value : this.id,
      secuencia: data.secuencia.present ? data.secuencia.value : this.secuencia,
      tipo: data.tipo.present ? data.tipo.value : this.tipo,
      datos: data.datos.present ? data.datos.value : this.datos,
      dependeDe: data.dependeDe.present ? data.dependeDe.value : this.dependeDe,
      creadoEn: data.creadoEn.present ? data.creadoEn.value : this.creadoEn,
      estado: data.estado.present ? data.estado.value : this.estado,
      error: data.error.present ? data.error.value : this.error,
      entidadId: data.entidadId.present ? data.entidadId.value : this.entidadId,
      intentos: data.intentos.present ? data.intentos.value : this.intentos,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OperacionLocal(')
          ..write('id: $id, ')
          ..write('secuencia: $secuencia, ')
          ..write('tipo: $tipo, ')
          ..write('datos: $datos, ')
          ..write('dependeDe: $dependeDe, ')
          ..write('creadoEn: $creadoEn, ')
          ..write('estado: $estado, ')
          ..write('error: $error, ')
          ..write('entidadId: $entidadId, ')
          ..write('intentos: $intentos')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    secuencia,
    tipo,
    datos,
    dependeDe,
    creadoEn,
    estado,
    error,
    entidadId,
    intentos,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OperacionLocal &&
          other.id == this.id &&
          other.secuencia == this.secuencia &&
          other.tipo == this.tipo &&
          other.datos == this.datos &&
          other.dependeDe == this.dependeDe &&
          other.creadoEn == this.creadoEn &&
          other.estado == this.estado &&
          other.error == this.error &&
          other.entidadId == this.entidadId &&
          other.intentos == this.intentos);
}

class ColaCompanion extends UpdateCompanion<OperacionLocal> {
  final Value<String> id;
  final Value<int> secuencia;
  final Value<String> tipo;
  final Value<String> datos;
  final Value<String> dependeDe;
  final Value<DateTime> creadoEn;
  final Value<String> estado;
  final Value<String?> error;
  final Value<String?> entidadId;
  final Value<int> intentos;
  final Value<int> rowid;
  const ColaCompanion({
    this.id = const Value.absent(),
    this.secuencia = const Value.absent(),
    this.tipo = const Value.absent(),
    this.datos = const Value.absent(),
    this.dependeDe = const Value.absent(),
    this.creadoEn = const Value.absent(),
    this.estado = const Value.absent(),
    this.error = const Value.absent(),
    this.entidadId = const Value.absent(),
    this.intentos = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ColaCompanion.insert({
    required String id,
    required int secuencia,
    required String tipo,
    required String datos,
    this.dependeDe = const Value.absent(),
    required DateTime creadoEn,
    this.estado = const Value.absent(),
    this.error = const Value.absent(),
    this.entidadId = const Value.absent(),
    this.intentos = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       secuencia = Value(secuencia),
       tipo = Value(tipo),
       datos = Value(datos),
       creadoEn = Value(creadoEn);
  static Insertable<OperacionLocal> custom({
    Expression<String>? id,
    Expression<int>? secuencia,
    Expression<String>? tipo,
    Expression<String>? datos,
    Expression<String>? dependeDe,
    Expression<DateTime>? creadoEn,
    Expression<String>? estado,
    Expression<String>? error,
    Expression<String>? entidadId,
    Expression<int>? intentos,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (secuencia != null) 'secuencia': secuencia,
      if (tipo != null) 'tipo': tipo,
      if (datos != null) 'datos': datos,
      if (dependeDe != null) 'depende_de': dependeDe,
      if (creadoEn != null) 'creado_en': creadoEn,
      if (estado != null) 'estado': estado,
      if (error != null) 'error': error,
      if (entidadId != null) 'entidad_id': entidadId,
      if (intentos != null) 'intentos': intentos,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ColaCompanion copyWith({
    Value<String>? id,
    Value<int>? secuencia,
    Value<String>? tipo,
    Value<String>? datos,
    Value<String>? dependeDe,
    Value<DateTime>? creadoEn,
    Value<String>? estado,
    Value<String?>? error,
    Value<String?>? entidadId,
    Value<int>? intentos,
    Value<int>? rowid,
  }) {
    return ColaCompanion(
      id: id ?? this.id,
      secuencia: secuencia ?? this.secuencia,
      tipo: tipo ?? this.tipo,
      datos: datos ?? this.datos,
      dependeDe: dependeDe ?? this.dependeDe,
      creadoEn: creadoEn ?? this.creadoEn,
      estado: estado ?? this.estado,
      error: error ?? this.error,
      entidadId: entidadId ?? this.entidadId,
      intentos: intentos ?? this.intentos,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (secuencia.present) {
      map['secuencia'] = Variable<int>(secuencia.value);
    }
    if (tipo.present) {
      map['tipo'] = Variable<String>(tipo.value);
    }
    if (datos.present) {
      map['datos'] = Variable<String>(datos.value);
    }
    if (dependeDe.present) {
      map['depende_de'] = Variable<String>(dependeDe.value);
    }
    if (creadoEn.present) {
      map['creado_en'] = Variable<DateTime>(creadoEn.value);
    }
    if (estado.present) {
      map['estado'] = Variable<String>(estado.value);
    }
    if (error.present) {
      map['error'] = Variable<String>(error.value);
    }
    if (entidadId.present) {
      map['entidad_id'] = Variable<String>(entidadId.value);
    }
    if (intentos.present) {
      map['intentos'] = Variable<int>(intentos.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ColaCompanion(')
          ..write('id: $id, ')
          ..write('secuencia: $secuencia, ')
          ..write('tipo: $tipo, ')
          ..write('datos: $datos, ')
          ..write('dependeDe: $dependeDe, ')
          ..write('creadoEn: $creadoEn, ')
          ..write('estado: $estado, ')
          ..write('error: $error, ')
          ..write('entidadId: $entidadId, ')
          ..write('intentos: $intentos, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AjustesTable extends Ajustes with TableInfo<$AjustesTable, Ajuste> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AjustesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _claveMeta = const VerificationMeta('clave');
  @override
  late final GeneratedColumn<String> clave = GeneratedColumn<String>(
    'clave',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valorMeta = const VerificationMeta('valor');
  @override
  late final GeneratedColumn<String> valor = GeneratedColumn<String>(
    'valor',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [clave, valor];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ajustes';
  @override
  VerificationContext validateIntegrity(
    Insertable<Ajuste> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('clave')) {
      context.handle(
        _claveMeta,
        clave.isAcceptableOrUnknown(data['clave']!, _claveMeta),
      );
    } else if (isInserting) {
      context.missing(_claveMeta);
    }
    if (data.containsKey('valor')) {
      context.handle(
        _valorMeta,
        valor.isAcceptableOrUnknown(data['valor']!, _valorMeta),
      );
    } else if (isInserting) {
      context.missing(_valorMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {clave};
  @override
  Ajuste map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Ajuste(
      clave: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}clave'],
      )!,
      valor: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}valor'],
      )!,
    );
  }

  @override
  $AjustesTable createAlias(String alias) {
    return $AjustesTable(attachedDatabase, alias);
  }
}

class Ajuste extends DataClass implements Insertable<Ajuste> {
  final String clave;
  final String valor;
  const Ajuste({required this.clave, required this.valor});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['clave'] = Variable<String>(clave);
    map['valor'] = Variable<String>(valor);
    return map;
  }

  AjustesCompanion toCompanion(bool nullToAbsent) {
    return AjustesCompanion(clave: Value(clave), valor: Value(valor));
  }

  factory Ajuste.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Ajuste(
      clave: serializer.fromJson<String>(json['clave']),
      valor: serializer.fromJson<String>(json['valor']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'clave': serializer.toJson<String>(clave),
      'valor': serializer.toJson<String>(valor),
    };
  }

  Ajuste copyWith({String? clave, String? valor}) =>
      Ajuste(clave: clave ?? this.clave, valor: valor ?? this.valor);
  Ajuste copyWithCompanion(AjustesCompanion data) {
    return Ajuste(
      clave: data.clave.present ? data.clave.value : this.clave,
      valor: data.valor.present ? data.valor.value : this.valor,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Ajuste(')
          ..write('clave: $clave, ')
          ..write('valor: $valor')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(clave, valor);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Ajuste &&
          other.clave == this.clave &&
          other.valor == this.valor);
}

class AjustesCompanion extends UpdateCompanion<Ajuste> {
  final Value<String> clave;
  final Value<String> valor;
  final Value<int> rowid;
  const AjustesCompanion({
    this.clave = const Value.absent(),
    this.valor = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AjustesCompanion.insert({
    required String clave,
    required String valor,
    this.rowid = const Value.absent(),
  }) : clave = Value(clave),
       valor = Value(valor);
  static Insertable<Ajuste> custom({
    Expression<String>? clave,
    Expression<String>? valor,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (clave != null) 'clave': clave,
      if (valor != null) 'valor': valor,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AjustesCompanion copyWith({
    Value<String>? clave,
    Value<String>? valor,
    Value<int>? rowid,
  }) {
    return AjustesCompanion(
      clave: clave ?? this.clave,
      valor: valor ?? this.valor,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (clave.present) {
      map['clave'] = Variable<String>(clave.value);
    }
    if (valor.present) {
      map['valor'] = Variable<String>(valor.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AjustesCompanion(')
          ..write('clave: $clave, ')
          ..write('valor: $valor, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CatalogoTable extends Catalogo
    with TableInfo<$CatalogoTable, ItemCatalogo> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CatalogoTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _varianteIdMeta = const VerificationMeta(
    'varianteId',
  );
  @override
  late final GeneratedColumn<String> varianteId = GeneratedColumn<String>(
    'variante_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nombreMeta = const VerificationMeta('nombre');
  @override
  late final GeneratedColumn<String> nombre = GeneratedColumn<String>(
    'nombre',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nombreCortoMeta = const VerificationMeta(
    'nombreCorto',
  );
  @override
  late final GeneratedColumn<String> nombreCorto = GeneratedColumn<String>(
    'nombre_corto',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _categoriaIdMeta = const VerificationMeta(
    'categoriaId',
  );
  @override
  late final GeneratedColumn<String> categoriaId = GeneratedColumn<String>(
    'categoria_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _imagenUrlMeta = const VerificationMeta(
    'imagenUrl',
  );
  @override
  late final GeneratedColumn<String> imagenUrl = GeneratedColumn<String>(
    'imagen_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _codigoMeta = const VerificationMeta('codigo');
  @override
  late final GeneratedColumn<String> codigo = GeneratedColumn<String>(
    'codigo',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _codigosMeta = const VerificationMeta(
    'codigos',
  );
  @override
  late final GeneratedColumn<String> codigos = GeneratedColumn<String>(
    'codigos',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(' '),
  );
  static const VerificationMeta _precioMeta = const VerificationMeta('precio');
  @override
  late final GeneratedColumn<int> precio = GeneratedColumn<int>(
    'precio',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _skuIdMeta = const VerificationMeta('skuId');
  @override
  late final GeneratedColumn<String> skuId = GeneratedColumn<String>(
    'sku_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _factorMeta = const VerificationMeta('factor');
  @override
  late final GeneratedColumn<double> factor = GeneratedColumn<double>(
    'factor',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _stockSkuMeta = const VerificationMeta(
    'stockSku',
  );
  @override
  late final GeneratedColumn<double> stockSku = GeneratedColumn<double>(
    'stock_sku',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _busquedaMeta = const VerificationMeta(
    'busqueda',
  );
  @override
  late final GeneratedColumn<String> busqueda = GeneratedColumn<String>(
    'busqueda',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    varianteId,
    nombre,
    nombreCorto,
    categoriaId,
    imagenUrl,
    codigo,
    codigos,
    precio,
    skuId,
    factor,
    stockSku,
    busqueda,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'catalogo';
  @override
  VerificationContext validateIntegrity(
    Insertable<ItemCatalogo> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('variante_id')) {
      context.handle(
        _varianteIdMeta,
        varianteId.isAcceptableOrUnknown(data['variante_id']!, _varianteIdMeta),
      );
    } else if (isInserting) {
      context.missing(_varianteIdMeta);
    }
    if (data.containsKey('nombre')) {
      context.handle(
        _nombreMeta,
        nombre.isAcceptableOrUnknown(data['nombre']!, _nombreMeta),
      );
    } else if (isInserting) {
      context.missing(_nombreMeta);
    }
    if (data.containsKey('nombre_corto')) {
      context.handle(
        _nombreCortoMeta,
        nombreCorto.isAcceptableOrUnknown(
          data['nombre_corto']!,
          _nombreCortoMeta,
        ),
      );
    }
    if (data.containsKey('categoria_id')) {
      context.handle(
        _categoriaIdMeta,
        categoriaId.isAcceptableOrUnknown(
          data['categoria_id']!,
          _categoriaIdMeta,
        ),
      );
    }
    if (data.containsKey('imagen_url')) {
      context.handle(
        _imagenUrlMeta,
        imagenUrl.isAcceptableOrUnknown(data['imagen_url']!, _imagenUrlMeta),
      );
    }
    if (data.containsKey('codigo')) {
      context.handle(
        _codigoMeta,
        codigo.isAcceptableOrUnknown(data['codigo']!, _codigoMeta),
      );
    }
    if (data.containsKey('codigos')) {
      context.handle(
        _codigosMeta,
        codigos.isAcceptableOrUnknown(data['codigos']!, _codigosMeta),
      );
    }
    if (data.containsKey('precio')) {
      context.handle(
        _precioMeta,
        precio.isAcceptableOrUnknown(data['precio']!, _precioMeta),
      );
    } else if (isInserting) {
      context.missing(_precioMeta);
    }
    if (data.containsKey('sku_id')) {
      context.handle(
        _skuIdMeta,
        skuId.isAcceptableOrUnknown(data['sku_id']!, _skuIdMeta),
      );
    }
    if (data.containsKey('factor')) {
      context.handle(
        _factorMeta,
        factor.isAcceptableOrUnknown(data['factor']!, _factorMeta),
      );
    }
    if (data.containsKey('stock_sku')) {
      context.handle(
        _stockSkuMeta,
        stockSku.isAcceptableOrUnknown(data['stock_sku']!, _stockSkuMeta),
      );
    }
    if (data.containsKey('busqueda')) {
      context.handle(
        _busquedaMeta,
        busqueda.isAcceptableOrUnknown(data['busqueda']!, _busquedaMeta),
      );
    } else if (isInserting) {
      context.missing(_busquedaMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {varianteId};
  @override
  ItemCatalogo map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ItemCatalogo(
      varianteId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}variante_id'],
      )!,
      nombre: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nombre'],
      )!,
      nombreCorto: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nombre_corto'],
      ),
      categoriaId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}categoria_id'],
      ),
      imagenUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}imagen_url'],
      ),
      codigo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}codigo'],
      ),
      codigos: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}codigos'],
      )!,
      precio: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}precio'],
      )!,
      skuId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sku_id'],
      ),
      factor: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}factor'],
      )!,
      stockSku: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}stock_sku'],
      ),
      busqueda: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}busqueda'],
      )!,
    );
  }

  @override
  $CatalogoTable createAlias(String alias) {
    return $CatalogoTable(attachedDatabase, alias);
  }
}

class ItemCatalogo extends DataClass implements Insertable<ItemCatalogo> {
  final String varianteId;
  final String nombre;
  final String? nombreCorto;
  final String? categoriaId;
  final String? imagenUrl;
  final String? codigo;
  final String codigos;
  final int precio;
  final String? skuId;
  final double factor;
  final double? stockSku;
  final String busqueda;
  const ItemCatalogo({
    required this.varianteId,
    required this.nombre,
    this.nombreCorto,
    this.categoriaId,
    this.imagenUrl,
    this.codigo,
    required this.codigos,
    required this.precio,
    this.skuId,
    required this.factor,
    this.stockSku,
    required this.busqueda,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['variante_id'] = Variable<String>(varianteId);
    map['nombre'] = Variable<String>(nombre);
    if (!nullToAbsent || nombreCorto != null) {
      map['nombre_corto'] = Variable<String>(nombreCorto);
    }
    if (!nullToAbsent || categoriaId != null) {
      map['categoria_id'] = Variable<String>(categoriaId);
    }
    if (!nullToAbsent || imagenUrl != null) {
      map['imagen_url'] = Variable<String>(imagenUrl);
    }
    if (!nullToAbsent || codigo != null) {
      map['codigo'] = Variable<String>(codigo);
    }
    map['codigos'] = Variable<String>(codigos);
    map['precio'] = Variable<int>(precio);
    if (!nullToAbsent || skuId != null) {
      map['sku_id'] = Variable<String>(skuId);
    }
    map['factor'] = Variable<double>(factor);
    if (!nullToAbsent || stockSku != null) {
      map['stock_sku'] = Variable<double>(stockSku);
    }
    map['busqueda'] = Variable<String>(busqueda);
    return map;
  }

  CatalogoCompanion toCompanion(bool nullToAbsent) {
    return CatalogoCompanion(
      varianteId: Value(varianteId),
      nombre: Value(nombre),
      nombreCorto: nombreCorto == null && nullToAbsent
          ? const Value.absent()
          : Value(nombreCorto),
      categoriaId: categoriaId == null && nullToAbsent
          ? const Value.absent()
          : Value(categoriaId),
      imagenUrl: imagenUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(imagenUrl),
      codigo: codigo == null && nullToAbsent
          ? const Value.absent()
          : Value(codigo),
      codigos: Value(codigos),
      precio: Value(precio),
      skuId: skuId == null && nullToAbsent
          ? const Value.absent()
          : Value(skuId),
      factor: Value(factor),
      stockSku: stockSku == null && nullToAbsent
          ? const Value.absent()
          : Value(stockSku),
      busqueda: Value(busqueda),
    );
  }

  factory ItemCatalogo.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ItemCatalogo(
      varianteId: serializer.fromJson<String>(json['varianteId']),
      nombre: serializer.fromJson<String>(json['nombre']),
      nombreCorto: serializer.fromJson<String?>(json['nombreCorto']),
      categoriaId: serializer.fromJson<String?>(json['categoriaId']),
      imagenUrl: serializer.fromJson<String?>(json['imagenUrl']),
      codigo: serializer.fromJson<String?>(json['codigo']),
      codigos: serializer.fromJson<String>(json['codigos']),
      precio: serializer.fromJson<int>(json['precio']),
      skuId: serializer.fromJson<String?>(json['skuId']),
      factor: serializer.fromJson<double>(json['factor']),
      stockSku: serializer.fromJson<double?>(json['stockSku']),
      busqueda: serializer.fromJson<String>(json['busqueda']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'varianteId': serializer.toJson<String>(varianteId),
      'nombre': serializer.toJson<String>(nombre),
      'nombreCorto': serializer.toJson<String?>(nombreCorto),
      'categoriaId': serializer.toJson<String?>(categoriaId),
      'imagenUrl': serializer.toJson<String?>(imagenUrl),
      'codigo': serializer.toJson<String?>(codigo),
      'codigos': serializer.toJson<String>(codigos),
      'precio': serializer.toJson<int>(precio),
      'skuId': serializer.toJson<String?>(skuId),
      'factor': serializer.toJson<double>(factor),
      'stockSku': serializer.toJson<double?>(stockSku),
      'busqueda': serializer.toJson<String>(busqueda),
    };
  }

  ItemCatalogo copyWith({
    String? varianteId,
    String? nombre,
    Value<String?> nombreCorto = const Value.absent(),
    Value<String?> categoriaId = const Value.absent(),
    Value<String?> imagenUrl = const Value.absent(),
    Value<String?> codigo = const Value.absent(),
    String? codigos,
    int? precio,
    Value<String?> skuId = const Value.absent(),
    double? factor,
    Value<double?> stockSku = const Value.absent(),
    String? busqueda,
  }) => ItemCatalogo(
    varianteId: varianteId ?? this.varianteId,
    nombre: nombre ?? this.nombre,
    nombreCorto: nombreCorto.present ? nombreCorto.value : this.nombreCorto,
    categoriaId: categoriaId.present ? categoriaId.value : this.categoriaId,
    imagenUrl: imagenUrl.present ? imagenUrl.value : this.imagenUrl,
    codigo: codigo.present ? codigo.value : this.codigo,
    codigos: codigos ?? this.codigos,
    precio: precio ?? this.precio,
    skuId: skuId.present ? skuId.value : this.skuId,
    factor: factor ?? this.factor,
    stockSku: stockSku.present ? stockSku.value : this.stockSku,
    busqueda: busqueda ?? this.busqueda,
  );
  ItemCatalogo copyWithCompanion(CatalogoCompanion data) {
    return ItemCatalogo(
      varianteId: data.varianteId.present
          ? data.varianteId.value
          : this.varianteId,
      nombre: data.nombre.present ? data.nombre.value : this.nombre,
      nombreCorto: data.nombreCorto.present
          ? data.nombreCorto.value
          : this.nombreCorto,
      categoriaId: data.categoriaId.present
          ? data.categoriaId.value
          : this.categoriaId,
      imagenUrl: data.imagenUrl.present ? data.imagenUrl.value : this.imagenUrl,
      codigo: data.codigo.present ? data.codigo.value : this.codigo,
      codigos: data.codigos.present ? data.codigos.value : this.codigos,
      precio: data.precio.present ? data.precio.value : this.precio,
      skuId: data.skuId.present ? data.skuId.value : this.skuId,
      factor: data.factor.present ? data.factor.value : this.factor,
      stockSku: data.stockSku.present ? data.stockSku.value : this.stockSku,
      busqueda: data.busqueda.present ? data.busqueda.value : this.busqueda,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ItemCatalogo(')
          ..write('varianteId: $varianteId, ')
          ..write('nombre: $nombre, ')
          ..write('nombreCorto: $nombreCorto, ')
          ..write('categoriaId: $categoriaId, ')
          ..write('imagenUrl: $imagenUrl, ')
          ..write('codigo: $codigo, ')
          ..write('codigos: $codigos, ')
          ..write('precio: $precio, ')
          ..write('skuId: $skuId, ')
          ..write('factor: $factor, ')
          ..write('stockSku: $stockSku, ')
          ..write('busqueda: $busqueda')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    varianteId,
    nombre,
    nombreCorto,
    categoriaId,
    imagenUrl,
    codigo,
    codigos,
    precio,
    skuId,
    factor,
    stockSku,
    busqueda,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ItemCatalogo &&
          other.varianteId == this.varianteId &&
          other.nombre == this.nombre &&
          other.nombreCorto == this.nombreCorto &&
          other.categoriaId == this.categoriaId &&
          other.imagenUrl == this.imagenUrl &&
          other.codigo == this.codigo &&
          other.codigos == this.codigos &&
          other.precio == this.precio &&
          other.skuId == this.skuId &&
          other.factor == this.factor &&
          other.stockSku == this.stockSku &&
          other.busqueda == this.busqueda);
}

class CatalogoCompanion extends UpdateCompanion<ItemCatalogo> {
  final Value<String> varianteId;
  final Value<String> nombre;
  final Value<String?> nombreCorto;
  final Value<String?> categoriaId;
  final Value<String?> imagenUrl;
  final Value<String?> codigo;
  final Value<String> codigos;
  final Value<int> precio;
  final Value<String?> skuId;
  final Value<double> factor;
  final Value<double?> stockSku;
  final Value<String> busqueda;
  final Value<int> rowid;
  const CatalogoCompanion({
    this.varianteId = const Value.absent(),
    this.nombre = const Value.absent(),
    this.nombreCorto = const Value.absent(),
    this.categoriaId = const Value.absent(),
    this.imagenUrl = const Value.absent(),
    this.codigo = const Value.absent(),
    this.codigos = const Value.absent(),
    this.precio = const Value.absent(),
    this.skuId = const Value.absent(),
    this.factor = const Value.absent(),
    this.stockSku = const Value.absent(),
    this.busqueda = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CatalogoCompanion.insert({
    required String varianteId,
    required String nombre,
    this.nombreCorto = const Value.absent(),
    this.categoriaId = const Value.absent(),
    this.imagenUrl = const Value.absent(),
    this.codigo = const Value.absent(),
    this.codigos = const Value.absent(),
    required int precio,
    this.skuId = const Value.absent(),
    this.factor = const Value.absent(),
    this.stockSku = const Value.absent(),
    required String busqueda,
    this.rowid = const Value.absent(),
  }) : varianteId = Value(varianteId),
       nombre = Value(nombre),
       precio = Value(precio),
       busqueda = Value(busqueda);
  static Insertable<ItemCatalogo> custom({
    Expression<String>? varianteId,
    Expression<String>? nombre,
    Expression<String>? nombreCorto,
    Expression<String>? categoriaId,
    Expression<String>? imagenUrl,
    Expression<String>? codigo,
    Expression<String>? codigos,
    Expression<int>? precio,
    Expression<String>? skuId,
    Expression<double>? factor,
    Expression<double>? stockSku,
    Expression<String>? busqueda,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (varianteId != null) 'variante_id': varianteId,
      if (nombre != null) 'nombre': nombre,
      if (nombreCorto != null) 'nombre_corto': nombreCorto,
      if (categoriaId != null) 'categoria_id': categoriaId,
      if (imagenUrl != null) 'imagen_url': imagenUrl,
      if (codigo != null) 'codigo': codigo,
      if (codigos != null) 'codigos': codigos,
      if (precio != null) 'precio': precio,
      if (skuId != null) 'sku_id': skuId,
      if (factor != null) 'factor': factor,
      if (stockSku != null) 'stock_sku': stockSku,
      if (busqueda != null) 'busqueda': busqueda,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CatalogoCompanion copyWith({
    Value<String>? varianteId,
    Value<String>? nombre,
    Value<String?>? nombreCorto,
    Value<String?>? categoriaId,
    Value<String?>? imagenUrl,
    Value<String?>? codigo,
    Value<String>? codigos,
    Value<int>? precio,
    Value<String?>? skuId,
    Value<double>? factor,
    Value<double?>? stockSku,
    Value<String>? busqueda,
    Value<int>? rowid,
  }) {
    return CatalogoCompanion(
      varianteId: varianteId ?? this.varianteId,
      nombre: nombre ?? this.nombre,
      nombreCorto: nombreCorto ?? this.nombreCorto,
      categoriaId: categoriaId ?? this.categoriaId,
      imagenUrl: imagenUrl ?? this.imagenUrl,
      codigo: codigo ?? this.codigo,
      codigos: codigos ?? this.codigos,
      precio: precio ?? this.precio,
      skuId: skuId ?? this.skuId,
      factor: factor ?? this.factor,
      stockSku: stockSku ?? this.stockSku,
      busqueda: busqueda ?? this.busqueda,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (varianteId.present) {
      map['variante_id'] = Variable<String>(varianteId.value);
    }
    if (nombre.present) {
      map['nombre'] = Variable<String>(nombre.value);
    }
    if (nombreCorto.present) {
      map['nombre_corto'] = Variable<String>(nombreCorto.value);
    }
    if (categoriaId.present) {
      map['categoria_id'] = Variable<String>(categoriaId.value);
    }
    if (imagenUrl.present) {
      map['imagen_url'] = Variable<String>(imagenUrl.value);
    }
    if (codigo.present) {
      map['codigo'] = Variable<String>(codigo.value);
    }
    if (codigos.present) {
      map['codigos'] = Variable<String>(codigos.value);
    }
    if (precio.present) {
      map['precio'] = Variable<int>(precio.value);
    }
    if (skuId.present) {
      map['sku_id'] = Variable<String>(skuId.value);
    }
    if (factor.present) {
      map['factor'] = Variable<double>(factor.value);
    }
    if (stockSku.present) {
      map['stock_sku'] = Variable<double>(stockSku.value);
    }
    if (busqueda.present) {
      map['busqueda'] = Variable<String>(busqueda.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CatalogoCompanion(')
          ..write('varianteId: $varianteId, ')
          ..write('nombre: $nombre, ')
          ..write('nombreCorto: $nombreCorto, ')
          ..write('categoriaId: $categoriaId, ')
          ..write('imagenUrl: $imagenUrl, ')
          ..write('codigo: $codigo, ')
          ..write('codigos: $codigos, ')
          ..write('precio: $precio, ')
          ..write('skuId: $skuId, ')
          ..write('factor: $factor, ')
          ..write('stockSku: $stockSku, ')
          ..write('busqueda: $busqueda, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $VentasLocalesTable extends VentasLocales
    with TableInfo<$VentasLocalesTable, VentaLocal> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $VentasLocalesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _numeroMeta = const VerificationMeta('numero');
  @override
  late final GeneratedColumn<String> numero = GeneratedColumn<String>(
    'numero',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _totalMeta = const VerificationMeta('total');
  @override
  late final GeneratedColumn<int> total = GeneratedColumn<int>(
    'total',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _turnoIdMeta = const VerificationMeta(
    'turnoId',
  );
  @override
  late final GeneratedColumn<String> turnoId = GeneratedColumn<String>(
    'turno_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pagosMeta = const VerificationMeta('pagos');
  @override
  late final GeneratedColumn<String> pagos = GeneratedColumn<String>(
    'pagos',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fechaMeta = const VerificationMeta('fecha');
  @override
  late final GeneratedColumn<DateTime> fecha = GeneratedColumn<DateTime>(
    'fecha',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _offlineMeta = const VerificationMeta(
    'offline',
  );
  @override
  late final GeneratedColumn<bool> offline = GeneratedColumn<bool>(
    'offline',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("offline" IN (0, 1))',
    ),
  );
  static const VerificationMeta _estadoMeta = const VerificationMeta('estado');
  @override
  late final GeneratedColumn<String> estado = GeneratedColumn<String>(
    'estado',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    numero,
    total,
    turnoId,
    pagos,
    fecha,
    offline,
    estado,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ventas_locales';
  @override
  VerificationContext validateIntegrity(
    Insertable<VentaLocal> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('numero')) {
      context.handle(
        _numeroMeta,
        numero.isAcceptableOrUnknown(data['numero']!, _numeroMeta),
      );
    } else if (isInserting) {
      context.missing(_numeroMeta);
    }
    if (data.containsKey('total')) {
      context.handle(
        _totalMeta,
        total.isAcceptableOrUnknown(data['total']!, _totalMeta),
      );
    } else if (isInserting) {
      context.missing(_totalMeta);
    }
    if (data.containsKey('turno_id')) {
      context.handle(
        _turnoIdMeta,
        turnoId.isAcceptableOrUnknown(data['turno_id']!, _turnoIdMeta),
      );
    }
    if (data.containsKey('pagos')) {
      context.handle(
        _pagosMeta,
        pagos.isAcceptableOrUnknown(data['pagos']!, _pagosMeta),
      );
    } else if (isInserting) {
      context.missing(_pagosMeta);
    }
    if (data.containsKey('fecha')) {
      context.handle(
        _fechaMeta,
        fecha.isAcceptableOrUnknown(data['fecha']!, _fechaMeta),
      );
    } else if (isInserting) {
      context.missing(_fechaMeta);
    }
    if (data.containsKey('offline')) {
      context.handle(
        _offlineMeta,
        offline.isAcceptableOrUnknown(data['offline']!, _offlineMeta),
      );
    } else if (isInserting) {
      context.missing(_offlineMeta);
    }
    if (data.containsKey('estado')) {
      context.handle(
        _estadoMeta,
        estado.isAcceptableOrUnknown(data['estado']!, _estadoMeta),
      );
    } else if (isInserting) {
      context.missing(_estadoMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  VentaLocal map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return VentaLocal(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      numero: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}numero'],
      )!,
      total: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total'],
      )!,
      turnoId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}turno_id'],
      ),
      pagos: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pagos'],
      )!,
      fecha: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}fecha'],
      )!,
      offline: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}offline'],
      )!,
      estado: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}estado'],
      )!,
    );
  }

  @override
  $VentasLocalesTable createAlias(String alias) {
    return $VentasLocalesTable(attachedDatabase, alias);
  }
}

class VentaLocal extends DataClass implements Insertable<VentaLocal> {
  final String id;
  final String numero;
  final int total;
  final String? turnoId;
  final String pagos;
  final DateTime fecha;
  final bool offline;
  final String estado;
  const VentaLocal({
    required this.id,
    required this.numero,
    required this.total,
    this.turnoId,
    required this.pagos,
    required this.fecha,
    required this.offline,
    required this.estado,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['numero'] = Variable<String>(numero);
    map['total'] = Variable<int>(total);
    if (!nullToAbsent || turnoId != null) {
      map['turno_id'] = Variable<String>(turnoId);
    }
    map['pagos'] = Variable<String>(pagos);
    map['fecha'] = Variable<DateTime>(fecha);
    map['offline'] = Variable<bool>(offline);
    map['estado'] = Variable<String>(estado);
    return map;
  }

  VentasLocalesCompanion toCompanion(bool nullToAbsent) {
    return VentasLocalesCompanion(
      id: Value(id),
      numero: Value(numero),
      total: Value(total),
      turnoId: turnoId == null && nullToAbsent
          ? const Value.absent()
          : Value(turnoId),
      pagos: Value(pagos),
      fecha: Value(fecha),
      offline: Value(offline),
      estado: Value(estado),
    );
  }

  factory VentaLocal.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return VentaLocal(
      id: serializer.fromJson<String>(json['id']),
      numero: serializer.fromJson<String>(json['numero']),
      total: serializer.fromJson<int>(json['total']),
      turnoId: serializer.fromJson<String?>(json['turnoId']),
      pagos: serializer.fromJson<String>(json['pagos']),
      fecha: serializer.fromJson<DateTime>(json['fecha']),
      offline: serializer.fromJson<bool>(json['offline']),
      estado: serializer.fromJson<String>(json['estado']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'numero': serializer.toJson<String>(numero),
      'total': serializer.toJson<int>(total),
      'turnoId': serializer.toJson<String?>(turnoId),
      'pagos': serializer.toJson<String>(pagos),
      'fecha': serializer.toJson<DateTime>(fecha),
      'offline': serializer.toJson<bool>(offline),
      'estado': serializer.toJson<String>(estado),
    };
  }

  VentaLocal copyWith({
    String? id,
    String? numero,
    int? total,
    Value<String?> turnoId = const Value.absent(),
    String? pagos,
    DateTime? fecha,
    bool? offline,
    String? estado,
  }) => VentaLocal(
    id: id ?? this.id,
    numero: numero ?? this.numero,
    total: total ?? this.total,
    turnoId: turnoId.present ? turnoId.value : this.turnoId,
    pagos: pagos ?? this.pagos,
    fecha: fecha ?? this.fecha,
    offline: offline ?? this.offline,
    estado: estado ?? this.estado,
  );
  VentaLocal copyWithCompanion(VentasLocalesCompanion data) {
    return VentaLocal(
      id: data.id.present ? data.id.value : this.id,
      numero: data.numero.present ? data.numero.value : this.numero,
      total: data.total.present ? data.total.value : this.total,
      turnoId: data.turnoId.present ? data.turnoId.value : this.turnoId,
      pagos: data.pagos.present ? data.pagos.value : this.pagos,
      fecha: data.fecha.present ? data.fecha.value : this.fecha,
      offline: data.offline.present ? data.offline.value : this.offline,
      estado: data.estado.present ? data.estado.value : this.estado,
    );
  }

  @override
  String toString() {
    return (StringBuffer('VentaLocal(')
          ..write('id: $id, ')
          ..write('numero: $numero, ')
          ..write('total: $total, ')
          ..write('turnoId: $turnoId, ')
          ..write('pagos: $pagos, ')
          ..write('fecha: $fecha, ')
          ..write('offline: $offline, ')
          ..write('estado: $estado')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, numero, total, turnoId, pagos, fecha, offline, estado);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VentaLocal &&
          other.id == this.id &&
          other.numero == this.numero &&
          other.total == this.total &&
          other.turnoId == this.turnoId &&
          other.pagos == this.pagos &&
          other.fecha == this.fecha &&
          other.offline == this.offline &&
          other.estado == this.estado);
}

class VentasLocalesCompanion extends UpdateCompanion<VentaLocal> {
  final Value<String> id;
  final Value<String> numero;
  final Value<int> total;
  final Value<String?> turnoId;
  final Value<String> pagos;
  final Value<DateTime> fecha;
  final Value<bool> offline;
  final Value<String> estado;
  final Value<int> rowid;
  const VentasLocalesCompanion({
    this.id = const Value.absent(),
    this.numero = const Value.absent(),
    this.total = const Value.absent(),
    this.turnoId = const Value.absent(),
    this.pagos = const Value.absent(),
    this.fecha = const Value.absent(),
    this.offline = const Value.absent(),
    this.estado = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  VentasLocalesCompanion.insert({
    required String id,
    required String numero,
    required int total,
    this.turnoId = const Value.absent(),
    required String pagos,
    required DateTime fecha,
    required bool offline,
    required String estado,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       numero = Value(numero),
       total = Value(total),
       pagos = Value(pagos),
       fecha = Value(fecha),
       offline = Value(offline),
       estado = Value(estado);
  static Insertable<VentaLocal> custom({
    Expression<String>? id,
    Expression<String>? numero,
    Expression<int>? total,
    Expression<String>? turnoId,
    Expression<String>? pagos,
    Expression<DateTime>? fecha,
    Expression<bool>? offline,
    Expression<String>? estado,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (numero != null) 'numero': numero,
      if (total != null) 'total': total,
      if (turnoId != null) 'turno_id': turnoId,
      if (pagos != null) 'pagos': pagos,
      if (fecha != null) 'fecha': fecha,
      if (offline != null) 'offline': offline,
      if (estado != null) 'estado': estado,
      if (rowid != null) 'rowid': rowid,
    });
  }

  VentasLocalesCompanion copyWith({
    Value<String>? id,
    Value<String>? numero,
    Value<int>? total,
    Value<String?>? turnoId,
    Value<String>? pagos,
    Value<DateTime>? fecha,
    Value<bool>? offline,
    Value<String>? estado,
    Value<int>? rowid,
  }) {
    return VentasLocalesCompanion(
      id: id ?? this.id,
      numero: numero ?? this.numero,
      total: total ?? this.total,
      turnoId: turnoId ?? this.turnoId,
      pagos: pagos ?? this.pagos,
      fecha: fecha ?? this.fecha,
      offline: offline ?? this.offline,
      estado: estado ?? this.estado,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (numero.present) {
      map['numero'] = Variable<String>(numero.value);
    }
    if (total.present) {
      map['total'] = Variable<int>(total.value);
    }
    if (turnoId.present) {
      map['turno_id'] = Variable<String>(turnoId.value);
    }
    if (pagos.present) {
      map['pagos'] = Variable<String>(pagos.value);
    }
    if (fecha.present) {
      map['fecha'] = Variable<DateTime>(fecha.value);
    }
    if (offline.present) {
      map['offline'] = Variable<bool>(offline.value);
    }
    if (estado.present) {
      map['estado'] = Variable<String>(estado.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('VentasLocalesCompanion(')
          ..write('id: $id, ')
          ..write('numero: $numero, ')
          ..write('total: $total, ')
          ..write('turnoId: $turnoId, ')
          ..write('pagos: $pagos, ')
          ..write('fecha: $fecha, ')
          ..write('offline: $offline, ')
          ..write('estado: $estado, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$BaseLocal extends GeneratedDatabase {
  _$BaseLocal(QueryExecutor e) : super(e);
  $BaseLocalManager get managers => $BaseLocalManager(this);
  late final $FilasTable filas = $FilasTable(this);
  late final $ColaTable cola = $ColaTable(this);
  late final $AjustesTable ajustes = $AjustesTable(this);
  late final $CatalogoTable catalogo = $CatalogoTable(this);
  late final $VentasLocalesTable ventasLocales = $VentasLocalesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    filas,
    cola,
    ajustes,
    catalogo,
    ventasLocales,
  ];
}

typedef $$FilasTableCreateCompanionBuilder = FilasCompanion Function({
  required String tabla,
  required String id,
  required int version,
  required String datos,
  Value<int> rowid,
});
typedef $$FilasTableUpdateCompanionBuilder = FilasCompanion Function({
  Value<String> tabla,
  Value<String> id,
  Value<int> version,
  Value<String> datos,
  Value<int> rowid,
});

class $$FilasTableFilterComposer extends Composer<_$BaseLocal, $FilasTable> {
  $$FilasTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get tabla => $composableBuilder(
    column: $table.tabla,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get datos => $composableBuilder(
    column: $table.datos,
    builder: (column) => ColumnFilters(column),
  );
}

class $$FilasTableOrderingComposer extends Composer<_$BaseLocal, $FilasTable> {
  $$FilasTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get tabla => $composableBuilder(
    column: $table.tabla,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get datos => $composableBuilder(
    column: $table.datos,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$FilasTableAnnotationComposer
    extends Composer<_$BaseLocal, $FilasTable> {
  $$FilasTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get tabla =>
      $composableBuilder(column: $table.tabla, builder: (column) => column);

  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<String> get datos =>
      $composableBuilder(column: $table.datos, builder: (column) => column);
}

class $$FilasTableTableManager
    extends
        RootTableManager<
          _$BaseLocal,
          $FilasTable,
          FilaSync,
          $$FilasTableFilterComposer,
          $$FilasTableOrderingComposer,
          $$FilasTableAnnotationComposer,
          $$FilasTableCreateCompanionBuilder,
          $$FilasTableUpdateCompanionBuilder,
          (FilaSync, BaseReferences<_$BaseLocal, $FilasTable, FilaSync>),
          FilaSync,
          PrefetchHooks Function()
        > {
  $$FilasTableTableManager(_$BaseLocal db, $FilasTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$FilasTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$FilasTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$FilasTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> tabla = const Value.absent(),
                Value<String> id = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<String> datos = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => FilasCompanion(
                tabla: tabla,
                id: id,
                version: version,
                datos: datos,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String tabla,
                required String id,
                required int version,
                required String datos,
                Value<int> rowid = const Value.absent(),
              }) => FilasCompanion.insert(
                tabla: tabla,
                id: id,
                version: version,
                datos: datos,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$FilasTable, FilaSync>(table),
                  BaseReferences<_$BaseLocal, $FilasTable, FilaSync>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$FilasTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseLocal,
      $FilasTable,
      FilaSync,
      $$FilasTableFilterComposer,
      $$FilasTableOrderingComposer,
      $$FilasTableAnnotationComposer,
      $$FilasTableCreateCompanionBuilder,
      $$FilasTableUpdateCompanionBuilder,
      (FilaSync, BaseReferences<_$BaseLocal, $FilasTable, FilaSync>),
      FilaSync,
      PrefetchHooks Function()
    >;
typedef $$ColaTableCreateCompanionBuilder = ColaCompanion Function({
  required String id,
  required int secuencia,
  required String tipo,
  required String datos,
  Value<String> dependeDe,
  required DateTime creadoEn,
  Value<String> estado,
  Value<String?> error,
  Value<String?> entidadId,
  Value<int> intentos,
  Value<int> rowid,
});
typedef $$ColaTableUpdateCompanionBuilder = ColaCompanion Function({
  Value<String> id,
  Value<int> secuencia,
  Value<String> tipo,
  Value<String> datos,
  Value<String> dependeDe,
  Value<DateTime> creadoEn,
  Value<String> estado,
  Value<String?> error,
  Value<String?> entidadId,
  Value<int> intentos,
  Value<int> rowid,
});

class $$ColaTableFilterComposer extends Composer<_$BaseLocal, $ColaTable> {
  $$ColaTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get secuencia => $composableBuilder(
    column: $table.secuencia,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tipo => $composableBuilder(
    column: $table.tipo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get datos => $composableBuilder(
    column: $table.datos,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dependeDe => $composableBuilder(
    column: $table.dependeDe,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get creadoEn => $composableBuilder(
    column: $table.creadoEn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get estado => $composableBuilder(
    column: $table.estado,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get error => $composableBuilder(
    column: $table.error,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entidadId => $composableBuilder(
    column: $table.entidadId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get intentos => $composableBuilder(
    column: $table.intentos,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ColaTableOrderingComposer extends Composer<_$BaseLocal, $ColaTable> {
  $$ColaTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get secuencia => $composableBuilder(
    column: $table.secuencia,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tipo => $composableBuilder(
    column: $table.tipo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get datos => $composableBuilder(
    column: $table.datos,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dependeDe => $composableBuilder(
    column: $table.dependeDe,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get creadoEn => $composableBuilder(
    column: $table.creadoEn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get estado => $composableBuilder(
    column: $table.estado,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get error => $composableBuilder(
    column: $table.error,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entidadId => $composableBuilder(
    column: $table.entidadId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get intentos => $composableBuilder(
    column: $table.intentos,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ColaTableAnnotationComposer extends Composer<_$BaseLocal, $ColaTable> {
  $$ColaTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get secuencia =>
      $composableBuilder(column: $table.secuencia, builder: (column) => column);

  GeneratedColumn<String> get tipo =>
      $composableBuilder(column: $table.tipo, builder: (column) => column);

  GeneratedColumn<String> get datos =>
      $composableBuilder(column: $table.datos, builder: (column) => column);

  GeneratedColumn<String> get dependeDe =>
      $composableBuilder(column: $table.dependeDe, builder: (column) => column);

  GeneratedColumn<DateTime> get creadoEn =>
      $composableBuilder(column: $table.creadoEn, builder: (column) => column);

  GeneratedColumn<String> get estado =>
      $composableBuilder(column: $table.estado, builder: (column) => column);

  GeneratedColumn<String> get error =>
      $composableBuilder(column: $table.error, builder: (column) => column);

  GeneratedColumn<String> get entidadId =>
      $composableBuilder(column: $table.entidadId, builder: (column) => column);

  GeneratedColumn<int> get intentos =>
      $composableBuilder(column: $table.intentos, builder: (column) => column);
}

class $$ColaTableTableManager
    extends
        RootTableManager<
          _$BaseLocal,
          $ColaTable,
          OperacionLocal,
          $$ColaTableFilterComposer,
          $$ColaTableOrderingComposer,
          $$ColaTableAnnotationComposer,
          $$ColaTableCreateCompanionBuilder,
          $$ColaTableUpdateCompanionBuilder,
          (
            OperacionLocal,
            BaseReferences<_$BaseLocal, $ColaTable, OperacionLocal>,
          ),
          OperacionLocal,
          PrefetchHooks Function()
        > {
  $$ColaTableTableManager(_$BaseLocal db, $ColaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ColaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ColaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ColaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> secuencia = const Value.absent(),
                Value<String> tipo = const Value.absent(),
                Value<String> datos = const Value.absent(),
                Value<String> dependeDe = const Value.absent(),
                Value<DateTime> creadoEn = const Value.absent(),
                Value<String> estado = const Value.absent(),
                Value<String?> error = const Value.absent(),
                Value<String?> entidadId = const Value.absent(),
                Value<int> intentos = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ColaCompanion(
                id: id,
                secuencia: secuencia,
                tipo: tipo,
                datos: datos,
                dependeDe: dependeDe,
                creadoEn: creadoEn,
                estado: estado,
                error: error,
                entidadId: entidadId,
                intentos: intentos,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int secuencia,
                required String tipo,
                required String datos,
                Value<String> dependeDe = const Value.absent(),
                required DateTime creadoEn,
                Value<String> estado = const Value.absent(),
                Value<String?> error = const Value.absent(),
                Value<String?> entidadId = const Value.absent(),
                Value<int> intentos = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ColaCompanion.insert(
                id: id,
                secuencia: secuencia,
                tipo: tipo,
                datos: datos,
                dependeDe: dependeDe,
                creadoEn: creadoEn,
                estado: estado,
                error: error,
                entidadId: entidadId,
                intentos: intentos,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ColaTable, OperacionLocal>(table),
                  BaseReferences<_$BaseLocal, $ColaTable, OperacionLocal>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ColaTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseLocal,
      $ColaTable,
      OperacionLocal,
      $$ColaTableFilterComposer,
      $$ColaTableOrderingComposer,
      $$ColaTableAnnotationComposer,
      $$ColaTableCreateCompanionBuilder,
      $$ColaTableUpdateCompanionBuilder,
      (OperacionLocal, BaseReferences<_$BaseLocal, $ColaTable, OperacionLocal>),
      OperacionLocal,
      PrefetchHooks Function()
    >;
typedef $$AjustesTableCreateCompanionBuilder = AjustesCompanion Function({
  required String clave,
  required String valor,
  Value<int> rowid,
});
typedef $$AjustesTableUpdateCompanionBuilder = AjustesCompanion Function({
  Value<String> clave,
  Value<String> valor,
  Value<int> rowid,
});

class $$AjustesTableFilterComposer
    extends Composer<_$BaseLocal, $AjustesTable> {
  $$AjustesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get clave => $composableBuilder(
    column: $table.clave,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get valor => $composableBuilder(
    column: $table.valor,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AjustesTableOrderingComposer
    extends Composer<_$BaseLocal, $AjustesTable> {
  $$AjustesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get clave => $composableBuilder(
    column: $table.clave,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get valor => $composableBuilder(
    column: $table.valor,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AjustesTableAnnotationComposer
    extends Composer<_$BaseLocal, $AjustesTable> {
  $$AjustesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get clave =>
      $composableBuilder(column: $table.clave, builder: (column) => column);

  GeneratedColumn<String> get valor =>
      $composableBuilder(column: $table.valor, builder: (column) => column);
}

class $$AjustesTableTableManager
    extends
        RootTableManager<
          _$BaseLocal,
          $AjustesTable,
          Ajuste,
          $$AjustesTableFilterComposer,
          $$AjustesTableOrderingComposer,
          $$AjustesTableAnnotationComposer,
          $$AjustesTableCreateCompanionBuilder,
          $$AjustesTableUpdateCompanionBuilder,
          (Ajuste, BaseReferences<_$BaseLocal, $AjustesTable, Ajuste>),
          Ajuste,
          PrefetchHooks Function()
        > {
  $$AjustesTableTableManager(_$BaseLocal db, $AjustesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AjustesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AjustesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AjustesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> clave = const Value.absent(),
            Value<String> valor = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => AjustesCompanion(clave: clave, valor: valor, rowid: rowid),
          createCompanionCallback:
              ({
                required String clave,
                required String valor,
                Value<int> rowid = const Value.absent(),
              }) => AjustesCompanion.insert(
                clave: clave,
                valor: valor,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AjustesTable, Ajuste>(table),
                  BaseReferences<_$BaseLocal, $AjustesTable, Ajuste>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AjustesTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseLocal,
      $AjustesTable,
      Ajuste,
      $$AjustesTableFilterComposer,
      $$AjustesTableOrderingComposer,
      $$AjustesTableAnnotationComposer,
      $$AjustesTableCreateCompanionBuilder,
      $$AjustesTableUpdateCompanionBuilder,
      (Ajuste, BaseReferences<_$BaseLocal, $AjustesTable, Ajuste>),
      Ajuste,
      PrefetchHooks Function()
    >;
typedef $$CatalogoTableCreateCompanionBuilder = CatalogoCompanion Function({
  required String varianteId,
  required String nombre,
  Value<String?> nombreCorto,
  Value<String?> categoriaId,
  Value<String?> imagenUrl,
  Value<String?> codigo,
  Value<String> codigos,
  required int precio,
  Value<String?> skuId,
  Value<double> factor,
  Value<double?> stockSku,
  required String busqueda,
  Value<int> rowid,
});
typedef $$CatalogoTableUpdateCompanionBuilder = CatalogoCompanion Function({
  Value<String> varianteId,
  Value<String> nombre,
  Value<String?> nombreCorto,
  Value<String?> categoriaId,
  Value<String?> imagenUrl,
  Value<String?> codigo,
  Value<String> codigos,
  Value<int> precio,
  Value<String?> skuId,
  Value<double> factor,
  Value<double?> stockSku,
  Value<String> busqueda,
  Value<int> rowid,
});

class $$CatalogoTableFilterComposer
    extends Composer<_$BaseLocal, $CatalogoTable> {
  $$CatalogoTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get varianteId => $composableBuilder(
    column: $table.varianteId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nombre => $composableBuilder(
    column: $table.nombre,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nombreCorto => $composableBuilder(
    column: $table.nombreCorto,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get categoriaId => $composableBuilder(
    column: $table.categoriaId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get imagenUrl => $composableBuilder(
    column: $table.imagenUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get codigo => $composableBuilder(
    column: $table.codigo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get codigos => $composableBuilder(
    column: $table.codigos,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get precio => $composableBuilder(
    column: $table.precio,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get skuId => $composableBuilder(
    column: $table.skuId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get factor => $composableBuilder(
    column: $table.factor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get stockSku => $composableBuilder(
    column: $table.stockSku,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get busqueda => $composableBuilder(
    column: $table.busqueda,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CatalogoTableOrderingComposer
    extends Composer<_$BaseLocal, $CatalogoTable> {
  $$CatalogoTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get varianteId => $composableBuilder(
    column: $table.varianteId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nombre => $composableBuilder(
    column: $table.nombre,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nombreCorto => $composableBuilder(
    column: $table.nombreCorto,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get categoriaId => $composableBuilder(
    column: $table.categoriaId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get imagenUrl => $composableBuilder(
    column: $table.imagenUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get codigo => $composableBuilder(
    column: $table.codigo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get codigos => $composableBuilder(
    column: $table.codigos,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get precio => $composableBuilder(
    column: $table.precio,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get skuId => $composableBuilder(
    column: $table.skuId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get factor => $composableBuilder(
    column: $table.factor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get stockSku => $composableBuilder(
    column: $table.stockSku,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get busqueda => $composableBuilder(
    column: $table.busqueda,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CatalogoTableAnnotationComposer
    extends Composer<_$BaseLocal, $CatalogoTable> {
  $$CatalogoTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get varianteId => $composableBuilder(
    column: $table.varianteId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get nombre =>
      $composableBuilder(column: $table.nombre, builder: (column) => column);

  GeneratedColumn<String> get nombreCorto => $composableBuilder(
    column: $table.nombreCorto,
    builder: (column) => column,
  );

  GeneratedColumn<String> get categoriaId => $composableBuilder(
    column: $table.categoriaId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get imagenUrl =>
      $composableBuilder(column: $table.imagenUrl, builder: (column) => column);

  GeneratedColumn<String> get codigo =>
      $composableBuilder(column: $table.codigo, builder: (column) => column);

  GeneratedColumn<String> get codigos =>
      $composableBuilder(column: $table.codigos, builder: (column) => column);

  GeneratedColumn<int> get precio =>
      $composableBuilder(column: $table.precio, builder: (column) => column);

  GeneratedColumn<String> get skuId =>
      $composableBuilder(column: $table.skuId, builder: (column) => column);

  GeneratedColumn<double> get factor =>
      $composableBuilder(column: $table.factor, builder: (column) => column);

  GeneratedColumn<double> get stockSku =>
      $composableBuilder(column: $table.stockSku, builder: (column) => column);

  GeneratedColumn<String> get busqueda =>
      $composableBuilder(column: $table.busqueda, builder: (column) => column);
}

class $$CatalogoTableTableManager
    extends
        RootTableManager<
          _$BaseLocal,
          $CatalogoTable,
          ItemCatalogo,
          $$CatalogoTableFilterComposer,
          $$CatalogoTableOrderingComposer,
          $$CatalogoTableAnnotationComposer,
          $$CatalogoTableCreateCompanionBuilder,
          $$CatalogoTableUpdateCompanionBuilder,
          (
            ItemCatalogo,
            BaseReferences<_$BaseLocal, $CatalogoTable, ItemCatalogo>,
          ),
          ItemCatalogo,
          PrefetchHooks Function()
        > {
  $$CatalogoTableTableManager(_$BaseLocal db, $CatalogoTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CatalogoTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CatalogoTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CatalogoTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> varianteId = const Value.absent(),
                Value<String> nombre = const Value.absent(),
                Value<String?> nombreCorto = const Value.absent(),
                Value<String?> categoriaId = const Value.absent(),
                Value<String?> imagenUrl = const Value.absent(),
                Value<String?> codigo = const Value.absent(),
                Value<String> codigos = const Value.absent(),
                Value<int> precio = const Value.absent(),
                Value<String?> skuId = const Value.absent(),
                Value<double> factor = const Value.absent(),
                Value<double?> stockSku = const Value.absent(),
                Value<String> busqueda = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CatalogoCompanion(
                varianteId: varianteId,
                nombre: nombre,
                nombreCorto: nombreCorto,
                categoriaId: categoriaId,
                imagenUrl: imagenUrl,
                codigo: codigo,
                codigos: codigos,
                precio: precio,
                skuId: skuId,
                factor: factor,
                stockSku: stockSku,
                busqueda: busqueda,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String varianteId,
                required String nombre,
                Value<String?> nombreCorto = const Value.absent(),
                Value<String?> categoriaId = const Value.absent(),
                Value<String?> imagenUrl = const Value.absent(),
                Value<String?> codigo = const Value.absent(),
                Value<String> codigos = const Value.absent(),
                required int precio,
                Value<String?> skuId = const Value.absent(),
                Value<double> factor = const Value.absent(),
                Value<double?> stockSku = const Value.absent(),
                required String busqueda,
                Value<int> rowid = const Value.absent(),
              }) => CatalogoCompanion.insert(
                varianteId: varianteId,
                nombre: nombre,
                nombreCorto: nombreCorto,
                categoriaId: categoriaId,
                imagenUrl: imagenUrl,
                codigo: codigo,
                codigos: codigos,
                precio: precio,
                skuId: skuId,
                factor: factor,
                stockSku: stockSku,
                busqueda: busqueda,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CatalogoTable, ItemCatalogo>(table),
                  BaseReferences<_$BaseLocal, $CatalogoTable, ItemCatalogo>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CatalogoTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseLocal,
      $CatalogoTable,
      ItemCatalogo,
      $$CatalogoTableFilterComposer,
      $$CatalogoTableOrderingComposer,
      $$CatalogoTableAnnotationComposer,
      $$CatalogoTableCreateCompanionBuilder,
      $$CatalogoTableUpdateCompanionBuilder,
      (ItemCatalogo, BaseReferences<_$BaseLocal, $CatalogoTable, ItemCatalogo>),
      ItemCatalogo,
      PrefetchHooks Function()
    >;
typedef $$VentasLocalesTableCreateCompanionBuilder =
    VentasLocalesCompanion Function({
      required String id,
      required String numero,
      required int total,
      Value<String?> turnoId,
      required String pagos,
      required DateTime fecha,
      required bool offline,
      required String estado,
      Value<int> rowid,
    });
typedef $$VentasLocalesTableUpdateCompanionBuilder =
    VentasLocalesCompanion Function({
      Value<String> id,
      Value<String> numero,
      Value<int> total,
      Value<String?> turnoId,
      Value<String> pagos,
      Value<DateTime> fecha,
      Value<bool> offline,
      Value<String> estado,
      Value<int> rowid,
    });

class $$VentasLocalesTableFilterComposer
    extends Composer<_$BaseLocal, $VentasLocalesTable> {
  $$VentasLocalesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get numero => $composableBuilder(
    column: $table.numero,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get total => $composableBuilder(
    column: $table.total,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get turnoId => $composableBuilder(
    column: $table.turnoId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pagos => $composableBuilder(
    column: $table.pagos,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get fecha => $composableBuilder(
    column: $table.fecha,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get offline => $composableBuilder(
    column: $table.offline,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get estado => $composableBuilder(
    column: $table.estado,
    builder: (column) => ColumnFilters(column),
  );
}

class $$VentasLocalesTableOrderingComposer
    extends Composer<_$BaseLocal, $VentasLocalesTable> {
  $$VentasLocalesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get numero => $composableBuilder(
    column: $table.numero,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get total => $composableBuilder(
    column: $table.total,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get turnoId => $composableBuilder(
    column: $table.turnoId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pagos => $composableBuilder(
    column: $table.pagos,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get fecha => $composableBuilder(
    column: $table.fecha,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get offline => $composableBuilder(
    column: $table.offline,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get estado => $composableBuilder(
    column: $table.estado,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$VentasLocalesTableAnnotationComposer
    extends Composer<_$BaseLocal, $VentasLocalesTable> {
  $$VentasLocalesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get numero =>
      $composableBuilder(column: $table.numero, builder: (column) => column);

  GeneratedColumn<int> get total =>
      $composableBuilder(column: $table.total, builder: (column) => column);

  GeneratedColumn<String> get turnoId =>
      $composableBuilder(column: $table.turnoId, builder: (column) => column);

  GeneratedColumn<String> get pagos =>
      $composableBuilder(column: $table.pagos, builder: (column) => column);

  GeneratedColumn<DateTime> get fecha =>
      $composableBuilder(column: $table.fecha, builder: (column) => column);

  GeneratedColumn<bool> get offline =>
      $composableBuilder(column: $table.offline, builder: (column) => column);

  GeneratedColumn<String> get estado =>
      $composableBuilder(column: $table.estado, builder: (column) => column);
}

class $$VentasLocalesTableTableManager
    extends
        RootTableManager<
          _$BaseLocal,
          $VentasLocalesTable,
          VentaLocal,
          $$VentasLocalesTableFilterComposer,
          $$VentasLocalesTableOrderingComposer,
          $$VentasLocalesTableAnnotationComposer,
          $$VentasLocalesTableCreateCompanionBuilder,
          $$VentasLocalesTableUpdateCompanionBuilder,
          (
            VentaLocal,
            BaseReferences<_$BaseLocal, $VentasLocalesTable, VentaLocal>,
          ),
          VentaLocal,
          PrefetchHooks Function()
        > {
  $$VentasLocalesTableTableManager(_$BaseLocal db, $VentasLocalesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$VentasLocalesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$VentasLocalesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$VentasLocalesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> numero = const Value.absent(),
                Value<int> total = const Value.absent(),
                Value<String?> turnoId = const Value.absent(),
                Value<String> pagos = const Value.absent(),
                Value<DateTime> fecha = const Value.absent(),
                Value<bool> offline = const Value.absent(),
                Value<String> estado = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => VentasLocalesCompanion(
                id: id,
                numero: numero,
                total: total,
                turnoId: turnoId,
                pagos: pagos,
                fecha: fecha,
                offline: offline,
                estado: estado,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String numero,
                required int total,
                Value<String?> turnoId = const Value.absent(),
                required String pagos,
                required DateTime fecha,
                required bool offline,
                required String estado,
                Value<int> rowid = const Value.absent(),
              }) => VentasLocalesCompanion.insert(
                id: id,
                numero: numero,
                total: total,
                turnoId: turnoId,
                pagos: pagos,
                fecha: fecha,
                offline: offline,
                estado: estado,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$VentasLocalesTable, VentaLocal>(table),
                  BaseReferences<_$BaseLocal, $VentasLocalesTable, VentaLocal>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$VentasLocalesTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseLocal,
      $VentasLocalesTable,
      VentaLocal,
      $$VentasLocalesTableFilterComposer,
      $$VentasLocalesTableOrderingComposer,
      $$VentasLocalesTableAnnotationComposer,
      $$VentasLocalesTableCreateCompanionBuilder,
      $$VentasLocalesTableUpdateCompanionBuilder,
      (
        VentaLocal,
        BaseReferences<_$BaseLocal, $VentasLocalesTable, VentaLocal>,
      ),
      VentaLocal,
      PrefetchHooks Function()
    >;

class $BaseLocalManager {
  final _$BaseLocal _db;
  $BaseLocalManager(this._db);
  $$FilasTableTableManager get filas =>
      $$FilasTableTableManager(_db, _db.filas);
  $$ColaTableTableManager get cola => $$ColaTableTableManager(_db, _db.cola);
  $$AjustesTableTableManager get ajustes =>
      $$AjustesTableTableManager(_db, _db.ajustes);
  $$CatalogoTableTableManager get catalogo =>
      $$CatalogoTableTableManager(_db, _db.catalogo);
  $$VentasLocalesTableTableManager get ventasLocales =>
      $$VentasLocalesTableTableManager(_db, _db.ventasLocales);
}
