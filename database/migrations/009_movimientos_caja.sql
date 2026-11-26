-- =============================================================================
-- Cultura Fit · 009 · Movimientos manuales de caja (ingresos / egresos)
-- Los cobros de ventas viven en venta_pagos; aquí solo caja chica, gastos,
-- retiros, pagos a proveedor y reembolsos de devoluciones.
-- =============================================================================

CREATE TABLE movimientos_caja (
    id             uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id     uuid NOT NULL REFERENCES empresas (id),
    sucursal_id    uuid NOT NULL REFERENCES sucursales (id),
    turno_caja_id  uuid REFERENCES turnos_caja (id),
    jornada_id     uuid REFERENCES jornadas (id),
    tipo           varchar(7) NOT NULL CHECK (tipo IN ('INGRESO', 'EGRESO')),
    concepto_id    uuid NOT NULL REFERENCES conceptos_caja (id),
    metodo_pago_id uuid NOT NULL REFERENCES metodos_pago (id),
    monto          numeric(12, 2) NOT NULL CHECK (monto > 0),
    descripcion    text,
    documento_ref  varchar(40),
    compra_id      uuid REFERENCES compras (id),
    devolucion_id  uuid REFERENCES devoluciones (id),
    usuario_id     uuid NOT NULL REFERENCES usuarios (id),
    dispositivo_id uuid REFERENCES dispositivos (id),
    estado         varchar(10) NOT NULL DEFAULT 'REGISTRADO' CHECK (estado IN ('REGISTRADO', 'ANULADO')),
    anulado_por    uuid REFERENCES usuarios (id),
    anulado_en     timestamptz,
    fecha          timestamptz NOT NULL DEFAULT now(),
    fecha_negocio  date NOT NULL DEFAULT (now() AT TIME ZONE 'America/Lima')::date,
    created_at     timestamptz NOT NULL DEFAULT now(),
    updated_at     timestamptz NOT NULL DEFAULT now(),
    CHECK ((estado = 'ANULADO') = (anulado_en IS NOT NULL)),
    CHECK (num_nonnulls(compra_id, devolucion_id) <= 1)
);
CREATE INDEX ix_movimientos_caja_turno ON movimientos_caja (turno_caja_id, metodo_pago_id) WHERE turno_caja_id IS NOT NULL;
CREATE INDEX ix_movimientos_caja_sucursal_dia ON movimientos_caja (sucursal_id, fecha_negocio);
CREATE INDEX ix_movimientos_caja_jornada ON movimientos_caja (jornada_id) WHERE jornada_id IS NOT NULL;
CREATE INDEX ix_movimientos_caja_compra ON movimientos_caja (compra_id) WHERE compra_id IS NOT NULL;
CREATE INDEX ix_movimientos_caja_devolucion ON movimientos_caja (devolucion_id) WHERE devolucion_id IS NOT NULL;

-- Solo se permite anular (estado/anulado_*); el resto del registro es inmutable
CREATE OR REPLACE FUNCTION tg_movimientos_caja_proteger() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Los movimientos de caja no se eliminan; anúlelos' USING ERRCODE = 'CF001';
    END IF;
    IF OLD.estado = 'ANULADO'
       OR (to_jsonb(NEW) - ARRAY['estado', 'anulado_por', 'anulado_en', 'updated_at'])
          <> (to_jsonb(OLD) - ARRAY['estado', 'anulado_por', 'anulado_en', 'updated_at']) THEN
        RAISE EXCEPTION 'El movimiento de caja % solo admite anulación', OLD.id USING ERRCODE = 'CF001';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_movimientos_caja_proteger
    BEFORE UPDATE OR DELETE ON movimientos_caja
    FOR EACH ROW EXECUTE FUNCTION tg_movimientos_caja_proteger();
