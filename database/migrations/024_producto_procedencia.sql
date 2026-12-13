-- =============================================================================
-- Cultura Fit · 024 · Procedencia del producto (NACIONAL / IMPORTADO)
-- Las categorías pasan a ser el tipo de producto (Proteínas, Creatinas…), la
-- marca va en su propia tabla y la procedencia queda como atributo del producto
-- para poder filtrar suplementos nacionales e importados.
-- =============================================================================

ALTER TABLE productos
    ADD COLUMN procedencia varchar(9)
        CHECK (procedencia IN ('NACIONAL', 'IMPORTADO'));

CREATE INDEX ix_productos_procedencia ON productos (empresa_id, procedencia) WHERE deleted_at IS NULL;

COMMENT ON COLUMN productos.procedencia IS 'NACIONAL o IMPORTADO; NULL si no aplica (batidos, postres, insumos).';
