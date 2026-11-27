-- =============================================================================
-- Cultura Fit · 016 · Cotizaciones, cuentas por pagar, recuperación/invitaciones,
-- devolución sobre crédito y limitador distribuido
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Devoluciones sobre ventas al crédito: ajustan saldo_pendiente y estado_pago
-- -----------------------------------------------------------------------------
ALTER TABLE ventas
    ADD COLUMN monto_devuelto          numeric(14, 2) NOT NULL DEFAULT 0 CHECK (monto_devuelto >= 0),
    ADD COLUMN monto_reembolsado_total numeric(14, 2) NOT NULL DEFAULT 0 CHECK (monto_reembolsado_total >= 0);

CREATE OR REPLACE FUNCTION tg_ventas_proteger() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_cambios text[];
    c_editables CONSTANT text[] := ARRAY[
        'estado', 'confirmada_en', 'anulada_en', 'anulada_por', 'motivo_anulacion',
        'total_pagado', 'vuelto', 'monto_devuelto', 'monto_reembolsado_total',
        'saldo_pendiente', 'estado_pago', 'observaciones', 'sincronizado_en', 'updated_at'];
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF OLD.estado <> 'BORRADOR' THEN
            RAISE EXCEPTION 'Solo se pueden eliminar ventas en BORRADOR (venta %)', OLD.id USING ERRCODE = 'CF001';
        END IF;
        RETURN OLD;
    END IF;

    IF OLD.estado = 'BORRADOR' THEN
        RETURN NEW;
    END IF;

    IF NEW.estado NOT IN (OLD.estado, 'ANULADA') THEN
        RAISE EXCEPTION 'Transición de estado inválida: % -> %', OLD.estado, NEW.estado USING ERRCODE = 'CF001';
    END IF;

    SELECT array_agg(n.key) INTO v_cambios
      FROM jsonb_each(to_jsonb(NEW)) n
     WHERE n.value IS DISTINCT FROM (to_jsonb(OLD) -> n.key)
       AND n.key <> ALL (c_editables);

    IF v_cambios IS NOT NULL THEN
        RAISE EXCEPTION 'La venta % ya fue emitida; no se puede modificar: %', OLD.id, v_cambios
            USING ERRCODE = 'CF001', HINT = 'Use una devolución o anulación.';
    END IF;
    RETURN NEW;
END;
$$;

DROP VIEW IF EXISTS v_ventas_diarias;
DROP VIEW IF EXISTS v_clientes_metricas;
DROP INDEX IF EXISTS ix_ventas_deuda;

ALTER TABLE ventas
    DROP COLUMN saldo_pendiente,
    DROP COLUMN estado_pago;

ALTER TABLE ventas
    ADD COLUMN saldo_pendiente numeric(14, 2) GENERATED ALWAYS AS (
        greatest(total - total_pagado - greatest(monto_devuelto - monto_reembolsado_total, 0), 0)
    ) STORED,
    ADD COLUMN estado_pago varchar(10) GENERATED ALWAYS AS (
        CASE WHEN total_pagado + greatest(monto_devuelto - monto_reembolsado_total, 0) >= total THEN 'PAGADO'
             WHEN total_pagado > 0 OR greatest(monto_devuelto - monto_reembolsado_total, 0) > 0 THEN 'PARCIAL'
             ELSE 'PENDIENTE' END
    ) STORED;

CREATE INDEX ix_ventas_deuda ON ventas (empresa_id, cliente_id) WHERE saldo_pendiente > 0 AND estado = 'COMPLETADA';

