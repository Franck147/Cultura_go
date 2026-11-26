-- =============================================================================
-- Cultura Fit · 011 · Sincronización offline-first y auditoría
--
-- PULL (servidor -> POS): cada tabla sincronizable tiene `version_sync` (reloj
-- lógico global). El POS pide `WHERE empresa_id = $1 AND version_sync > $cursor`
-- tabla por tabla, más `sync_eliminaciones` para los borrados físicos.
--
-- PUSH (POS -> servidor): el POS envía lotes de operaciones con UUID propio.
-- `sync_operaciones.id` es la llave de idempotencia: reenviar no duplica.
-- =============================================================================

CREATE TABLE sync_eliminaciones (
    id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    empresa_id   uuid NOT NULL,
    tabla        text NOT NULL,
    registro_id  uuid NOT NULL,
    version_sync bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    eliminado_en timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ix_sync_eliminaciones ON sync_eliminaciones (empresa_id, version_sync);

CREATE TABLE sync_lotes (
    id                uuid PRIMARY KEY,
    empresa_id        uuid NOT NULL REFERENCES empresas (id),
    dispositivo_id    uuid NOT NULL REFERENCES dispositivos (id),
    usuario_id        uuid REFERENCES usuarios (id),
    estado            varchar(24) NOT NULL DEFAULT 'RECIBIDO'
        CHECK (estado IN ('RECIBIDO', 'PROCESADO', 'PROCESADO_CON_ERRORES', 'FALLIDO')),
    total_operaciones integer NOT NULL DEFAULT 0,
    aplicadas         integer NOT NULL DEFAULT 0,
    rechazadas        integer NOT NULL DEFAULT 0,
    recibido_en       timestamptz NOT NULL DEFAULT now(),
    procesado_en      timestamptz
);
CREATE INDEX ix_sync_lotes_dispositivo ON sync_lotes (dispositivo_id, recibido_en DESC);

CREATE TABLE sync_operaciones (
    id                     uuid PRIMARY KEY,
    lote_id                uuid NOT NULL REFERENCES sync_lotes (id),
    empresa_id             uuid NOT NULL REFERENCES empresas (id),
    dispositivo_id         uuid NOT NULL REFERENCES dispositivos (id),
    secuencia_local        bigint NOT NULL,
    entidad                varchar(20) NOT NULL
        CHECK (entidad IN ('VENTA', 'DEVOLUCION', 'MOVIMIENTO_CAJA', 'CLIENTE', 'JORNADA', 'TURNO_CAJA')),
    entidad_id             uuid NOT NULL,
    operacion              varchar(10) NOT NULL CHECK (operacion IN ('CREAR', 'ACTUALIZAR', 'ANULAR', 'CERRAR')),
    payload                jsonb NOT NULL,
    estado                 varchar(10) NOT NULL DEFAULT 'PENDIENTE'
        CHECK (estado IN ('PENDIENTE', 'APLICADA', 'RECHAZADA', 'CONFLICTO')),
    error_codigo           varchar(10),
    error_mensaje          text,
    creado_en_dispositivo  timestamptz NOT NULL,
    recibido_en            timestamptz NOT NULL DEFAULT now(),
    aplicado_en            timestamptz
);
CREATE INDEX ix_sync_operaciones_lote ON sync_operaciones (lote_id, secuencia_local);
CREATE INDEX ix_sync_operaciones_entidad ON sync_operaciones (entidad, entidad_id);
CREATE INDEX ix_sync_operaciones_pendientes ON sync_operaciones (dispositivo_id, secuencia_local)
    WHERE estado IN ('PENDIENTE', 'CONFLICTO');

-- -----------------------------------------------------------------------------
-- Auditoría genérica (quién cambió qué y cuándo). Solo guarda columnas cambiadas.
-- -----------------------------------------------------------------------------
CREATE TABLE auditoria (
    id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    empresa_id      uuid,
    usuario_id      uuid,
    tabla           text NOT NULL,
    registro_id     uuid,
    accion          char(1) NOT NULL CHECK (accion IN ('I', 'U', 'D')),
    cambios_antes   jsonb,
    cambios_despues jsonb,
    ip              inet,
    created_at      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ix_auditoria_registro ON auditoria (tabla, registro_id);
CREATE INDEX ix_auditoria_empresa_fecha ON auditoria (empresa_id, created_at DESC);
CREATE INDEX ix_auditoria_usuario_fecha ON auditoria (usuario_id, created_at DESC) WHERE usuario_id IS NOT NULL;

CREATE TRIGGER trg_auditoria_inmutable
    BEFORE UPDATE OR DELETE ON auditoria
    FOR EACH ROW EXECUTE FUNCTION tg_inmutable();

CREATE OR REPLACE FUNCTION tg_auditar() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    c_excluir CONSTANT text[] := ARRAY[
        'password_hash', 'pin_hash', 'credenciales_cifradas', 'refresh_token_hash',
        'updated_at', 'version_sync', 'ultimo_acceso_en', 'ultimo_movimiento_en'];
    v_old     jsonb;
    v_new     jsonb;
    v_antes   jsonb;
    v_despues jsonb;
    v_fila    jsonb;
BEGIN
    IF TG_OP <> 'INSERT' THEN v_old := to_jsonb(OLD) - c_excluir; END IF;
    IF TG_OP <> 'DELETE' THEN v_new := to_jsonb(NEW) - c_excluir; END IF;

    IF TG_OP = 'UPDATE' THEN
        SELECT jsonb_object_agg(n.key, v_old -> n.key), jsonb_object_agg(n.key, n.value)
          INTO v_antes, v_despues
          FROM jsonb_each(v_new) n
         WHERE n.value IS DISTINCT FROM v_old -> n.key;
        IF v_despues IS NULL THEN
            RETURN NULL;
        END IF;
    ELSE
        v_antes := v_old;
        v_despues := v_new;
    END IF;

    v_fila := coalesce(v_new, v_old);

    INSERT INTO auditoria (empresa_id, usuario_id, tabla, registro_id, accion, cambios_antes, cambios_despues, ip)
    VALUES (CASE WHEN TG_TABLE_NAME = 'empresas' THEN (v_fila ->> 'id')::uuid ELSE (v_fila ->> 'empresa_id')::uuid END,
            fn_ctx_usuario(),
            TG_TABLE_NAME,
            (v_fila ->> 'id')::uuid,
            left(TG_OP, 1),
            v_antes,
            v_despues,
            fn_ctx_ip());
    RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION tg_sync_tombstone() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO sync_eliminaciones (empresa_id, tabla, registro_id)
    VALUES (OLD.empresa_id, TG_TABLE_NAME, OLD.id);
    RETURN NULL;
END;
$$;

-- -----------------------------------------------------------------------------
-- Conexión de triggers transversales
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    t text;
    tablas_sync CONSTANT text[] := ARRAY[
        'empresa_configuracion', 'sucursales', 'roles', 'rol_permisos', 'empleados', 'empleado_sucursales',
        'cajas', 'impresoras', 'cuentas_cobro', 'metodos_pago', 'sucursal_metodos_pago', 'series',
        'categorias', 'marcas', 'atributos', 'atributo_valores', 'skus', 'productos', 'producto_variantes',
        'variante_valores', 'codigos_barra', 'producto_imagenes', 'combo_componentes',
        'variante_precios_sucursal', 'clientes', 'conceptos_caja', 'stock'];
    tablas_updated_at CONSTANT text[] := ARRAY[
        'empresas', 'suscripciones', 'empresa_integraciones', 'usuarios', 'planes', 'dispositivos',
        'proveedores', 'lotes', 'jornadas', 'turnos_caja', 'ventas', 'devoluciones', 'compras',
        'stock_lotes', 'transferencias', 'transferencia_detalles', 'ajustes_inventario',
        'movimientos_caja', 'comprobantes_electronicos', 'sunat_resumenes', 'envios_whatsapp'];
    tablas_auditoria_total CONSTANT text[] := ARRAY[
        'empresas', 'empresa_configuracion', 'empresa_integraciones', 'suscripciones', 'sucursales', 'usuarios',
        'roles', 'rol_permisos', 'empleados', 'empleado_sucursales', 'cajas', 'cuentas_cobro', 'metodos_pago',
        'sucursal_metodos_pago', 'skus', 'productos', 'producto_variantes', 'variante_precios_sucursal',
        'clientes', 'proveedores'];
    tablas_auditoria_cambios CONSTANT text[] := ARRAY[
        'ventas', 'devoluciones', 'compras', 'transferencias', 'ajustes_inventario',
        'movimientos_caja', 'turnos_caja', 'jornadas'];
BEGIN
    FOREACH t IN ARRAY tablas_sync LOOP
        EXECUTE format('CREATE TRIGGER trg_%1$s_version_sync BEFORE UPDATE ON %1$I
                        FOR EACH ROW EXECUTE FUNCTION tg_version_sync()', t);
        EXECUTE format('CREATE TRIGGER trg_%1$s_tombstone AFTER DELETE ON %1$I
                        FOR EACH ROW EXECUTE FUNCTION tg_sync_tombstone()', t);
        EXECUTE format('CREATE INDEX ix_%1$s_sync ON %1$I (empresa_id, version_sync)', t);
    END LOOP;

    FOREACH t IN ARRAY tablas_updated_at LOOP
        EXECUTE format('CREATE TRIGGER trg_%1$s_updated_at BEFORE UPDATE ON %1$I
                        FOR EACH ROW EXECUTE FUNCTION tg_set_updated_at()', t);
    END LOOP;

    FOREACH t IN ARRAY tablas_auditoria_total LOOP
        EXECUTE format('CREATE TRIGGER trg_%1$s_auditoria AFTER INSERT OR UPDATE OR DELETE ON %1$I
                        FOR EACH ROW EXECUTE FUNCTION tg_auditar()', t);
    END LOOP;

    FOREACH t IN ARRAY tablas_auditoria_cambios LOOP
        EXECUTE format('CREATE TRIGGER trg_%1$s_auditoria AFTER UPDATE OR DELETE ON %1$I
                        FOR EACH ROW EXECUTE FUNCTION tg_auditar()', t);
    END LOOP;
END;
$$;

-- Columnas que se cambian en cada venta no se auditan (correlativo, saldos)
CREATE TRIGGER trg_series_auditoria
    AFTER INSERT OR DELETE OR UPDATE OF serie, tipo_comprobante, sucursal_id, caja_id, activo ON series
    FOR EACH ROW EXECUTE FUNCTION tg_auditar();

CREATE TRIGGER trg_stock_auditoria
    AFTER UPDATE OF stock_minimo, stock_maximo, ubicacion ON stock
    FOR EACH ROW EXECUTE FUNCTION tg_auditar();
