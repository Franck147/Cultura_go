-- =============================================================================
-- Cultura Fit · 004 · Catálogo: categorías, marcas, atributos, SKUs, lotes,
-- productos, variantes, combos, proveedores y clientes
-- =============================================================================

CREATE TABLE categorias (
    id           uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id   uuid NOT NULL REFERENCES empresas (id),
    nombre       text NOT NULL,
    descripcion  text,
    color        varchar(7) CHECK (color ~ '^#[0-9A-Fa-f]{6}$'),
    icono        varchar(40),
    favorito     boolean NOT NULL DEFAULT false,
    orden        smallint NOT NULL DEFAULT 0,
    activo       boolean NOT NULL DEFAULT true,
    version_sync bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at   timestamptz NOT NULL DEFAULT now(),
    updated_at   timestamptz NOT NULL DEFAULT now(),
    deleted_at   timestamptz
);
CREATE UNIQUE INDEX ux_categorias_nombre ON categorias (empresa_id, f_normalizar(nombre)) WHERE deleted_at IS NULL;
CREATE INDEX ix_categorias_pos ON categorias (empresa_id, favorito DESC, orden) WHERE activo AND deleted_at IS NULL;

CREATE TABLE marcas (
    id           uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id   uuid NOT NULL REFERENCES empresas (id),
    nombre       text NOT NULL,
    descripcion  text,
    logo_url     text,
    activo       boolean NOT NULL DEFAULT true,
    version_sync bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at   timestamptz NOT NULL DEFAULT now(),
    updated_at   timestamptz NOT NULL DEFAULT now(),
    deleted_at   timestamptz
);
CREATE UNIQUE INDEX ux_marcas_nombre ON marcas (empresa_id, f_normalizar(nombre)) WHERE deleted_at IS NULL;

-- Atributos globales de variante (Sabor, Presentación, Talla) y sus valores
CREATE TABLE atributos (
    id           uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id   uuid NOT NULL REFERENCES empresas (id),
    nombre       text NOT NULL,
    orden        smallint NOT NULL DEFAULT 0,
    activo       boolean NOT NULL DEFAULT true,
    version_sync bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at   timestamptz NOT NULL DEFAULT now(),
    updated_at   timestamptz NOT NULL DEFAULT now(),
    deleted_at   timestamptz
);
CREATE UNIQUE INDEX ux_atributos_nombre ON atributos (empresa_id, f_normalizar(nombre)) WHERE deleted_at IS NULL;

CREATE TABLE atributo_valores (
    id           uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id   uuid NOT NULL REFERENCES empresas (id),
    atributo_id  uuid NOT NULL REFERENCES atributos (id) ON DELETE CASCADE,
    valor        text NOT NULL,
    color        varchar(7) CHECK (color ~ '^#[0-9A-Fa-f]{6}$'),
    orden        smallint NOT NULL DEFAULT 0,
    activo       boolean NOT NULL DEFAULT true,
    version_sync bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at   timestamptz NOT NULL DEFAULT now(),
    updated_at   timestamptz NOT NULL DEFAULT now(),
    UNIQUE (atributo_id, id)
);
CREATE UNIQUE INDEX ux_atributo_valores_valor ON atributo_valores (atributo_id, f_normalizar(valor));

CREATE TABLE proveedores (
    id               uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id       uuid NOT NULL REFERENCES empresas (id),
    tipo_documento   varchar(1) NOT NULL DEFAULT '6' REFERENCES sunat_tipos_documento (codigo),
    numero_documento varchar(15),
    razon_social     text NOT NULL,
    nombre_comercial text,
    contacto         text,
    email            citext,
    telefono         varchar(20),
    direccion        text,
    ubigeo           char(6) REFERENCES ubigeos (codigo),
    notas            text,
    activo           boolean NOT NULL DEFAULT true,
    created_at       timestamptz NOT NULL DEFAULT now(),
    updated_at       timestamptz NOT NULL DEFAULT now(),
    deleted_at       timestamptz,
    CHECK (numero_documento IS NULL OR fn_documento_valido(tipo_documento, numero_documento))
);
CREATE UNIQUE INDEX ux_proveedores_documento ON proveedores (empresa_id, tipo_documento, numero_documento)
    WHERE numero_documento IS NOT NULL AND deleted_at IS NULL;
