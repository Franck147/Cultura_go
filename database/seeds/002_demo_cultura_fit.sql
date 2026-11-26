-- =============================================================================
-- Cultura Fit · Seed 002 · Datos de demostración (SOLO desarrollo)
--
-- Empresa con el RUC de pruebas SUNAT beta, 3 sucursales en Huamanga, cajas,
-- series, usuarios, catálogo de suplementos con SKU compartido (pote/scoop),
-- combo, servicio, lotes con vencimiento y stock inicial vía Kardex.
--
-- Usuarios demo (contraseña de desarrollo: CulturaFit#2026 — cambiar fuera de local):
--   admin@culturafit.test · cajero1@culturafit.test · almacen@culturafit.test
-- =============================================================================

DO $$
DECLARE
    v_empresa  uuid;
    v_admin    uuid;
    v_cajero   uuid;
    v_almacen  uuid;
    v_suc      uuid[] := ARRAY[]::uuid[];
    v_caja     uuid;
    v_id       uuid;
    v_rol_admin uuid; v_rol_cajero uuid; v_rol_almacen uuid;
    v_cat_prot uuid; v_cat_crea uuid; v_cat_pre uuid; v_cat_acc uuid; v_cat_bat uuid;
    v_mar_on   uuid; v_mar_mt  uuid; v_mar_cf  uuid;
    v_atr_sabor uuid; v_atr_pres uuid;
    v_val_choc uuid; v_val_vain uuid; v_val_5lb uuid; v_val_scoop uuid;
    v_sku_choc uuid; v_sku_vain uuid; v_sku_crea uuid; v_sku_shaker uuid;
    v_lote_a uuid; v_lote_b uuid; v_lote_v uuid; v_lote_c uuid;
    v_p_whey uuid; v_p_crea uuid; v_p_combo uuid; v_p_batido uuid; v_p_shaker uuid;
    v_v_choc5 uuid; v_v_scoop uuid; v_v_vain5 uuid; v_v_crea uuid; v_v_combo uuid; v_v_shaker uuid;
    v_ajuste uuid;
    i int;
BEGIN
    IF EXISTS (SELECT 1 FROM empresas WHERE ruc = '20000000001') THEN
        RAISE NOTICE 'Seed demo ya aplicado; se omite.';
        RETURN;
    END IF;

    -- Usuarios ------------------------------------------------------------------
    INSERT INTO usuarios (email, password_hash, nombres, apellidos, telefono, email_verificado_en)
    VALUES ('admin@culturafit.test', crypt('CulturaFit#2026', gen_salt('bf', 10)), 'Administrador', 'Cultura Fit', '966000001', now())
    RETURNING id INTO v_admin;
    INSERT INTO usuarios (email, password_hash, nombres, apellidos, telefono)
    VALUES ('cajero1@culturafit.test', crypt('CulturaFit#2026', gen_salt('bf', 10)), 'Cajero', 'Sucursal 1', '966000002')
    RETURNING id INTO v_cajero;
    INSERT INTO usuarios (email, password_hash, nombres, apellidos, telefono)
    VALUES ('almacen@culturafit.test', crypt('CulturaFit#2026', gen_salt('bf', 10)), 'Almacenero', 'Central', '966000003')
    RETURNING id INTO v_almacen;

    PERFORM set_config('app.usuario_id', v_admin::text, true);

    -- Empresa (dispara el provisionamiento: config, métodos, roles, conceptos) ---
    INSERT INTO empresas (ruc, razon_social, nombre_comercial, rubro, descripcion, whatsapp, email, direccion_fiscal, ubigeo)
    VALUES ('20000000001', 'CULTURA FIT S.A.C.', 'Cultura Fit', 'Suplementos deportivos',
            'Cadena de tiendas de suplementos deportivos', '966000000', 'contacto@culturafit.test',
            'Ayacucho, Huamanga', '050101')
    RETURNING id INTO v_empresa;

    PERFORM set_config('app.empresa_id', v_empresa::text, true);

    INSERT INTO suscripciones (empresa_id, plan_id, estado, inicio)
    SELECT v_empresa, id, 'ACTIVA', current_date FROM planes WHERE codigo = 'EMPRESARIAL';

    UPDATE empresa_configuracion
       SET facturador_habilitado = true,
           ticket_nota_pie       = '¡Gracias por entrenar con Cultura Fit!',
           dias_alerta_vencimiento = 60
     WHERE empresa_id = v_empresa;

    INSERT INTO cuentas_cobro (empresa_id, tipo, entidad, titular, telefono, orden)
    VALUES (v_empresa, 'BILLETERA', 'Yape', 'Cultura Fit', '966000000', 1);

    -- Sucursales, cajas y series ---------------------------------------------
    FOR i IN 1..3 LOOP
        INSERT INTO sucursales (empresa_id, codigo, nombre, codigo_establecimiento_sunat, direccion, ubigeo, es_principal)
        VALUES (v_empresa, 'S0' || i, 'Sucursal ' || i, lpad((i - 1)::text, 4, '0'), 'Por definir', '050101', i = 1)
        RETURNING id INTO v_id;
        v_suc := v_suc || v_id;

        INSERT INTO cajas (empresa_id, sucursal_id, codigo, nombre)
        VALUES (v_empresa, v_id, 'C1', 'Caja 1')
        RETURNING id INTO v_caja;

        INSERT INTO series (empresa_id, sucursal_id, caja_id, tipo_comprobante, serie) VALUES
            (v_empresa, v_id, v_caja, 'TICKET',       'T00' || i),
            (v_empresa, v_id, v_caja, 'BOLETA',       'B00' || i),
            (v_empresa, v_id, v_caja, 'FACTURA',      'F00' || i),
            (v_empresa, v_id, v_caja, 'NOTA_CREDITO', 'BC0' || i),
            (v_empresa, v_id, v_caja, 'NOTA_CREDITO', 'FC0' || i);
    END LOOP;

    -- Empleados ---------------------------------------------------------------
    SELECT id INTO v_rol_admin   FROM roles WHERE empresa_id = v_empresa AND codigo = 'ADMINISTRADOR';
    SELECT id INTO v_rol_cajero  FROM roles WHERE empresa_id = v_empresa AND codigo = 'CAJERO';
    SELECT id INTO v_rol_almacen FROM roles WHERE empresa_id = v_empresa AND codigo = 'ALMACENERO';

    INSERT INTO empleados (empresa_id, usuario_id, rol_id, cargo, es_propietario, todas_sucursales, sucursal_predeterminada_id)
    VALUES (v_empresa, v_admin, v_rol_admin, 'Gerente general', true, true, v_suc[1]);

    INSERT INTO empleados (empresa_id, usuario_id, rol_id, cargo, sucursal_predeterminada_id, pin_hash)
    VALUES (v_empresa, v_cajero, v_rol_cajero, 'Cajero', v_suc[1], crypt('1234', gen_salt('bf', 10)))
    RETURNING id INTO v_id;
    INSERT INTO empleado_sucursales (empresa_id, empleado_id, sucursal_id) VALUES (v_empresa, v_id, v_suc[1]);

    INSERT INTO empleados (empresa_id, usuario_id, rol_id, cargo, todas_sucursales, sucursal_predeterminada_id)
    VALUES (v_empresa, v_almacen, v_rol_almacen, 'Jefe de almacén', true, v_suc[1]);

    -- Catálogo ----------------------------------------------------------------
    INSERT INTO categorias (empresa_id, nombre, favorito, orden) VALUES (v_empresa, 'Proteínas', true, 1) RETURNING id INTO v_cat_prot;
    INSERT INTO categorias (empresa_id, nombre, favorito, orden) VALUES (v_empresa, 'Creatinas', true, 2) RETURNING id INTO v_cat_crea;
    INSERT INTO categorias (empresa_id, nombre, favorito, orden) VALUES (v_empresa, 'Pre-entrenos', true, 3) RETURNING id INTO v_cat_pre;
    INSERT INTO categorias (empresa_id, nombre, orden) VALUES
        (v_empresa, 'Aminoácidos', 4), (v_empresa, 'Ganadores de masa', 5),
        (v_empresa, 'Quemadores', 6), (v_empresa, 'Vitaminas y salud', 7);
    INSERT INTO categorias (empresa_id, nombre, orden) VALUES (v_empresa, 'Accesorios', 8) RETURNING id INTO v_cat_acc;
    INSERT INTO categorias (empresa_id, nombre, orden) VALUES (v_empresa, 'Batidos preparados', 9) RETURNING id INTO v_cat_bat;

    INSERT INTO marcas (empresa_id, nombre) VALUES (v_empresa, 'Optimum Nutrition') RETURNING id INTO v_mar_on;
    INSERT INTO marcas (empresa_id, nombre) VALUES (v_empresa, 'MuscleTech') RETURNING id INTO v_mar_mt;
    INSERT INTO marcas (empresa_id, nombre) VALUES (v_empresa, 'Mutant'), (v_empresa, 'Dymatize');
    INSERT INTO marcas (empresa_id, nombre) VALUES (v_empresa, 'Cultura Fit') RETURNING id INTO v_mar_cf;

    INSERT INTO atributos (empresa_id, nombre, orden) VALUES (v_empresa, 'Sabor', 1) RETURNING id INTO v_atr_sabor;
    INSERT INTO atributos (empresa_id, nombre, orden) VALUES (v_empresa, 'Presentación', 2) RETURNING id INTO v_atr_pres;
    INSERT INTO atributos (empresa_id, nombre, orden) VALUES (v_empresa, 'Talla', 3);

    INSERT INTO atributo_valores (empresa_id, atributo_id, valor, orden) VALUES (v_empresa, v_atr_sabor, 'Chocolate', 1) RETURNING id INTO v_val_choc;
    INSERT INTO atributo_valores (empresa_id, atributo_id, valor, orden) VALUES (v_empresa, v_atr_sabor, 'Vainilla', 2) RETURNING id INTO v_val_vain;
    INSERT INTO atributo_valores (empresa_id, atributo_id, valor, orden) VALUES
        (v_empresa, v_atr_sabor, 'Fresa', 3), (v_empresa, v_atr_sabor, 'Cookies & Cream', 4), (v_empresa, v_atr_sabor, 'Sin sabor', 5),
        (v_empresa, v_atr_pres, '1 lb', 1), (v_empresa, v_atr_pres, '2 lb', 2), (v_empresa, v_atr_pres, '300 g', 4);
    INSERT INTO atributo_valores (empresa_id, atributo_id, valor, orden) VALUES (v_empresa, v_atr_pres, '5 lb', 3) RETURNING id INTO v_val_5lb;
    INSERT INTO atributo_valores (empresa_id, atributo_id, valor, orden) VALUES (v_empresa, v_atr_pres, 'Scoop', 5) RETURNING id INTO v_val_scoop;

    -- SKUs: el chocolate se comparte entre pote (74 servicios) y scoop suelto
    INSERT INTO skus (empresa_id, codigo, nombre, es_compartido, controla_lotes)
    VALUES (v_empresa, 'WHEY-GS-CHOC', 'Gold Standard Whey Chocolate (servicios)', true, true) RETURNING id INTO v_sku_choc;
    INSERT INTO skus (empresa_id, codigo, nombre, controla_lotes)
    VALUES (v_empresa, 'WHEY-GS-VAIN-5LB', 'Gold Standard Whey Vainilla 5 lb', true) RETURNING id INTO v_sku_vain;
    INSERT INTO skus (empresa_id, codigo, nombre, controla_lotes)
    VALUES (v_empresa, 'CREA-MT-PLAT-400', 'Platinum Creatine 400 g', true) RETURNING id INTO v_sku_crea;
    INSERT INTO skus (empresa_id, codigo, nombre)
    VALUES (v_empresa, 'SHAKER-CF-600', 'Shaker Cultura Fit 600 ml') RETURNING id INTO v_sku_shaker;

    -- Productos
    INSERT INTO productos (empresa_id, categoria_id, marca_id, nombre, nombre_corto, tiene_variantes)
    VALUES (v_empresa, v_cat_prot, v_mar_on, 'Gold Standard 100% Whey', 'GS WHEY', true) RETURNING id INTO v_p_whey;

    INSERT INTO producto_variantes (empresa_id, producto_id, sku_id, factor_sku, codigo, nombre, precio_venta, costo_referencial, es_principal, orden)
    VALUES (v_empresa, v_p_whey, v_sku_choc, 74, 'ON-GS-CHOC-5LB', 'Chocolate · 5 lb', 389.00, 250.00, true, 1) RETURNING id INTO v_v_choc5;
    INSERT INTO producto_variantes (empresa_id, producto_id, sku_id, factor_sku, codigo, nombre, precio_venta, costo_referencial, orden)
    VALUES (v_empresa, v_p_whey, v_sku_choc, 1, 'ON-GS-CHOC-SCOOP', 'Chocolate · Scoop', 6.00, 3.378378, 2) RETURNING id INTO v_v_scoop;
    INSERT INTO producto_variantes (empresa_id, producto_id, sku_id, factor_sku, codigo, nombre, precio_venta, costo_referencial, orden)
    VALUES (v_empresa, v_p_whey, v_sku_vain, 1, 'ON-GS-VAIN-5LB', 'Vainilla · 5 lb', 389.00, 255.00, 3) RETURNING id INTO v_v_vain5;

    INSERT INTO variante_valores (empresa_id, variante_id, atributo_id, atributo_valor_id) VALUES
        (v_empresa, v_v_choc5, v_atr_sabor, v_val_choc), (v_empresa, v_v_choc5, v_atr_pres, v_val_5lb),
        (v_empresa, v_v_scoop, v_atr_sabor, v_val_choc), (v_empresa, v_v_scoop, v_atr_pres, v_val_scoop),
        (v_empresa, v_v_vain5, v_atr_sabor, v_val_vain), (v_empresa, v_v_vain5, v_atr_pres, v_val_5lb);

    INSERT INTO productos (empresa_id, categoria_id, marca_id, nombre, nombre_corto)
    VALUES (v_empresa, v_cat_crea, v_mar_mt, 'Platinum 100% Creatine 400 g', 'CREATINA PLAT') RETURNING id INTO v_p_crea;
    INSERT INTO producto_variantes (empresa_id, producto_id, sku_id, codigo, precio_venta, costo_referencial, es_principal)
    VALUES (v_empresa, v_p_crea, v_sku_crea, 'MT-PLAT-CREA-400', 119.00, 70.00, true) RETURNING id INTO v_v_crea;

    INSERT INTO productos (empresa_id, categoria_id, marca_id, nombre, nombre_corto)
    VALUES (v_empresa, v_cat_acc, v_mar_cf, 'Shaker Cultura Fit 600 ml', 'SHAKER CF') RETURNING id INTO v_p_shaker;
    INSERT INTO producto_variantes (empresa_id, producto_id, sku_id, codigo, precio_venta, costo_referencial, es_principal)
    VALUES (v_empresa, v_p_shaker, v_sku_shaker, 'CF-SHAKER-600', 25.00, 8.00, true) RETURNING id INTO v_v_shaker;

    INSERT INTO productos (empresa_id, categoria_id, tipo, nombre, nombre_corto)
    VALUES (v_empresa, v_cat_prot, 'COMBO', 'Combo Volumen (Whey 5 lb + Creatina)', 'COMBO VOLUMEN') RETURNING id INTO v_p_combo;
    INSERT INTO producto_variantes (empresa_id, producto_id, codigo, precio_venta, es_principal)
    VALUES (v_empresa, v_p_combo, 'COMBO-VOLUMEN', 479.00, true) RETURNING id INTO v_v_combo;
    INSERT INTO combo_componentes (empresa_id, combo_variante_id, componente_variante_id, cantidad) VALUES
        (v_empresa, v_v_combo, v_v_choc5, 1),
        (v_empresa, v_v_combo, v_v_crea, 1);

    INSERT INTO productos (empresa_id, categoria_id, tipo, nombre, nombre_corto, unidad_medida)
    VALUES (v_empresa, v_cat_bat, 'SERVICIO', 'Batido preparado', 'BATIDO', 'ZZ') RETURNING id INTO v_p_batido;
    INSERT INTO producto_variantes (empresa_id, producto_id, codigo, precio_venta, es_principal)
    VALUES (v_empresa, v_p_batido, 'SRV-BATIDO', 12.00, true);

    INSERT INTO codigos_barra (empresa_id, variante_id, codigo, tipo) VALUES
        (v_empresa, v_v_choc5,  '2000000000011', 'EAN13'),
        (v_empresa, v_v_vain5,  '2000000000028', 'EAN13'),
        (v_empresa, v_v_crea,   '2000000000035', 'EAN13'),
        (v_empresa, v_v_shaker, '2000000000042', 'EAN13');

    INSERT INTO producto_imagenes (empresa_id, producto_id, origen, url, orden)
    VALUES (v_empresa, v_p_whey, 'URL_EXTERNA', 'https://example.com/img/gold-standard-whey.webp', 1);

    INSERT INTO proveedores (empresa_id, tipo_documento, razon_social, contacto, telefono)
    VALUES (v_empresa, '6', 'Distribuidora de Suplementos (demo)', 'Ventas', '966000099');

    INSERT INTO clientes (empresa_id, tipo_documento, numero_documento, nombre_razon_social, telefono, sucursal_registro_id)
    VALUES (v_empresa, '1', '12345678', 'Cliente Demo', '966000010', v_suc[1]);

    -- Lotes ---------------------------------------------------------------------
    INSERT INTO lotes (empresa_id, sku_id, codigo, fecha_vencimiento) VALUES (v_empresa, v_sku_choc, 'GSC-2703', DATE '2027-03-31') RETURNING id INTO v_lote_a;
    INSERT INTO lotes (empresa_id, sku_id, codigo, fecha_vencimiento) VALUES (v_empresa, v_sku_choc, 'GSC-2709', DATE '2027-09-30') RETURNING id INTO v_lote_b;
    INSERT INTO lotes (empresa_id, sku_id, codigo, fecha_vencimiento) VALUES (v_empresa, v_sku_vain, 'GSV-2706', DATE '2027-06-30') RETURNING id INTO v_lote_v;
    INSERT INTO lotes (empresa_id, sku_id, codigo, fecha_vencimiento) VALUES (v_empresa, v_sku_crea, 'PCR-2701', DATE '2027-01-31') RETURNING id INTO v_lote_c;

    -- Stock inicial Sucursal 1 (vía Kardex) ----------------------------------
    INSERT INTO ajustes_inventario (empresa_id, sucursal_id, tipo, motivo, usuario_id)
    VALUES (v_empresa, v_suc[1], 'STOCK_INICIAL', 'Inventario de apertura', v_admin) RETURNING id INTO v_ajuste;
    INSERT INTO ajuste_detalles (empresa_id, ajuste_id, sku_id, lote_id, diferencia, costo_unitario) VALUES
        (v_empresa, v_ajuste, v_sku_choc,   v_lote_a, 370, round(250.0 / 74, 6)),
        (v_empresa, v_ajuste, v_sku_choc,   v_lote_b, 222, round(250.0 / 74, 6)),
        (v_empresa, v_ajuste, v_sku_vain,   v_lote_v, 4,   255.00),
        (v_empresa, v_ajuste, v_sku_crea,   v_lote_c, 10,  70.00),
        (v_empresa, v_ajuste, v_sku_shaker, NULL,     20,  8.00);
    PERFORM fn_aplicar_ajuste(v_ajuste, v_admin);

    -- Stock inicial Sucursal 2 ------------------------------------------------
    INSERT INTO ajustes_inventario (empresa_id, sucursal_id, tipo, motivo, usuario_id)
    VALUES (v_empresa, v_suc[2], 'STOCK_INICIAL', 'Inventario de apertura', v_admin) RETURNING id INTO v_ajuste;
    INSERT INTO ajuste_detalles (empresa_id, ajuste_id, sku_id, lote_id, diferencia, costo_unitario) VALUES
        (v_empresa, v_ajuste, v_sku_choc, v_lote_b, 148, round(250.0 / 74, 6)),
        (v_empresa, v_ajuste, v_sku_crea, v_lote_c, 5,   70.00);
    PERFORM fn_aplicar_ajuste(v_ajuste, v_admin);

    -- Stock mínimo por sucursal (Sucursal 3 queda sin stock a propósito) -------
    UPDATE stock SET stock_minimo = 148 WHERE sku_id = v_sku_choc;
    UPDATE stock SET stock_minimo = 2   WHERE sku_id IN (v_sku_vain, v_sku_crea);
    UPDATE stock SET stock_minimo = 5   WHERE sku_id = v_sku_shaker;

    RAISE NOTICE 'Seed demo Cultura Fit creado (empresa %)', v_empresa;
END;
$$;
