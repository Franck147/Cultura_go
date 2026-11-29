-- =============================================================================
-- Cultura Fit · 017 · Descuento a cliente registrado como gasto
-- La venta se cobra a precio de lista (el ticket no muestra descuentos). Si al
-- cliente se le rebaja algo, el cajero registra un EGRESO con el concepto de
-- sistema DESCUENTO_CLIENTE enlazado al ticket: la caja cuadra con lo cobrado y
-- el descuento queda trazado en Gastos (quién, cuánto, a qué ticket).
-- =============================================================================

-- Concepto de sistema para las empresas existentes ...
INSERT INTO conceptos_caja (empresa_id, tipo, codigo, nombre, es_sistema)
SELECT id, 'EGRESO', 'DESCUENTO_CLIENTE', 'Descuento a cliente', true FROM empresas
ON CONFLICT DO NOTHING;

-- ... y para las que se creen después (se suma al provisionamiento de 011)
CREATE OR REPLACE FUNCTION tg_empresa_concepto_descuento() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO conceptos_caja (empresa_id, tipo, codigo, nombre, es_sistema)
    VALUES (NEW.id, 'EGRESO', 'DESCUENTO_CLIENTE', 'Descuento a cliente', true)
    ON CONFLICT DO NOTHING;
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_empresas_concepto_descuento
    AFTER INSERT ON empresas
    FOR EACH ROW EXECUTE FUNCTION tg_empresa_concepto_descuento();

-- Enlace del movimiento con el ticket al que corresponde
ALTER TABLE movimientos_caja ADD COLUMN venta_id uuid REFERENCES ventas (id);
CREATE INDEX ix_movimientos_caja_venta ON movimientos_caja (venta_id) WHERE venta_id IS NOT NULL;

ALTER TABLE movimientos_caja
    ADD CONSTRAINT ck_movimientos_caja_un_documento CHECK (num_nonnulls(compra_id, devolucion_id, venta_id) <= 1);

COMMENT ON COLUMN movimientos_caja.venta_id IS 'Ticket al que corresponde el egreso (p. ej. DESCUENTO_CLIENTE). La API exige que sea de la misma sucursal y no supere el total.';