CREATE INDEX ix_proveedores_busqueda ON proveedores USING gin (f_normalizar(razon_social) gin_trgm_ops);

-- -----------------------------------------------------------------------------
-- SKU = unidad física de inventario. El stock y el Kardex viven aquí, no en la
-- variante. Una variante consume `factor_sku` unidades base de su SKU, lo que
-- permite que varias presentaciones compartan stock físico:
--   SKU WHEY-GS-CHOC (unidad base = servicio/scoop)
--     · Pote 5 lb  -> factor 74
--     · Scoop      -> factor 1
-- Sin "SKU compartido", la aplicación crea un SKU dedicado (es_compartido=false).
-- -----------------------------------------------------------------------------
CREATE TABLE skus (
    id             uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id     uuid NOT NULL REFERENCES empresas (id),
    codigo         varchar(40) NOT NULL CHECK (codigo ~ '^[A-Z0-9][A-Z0-9._-]*$'),
    nombre         text NOT NULL,
    unidad_base    varchar(3) NOT NULL DEFAULT 'NIU' REFERENCES sunat_unidades_medida (codigo),
    es_compartido  boolean NOT NULL DEFAULT false,
    controla_lotes boolean NOT NULL DEFAULT false,
    activo         boolean NOT NULL DEFAULT true,
    version_sync   bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at     timestamptz NOT NULL DEFAULT now(),
    updated_at     timestamptz NOT NULL DEFAULT now(),
    deleted_at     timestamptz
);
CREATE UNIQUE INDEX ux_skus_codigo ON skus (empresa_id, codigo) WHERE deleted_at IS NULL;
CREATE INDEX ix_skus_compartidos ON skus (empresa_id) WHERE es_compartido AND deleted_at IS NULL;

-- Lotes / vencimientos (suplementos). Un lote pertenece a un SKU y circula entre sucursales.
CREATE TABLE lotes (
    id                uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id        uuid NOT NULL REFERENCES empresas (id),
    sku_id            uuid NOT NULL REFERENCES skus (id),
    codigo            varchar(40) NOT NULL,
    fecha_vencimiento date,
    fecha_fabricacion date,
    proveedor_id      uuid REFERENCES proveedores (id),
    observacion       text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    UNIQUE (sku_id, codigo),
    UNIQUE (id, sku_id),
    CHECK (fecha_fabricacion IS NULL OR fecha_vencimiento IS NULL OR fecha_fabricacion <= fecha_vencimiento)
);
CREATE INDEX ix_lotes_vencimiento ON lotes (empresa_id, fecha_vencimiento) WHERE fecha_vencimiento IS NOT NULL;

-- -----------------------------------------------------------------------------
-- Productos y variantes. Toda venta/compra apunta a una variante; un producto
-- sin variantes tiene una única variante principal.
-- -----------------------------------------------------------------------------
CREATE TABLE productos (
    id               uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id       uuid NOT NULL REFERENCES empresas (id),
    categoria_id     uuid REFERENCES categorias (id),
    marca_id         uuid REFERENCES marcas (id),
    tipo             varchar(10) NOT NULL DEFAULT 'BIEN' CHECK (tipo IN ('BIEN', 'SERVICIO', 'COMBO')),
    nombre           text NOT NULL,
    nombre_corto     varchar(40),
    descripcion      text,
    unidad_medida    varchar(3) NOT NULL DEFAULT 'NIU' REFERENCES sunat_unidades_medida (codigo),
    afectacion_igv   char(2) NOT NULL DEFAULT '10' REFERENCES sunat_afectaciones_igv (codigo),
    aplica_icbper    boolean NOT NULL DEFAULT false,
    tiene_variantes  boolean NOT NULL DEFAULT false,
    activo           boolean NOT NULL DEFAULT true,
    version_sync     bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at       timestamptz NOT NULL DEFAULT now(),
    updated_at       timestamptz NOT NULL DEFAULT now(),
    deleted_at       timestamptz
);
CREATE INDEX ix_productos_busqueda ON productos USING gin (f_normalizar(nombre) gin_trgm_ops) WHERE deleted_at IS NULL;
CREATE INDEX ix_productos_categoria ON productos (empresa_id, categoria_id) WHERE deleted_at IS NULL;
CREATE INDEX ix_productos_marca ON productos (marca_id) WHERE deleted_at IS NULL;

