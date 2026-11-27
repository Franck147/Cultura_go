-- =============================================================================
-- Cultura Fit · 016 · Códigos de error de la API en sync_operaciones (Fase 3 · Sync)
--
-- El push guarda el `code` del Problem Details de cada operación rechazada
-- (TOTAL_NO_CUADRA, SUCURSAL_NO_PERMITIDA, CAJA_CERRADA…), más largos que los
-- SQLSTATE (CF004) para los que se dimensionó la columna.
-- =============================================================================

ALTER TABLE sync_operaciones ALTER COLUMN error_codigo TYPE varchar(40);

COMMENT ON COLUMN sync_operaciones.error_codigo IS 'Código estable del error (Problem.code): CF004, TOTAL_NO_CUADRA, CAJA_CERRADA…';
