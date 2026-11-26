-- =============================================================================
-- Cultura Fit · 014 · Rotación de refresh tokens tolerante a reintentos
--
-- Cada /auth/refresh reemplaza el hash del refresh token. Si la respuesta se
-- pierde (red inestable en tienda), el POS reintenta con el token anterior:
-- se acepta durante una ventana corta (la define la API) en lugar de cerrar la
-- sesión del cajero.
-- =============================================================================

ALTER TABLE sesiones
    ADD COLUMN refresh_hash_anterior text,
    ADD COLUMN rotada_en timestamptz;

CREATE INDEX ix_sesiones_refresh_anterior ON sesiones (refresh_hash_anterior)
    WHERE refresh_hash_anterior IS NOT NULL;

CREATE INDEX ix_sesiones_dispositivo_activas ON sesiones (dispositivo_id)
    WHERE dispositivo_id IS NOT NULL AND revocada_en IS NULL;

COMMENT ON COLUMN sesiones.refresh_hash_anterior IS
    'Hash del refresh token previo; válido solo poco después de rotar (reintentos del POS).';