CREATE TABLE producto_variantes (
    id                uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id        uuid NOT NULL REFERENCES empresas (id),
    producto_id       uuid NOT NULL REFERENCES productos (id) ON DELETE CASCADE,
    sku_id            uuid REFERENCES skus (id),
    factor_sku        numeric(14, 4) NOT NULL DEFAULT 1 CHECK (factor_sku > 0),
    controla_stock    boolean GENERATED ALWAYS AS (sku_id IS NOT NULL) STORED,
    codigo            varchar(40),
    nombre            text,
    precio_venta      numeric(12, 2) NOT NULL CHECK (precio_venta >= 0),
    precio_minimo     numeric(12, 2) CHECK (precio_minimo >= 0),
    costo_referencial numeric(18, 6) NOT NULL DEFAULT 0 CHECK (costo_referencial >= 0),
    es_principal      boolean NOT NULL DEFAULT false,
    orden             smallint NOT NULL DEFAULT 0,
    activo            boolean NOT NULL DEFAULT true,
    version_sync      bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    deleted_at        timestamptz,
    CHECK (precio_minimo IS NULL OR precio_minimo <= precio_venta)
);
CREATE UNIQUE INDEX ux_variantes_codigo ON producto_variantes (empresa_id, codigo) WHERE codigo IS NOT NULL AND deleted_at IS NULL;
CREATE UNIQUE INDEX ux_variantes_principal ON producto_variantes (producto_id) WHERE es_principal AND deleted_at IS NULL;
CREATE INDEX ix_variantes_producto ON producto_variantes (producto_id);
CREATE INDEX ix_variantes_sku ON producto_variantes (sku_id) WHERE sku_id IS NOT NULL;
COMMENT ON COLUMN producto_variantes.costo_referencial IS 'Último costo de compra sin IGV por unidad de la variante (formulario y margen). El costo contable es el promedio del Kardex.';

CREATE TABLE variante_valores (
    id                uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id        uuid NOT NULL REFERENCES empresas (id),
    variante_id       uuid NOT NULL REFERENCES producto_variantes (id) ON DELETE CASCADE,
    atributo_id       uuid NOT NULL,
    atributo_valor_id uuid NOT NULL,
    version_sync      bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY (atributo_id, atributo_valor_id) REFERENCES atributo_valores (atributo_id, id),
    UNIQUE (variante_id, atributo_id)
);
CREATE INDEX ix_variante_valores_valor ON variante_valores (atributo_valor_id);