CREATE OR REPLACE VIEW v_ventas_diarias AS
WITH ve AS (
    SELECT empresa_id, sucursal_id, fecha_negocio,
           count(*) FILTER (WHERE estado = 'COMPLETADA')                          AS cantidad_ventas,
           coalesce(sum(total) FILTER (WHERE estado = 'COMPLETADA'), 0)            AS total_ventas,
           count(*) FILTER (WHERE estado = 'ANULADA')                              AS ventas_anuladas,
           coalesce(sum(saldo_pendiente) FILTER (WHERE estado = 'COMPLETADA'), 0)  AS total_credito
      FROM ventas
     WHERE estado <> 'BORRADOR'
     GROUP BY empresa_id, sucursal_id, fecha_negocio
), de AS (
    SELECT empresa_id, sucursal_id, fecha_negocio, sum(total) AS devoluciones
      FROM devoluciones
     WHERE estado = 'REGISTRADA' AND tipo <> 'ANULACION'
     GROUP BY empresa_id, sucursal_id, fecha_negocio
)
SELECT ve.empresa_id, ve.sucursal_id, ve.fecha_negocio, ve.cantidad_ventas, ve.total_ventas,
       coalesce(de.devoluciones, 0)                   AS devoluciones,
       ve.total_ventas - coalesce(de.devoluciones, 0) AS ventas_netas,
       CASE WHEN ve.cantidad_ventas > 0 THEN round(ve.total_ventas / ve.cantidad_ventas, 2) ELSE 0 END AS ticket_promedio,
       ve.ventas_anuladas, ve.total_credito
  FROM ve
  LEFT JOIN de USING (empresa_id, sucursal_id, fecha_negocio);

CREATE OR REPLACE VIEW v_clientes_metricas AS
SELECT c.id AS cliente_id, c.empresa_id, c.tipo_documento, c.numero_documento, c.nombre_razon_social,
       c.telefono, c.created_at,
       count(v.id)                         AS compras,
       coalesce(sum(v.total), 0)           AS total_comprado,
       max(v.fecha_emision)                AS ultima_compra,
       coalesce(sum(v.saldo_pendiente), 0) AS deuda,
       count(v.id) >= 2                    AS es_recurrente
  FROM clientes c
  LEFT JOIN ventas v ON v.cliente_id = c.id AND v.estado = 'COMPLETADA'
 WHERE c.deleted_at IS NULL
 GROUP BY c.id;

CREATE OR REPLACE FUNCTION tg_devoluciones_actualizar_venta() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_venta_id uuid := coalesce(NEW.venta_id, OLD.venta_id);
BEGIN
    UPDATE ventas v
       SET monto_devuelto          = d.devuelto,
           monto_reembolsado_total = d.reembolsado
      FROM (SELECT coalesce(sum(total), 0)             AS devuelto,
                   coalesce(sum(monto_reembolsado), 0) AS reembolsado
              FROM devoluciones
             WHERE venta_id = v_venta_id
               AND estado = 'REGISTRADA'
               AND tipo <> 'ANULACION') d
     WHERE v.id = v_venta_id
       AND (v.monto_devuelto, v.monto_reembolsado_total) IS DISTINCT FROM (d.devuelto, d.reembolsado);
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_devoluciones_actualizar_venta
    AFTER INSERT OR UPDATE OR DELETE ON devoluciones
    FOR EACH ROW EXECUTE FUNCTION tg_devoluciones_actualizar_venta();

-- -----------------------------------------------------------------------------
-- 2. Cotizaciones
-- -----------------------------------------------------------------------------
CREATE TABLE cotizacion_secuencias (
    empresa_id uuid PRIMARY KEY REFERENCES empresas (id) ON DELETE CASCADE,
    ultimo     integer NOT NULL DEFAULT 0 CHECK (ultimo >= 0)
);

CREATE OR REPLACE FUNCTION fn_siguiente_numero_cotizacion(p_empresa_id uuid) RETURNS varchar(20)
LANGUAGE plpgsql AS $$
DECLARE
    v_n integer;
BEGIN
    INSERT INTO cotizacion_secuencias (empresa_id, ultimo)
    VALUES (p_empresa_id, 1)
    ON CONFLICT (empresa_id) DO UPDATE
       SET ultimo = cotizacion_secuencias.ultimo + 1
    RETURNING ultimo INTO v_n;
    RETURN 'COT-' || lpad(v_n::text, 6, '0');
END;
$$;

