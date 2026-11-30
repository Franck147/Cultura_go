-- =============================================================================
-- Cultura Fit · 004 · Catálogo real e imágenes WebP migradas de CULTURAFIT
-- Contiene 18 categorías y 90 productos deduplicados (idempotente).
-- Depende de las imágenes WebP en backend/uploads/catalogo/culturafit/.
-- =============================================================================

DO $$
DECLARE
    v_empresa   uuid;
    v_sucursal  uuid;
    v_usuario   uuid;
    v_cat_id    uuid;
    v_sku_id    uuid;
    v_prod_id   uuid;
    v_ajuste_id uuid;
    v_sku_cod   text;
    v_tiene_st  boolean;
    v_skus_stock uuid[] := ARRAY[]::uuid[];
    v_cat_map   jsonb := '{}'::jsonb;
    r_cat       record;
    r_prod      record;
BEGIN
    SELECT id INTO v_empresa FROM empresas WHERE ruc = '20000000001' AND activo ORDER BY created_at LIMIT 1;
    IF v_empresa IS NULL THEN
        SELECT id INTO v_empresa FROM empresas WHERE activo ORDER BY created_at LIMIT 1;
    END IF;
    IF v_empresa IS NULL THEN
        RAISE NOTICE '004_catalogo_culturafit_real: no hay empresa activa; omitiendo seed.';
        RETURN;
    END IF;

    SELECT id INTO v_sucursal FROM sucursales WHERE empresa_id = v_empresa AND activo ORDER BY es_principal DESC, codigo ASC LIMIT 1;
    SELECT u.id INTO v_usuario
      FROM usuarios u
      LEFT JOIN empleados emp ON emp.usuario_id = u.id AND emp.empresa_id = v_empresa
     WHERE u.activo AND (emp.empresa_id = v_empresa OR u.email = 'admin@culturafit.test')
     ORDER BY CASE WHEN u.email = 'admin@culturafit.test' THEN 0 ELSE 1 END, u.created_at LIMIT 1;
    IF v_usuario IS NULL THEN
        SELECT id INTO v_usuario FROM usuarios WHERE activo ORDER BY created_at LIMIT 1;
    END IF;

    -- 1. Categorías (18) --------------------------------------------------
    FOR r_cat IN
        SELECT * FROM (VALUES
            (1, 'Dragon Pharma', true, 1),
            (2, 'Ultimate Nutrition', true, 2),
            (3, 'Optimum Nutrition', true, 3),
            (4, '1.- Proteínas Nacionales', true, 4),
            (5, 'Roni Colleman', true, 5),
            (6, 'Lvl Pro', true, 6),
            (7, 'Dymatize', true, 7),
            (8, 'Applied Nutrition', true, 8),
            (9, 'C4', false, 9),
            (10, 'Innova Nutrition', true, 10),
            (11, 'Insane Labs', true, 11),
            (12, 'Kevin Levrone', true, 12),
            (13, 'Scitec Nutrition', true, 13),
            (14, 'Yava Labs', true, 14),
            (15, 'ProSupps', false, 15),
            (16, 'Pre-entrenos', true, 16),
            (17, 'JUGOS', true, 17),
            (18, 'PROTEINAS IMPORTADAS', true, 18)
        ) AS c(legacy_id, nombre, activo, orden)
    LOOP
        SELECT id INTO v_cat_id
          FROM categorias
         WHERE empresa_id = v_empresa AND f_normalizar(nombre) = f_normalizar(r_cat.nombre) AND deleted_at IS NULL
         LIMIT 1;
        IF v_cat_id IS NULL THEN
            INSERT INTO categorias (empresa_id, nombre, orden, activo)
            VALUES (v_empresa, r_cat.nombre, r_cat.orden, r_cat.activo)
            RETURNING id INTO v_cat_id;
        END IF;
        v_cat_map := v_cat_map || jsonb_build_object(r_cat.legacy_id::text, v_cat_id::text);
    END LOOP;

    -- 2. Productos, SKUs, variantes e imágenes (90) ----------------------
    FOR r_prod IN
        SELECT * FROM (VALUES
            (1, 6, 'Creatina Level 250 gr', 37.00::numeric, 65.00::numeric, 4::numeric, true, '/uploads/catalogo/culturafit/prod_1789151162_339.webp', 'catalogo/culturafit/prod_1789151162_339.webp', 500, 500, 110872),
            (2, 6, 'Creatina Level 500g', 72.00::numeric, 110.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1786924669_220.webp', 'catalogo/culturafit/prod_1786924669_220.webp', 291, 465, 103102),
            (3, 16, 'Creatina UN 500 GR', 73.50::numeric, 110.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789950321_290.webp', 'catalogo/culturafit/prod_1789950321_290.webp', 416, 500, 97916),
            (4, 16, 'Creatina UN 250 gr', 37.00::numeric, 65.00::numeric, 4::numeric, true, '/uploads/catalogo/culturafit/prod_1789151973_503.webp', 'catalogo/culturafit/prod_1789151973_503.webp', 372, 500, 70158),
            (5, 11, 'Creatina Insane Labs 1 kg', 155.00::numeric, 180.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789150901_403.webp', 'catalogo/culturafit/prod_1789150901_403.webp', 500, 500, 98380),
            (6, 5, 'Creatina Ronie Coleman 1 kg', 140.00::numeric, 180.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789151360_594.webp', 'catalogo/culturafit/prod_1789151360_594.webp', 500, 500, 136184),
            (7, 5, 'Creatina Ronnie Coleman 300 gr', 54.00::numeric, 80.00::numeric, 6::numeric, true, '/uploads/catalogo/culturafit/prod_1789151390_116.webp', 'catalogo/culturafit/prod_1789151390_116.webp', 393, 500, 113180),
            (8, 14, 'Creatina Yava Labs 1 kg', 112.00::numeric, 150.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789950353_325.webp', 'catalogo/culturafit/prod_1789950353_325.webp', 500, 500, 102518),
            (9, 1, 'Creatina Dragon Pharma 1KG', 140.00::numeric, 200.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789150795_371.webp', 'catalogo/culturafit/prod_1789150795_371.webp', 500, 500, 57572),
            (10, 1, 'Creatina Dragon Pharma 300 Gr', 50.00::numeric, 85.00::numeric, 9::numeric, true, '/uploads/catalogo/culturafit/prod_1789150824_137.webp', 'catalogo/culturafit/prod_1789150824_137.webp', 500, 500, 59436),
            (11, 7, 'Creatina Dymatize 300 Gr', 75.00::numeric, 130.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789150871_311.webp', 'catalogo/culturafit/prod_1789150871_311.webp', 500, 425, 122664),
            (12, 12, 'Creatina Kevin Levrone 300 Gr', 40.00::numeric, 70.00::numeric, 6::numeric, true, '/uploads/catalogo/culturafit/prod_1789150982_823.webp', 'catalogo/culturafit/prod_1789150982_823.webp', 500, 500, 80782),
            (13, 12, 'Creatina Kevin Levrone 500 Gr', 71.00::numeric, 100.00::numeric, 4::numeric, true, '/uploads/catalogo/culturafit/prod_1789151122_983.webp', 'catalogo/culturafit/prod_1789151122_983.webp', 275, 500, 61374),
            (14, 2, 'Creatina Ultimate 120 Gr', 15.00::numeric, 40.00::numeric, 6::numeric, true, '/uploads/catalogo/culturafit/prod_1789151539_700.webp', 'catalogo/culturafit/prod_1789151539_700.webp', 373, 500, 92120),
            (15, 2, 'Creatina Ultimate 300 Gr', 55.00::numeric, 90.00::numeric, 6::numeric, true, '/uploads/catalogo/culturafit/prod_1789151840_771.webp', 'catalogo/culturafit/prod_1789151840_771.webp', 373, 500, 92120),
            (16, 2, 'Creatina Ultimate Fruit Punch 300 Gr', 64.00::numeric, 100.00::numeric, 6::numeric, true, '/uploads/catalogo/culturafit/prod_1789151942_433.webp', 'catalogo/culturafit/prod_1789151942_433.webp', 500, 500, 104726),
            (17, 2, 'Creatina Ultimate 1Kg', 140.00::numeric, 200.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789151764_751.webp', 'catalogo/culturafit/prod_1789151764_751.webp', 500, 500, 120174),
            (19, 8, 'Creatina Applied 150 Gr', 20.00::numeric, 40.00::numeric, 1::numeric, true, '/uploads/catalogo/culturafit/prod_1789150179_923.webp', 'catalogo/culturafit/prod_1789150179_923.webp', 360, 360, 77602),
            (20, 8, 'Creatina Applied 250 Gr', 47.00::numeric, 80.00::numeric, 6::numeric, true, '/uploads/catalogo/culturafit/prod_1789150588_126.webp', 'catalogo/culturafit/prod_1789150588_126.webp', 500, 500, 125618),
            (21, 8, 'Creatina Applied 500 Gr', 78.00::numeric, 120.00::numeric, 4::numeric, true, '/uploads/catalogo/culturafit/prod_1789150715_369.webp', 'catalogo/culturafit/prod_1789150715_369.webp', 500, 500, 129592),
            (22, 8, 'Creatina Applied 1Kg', 140.00::numeric, 180.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789150474_695.webp', 'catalogo/culturafit/prod_1789150474_695.webp', 500, 500, 77756),
            (23, 3, 'Creatina Optimus Nutrition 300 Gr', 90.00::numeric, 130.00::numeric, 8::numeric, true, '/uploads/catalogo/culturafit/prod_1789151290_498.webp', 'catalogo/culturafit/prod_1789151290_498.webp', 418, 418, 50894),
            (24, 3, 'Creatina Optimus Nutrition 600 Gr', 142.00::numeric, 200.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789151326_891.webp', 'catalogo/culturafit/prod_1789151326_891.webp', 500, 500, 137804),
            (25, 3, 'Creatina Optimus Nutrition 1,2 Kg', 245.00::numeric, 290.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789151244_815.webp', 'catalogo/culturafit/prod_1789151244_815.webp', 310, 500, 75080),
            (27, 10, 'Creatina Creaone 500 Gr', 57.00::numeric, 90.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789150745_484.webp', 'catalogo/culturafit/prod_1789150745_484.webp', 500, 500, 104470),
            (28, 13, 'Creatina Scitec Nutrition 300 Gr', 50.00::numeric, 80.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789151484_806.webp', 'catalogo/culturafit/prod_1789151484_806.webp', 418, 418, 46690),
            (30, 2, 'Lipo 6 Black', 80.00::numeric, 120.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789950691_327.webp', 'catalogo/culturafit/prod_1789950691_327.webp', 500, 500, 97134),
            (31, 2, 'Lipo 6 Intense', 80.00::numeric, 130.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789950717_707.webp', 'catalogo/culturafit/prod_1789950717_707.webp', 251, 500, 94770),
            (32, 1, 'Black Viper', 100.00::numeric, 150.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789150240_454.webp', 'catalogo/culturafit/prod_1789150240_454.webp', 262, 500, 76096),
            (33, 12, 'Gold Levro Lean', 40.00::numeric, 80.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789950493_478.webp', 'catalogo/culturafit/prod_1789950493_478.webp', 418, 418, 54246),
            (34, 1, 'Fat Loss', 40.00::numeric, 80.00::numeric, 1::numeric, true, NULL::text, NULL::text, NULL::smallint, NULL::smallint, NULL::integer),
            (36, 6, 'Cla', 50.00::numeric, 80.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789150440_288.webp', 'catalogo/culturafit/prod_1789150440_288.webp', 500, 500, 104140),
            (38, 2, 'L-carnitine 3000', 65.00::numeric, 120.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789950603_850.webp', 'catalogo/culturafit/prod_1789950603_850.webp', 147, 500, 64198),
            (40, 2, 'L-carnitine pastillas1000', 60.00::numeric, 100.00::numeric, 4::numeric, true, '/uploads/catalogo/culturafit/prod_1789950663_263.webp', 'catalogo/culturafit/prod_1789950663_263.webp', 447, 447, 38726),
            (41, 11, 'Psychotic red 30 serv', 100.00::numeric, 150.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789951150_500.webp', 'catalogo/culturafit/prod_1789951150_500.webp', 343, 500, 154544),
            (42, 11, 'Psychotic Saw', 140.00::numeric, 180.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789951193_652.webp', 'catalogo/culturafit/prod_1789951193_652.webp', 367, 500, 130802),
            (43, 11, 'Psychotic Test', 140.00::numeric, 180.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789951221_267.webp', 'catalogo/culturafit/prod_1789951221_267.webp', 280, 500, 116856),
            (44, 11, 'Psychotic Black', 110.00::numeric, 140.00::numeric, 1::numeric, true, '/uploads/catalogo/culturafit/prod_1789951164_169.webp', 'catalogo/culturafit/prod_1789951164_169.webp', 405, 500, 119608),
            (45, 16, 'Psychosis', 100.00::numeric, 140.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789951091_422.webp', 'catalogo/culturafit/prod_1789951091_422.webp', 500, 500, 136764),
            (47, 16, 'Hyde', 100.00::numeric, 140.00::numeric, 1::numeric, true, '/uploads/catalogo/culturafit/prod_1789950540_157.webp', 'catalogo/culturafit/prod_1789950540_157.webp', 225, 225, 36688),
            (48, 6, 'Pre boost', 72.00::numeric, 120.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789950962_201.webp', 'catalogo/culturafit/prod_1789950962_201.webp', 500, 500, 152946),
            (49, 3, 'Nox rage', 67.00::numeric, 110.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789950771_375.webp', 'catalogo/culturafit/prod_1789950771_375.webp', 500, 500, 94036),
            (50, 3, 'Agresive Pump', 70.00::numeric, 110.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789150231_793.webp', 'catalogo/culturafit/prod_1789150231_793.webp', 500, 500, 83500),
            (51, 16, 'Joker', 125.00::numeric, 180.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789950577_734.webp', 'catalogo/culturafit/prod_1789950577_734.webp', 461, 500, 263522),
            (52, 16, 'Maniac', 120.00::numeric, 170.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789950746_632.webp', 'catalogo/culturafit/prod_1789950746_632.webp', 432, 500, 192986),
            (53, 16, 'C4 Sport 30 Serv', 107.00::numeric, 150.00::numeric, 1::numeric, true, '/uploads/catalogo/culturafit/prod_1789150370_628.webp', 'catalogo/culturafit/prod_1789150370_628.webp', 443, 500, 116524),
            (54, 16, 'C4 Original 60 Serv', 150.00::numeric, 190.00::numeric, 0::numeric, true, '/uploads/catalogo/culturafit/prod_1789150327_860.webp', 'catalogo/culturafit/prod_1789150327_860.webp', 379, 500, 184620),
            (55, 16, 'Out Rage', 115.00::numeric, 160.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789950860_310.webp', 'catalogo/culturafit/prod_1789950860_310.webp', 447, 447, 194726),
            (56, 4, 'BigM 2kg', 0.00::numeric, 85.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1789953175_527.webp', 'catalogo/culturafit/prod_1789953175_527.webp', 500, 500, 89914),
            (57, 4, 'BigM 3kg', 0.00::numeric, 110.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789953243_224.webp', 'catalogo/culturafit/prod_1789953243_224.webp', 500, 500, 89984),
            (58, 4, 'BigM 5kg', 0.00::numeric, 150.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789953322_562.webp', 'catalogo/culturafit/prod_1789953322_562.webp', 500, 500, 89984),
            (59, 4, 'Soja Complex 1k', 0.00::numeric, 100.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789953467_181.webp', 'catalogo/culturafit/prod_1789953467_181.webp', 500, 500, 90262),
            (60, 4, 'Iso Whey 90 1.1 Kg', 0.00::numeric, 120.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789953610_434.webp', 'catalogo/culturafit/prod_1789953610_434.webp', 286, 500, 81428),
            (61, 4, 'Iso Whey 90 2.5 kg', 0.00::numeric, 250.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789953718_949.webp', 'catalogo/culturafit/prod_1789953718_949.webp', 333, 500, 106572),
            (62, 4, 'Iso Whey 90 5kg', 0.00::numeric, 380.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789953839_647.webp', 'catalogo/culturafit/prod_1789953839_647.webp', 420, 500, 96570),
            (63, 4, 'Nitro Whey 5kg', 0.00::numeric, 280.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789954004_681.webp', 'catalogo/culturafit/prod_1789954004_681.webp', 269, 500, 86788),
            (64, 4, 'Nitro Whey 2.5 kg', 0.00::numeric, 180.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789954040_598.webp', 'catalogo/culturafit/prod_1789954040_598.webp', 312, 500, 104648),
            (65, 4, 'Nitro Whey 1kg', 0.00::numeric, 100.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789954125_812.webp', 'catalogo/culturafit/prod_1789954125_812.webp', 269, 500, 86788),
            (66, 4, 'Whey Pro 3 kg', 0.00::numeric, 160.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789954337_144.webp', 'catalogo/culturafit/prod_1789954337_144.webp', 500, 500, 82844),
            (67, 4, 'Whey Pro 5 kg', 0.00::numeric, 100.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789954363_209.webp', 'catalogo/culturafit/prod_1789954363_209.webp', 268, 500, 87696),
            (68, 4, 'Whey Pro 1.1 kg', 0.00::numeric, 90.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789954440_984.webp', 'catalogo/culturafit/prod_1789954440_984.webp', 268, 500, 87696),
            (69, 4, 'FEM PRO 1.1 KG', 0.00::numeric, 100.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789954775_358.webp', 'catalogo/culturafit/prod_1789954775_358.webp', 447, 447, 84750),
            (70, 4, 'Fitfem Iso Fit 1.1 Kg', 0.00::numeric, 100.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1789954852_744.webp', 'catalogo/culturafit/prod_1789954852_744.webp', 286, 500, 101408),
            (71, 4, 'Carbo Plex 5kg', 0.00::numeric, 110.00::numeric, 1::numeric, true, '/uploads/catalogo/culturafit/prod_1790005185_474.webp', 'catalogo/culturafit/prod_1790005185_474.webp', 500, 497, 89080),
            (72, 4, 'Carbo Plex 2kg', 0.00::numeric, 70.00::numeric, 1::numeric, true, '/uploads/catalogo/culturafit/prod_1790005299_504.webp', 'catalogo/culturafit/prod_1790005299_504.webp', 500, 496, 90636),
            (73, 4, 'Maltodex 5kg', 0.00::numeric, 100.00::numeric, 1::numeric, true, '/uploads/catalogo/culturafit/prod_1790005492_171.webp', 'catalogo/culturafit/prod_1790005492_171.webp', 492, 500, 88844),
            (74, 4, 'Pro Mass XL 2kg', 0.00::numeric, 90.00::numeric, 2::numeric, true, '/uploads/catalogo/culturafit/prod_1790005737_562.webp', 'catalogo/culturafit/prod_1790005737_562.webp', 317, 500, 127646),
            (75, 4, 'Pro Mass XL 3kg', 0.00::numeric, 110.00::numeric, 1::numeric, true, '/uploads/catalogo/culturafit/prod_1790006591_644.webp', 'catalogo/culturafit/prod_1790006591_644.webp', 486, 500, 120316),
            (76, 4, 'Lady Gain', 0.00::numeric, 100.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790446507_630.webp', 'catalogo/culturafit/prod_1790446507_630.webp', 447, 447, 69820),
            (77, 4, 'Lady pro', 0.00::numeric, 100.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790446585_496.webp', 'catalogo/culturafit/prod_1790446585_496.webp', 500, 500, 95118),
            (78, 4, 'Testo Zma pro', 0.00::numeric, 120.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790446768_135.webp', 'catalogo/culturafit/prod_1790446768_135.webp', 410, 500, 95962),
            (79, 4, 'one whey isolate', 0.00::numeric, 120.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790446927_329.webp', 'catalogo/culturafit/prod_1790446927_329.webp', 500, 500, 80238),
            (80, 4, 'one whey pro', 0.00::numeric, 100.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790446990_489.webp', 'catalogo/culturafit/prod_1790446990_489.webp', 500, 500, 82136),
            (81, 4, 'whey powder', 0.00::numeric, 90.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790447094_220.webp', 'catalogo/culturafit/prod_1790447094_220.webp', 447, 447, 52144),
            (82, 4, 'One Mass', 0.00::numeric, 100.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790447337_422.webp', 'catalogo/culturafit/prod_1790447337_422.webp', 288, 500, 74800),
            (83, 4, 'Collagen one', 0.00::numeric, 100.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790447432_557.webp', 'catalogo/culturafit/prod_1790447432_557.webp', 447, 447, 63648),
            (84, 4, 'Bcaa 1 kg', 0.00::numeric, 120.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790447531_226.webp', 'catalogo/culturafit/prod_1790447531_226.webp', 245, 500, 80586),
            (85, 4, 'Bcaa 500 gr 85.00', 0.00::numeric, 85.00::numeric, 1::numeric, true, '/uploads/catalogo/culturafit/prod_1790447644_774.webp', 'catalogo/culturafit/prod_1790447644_774.webp', 447, 447, 62646),
            (86, 4, 'One pre 500 gr', 0.00::numeric, 85.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790447701_983.webp', 'catalogo/culturafit/prod_1790447701_983.webp', 354, 500, 103322),
            (87, 4, 'One pre 1 kg', 0.00::numeric, 110.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790447749_564.webp', 'catalogo/culturafit/prod_1790447749_564.webp', 500, 500, 88762),
            (88, 4, 'Pro Mass XL 5kg', 0.00::numeric, 200.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790447802_741.webp', 'catalogo/culturafit/prod_1790447802_741.webp', 486, 500, 120316),
            (89, 4, '100%Whey 1kg', 0.00::numeric, 100.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790447860_795.webp', 'catalogo/culturafit/prod_1790447860_795.webp', 334, 500, 52868),
            (90, 4, '100 %whey 3 kg', 0.00::numeric, 160.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790447905_493.webp', 'catalogo/culturafit/prod_1790447905_493.webp', 500, 500, 109960),
            (91, 4, 'Iso pro 1 kg', 0.00::numeric, 110.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790447949_325.webp', 'catalogo/culturafit/prod_1790447949_325.webp', 500, 500, 107948),
            (92, 4, 'Iso Pro 3 kg', 0.00::numeric, 230.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790447991_420.webp', 'catalogo/culturafit/prod_1790447991_420.webp', 500, 500, 117386),
            (93, 4, 'Hydro 2.5 lb', 0.00::numeric, 220.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790448299_878.webp', 'catalogo/culturafit/prod_1790448299_878.webp', 315, 500, 108050),
            (94, 4, 'Hydro 5.5 lb', 0.00::numeric, 320.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790448355_586.webp', 'catalogo/culturafit/prod_1790448355_586.webp', 405, 500, 147768),
            (95, 4, 'Supreme mass', 0.00::numeric, 180.00::numeric, 3::numeric, true, '/uploads/catalogo/culturafit/prod_1790448515_878.webp', 'catalogo/culturafit/prod_1790448515_878.webp', 340, 500, 75542),
            (96, 17, 'BATIDO PROTEICO', 10.00::numeric, 13.00::numeric, 8::numeric, true, NULL::text, NULL::text, NULL::smallint, NULL::smallint, NULL::integer),
            (97, 18, 'PRO STAR WEY 5LB', 120.00::numeric, 150.00::numeric, 20::numeric, true, NULL::text, NULL::text, NULL::smallint, NULL::smallint, NULL::integer)
        ) AS p(legacy_id, cat_id, nombre, pc, pv, stock_inicial, activo, img_url, img_key, ancho, alto, peso_bytes)
    LOOP
        v_sku_cod := 'CF-REAL-' || lpad(r_prod.legacy_id::text, 3, '0');
        v_cat_id  := (v_cat_map ->> r_prod.cat_id::text)::uuid;

        SELECT id INTO v_sku_id
          FROM skus
         WHERE empresa_id = v_empresa AND codigo = v_sku_cod AND deleted_at IS NULL
         LIMIT 1;

        IF v_sku_id IS NULL THEN
            INSERT INTO skus (empresa_id, codigo, nombre, unidad_base, es_compartido, controla_lotes, activo)
            VALUES (v_empresa, v_sku_cod, r_prod.nombre, 'UND', false, false, r_prod.activo)
            RETURNING id INTO v_sku_id;

            INSERT INTO productos (empresa_id, categoria_id, tipo, nombre, nombre_corto, unidad_medida, tiene_variantes, activo)
            VALUES (v_empresa, v_cat_id, 'BIEN', r_prod.nombre, left(r_prod.nombre, 40), 'UND', false, r_prod.activo)
            RETURNING id INTO v_prod_id;

            INSERT INTO producto_variantes (empresa_id, producto_id, sku_id, factor_sku, codigo, precio_venta, costo_referencial, es_principal, orden, activo)
            VALUES (v_empresa, v_prod_id, v_sku_id, 1, v_sku_cod, r_prod.pv, r_prod.pc, true, 0, r_prod.activo);

            IF r_prod.img_url IS NOT NULL THEN
                INSERT INTO producto_imagenes (empresa_id, producto_id, origen, url, r2_key, mime_type, ancho, alto, peso_bytes, orden)
                VALUES (v_empresa, v_prod_id, 'LOCAL', r_prod.img_url, r_prod.img_key, 'image/webp', r_prod.ancho, r_prod.alto, r_prod.peso_bytes, 1);
            END IF;
        END IF;

        IF v_sucursal IS NOT NULL AND v_usuario IS NOT NULL AND r_prod.stock_inicial > 0 THEN
            SELECT EXISTS (
                SELECT 1 FROM stock WHERE sucursal_id = v_sucursal AND sku_id = v_sku_id
            ) INTO v_tiene_st;
            IF NOT v_tiene_st THEN
                IF v_ajuste_id IS NULL THEN
                    INSERT INTO ajustes_inventario (empresa_id, sucursal_id, tipo, motivo, usuario_id)
                    VALUES (v_empresa, v_sucursal, 'STOCK_INICIAL', 'Catálogo real Cultura Fit', v_usuario)
                    RETURNING id INTO v_ajuste_id;
                END IF;
                INSERT INTO ajuste_detalles (empresa_id, ajuste_id, sku_id, diferencia, costo_unitario)
                VALUES (v_empresa, v_ajuste_id, v_sku_id, r_prod.stock_inicial, r_prod.pc);
                v_skus_stock := array_append(v_skus_stock, v_sku_id);
            END IF;
        END IF;
    END LOOP;

    IF v_ajuste_id IS NOT NULL THEN
        PERFORM fn_aplicar_ajuste(v_ajuste_id, v_usuario);
        UPDATE stock SET stock_minimo = 5 WHERE sucursal_id = v_sucursal AND sku_id = ANY(v_skus_stock) AND stock_minimo = 0;
    END IF;

    RAISE NOTICE 'Seed catálogo real CULTURAFIT aplicado (empresa %)', v_empresa;
END;
$$;