CREATE TABLE codigos_barra (
    id           uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id   uuid NOT NULL REFERENCES empresas (id),
    variante_id  uuid NOT NULL REFERENCES producto_variantes (id) ON DELETE CASCADE,
    codigo       varchar(64) NOT NULL CHECK (codigo ~ '^[0-9A-Za-z._/+-]+$'),
    tipo         varchar(10) CHECK (tipo IN ('EAN13', 'EAN8', 'UPCA', 'UPCE', 'CODE128', 'CODE39', 'QR', 'INTERNO')),
    es_principal boolean NOT NULL DEFAULT true,
    version_sync bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at   timestamptz NOT NULL DEFAULT now(),
    updated_at   timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX ux_codigos_barra ON codigos_barra (empresa_id, codigo);
CREATE INDEX ix_codigos_barra_variante ON codigos_barra (variante_id);

-- Hasta 5 imágenes por producto: URL externa o archivo .webp (≤500x500) en Cloudflare R2
CREATE TABLE producto_imagenes (
    id           uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id   uuid NOT NULL REFERENCES empresas (id),
    producto_id  uuid NOT NULL REFERENCES productos (id) ON DELETE CASCADE,
    variante_id  uuid REFERENCES producto_variantes (id) ON DELETE CASCADE,
    origen       varchar(12) NOT NULL CHECK (origen IN ('URL_EXTERNA', 'R2')),
    url          text NOT NULL,
    r2_key       text,
    mime_type    varchar(30),
    ancho        smallint,
    alto         smallint,
    peso_bytes   integer CHECK (peso_bytes > 0),
    orden        smallint NOT NULL CHECK (orden BETWEEN 1 AND 5),
    version_sync bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at   timestamptz NOT NULL DEFAULT now(),
    updated_at   timestamptz NOT NULL DEFAULT now(),
    UNIQUE (producto_id, orden),
    CHECK (origen <> 'R2' OR (r2_key IS NOT NULL AND mime_type = 'image/webp' AND ancho <= 500 AND alto <= 500))
);
CREATE INDEX ix_producto_imagenes_variante ON producto_imagenes (variante_id) WHERE variante_id IS NOT NULL;

-- Composición de combos: la variante combo descuenta el stock de sus componentes
CREATE TABLE combo_componentes (
    id                     uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id             uuid NOT NULL REFERENCES empresas (id),
    combo_variante_id      uuid NOT NULL REFERENCES producto_variantes (id) ON DELETE CASCADE,
    componente_variante_id uuid NOT NULL REFERENCES producto_variantes (id),
    cantidad               numeric(14, 3) NOT NULL CHECK (cantidad > 0),
    version_sync           bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at             timestamptz NOT NULL DEFAULT now(),
    updated_at             timestamptz NOT NULL DEFAULT now(),
    UNIQUE (combo_variante_id, componente_variante_id),
    CHECK (combo_variante_id <> componente_variante_id)
);
CREATE INDEX ix_combo_componentes_componente ON combo_componentes (componente_variante_id);

-- Precio diferenciado por sucursal (opcional; si no existe se usa precio_venta)
CREATE TABLE variante_precios_sucursal (
    id           uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id   uuid NOT NULL REFERENCES empresas (id),
    variante_id  uuid NOT NULL REFERENCES producto_variantes (id) ON DELETE CASCADE,
    sucursal_id  uuid NOT NULL REFERENCES sucursales (id) ON DELETE CASCADE,
    precio_venta numeric(12, 2) NOT NULL CHECK (precio_venta >= 0),
    version_sync bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at   timestamptz NOT NULL DEFAULT now(),
    updated_at   timestamptz NOT NULL DEFAULT now(),
    UNIQUE (variante_id, sucursal_id)
);

-- Reglas que un CHECK no puede expresar (dependen de otras tablas)
CREATE OR REPLACE FUNCTION tg_validar_variante() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_tipo         text;
    v_empresa_prod uuid;
    v_empresa_sku  uuid;
BEGIN
    SELECT tipo, empresa_id INTO v_tipo, v_empresa_prod FROM productos WHERE id = NEW.producto_id;

    IF v_empresa_prod <> NEW.empresa_id THEN
        RAISE EXCEPTION 'La variante y su producto pertenecen a empresas distintas' USING ERRCODE = 'CF004';
    END IF;

    IF v_tipo IN ('SERVICIO', 'COMBO') AND NEW.sku_id IS NOT NULL THEN
        RAISE EXCEPTION 'Un producto de tipo % no controla stock propio (sku_id debe ser NULL)', v_tipo
            USING ERRCODE = 'CF004';
    END IF;

    IF NEW.sku_id IS NOT NULL THEN
        SELECT empresa_id INTO v_empresa_sku FROM skus WHERE id = NEW.sku_id;
        IF v_empresa_sku <> NEW.empresa_id THEN
            RAISE EXCEPTION 'El SKU pertenece a otra empresa' USING ERRCODE = 'CF004';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_variantes_validar
    BEFORE INSERT OR UPDATE OF producto_id, sku_id, empresa_id ON producto_variantes
    FOR EACH ROW EXECUTE FUNCTION tg_validar_variante();

CREATE OR REPLACE FUNCTION tg_validar_combo() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM producto_variantes v JOIN productos p ON p.id = v.producto_id
                    WHERE v.id = NEW.combo_variante_id AND p.tipo = 'COMBO') THEN
        RAISE EXCEPTION 'La variante % no pertenece a un producto de tipo COMBO', NEW.combo_variante_id
            USING ERRCODE = 'CF004';
    END IF;
    IF EXISTS (SELECT 1 FROM producto_variantes v JOIN productos p ON p.id = v.producto_id
                WHERE v.id = NEW.componente_variante_id AND p.tipo = 'COMBO') THEN
        RAISE EXCEPTION 'Un combo no puede contener otro combo' USING ERRCODE = 'CF004';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_combo_componentes_validar
    BEFORE INSERT OR UPDATE ON combo_componentes
    FOR EACH ROW EXECUTE FUNCTION tg_validar_combo();