CREATE TABLE cotizaciones (
    id                       uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id               uuid NOT NULL REFERENCES empresas (id),
    sucursal_id              uuid NOT NULL REFERENCES sucursales (id),
    usuario_id               uuid NOT NULL REFERENCES usuarios (id),
    vendedor_id              uuid REFERENCES usuarios (id),
    cliente_id               uuid REFERENCES clientes (id),
    cliente_tipo_documento   varchar(1) REFERENCES tipos_documento_identidad (codigo),
    cliente_numero_documento varchar(15),
    cliente_nombre           text,
    cliente_telefono         varchar(20),
    numero                   varchar(20) NOT NULL,
    fecha_emision            timestamptz NOT NULL DEFAULT now(),
    fecha_vencimiento        date,
    moneda                   char(3) NOT NULL DEFAULT 'PEN',
    subtotal                 numeric(14, 2) NOT NULL DEFAULT 0 CHECK (subtotal >= 0),
    descuento_items          numeric(14, 2) NOT NULL DEFAULT 0 CHECK (descuento_items >= 0),
    descuento_global         numeric(14, 2) NOT NULL DEFAULT 0 CHECK (descuento_global >= 0),
    total                    numeric(14, 2) NOT NULL DEFAULT 0 CHECK (total >= 0),
    estado                   varchar(15) NOT NULL DEFAULT 'ENVIADA'
        CHECK (estado IN ('BORRADOR', 'ENVIADA', 'ACEPTADA', 'RECHAZADA', 'CONVERTIDA', 'VENCIDA', 'ANULADA')),
    venta_id                 uuid REFERENCES ventas (id),
    observaciones            text,
    terminos                 text,
    created_at               timestamptz NOT NULL DEFAULT now(),
    updated_at               timestamptz NOT NULL DEFAULT now(),
    UNIQUE (empresa_id, numero)
);
CREATE INDEX ix_cotizaciones_sucursal_fecha ON cotizaciones (sucursal_id, fecha_emision DESC, id DESC);
CREATE INDEX ix_cotizaciones_empresa_estado ON cotizaciones (empresa_id, estado);

CREATE TABLE cotizacion_detalles (
    id              uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id      uuid NOT NULL REFERENCES empresas (id),
    cotizacion_id   uuid NOT NULL REFERENCES cotizaciones (id) ON DELETE CASCADE,
    item            smallint NOT NULL CHECK (item > 0),
    variante_id     uuid REFERENCES producto_variantes (id),
    producto_id     uuid REFERENCES productos (id),
    codigo          varchar(40),
    descripcion     text NOT NULL,
    unidad_medida   varchar(3) NOT NULL DEFAULT 'UND' REFERENCES unidades_medida (codigo),
    cantidad        numeric(14, 3) NOT NULL CHECK (cantidad > 0),
    precio_unitario numeric(12, 4) NOT NULL CHECK (precio_unitario >= 0),
    descuento       numeric(12, 2) NOT NULL DEFAULT 0 CHECK (descuento >= 0),
    total           numeric(14, 2) NOT NULL CHECK (total >= 0),
    created_at      timestamptz NOT NULL DEFAULT now(),
    UNIQUE (cotizacion_id, item)
);
CREATE INDEX ix_cotizacion_detalles_cot ON cotizacion_detalles (cotizacion_id);

CREATE TRIGGER trg_cotizaciones_updated_at
    BEFORE UPDATE ON cotizaciones
    FOR EACH ROW EXECUTE FUNCTION tg_set_updated_at();

-- -----------------------------------------------------------------------------
-- 3. Cuentas por pagar a proveedores (CxP)
-- -----------------------------------------------------------------------------
CREATE TABLE cuentas_por_pagar (
    id                   uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id           uuid NOT NULL REFERENCES empresas (id),
    sucursal_id          uuid NOT NULL REFERENCES sucursales (id),
    proveedor_id         uuid NOT NULL REFERENCES proveedores (id),
    compra_id            uuid REFERENCES compras (id),
    documento_referencia varchar(40),
    concepto             text NOT NULL,
    fecha_emision        date NOT NULL DEFAULT current_date,
    fecha_vencimiento    date,
    moneda               char(3) NOT NULL DEFAULT 'PEN',
    monto_total          numeric(14, 2) NOT NULL CHECK (monto_total > 0),
    monto_pagado         numeric(14, 2) NOT NULL DEFAULT 0 CHECK (monto_pagado >= 0),
    saldo_pendiente      numeric(14, 2) GENERATED ALWAYS AS (greatest(monto_total - monto_pagado, 0)) STORED,
    estado               varchar(12) NOT NULL DEFAULT 'PENDIENTE'
        CHECK (estado IN ('PENDIENTE', 'PARCIAL', 'PAGADA', 'ANULADA')),
    observaciones        text,
    usuario_id           uuid NOT NULL REFERENCES usuarios (id),
    anulada_en           timestamptz,
    anulada_por          uuid REFERENCES usuarios (id),
    motivo_anulacion     text,
    created_at           timestamptz NOT NULL DEFAULT now(),
    updated_at           timestamptz NOT NULL DEFAULT now(),
    CHECK ((estado = 'ANULADA') = (anulada_en IS NOT NULL)),
    CHECK (fecha_vencimiento IS NULL OR fecha_vencimiento >= fecha_emision)
);
CREATE INDEX ix_cxp_vencimiento ON cuentas_por_pagar (empresa_id, sucursal_id, fecha_vencimiento)
    WHERE estado IN ('PENDIENTE', 'PARCIAL');
