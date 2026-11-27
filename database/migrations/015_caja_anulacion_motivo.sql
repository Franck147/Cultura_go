-- =============================================================================
-- Cultura Fit · 015 · Motivo al anular movimientos de caja (Fase 3 · Caja)
--
-- POST /movimientos-caja/{id}/anular exige un motivo. El trigger de 009 solo
-- permitía cambiar estado/anulado_*: se amplía para aceptar el motivo, que
-- además queda en la auditoría (trg_movimientos_caja_auditoria).
-- =============================================================================

ALTER TABLE movimientos_caja ADD COLUMN motivo_anulacion text;

ALTER TABLE movimientos_caja
    ADD CONSTRAINT ck_movimientos_caja_motivo CHECK (estado = 'ANULADO' OR motivo_anulacion IS NULL);

CREATE OR REPLACE FUNCTION tg_movimientos_caja_proteger() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'Los movimientos de caja no se eliminan; anúlelos' USING ERRCODE = 'CF001';
    END IF;
    IF OLD.estado = 'ANULADO'
       OR (to_jsonb(NEW) - ARRAY['estado', 'anulado_por', 'anulado_en', 'motivo_anulacion', 'updated_at'])
          <> (to_jsonb(OLD) - ARRAY['estado', 'anulado_por', 'anulado_en', 'motivo_anulacion', 'updated_at']) THEN
        RAISE EXCEPTION 'El movimiento de caja % solo admite anulación', OLD.id USING ERRCODE = 'CF001';
    END IF;
    RETURN NEW;
END;
$$;

COMMENT ON COLUMN movimientos_caja.motivo_anulacion IS 'Motivo indicado al anular el movimiento (obligatorio en la API).';
