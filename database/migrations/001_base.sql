-- =============================================================================
-- Cultura Fit · 001 · Extensiones, utilidades y funciones genéricas
-- PostgreSQL 16 / 17
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS unaccent;
CREATE EXTENSION IF NOT EXISTS citext;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- -----------------------------------------------------------------------------
-- Identificadores UUIDv7: ordenables por tiempo (índices B-tree compactos) y
-- generables en el cliente offline sin colisiones. PG18 trae uuidv7() nativo;
-- se usa un nombre propio para no chocar al migrar.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION uuid_v7() RETURNS uuid
LANGUAGE sql VOLATILE PARALLEL SAFE AS $$
    SELECT encode(
        set_bit(
            set_bit(
                overlay(uuid_send(gen_random_uuid())
                        PLACING substring(int8send(floor(extract(epoch FROM clock_timestamp()) * 1000)::bigint) FROM 3)
                        FROM 1 FOR 6),
                52, 1),
            53, 1),
        'hex')::uuid;
$$;

-- -----------------------------------------------------------------------------
-- Normalización de texto para búsquedas (sin tildes, minúsculas).
-- unaccent() no es IMMUTABLE; este envoltorio fija el diccionario y sí lo es,
-- lo que permite usarlo en índices de expresión.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION f_unaccent(text) RETURNS text
LANGUAGE sql IMMUTABLE PARALLEL SAFE STRICT AS $$
    SELECT public.unaccent('public.unaccent'::regdictionary, $1);
$$;

CREATE OR REPLACE FUNCTION f_normalizar(text) RETURNS text
LANGUAGE sql IMMUTABLE PARALLEL SAFE STRICT AS $$
    SELECT lower(public.f_unaccent(btrim($1)));
$$;

-- -----------------------------------------------------------------------------
-- Validación de documentos de identidad (catálogo 06 SUNAT).
-- RUC: prefijo válido + dígito verificador módulo 11.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_ruc_valido(p_ruc text) RETURNS boolean
LANGUAGE plpgsql IMMUTABLE PARALLEL SAFE STRICT AS $$
DECLARE
    v_pesos int[] := ARRAY[5, 4, 3, 2, 7, 6, 5, 4, 3, 2];
    v_suma  int := 0;
    v_dv    int;
BEGIN
    IF p_ruc !~ '^(10|15|16|17|20)[0-9]{9}$' THEN
        RETURN false;
    END IF;
    FOR i IN 1..10 LOOP
        v_suma := v_suma + substr(p_ruc, i, 1)::int * v_pesos[i];
    END LOOP;
    v_dv := 11 - (v_suma % 11);
    IF v_dv = 10 THEN v_dv := 0; ELSIF v_dv = 11 THEN v_dv := 1; END IF;
    RETURN v_dv = substr(p_ruc, 11, 1)::int;
END;
$$;

CREATE OR REPLACE FUNCTION fn_documento_valido(p_tipo text, p_numero text) RETURNS boolean
LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
    SELECT CASE p_tipo
        WHEN '1' THEN p_numero ~ '^[0-9]{8}$'
        WHEN '6' THEN fn_ruc_valido(p_numero)
        WHEN '4' THEN p_numero ~ '^[A-Za-z0-9]{8,12}$'
        WHEN '7' THEN p_numero ~ '^[A-Za-z0-9]{6,12}$'
        WHEN 'A' THEN p_numero ~ '^[A-Za-z0-9]{6,15}$'
        ELSE p_numero ~ '^[A-Za-z0-9-]{1,15}$'
    END;
$$;

-- -----------------------------------------------------------------------------
-- Contexto de la petición. El backend ejecuta al inicio de cada transacción:
--   SELECT set_config('app.usuario_id', '<uuid>', true),
--          set_config('app.empresa_id', '<uuid>', true),
--          set_config('app.ip', '<ip>', true);
-- Lo consumen la auditoría y las funciones de negocio.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_ctx_usuario() RETURNS uuid
LANGUAGE sql STABLE AS $$
    SELECT NULLIF(current_setting('app.usuario_id', true), '')::uuid;
$$;

CREATE OR REPLACE FUNCTION fn_ctx_empresa() RETURNS uuid
LANGUAGE sql STABLE AS $$
    SELECT NULLIF(current_setting('app.empresa_id', true), '')::uuid;
$$;

CREATE OR REPLACE FUNCTION fn_ctx_ip() RETURNS inet
LANGUAGE plpgsql STABLE AS $$
BEGIN
    RETURN NULLIF(current_setting('app.ip', true), '')::inet;
EXCEPTION WHEN invalid_text_representation THEN
    RETURN NULL;
END;
$$;

-- -----------------------------------------------------------------------------
-- Secuencias globales
--   seq_version_sync: reloj lógico para la sincronización incremental (pull)
--   seq_kardex:       orden estricto de aplicación de movimientos de stock
-- -----------------------------------------------------------------------------
CREATE SEQUENCE IF NOT EXISTS seq_version_sync AS bigint;
CREATE SEQUENCE IF NOT EXISTS seq_kardex AS bigint;

-- -----------------------------------------------------------------------------
-- Funciones de trigger genéricas
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION tg_set_updated_at() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION tg_version_sync() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    NEW.version_sync := nextval('seq_version_sync');
    NEW.updated_at := now();
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION tg_inmutable() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'La tabla % es inmutable', TG_TABLE_NAME
        USING ERRCODE = 'CF001',
              HINT = 'Registre un movimiento compensatorio en lugar de modificar o eliminar.';
END;
$$;

-- -----------------------------------------------------------------------------
-- Códigos de error propios (SQLSTATE clase CF) que el backend traduce a HTTP:
--   CF001  Registro inmutable / bloqueado               -> 409
--   CF002  Stock insuficiente                           -> 409
--   CF003  Serie inactiva o inexistente                 -> 422
--   CF004  Regla de negocio incumplida                  -> 422
--   CF005  Operación ya aplicada (idempotencia)         -> 409
--   CF404  Registro no encontrado                       -> 404
-- -----------------------------------------------------------------------------