CREATE UNIQUE INDEX ux_cxp_compra ON cuentas_por_pagar (compra_id)
    WHERE compra_id IS NOT NULL AND estado <> 'ANULADA';

CREATE TABLE cuenta_por_pagar_pagos (
    id                  uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id          uuid NOT NULL REFERENCES empresas (id),
    cuenta_por_pagar_id uuid NOT NULL REFERENCES cuentas_por_pagar (id) ON DELETE CASCADE,
    sucursal_id         uuid NOT NULL REFERENCES sucursales (id),
    metodo_pago_id      uuid NOT NULL REFERENCES metodos_pago (id),
    turno_caja_id       uuid REFERENCES turnos_caja (id),
    movimiento_caja_id  uuid REFERENCES movimientos_caja (id),
    monto               numeric(14, 2) NOT NULL CHECK (monto > 0),
    referencia          varchar(60),
    observacion         text,
    usuario_id          uuid NOT NULL REFERENCES usuarios (id),
    fecha               timestamptz NOT NULL DEFAULT now(),
    created_at          timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ix_cxp_pagos_cxp ON cuenta_por_pagar_pagos (cuenta_por_pagar_id, fecha);

CREATE OR REPLACE FUNCTION tg_cxp_pagos_totalizar() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_cxp_id    uuid := coalesce(NEW.cuenta_por_pagar_id, OLD.cuenta_por_pagar_id);
    v_compra_id uuid;
    v_pagado    numeric;
    v_total     numeric;
    v_estado    varchar(12);
BEGIN
    SELECT coalesce(sum(monto), 0) INTO v_pagado
      FROM cuenta_por_pagar_pagos WHERE cuenta_por_pagar_id = v_cxp_id;

    SELECT monto_total, estado, compra_id INTO v_total, v_estado, v_compra_id
      FROM cuentas_por_pagar WHERE id = v_cxp_id FOR UPDATE;

    IF v_estado IS NULL OR v_estado = 'ANULADA' THEN
        RETURN NULL;
    END IF;

    UPDATE cuentas_por_pagar
       SET monto_pagado = v_pagado,
           estado       = CASE WHEN v_pagado >= v_total THEN 'PAGADA'
                               WHEN v_pagado > 0 THEN 'PARCIAL'
                               ELSE 'PENDIENTE' END
     WHERE id = v_cxp_id;

    IF v_compra_id IS NOT NULL THEN
        UPDATE compras SET monto_pagado = least(total, v_pagado) WHERE id = v_compra_id;
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_cxp_pagos_totalizar
    AFTER INSERT OR UPDATE OR DELETE ON cuenta_por_pagar_pagos
    FOR EACH ROW EXECUTE FUNCTION tg_cxp_pagos_totalizar();

CREATE TRIGGER trg_cxp_updated_at
    BEFORE UPDATE ON cuentas_por_pagar
    FOR EACH ROW EXECUTE FUNCTION tg_set_updated_at();

-- -----------------------------------------------------------------------------
-- 4. Recuperación de contraseña, invitaciones y limitador distribuido
-- -----------------------------------------------------------------------------
CREATE TABLE tokens_recuperacion (
    id         uuid PRIMARY KEY DEFAULT uuid_v7(),
    usuario_id uuid NOT NULL REFERENCES usuarios (id) ON DELETE CASCADE,
    token_hash char(64) NOT NULL UNIQUE,
    expira_en  timestamptz NOT NULL,
    usado_en   timestamptz,
    ip         inet,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ix_tokens_recuperacion_usuario ON tokens_recuperacion (usuario_id, expira_en DESC);

CREATE TABLE invitaciones_empleado (
    id                         uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id                 uuid NOT NULL REFERENCES empresas (id) ON DELETE CASCADE,
    email                      citext NOT NULL,
    nombres                    text NOT NULL,
    apellidos                  text,
    rol_id                     uuid NOT NULL REFERENCES roles (id),
    cargo                      text,
    todas_sucursales           boolean NOT NULL DEFAULT false,
    sucursal_predeterminada_id uuid REFERENCES sucursales (id),
    sucursales_ids             uuid[] NOT NULL DEFAULT '{}',
    token_hash                 char(64) NOT NULL UNIQUE,
    estado                     varchar(12) NOT NULL DEFAULT 'PENDIENTE'
        CHECK (estado IN ('PENDIENTE', 'ACEPTADA', 'REVOCADA', 'EXPIRADA')),
    invitado_por               uuid NOT NULL REFERENCES usuarios (id),
    expira_en                  timestamptz NOT NULL,
    aceptada_en                timestamptz,
    created_at                 timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ix_invitaciones_empresa_estado ON invitaciones_empleado (empresa_id, estado);
CREATE UNIQUE INDEX ux_invitaciones_pendiente ON invitaciones_empleado (empresa_id, email)
    WHERE estado = 'PENDIENTE';

CREATE TABLE intentos_acceso (
    clave          text PRIMARY KEY,
    fallos         integer NOT NULL DEFAULT 0,
    inicio_ventana timestamptz NOT NULL DEFAULT now(),
    updated_at     timestamptz NOT NULL DEFAULT now()
);

-- -----------------------------------------------------------------------------
-- 5. Permisos RBAC para Cotizaciones y Cuentas por Pagar
-- -----------------------------------------------------------------------------
INSERT INTO permisos (codigo, modulo, accion, descripcion, orden) VALUES
    ('cotizaciones.ver',       'cotizaciones', 'ver',       'Ver cotizaciones', 68),
    ('cotizaciones.crear',     'cotizaciones', 'crear',     'Crear y editar cotizaciones', 69),
    ('cotizaciones.convertir', 'cotizaciones', 'convertir', 'Convertir cotizaciones en ventas', 70),
    ('cxp.ver',                'cxp',          'ver',       'Ver cuentas por pagar a proveedores', 83),
    ('cxp.gestionar',          'cxp',          'gestionar', 'Registrar y pagar cuentas por pagar', 84)
ON CONFLICT (codigo) DO NOTHING;

INSERT INTO permisos_rol_base (rol_codigo, permiso_codigo) VALUES
    ('ADMINISTRADOR', 'cotizaciones.ver'),
    ('ADMINISTRADOR', 'cotizaciones.crear'),
    ('ADMINISTRADOR', 'cotizaciones.convertir'),
    ('ADMINISTRADOR', 'cxp.ver'),
    ('ADMINISTRADOR', 'cxp.gestionar'),
    ('SUPERVISOR',    'cotizaciones.ver'),
    ('SUPERVISOR',    'cotizaciones.crear'),
    ('SUPERVISOR',    'cotizaciones.convertir'),
    ('SUPERVISOR',    'cxp.ver'),
    ('SUPERVISOR',    'cxp.gestionar'),
    ('CAJERO',        'cotizaciones.ver'),
    ('CAJERO',        'cotizaciones.crear'),
    ('CAJERO',        'cotizaciones.convertir'),
    ('VENDEDOR',      'cotizaciones.ver'),
    ('VENDEDOR',      'cotizaciones.crear'),
    ('VENDEDOR',      'cotizaciones.convertir'),
    ('ALMACENERO',    'cxp.ver')
ON CONFLICT DO NOTHING;

INSERT INTO rol_permisos (empresa_id, rol_id, permiso_id)
SELECT r.empresa_id, r.id, p.id
  FROM roles r
  JOIN permisos_rol_base b ON b.rol_codigo = r.codigo
  JOIN permisos p ON p.codigo = b.permiso_codigo
 WHERE r.es_sistema
   AND p.codigo IN ('cotizaciones.ver', 'cotizaciones.crear', 'cotizaciones.convertir', 'cxp.ver', 'cxp.gestionar')
ON CONFLICT (rol_id, permiso_id) DO NOTHING;