-- Explota una variante en consumos de SKU (resuelve factor y combos)
CREATE OR REPLACE FUNCTION fn_explotar_variante(p_variante_id uuid, p_cantidad numeric)
RETURNS TABLE (sku_id uuid, cantidad_base numeric, variante_origen_id uuid)
LANGUAGE sql STABLE AS $$
    SELECT v.sku_id, p_cantidad * v.factor_sku, v.id
      FROM producto_variantes v
     WHERE v.id = p_variante_id
       AND v.sku_id IS NOT NULL
    UNION ALL
    SELECT c.sku_id, p_cantidad * cc.cantidad * c.factor_sku, c.id
      FROM combo_componentes cc
      JOIN producto_variantes c ON c.id = cc.componente_variante_id
     WHERE cc.combo_variante_id = p_variante_id
       AND c.sku_id IS NOT NULL;
$$;

-- -----------------------------------------------------------------------------
-- Clientes (CRM)
-- -----------------------------------------------------------------------------
CREATE TABLE clientes (
    id                   uuid PRIMARY KEY DEFAULT uuid_v7(),
    empresa_id           uuid NOT NULL REFERENCES empresas (id),
    tipo_documento       varchar(1) NOT NULL DEFAULT '1' REFERENCES sunat_tipos_documento (codigo),
    numero_documento     varchar(15),
    nombre_razon_social  text NOT NULL,
    nombre_comercial     text,
    direccion            text,
    ubigeo               char(6) REFERENCES ubigeos (codigo),
    telefono             varchar(20),
    email                citext,
    fecha_nacimiento     date,
    estado_contribuyente text,
    condicion_domicilio  text,
    fuente_datos         varchar(10) NOT NULL DEFAULT 'MANUAL' CHECK (fuente_datos IN ('MANUAL', 'RENIEC', 'SUNAT')),
    limite_credito       numeric(12, 2) NOT NULL DEFAULT 0 CHECK (limite_credito >= 0),
    sucursal_registro_id uuid REFERENCES sucursales (id),
    notas                text,
    activo               boolean NOT NULL DEFAULT true,
    version_sync         bigint NOT NULL DEFAULT nextval('seq_version_sync'),
    created_at           timestamptz NOT NULL DEFAULT now(),
    updated_at           timestamptz NOT NULL DEFAULT now(),
    deleted_at           timestamptz,
    CHECK (numero_documento IS NULL OR fn_documento_valido(tipo_documento, numero_documento))
);
CREATE UNIQUE INDEX ux_clientes_documento ON clientes (empresa_id, tipo_documento, numero_documento)
    WHERE numero_documento IS NOT NULL AND deleted_at IS NULL;
CREATE INDEX ix_clientes_busqueda ON clientes USING gin (f_normalizar(nombre_razon_social) gin_trgm_ops) WHERE deleted_at IS NULL;
CREATE INDEX ix_clientes_alta ON clientes (empresa_id, created_at);
CREATE INDEX ix_clientes_telefono ON clientes (empresa_id, telefono) WHERE telefono IS NOT NULL;
