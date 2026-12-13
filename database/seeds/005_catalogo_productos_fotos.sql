-- =============================================================================
-- Cultura Fit · 005 · Productos fotografiados en tienda (diciembre 2026)
-- 91 productos con variantes Sabor × Presentación, stock 0 y precio REFERENCIAL
-- (revisar y corregir desde el panel). Idempotente: no duplica ni pisa cambios.
-- Imágenes WebP 500x500 en backend/uploads/catalogo/culturafit/nuevos/.
-- Reemplaza a productos del sistema anterior (una variante por talla, sin sabor):
-- si están vacíos (sin stock ni ventas) se retiran; si no, se dejan y se avisa.
-- Requiere la migración 024 y, para las categorías, 004_catalogo_culturafit_real.sql
-- (o las crea aquí si faltan).
-- =============================================================================
DO $$
DECLARE
    v_empresa uuid;
    v_sabor   uuid;
    v_pres    uuid;
    v_cat     uuid;
    v_marca   uuid;
    v_prod    uuid;
    v_sku     uuid;
    v_var     uuid;
    v_val     uuid;
    v_nvar    int;
    r         record;
    x         record;
    v_nuevos  int := 0;
BEGIN
    SELECT id INTO v_empresa FROM empresas WHERE ruc = '20000000001' AND activo ORDER BY created_at LIMIT 1;
    IF v_empresa IS NULL THEN
        SELECT id INTO v_empresa FROM empresas WHERE activo ORDER BY created_at LIMIT 1;
    END IF;
    IF v_empresa IS NULL THEN
        RAISE NOTICE '005_catalogo_productos_fotos: no hay empresa activa; omitiendo seed.';
        RETURN;
    END IF;

    CREATE TEMP TABLE t_prod (codigo text, nombre text, categoria text, marca text, procedencia text,
                              img_url text, img_key text, ancho smallint, alto smallint, peso_bytes integer) ON COMMIT DROP;
    INSERT INTO t_prod VALUES
        ('UN-NITRO', 'Nitro Whey Universe Nutrition', 'PROTEÍNAS', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/un-nitro.webp', 'catalogo/culturafit/nuevos/un-nitro.webp', 500, 500, 15112),
        ('UN-ISO90', 'Iso Whey 90 Universe Nutrition', 'PROTEÍNAS', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/un-iso90.webp', 'catalogo/culturafit/nuevos/un-iso90.webp', 500, 500, 17650),
        ('UN-WHEYPRO', 'Whey Pro Universe Nutrition', 'PROTEÍNAS', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/un-wheypro.webp', 'catalogo/culturafit/nuevos/un-wheypro.webp', 500, 500, 16876),
        ('UN-BIGM', 'Big M Universe Nutrition', 'GANADORES DE PESO', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/un-bigm.webp', 'catalogo/culturafit/nuevos/un-bigm.webp', 500, 500, 17950),
        ('UN-BIOGEN', 'Biogen NF Universe Nutrition (niños)', 'VITAMINAS Y SALUD', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/un-biogen.webp', 'catalogo/culturafit/nuevos/un-biogen.webp', 500, 500, 21920),
        ('UN-BCAA6000', 'BCAA 6000 Universe Nutrition', 'AMINOÁCIDOS', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/un-bcaa6000.webp', 'catalogo/culturafit/nuevos/un-bcaa6000.webp', 500, 500, 12102),
        ('UN-CLA1000', 'CLA 1000 Universe Nutrition 60 softgels', 'QUEMADORES', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/un-cla1000.webp', 'catalogo/culturafit/nuevos/un-cla1000.webp', 500, 500, 11092),
        ('UN-OMEGA3', 'Omega-3 Fish Oil Universe Nutrition 90 softgels', 'VITAMINAS Y SALUD', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/un-omega3.webp', 'catalogo/culturafit/nuevos/un-omega3.webp', 500, 500, 13776),
        ('ADN-ISOPRO', 'Iso Pro Whey ADN', 'PROTEÍNAS', 'ADN', 'NACIONAL', NULL, NULL, NULL, NULL, NULL),
        ('ADN-WHEYPRO', '100% Whey Pro ADN', 'PROTEÍNAS', 'ADN', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/adn-wheypro.webp', 'catalogo/culturafit/nuevos/adn-wheypro.webp', 500, 500, 16342),
        ('ADN-WOMENS', 'Women''s Pro ADN', 'PROTEÍNAS', 'ADN', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/adn-womens.webp', 'catalogo/culturafit/nuevos/adn-womens.webp', 500, 500, 10010),
        ('ADN-PROMASS', 'Pro Mass XL ADN', 'GANADORES DE PESO', 'ADN', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/adn-promass.webp', 'catalogo/culturafit/nuevos/adn-promass.webp', 500, 500, 19844),
        ('ADN-CREA', 'Creatina 100% ADN 1 kg', 'CREATINAS', 'ADN', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/adn-crea.webp', 'catalogo/culturafit/nuevos/adn-crea.webp', 500, 500, 17310),
        ('ADN-PREADN', 'PreADN Thunder ADN', 'PRE-ENTRENOS', 'ADN', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/adn-preadn.webp', 'catalogo/culturafit/nuevos/adn-preadn.webp', 500, 500, 15972),
        ('FF-FEMPRO', 'Fem Pro FitFem', 'PROTEÍNAS', 'FITFEM', 'NACIONAL', NULL, NULL, NULL, NULL, NULL),
        ('FF-TEAFIT', 'TeaFit Green Tea Powder FitFem', 'QUEMADORES', 'FITFEM', 'NACIONAL', NULL, NULL, NULL, NULL, NULL),
        ('INN-ONEWHEY', 'One Whey Pro Innovate Nutrition', 'PROTEÍNAS', 'INNOVATE NUTRITION', 'NACIONAL', NULL, NULL, NULL, NULL, NULL),
        ('INN-WHEYPOW', 'Whey Powder Innovate Nutrition', 'PROTEÍNAS', 'INNOVATE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/inn-wheypow.webp', 'catalogo/culturafit/nuevos/inn-wheypow.webp', 500, 500, 20684),
        ('INN-ONEISO', 'One Whey Isolate Innovate Nutrition', 'PROTEÍNAS', 'INNOVATE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/inn-oneiso.webp', 'catalogo/culturafit/nuevos/inn-oneiso.webp', 500, 500, 26170),
        ('INN-ONEMASS', 'One Mass Innovate Nutrition', 'GANADORES DE PESO', 'INNOVATE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/inn-onemass.webp', 'catalogo/culturafit/nuevos/inn-onemass.webp', 500, 500, 20198),
        ('INN-LADYGAIN', 'Lady Gain Innovate Nutrition', 'GANADORES DE PESO', 'INNOVATE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/inn-ladygain.webp', 'catalogo/culturafit/nuevos/inn-ladygain.webp', 500, 500, 20328),
        ('INN-BCAA12K', 'BCAA One 12000 Innovate Nutrition', 'AMINOÁCIDOS', 'INNOVATE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/inn-bcaa12k.webp', 'catalogo/culturafit/nuevos/inn-bcaa12k.webp', 500, 500, 21916),
        ('INN-MULTIONE', 'Multi One Innovate Nutrition 90 cápsulas', 'VITAMINAS Y SALUD', 'INNOVATE NUTRITION', 'NACIONAL', NULL, NULL, NULL, NULL, NULL),
        ('SUP-HYDRO', '100% Hydro Whey Isolate Supreme Nutrition', 'PROTEÍNAS', 'SUPREME NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/sup-hydro.webp', 'catalogo/culturafit/nuevos/sup-hydro.webp', 500, 500, 23924),
        ('SUP-WHEYPLAT', '100% Whey Platinum Pro Supreme Nutrition', 'PROTEÍNAS', 'SUPREME NUTRITION', 'NACIONAL', NULL, NULL, NULL, NULL, NULL),
        ('SUP-MASS', 'Supreme Mass Supreme Nutrition', 'GANADORES DE PESO', 'SUPREME NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/sup-mass.webp', 'catalogo/culturafit/nuevos/sup-mass.webp', 500, 500, 21046),
        ('SUP-CREA', 'Supreme 100% Creatine Supreme Nutrition', 'CREATINAS', 'SUPREME NUTRITION', 'NACIONAL', NULL, NULL, NULL, NULL, NULL),
        ('SUP-BCAA8000', 'Supreme BCAA 8000 Supreme Nutrition', 'AMINOÁCIDOS', 'SUPREME NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/sup-bcaa8000.webp', 'catalogo/culturafit/nuevos/sup-bcaa8000.webp', 500, 500, 22520),
        ('SUP-OMEGAKR', 'Omega-3 Krill Oil Supreme Nutrition 60 softgels', 'VITAMINAS Y SALUD', 'SUPREME NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/nuevos/sup-omegakr.webp', 'catalogo/culturafit/nuevos/sup-omegakr.webp', 500, 500, 13998),
        ('SUP-AGRESS', 'Agressive Power Líquido Supreme Nutrition', 'PRE-ENTRENOS', 'SUPREME NUTRITION', 'NACIONAL', NULL, NULL, NULL, NULL, NULL),
        ('LVL-ISOGOLD', 'Iso Gold Whey Level Pro', 'PROTEÍNAS', 'LEVEL PRO', NULL, '/uploads/catalogo/culturafit/nuevos/lvl-isogold.webp', 'catalogo/culturafit/nuevos/lvl-isogold.webp', 500, 500, 21694),
        ('LVL-WHEYGOLD', 'Whey Gold Pro Level Pro', 'PROTEÍNAS', 'LEVEL PRO', NULL, '/uploads/catalogo/culturafit/nuevos/lvl-wheygold.webp', 'catalogo/culturafit/nuevos/lvl-wheygold.webp', 500, 500, 32034),
        ('LVL-MASSPRO', 'Mass Pro Level Pro', 'GANADORES DE PESO', 'LEVEL PRO', NULL, '/uploads/catalogo/culturafit/nuevos/lvl-masspro.webp', 'catalogo/culturafit/nuevos/lvl-masspro.webp', 500, 500, 20044),
        ('LVL-CREA1K', 'Creatina Level Pro 1 kg', 'CREATINAS', 'LEVEL PRO', NULL, '/uploads/catalogo/culturafit/nuevos/lvl-crea1k.webp', 'catalogo/culturafit/nuevos/lvl-crea1k.webp', 500, 500, 20446),
        ('LVL-BCAA8', 'BCAA 8.0 Level Pro', 'AMINOÁCIDOS', 'LEVEL PRO', NULL, '/uploads/catalogo/culturafit/nuevos/lvl-bcaa8.webp', 'catalogo/culturafit/nuevos/lvl-bcaa8.webp', 500, 500, 14416),
        ('LVL-ASHWA', 'Ashwa Boost Gummies Level Pro 60 gomitas', 'VITAMINAS Y SALUD', 'LEVEL PRO', NULL, NULL, NULL, NULL, NULL, NULL),
        ('LVL-RESVE', 'Pure Resveratrol Level Pro 60 gomitas', 'VITAMINAS Y SALUD', 'LEVEL PRO', NULL, '/uploads/catalogo/culturafit/nuevos/lvl-resve.webp', 'catalogo/culturafit/nuevos/lvl-resve.webp', 500, 500, 15846),
        ('LVL-RIPPED', 'Ripped Pro X6 Level Pro', 'QUEMADORES', 'LEVEL PRO', NULL, '/uploads/catalogo/culturafit/nuevos/lvl-ripped.webp', 'catalogo/culturafit/nuevos/lvl-ripped.webp', 500, 500, 16318),
        ('BH-RICECREAM', 'Rice Cream Muscle BluHealth Nutrition', 'CARBOHIDRATOS', 'BLUHEALTH NUTRITION', NULL, '/uploads/catalogo/culturafit/nuevos/bh-ricecream.webp', 'catalogo/culturafit/nuevos/bh-ricecream.webp', 500, 500, 28100),
        ('YAVA-EAA', 'EAA Complex Yava Labs 300 g', 'AMINOÁCIDOS', 'YAVA LABS', NULL, '/uploads/catalogo/culturafit/nuevos/yava-eaa.webp', 'catalogo/culturafit/nuevos/yava-eaa.webp', 500, 500, 25728),
        ('ON-GSWHEY', 'Gold Standard 100% Whey Optimum Nutrition', 'PROTEÍNAS', 'OPTIMUM NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/on-gswhey.webp', 'catalogo/culturafit/nuevos/on-gswhey.webp', 500, 500, 18940),
        ('ON-SERIOUS', 'Serious Mass Optimum Nutrition', 'GANADORES DE PESO', 'OPTIMUM NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/on-serious.webp', 'catalogo/culturafit/nuevos/on-serious.webp', 500, 500, 27998),
        ('ON-OPTIMEN', 'Opti-Men Optimum Nutrition 240 tabletas', 'VITAMINAS Y SALUD', 'OPTIMUM NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/on-optimen.webp', 'catalogo/culturafit/nuevos/on-optimen.webp', 500, 500, 17676),
        ('DYM-ISO100', 'ISO100 Hydrolyzed Dymatize', 'PROTEÍNAS', 'DYMATIZE', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/dym-iso100.webp', 'catalogo/culturafit/nuevos/dym-iso100.webp', 500, 500, 20076),
        ('ULT-PROSTAR', 'Prostar 100% Whey Ultimate Nutrition', 'PROTEÍNAS', 'ULTIMATE NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/ult-prostar.webp', 'catalogo/culturafit/nuevos/ult-prostar.webp', 500, 500, 18904),
        ('ULT-ISOSENS', 'Iso Sensation 93 Ultimate Nutrition', 'PROTEÍNAS', 'ULTIMATE NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/ult-isosens.webp', 'catalogo/culturafit/nuevos/ult-isosens.webp', 500, 500, 29246),
        ('ULT-ISOCOOL', 'Iso Cool Ultimate Nutrition', 'PROTEÍNAS', 'ULTIMATE NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/ult-isocool.webp', 'catalogo/culturafit/nuevos/ult-isocool.webp', 500, 500, 23076),
        ('SCI-ANAISO', 'Anabolic Iso + Hydro Scitec Nutrition', 'PROTEÍNAS', 'SCITEC NUTRITION', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL),
        ('SCI-WHEYISO', '100% Whey Isolate Scitec Nutrition', 'PROTEÍNAS', 'SCITEC NUTRITION', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL),
        ('SCI-HOTBLOOD', 'Hot Blood Hardcore Scitec Nutrition 700 g', 'PRE-ENTRENOS', 'SCITEC NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/sci-hotblood.webp', 'catalogo/culturafit/nuevos/sci-hotblood.webp', 500, 500, 15118),
        ('PS-DIESEL', 'Diesel New Zealand Whey Isolate Perfect Sports', 'PROTEÍNAS', 'PERFECT SPORTS', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/ps-diesel.webp', 'catalogo/culturafit/nuevos/ps-diesel.webp', 500, 500, 19994),
        ('PS-CREA', 'Creatina Essentials Perfect Sports', 'CREATINAS', 'PERFECT SPORTS', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL),
        ('BSN-SYNTHA6', 'Syntha-6 BSN', 'PROTEÍNAS', 'BSN', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/bsn-syntha6.webp', 'catalogo/culturafit/nuevos/bsn-syntha6.webp', 500, 500, 19932),
        ('APP-ISOXP', 'ISO-XP 100% Whey Isolate Applied Nutrition', 'PROTEÍNAS', 'APPLIED NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/app-isoxp.webp', 'catalogo/culturafit/nuevos/app-isoxp.webp', 500, 500, 27828),
        ('APP-RICE', 'Cream of Rice Applied Nutrition 1 kg', 'CARBOHIDRATOS', 'APPLIED NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/app-rice.webp', 'catalogo/culturafit/nuevos/app-rice.webp', 500, 500, 26778),
        ('APP-GLUTA', 'L-Glutamine Applied Nutrition 500 g', 'AMINOÁCIDOS', 'APPLIED NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/app-gluta.webp', 'catalogo/culturafit/nuevos/app-gluta.webp', 500, 500, 15494),
        ('APP-BETA', 'Beta Alanine Applied Nutrition 500 g', 'AMINOÁCIDOS', 'APPLIED NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/app-beta.webp', 'catalogo/culturafit/nuevos/app-beta.webp', 500, 500, 20572),
        ('OS-ISOGOLD', 'Iso Gold Whey Isolate One Science', 'PROTEÍNAS', 'ONE SCIENCE', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL),
        ('ISOPURE-ZC', 'Isopure Zero Carb', 'PROTEÍNAS', 'ISOPURE', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/isopure-zc.webp', 'catalogo/culturafit/nuevos/isopure-zc.webp', 500, 500, 10518),
        ('KL-LEVROWHEY', 'Levro Whey Supreme Kevin Levrone', 'PROTEÍNAS', 'KEVIN LEVRONE', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/kl-levrowhey.webp', 'catalogo/culturafit/nuevos/kl-levrowhey.webp', 500, 500, 14058),
        ('KL-MMM', 'Gold Maryland Muscle Machine Extreme Kevin Levrone', 'PRE-ENTRENOS', 'KEVIN LEVRONE', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL),
        ('KL-SCATTER', 'Scatterbrain Kevin Levrone 270 g', 'PRE-ENTRENOS', 'KEVIN LEVRONE', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL),
        ('KL-ALPHATX9', 'Alpha TX9 Kevin Levrone', 'POTENCIADORES DE TESTOSTERONA', 'KEVIN LEVRONE', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/kl-alphatx9.webp', 'catalogo/culturafit/nuevos/kl-alphatx9.webp', 500, 500, 22950),
        ('MM-CARNIVOR', 'Carnivor Mass MuscleMeds', 'GANADORES DE PESO', 'MUSCLEMEDS', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/mm-carnivor.webp', 'catalogo/culturafit/nuevos/mm-carnivor.webp', 500, 500, 19664),
        ('MUT-MASS', 'Mutant Mass', 'GANADORES DE PESO', 'MUTANT', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/mut-mass.webp', 'catalogo/culturafit/nuevos/mut-mass.webp', 500, 500, 31212),
        ('MUT-MADNESS', 'Madness Mutant 270 g', 'PRE-ENTRENOS', 'MUTANT', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/mut-madness.webp', 'catalogo/culturafit/nuevos/mut-madness.webp', 500, 500, 29110),
        ('RC-KINGMASS', 'King Mass XL Ronnie Coleman', 'GANADORES DE PESO', 'RONNIE COLEMAN', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/rc-kingmass.webp', 'catalogo/culturafit/nuevos/rc-kingmass.webp', 500, 500, 18434),
        ('RC-VITAXS', 'Vita XS Ronnie Coleman 120 tabletas', 'VITAMINAS Y SALUD', 'RONNIE COLEMAN', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/rc-vitaxs.webp', 'catalogo/culturafit/nuevos/rc-vitaxs.webp', 500, 500, 13704),
        ('EVO-CREA', 'Creatina Evogen 300 g', 'CREATINAS', 'EVOGEN', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/evo-crea.webp', 'catalogo/culturafit/nuevos/evo-crea.webp', 500, 500, 18600),
        ('EVO-EVPAQ', 'EVP AQ Pre-entreno Líquido Evogen 473 ml', 'PRE-ENTRENOS', 'EVOGEN', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/evo-evpaq.webp', 'catalogo/culturafit/nuevos/evo-evpaq.webp', 500, 500, 11816),
        ('INS-CREA300', 'Creatina Insane Labz 300 g', 'CREATINAS', 'INSANE LABS', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/ins-crea300.webp', 'catalogo/culturafit/nuevos/ins-crea300.webp', 500, 500, 34348),
        ('INS-PSYCHOTIC', 'Psychotic Insane Labz', 'PRE-ENTRENOS', 'INSANE LABS', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/ins-psychotic.webp', 'catalogo/culturafit/nuevos/ins-psychotic.webp', 500, 500, 25568),
        ('DP-CREA500', 'Creatina Dragon Pharma 500 g', 'CREATINAS', 'DRAGON PHARMA', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/dp-crea500.webp', 'catalogo/culturafit/nuevos/dp-crea500.webp', 500, 500, 16896),
        ('MET-CREA', 'Creatina Pure Pharma Grade Metabolic Nutrition', 'CREATINAS', 'METABOLIC NUTRITION', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL),
        ('MET-CITRU', 'Citrulline Pure Pharma Grade Metabolic Nutrition', 'AMINOÁCIDOS', 'METABOLIC NUTRITION', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL),
        ('MET-NAC', 'NAC Extra Strength Metabolic Nutrition 90 cápsulas', 'VITAMINAS Y SALUD', 'METABOLIC NUTRITION', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL),
        ('TL-JOKER', 'Joker Extreme Pre-Workout Terror Labz 300 g', 'PRE-ENTRENOS', 'TERROR LABZ', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL),
        ('TL-MANIAC', 'Maniac Extreme Pre-Workout Terror Labz', 'PRE-ENTRENOS', 'TERROR LABZ', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/tl-maniac.webp', 'catalogo/culturafit/nuevos/tl-maniac.webp', 500, 500, 40152),
        ('FTX-FOCKUZ', 'Fockuz Advanced 305 Fortex Clinic', 'PRE-ENTRENOS', 'FORTEX CLINIC', NULL, NULL, NULL, NULL, NULL, NULL),
        ('NC-MAGGLY', 'Magnesium Glycinate Nutricost 250 g', 'VITAMINAS Y SALUD', 'NUTRICOST', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/nc-maggly.webp', 'catalogo/culturafit/nuevos/nc-maggly.webp', 500, 500, 14268),
        ('NC-CITRU', 'L-Citrulline 1500 mg Nutricost 180 cápsulas', 'AMINOÁCIDOS', 'NUTRICOST', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL),
        ('NC-MELA', 'Melatonin Gummies 1 mg Nutricost 180 gomitas', 'VITAMINAS Y SALUD', 'NUTRICOST', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/nc-mela.webp', 'catalogo/culturafit/nuevos/nc-mela.webp', 500, 500, 14462),
        ('WM-OMEGA3', 'Omega 3 Fish Oil 1000 mg Windmill 90 softgels', 'VITAMINAS Y SALUD', 'WINDMILL', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/wm-omega3.webp', 'catalogo/culturafit/nuevos/wm-omega3.webp', 500, 500, 17328),
        ('WM-B12', 'Vitamina B12 1000 mcg Quick Melt Windmill 100 tabletas', 'VITAMINAS Y SALUD', 'WINDMILL', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/wm-b12.webp', 'catalogo/culturafit/nuevos/wm-b12.webp', 500, 500, 18490),
        ('WM-SELENIO', 'Selenium 200 mcg Windmill 100 tabletas', 'VITAMINAS Y SALUD', 'WINDMILL', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL),
        ('WM-GLUCOS', 'Glucosamine Chondroitin & MSM Windmill 60 tabletas', 'VITAMINAS Y SALUD', 'WINDMILL', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/wm-glucos.webp', 'catalogo/culturafit/nuevos/wm-glucos.webp', 500, 500, 17712),
        ('WM-MAGCIT', 'Magnesium Citrate 400 mg Windmill 60 tabletas', 'VITAMINAS Y SALUD', 'WINDMILL', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/wm-magcit.webp', 'catalogo/culturafit/nuevos/wm-magcit.webp', 500, 500, 15276),
        ('WM-CALMAG', 'Cal-Mag-Zinc Windmill 100 tabletas', 'VITAMINAS Y SALUD', 'WINDMILL', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL),
        ('WM-C1000', 'Vitamina C 1000 mg Liberación Prolongada Windmill 100 tabletas', 'VITAMINAS Y SALUD', 'WINDMILL', 'IMPORTADO', '/uploads/catalogo/culturafit/nuevos/wm-c1000.webp', 'catalogo/culturafit/nuevos/wm-c1000.webp', 500, 500, 14052),
        ('WM-C500', 'Vitamina C 500 mg Windmill 250 tabletas', 'VITAMINAS Y SALUD', 'WINDMILL', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL),
        ('VD-KIDSC', 'Kid''s Vitamin C Gummies VitaDrops 60 gomitas', 'VITAMINAS Y SALUD', 'VITADROPS', 'IMPORTADO', NULL, NULL, NULL, NULL, NULL);

    CREATE TEMP TABLE t_var (producto text, codigo text, orden smallint, sabor text, presentacion text, precio numeric) ON COMMIT DROP;
    INSERT INTO t_var VALUES
        ('UN-NITRO', 'UN-NITRO-1.1KG-CHOCOLATE', 1, 'Chocolate', '1.1 kg', 100.00),
        ('UN-NITRO', 'UN-NITRO-1.1KG-VAINILLA', 2, 'Vainilla', '1.1 kg', 100.00),
        ('UN-NITRO', 'UN-NITRO-1.1KG-COOKIES', 3, 'Cookies', '1.1 kg', 100.00),
        ('UN-NITRO', 'UN-NITRO-2.5KG-CHOCOLATE', 4, 'Chocolate', '2.5 kg', 180.00),
        ('UN-NITRO', 'UN-NITRO-2.5KG-VAINILLA', 5, 'Vainilla', '2.5 kg', 180.00),
        ('UN-NITRO', 'UN-NITRO-2.5KG-COOKIES', 6, 'Cookies', '2.5 kg', 180.00),
        ('UN-NITRO', 'UN-NITRO-5KG-CHOCOLATE', 7, 'Chocolate', '5 kg', 280.00),
        ('UN-NITRO', 'UN-NITRO-5KG-VAINILLA', 8, 'Vainilla', '5 kg', 280.00),
        ('UN-NITRO', 'UN-NITRO-5KG-COOKIES', 9, 'Cookies', '5 kg', 280.00),
        ('UN-ISO90', 'UN-ISO90-1.1KG-CHOCOLATE', 1, 'Chocolate', '1.1 kg', 120.00),
        ('UN-ISO90', 'UN-ISO90-1.1KG-VAINILLA', 2, 'Vainilla', '1.1 kg', 120.00),
        ('UN-ISO90', 'UN-ISO90-1.1KG-COOKIES', 3, 'Cookies', '1.1 kg', 120.00),
        ('UN-ISO90', 'UN-ISO90-2.5KG-CHOCOLATE', 4, 'Chocolate', '2.5 kg', 250.00),
        ('UN-ISO90', 'UN-ISO90-2.5KG-VAINILLA', 5, 'Vainilla', '2.5 kg', 250.00),
        ('UN-ISO90', 'UN-ISO90-2.5KG-COOKIES', 6, 'Cookies', '2.5 kg', 250.00),
        ('UN-ISO90', 'UN-ISO90-5KG-CHOCOLATE', 7, 'Chocolate', '5 kg', 380.00),
        ('UN-ISO90', 'UN-ISO90-5KG-VAINILLA', 8, 'Vainilla', '5 kg', 380.00),
        ('UN-ISO90', 'UN-ISO90-5KG-COOKIES', 9, 'Cookies', '5 kg', 380.00),
        ('UN-WHEYPRO', 'UN-WHEYPRO-1.1KG-CHOCOLATE', 1, 'Chocolate', '1.1 kg', 90.00),
        ('UN-WHEYPRO', 'UN-WHEYPRO-1.1KG-VAINILLA', 2, 'Vainilla', '1.1 kg', 90.00),
        ('UN-WHEYPRO', 'UN-WHEYPRO-1.1KG-COOKIES', 3, 'Cookies', '1.1 kg', 90.00),
        ('UN-WHEYPRO', 'UN-WHEYPRO-3KG-CHOCOLATE', 4, 'Chocolate', '3 kg', 160.00),
        ('UN-WHEYPRO', 'UN-WHEYPRO-3KG-VAINILLA', 5, 'Vainilla', '3 kg', 160.00),
        ('UN-WHEYPRO', 'UN-WHEYPRO-3KG-COOKIES', 6, 'Cookies', '3 kg', 160.00),
        ('UN-WHEYPRO', 'UN-WHEYPRO-5KG-CHOCOLATE', 7, 'Chocolate', '5 kg', 250.00),
        ('UN-WHEYPRO', 'UN-WHEYPRO-5KG-VAINILLA', 8, 'Vainilla', '5 kg', 250.00),
        ('UN-WHEYPRO', 'UN-WHEYPRO-5KG-COOKIES', 9, 'Cookies', '5 kg', 250.00),
        ('UN-BIGM', 'UN-BIGM-2KG-CHOCOLATE', 1, 'Chocolate', '2 kg', 85.00),
        ('UN-BIGM', 'UN-BIGM-2KG-VAINILLA', 2, 'Vainilla', '2 kg', 85.00),
        ('UN-BIGM', 'UN-BIGM-2KG-COOKIES', 3, 'Cookies', '2 kg', 85.00),
        ('UN-BIGM', 'UN-BIGM-3KG-CHOCOLATE', 4, 'Chocolate', '3 kg', 110.00),
        ('UN-BIGM', 'UN-BIGM-3KG-VAINILLA', 5, 'Vainilla', '3 kg', 110.00),
        ('UN-BIGM', 'UN-BIGM-3KG-COOKIES', 6, 'Cookies', '3 kg', 110.00),
        ('UN-BIGM', 'UN-BIGM-5KG-CHOCOLATE', 7, 'Chocolate', '5 kg', 150.00),
        ('UN-BIGM', 'UN-BIGM-5KG-VAINILLA', 8, 'Vainilla', '5 kg', 150.00),
        ('UN-BIGM', 'UN-BIGM-5KG-COOKIES', 9, 'Cookies', '5 kg', 150.00),
        ('UN-BIOGEN', 'UN-BIOGEN-500G-VAINILLA', 1, 'Vainilla', '500 g', 70.00),
        ('UN-BIOGEN', 'UN-BIOGEN-500G-CHOCOLATE', 2, 'Chocolate', '500 g', 70.00),
        ('UN-BCAA6000', 'UN-BCAA6000-500G-CITRUSPUNCH', 1, 'Citrus Punch', '500 g (70 serv)', 85.00),
        ('UN-BCAA6000', 'UN-BCAA6000-500G-FRUITPUNCH', 2, 'Fruit Punch', '500 g (70 serv)', 85.00),
        ('UN-BCAA6000', 'UN-BCAA6000-1KG-CITRUSPUNCH', 3, 'Citrus Punch', '1 kg (140 serv)', 120.00),
        ('UN-BCAA6000', 'UN-BCAA6000-1KG-FRUITPUNCH', 4, 'Fruit Punch', '1 kg (140 serv)', 120.00),
        ('UN-CLA1000', 'UN-CLA1000-60SOFTGELS', 1, NULL, '60 softgels', 70.00),
        ('UN-OMEGA3', 'UN-OMEGA3-90SOFTGELS', 1, NULL, '90 softgels', 60.00),
        ('ADN-ISOPRO', 'ADN-ISOPRO-1KG-VAINILLA', 1, 'Vainilla', '1 kg', 110.00),
        ('ADN-ISOPRO', 'ADN-ISOPRO-1KG-CHOCOLATE', 2, 'Chocolate', '1 kg', 110.00),
        ('ADN-ISOPRO', 'ADN-ISOPRO-3KG-VAINILLA', 3, 'Vainilla', '3 kg', 230.00),
        ('ADN-ISOPRO', 'ADN-ISOPRO-3KG-CHOCOLATE', 4, 'Chocolate', '3 kg', 230.00),
        ('ADN-WHEYPRO', 'ADN-WHEYPRO-1KG-CHOCOLATE', 1, 'Chocolate', '1 kg', 100.00),
        ('ADN-WHEYPRO', 'ADN-WHEYPRO-1KG-VAINILLA', 2, 'Vainilla', '1 kg', 100.00),
        ('ADN-WHEYPRO', 'ADN-WHEYPRO-1KG-COOKIES', 3, 'Cookies', '1 kg', 100.00),
        ('ADN-WHEYPRO', 'ADN-WHEYPRO-3KG-CHOCOLATE', 4, 'Chocolate', '3 kg', 160.00),
        ('ADN-WHEYPRO', 'ADN-WHEYPRO-3KG-VAINILLA', 5, 'Vainilla', '3 kg', 160.00),
        ('ADN-WHEYPRO', 'ADN-WHEYPRO-3KG-COOKIES', 6, 'Cookies', '3 kg', 160.00),
        ('ADN-WOMENS', 'ADN-WOMENS-1KG-VAINILLA', 1, 'Vainilla', '1 kg', 100.00),
        ('ADN-PROMASS', 'ADN-PROMASS-2KG-VAINILLA', 1, 'Vainilla', '2 kg', 90.00),
        ('ADN-PROMASS', 'ADN-PROMASS-2KG-CHOCOLATE', 2, 'Chocolate', '2 kg', 90.00),
        ('ADN-PROMASS', 'ADN-PROMASS-2KG-COOKIES', 3, 'Cookies', '2 kg', 90.00),
        ('ADN-PROMASS', 'ADN-PROMASS-3KG-VAINILLA', 4, 'Vainilla', '3 kg', 110.00),
        ('ADN-PROMASS', 'ADN-PROMASS-3KG-CHOCOLATE', 5, 'Chocolate', '3 kg', 110.00),
        ('ADN-PROMASS', 'ADN-PROMASS-3KG-COOKIES', 6, 'Cookies', '3 kg', 110.00),
        ('ADN-PROMASS', 'ADN-PROMASS-5KG-VAINILLA', 7, 'Vainilla', '5 kg', 200.00),
        ('ADN-PROMASS', 'ADN-PROMASS-5KG-CHOCOLATE', 8, 'Chocolate', '5 kg', 200.00),
        ('ADN-PROMASS', 'ADN-PROMASS-5KG-COOKIES', 9, 'Cookies', '5 kg', 200.00),
        ('ADN-CREA', 'ADN-CREA-1KG', 1, NULL, '1 kg (200 serv)', 150.00),
        ('ADN-PREADN', 'ADN-PREADN-44SERV-FRUITPUNCH', 1, 'Fruit Punch', '44 serv', 100.00),
        ('FF-FEMPRO', 'FF-FEMPRO-1.1KG-CHOCOLATE', 1, 'Chocolate', '1.1 kg', 100.00),
        ('FF-FEMPRO', 'FF-FEMPRO-1.1KG-VAINILLA', 2, 'Vainilla', '1.1 kg', 100.00),
        ('FF-TEAFIT', 'FF-TEAFIT-100G-FRAMBUESA', 1, 'Frambuesa', '100 g', 50.00),
        ('INN-ONEWHEY', 'INN-ONEWHEY-1.1KG-VAINILLA', 1, 'Vainilla', '1.1 kg', 100.00),
        ('INN-ONEWHEY', 'INN-ONEWHEY-1.1KG-CHOCOLATE', 2, 'Chocolate', '1.1 kg', 100.00),
        ('INN-ONEWHEY', 'INN-ONEWHEY-1.1KG-COOKIES', 3, 'Cookies', '1.1 kg', 100.00),
        ('INN-WHEYPOW', 'INN-WHEYPOW-1.1KG-VAINILLA', 1, 'Vainilla', '1.1 kg', 90.00),
        ('INN-WHEYPOW', 'INN-WHEYPOW-1.1KG-CHOCOLATE', 2, 'Chocolate', '1.1 kg', 90.00),
        ('INN-ONEISO', 'INN-ONEISO-1.1KG-VAINILLA', 1, 'Vainilla', '1.1 kg', 120.00),
        ('INN-ONEISO', 'INN-ONEISO-1.1KG-CHOCOLATE', 2, 'Chocolate', '1.1 kg', 120.00),
        ('INN-ONEMASS', 'INN-ONEMASS-2KG-CHOCOLATE', 1, 'Chocolate', '2 kg', 100.00),
        ('INN-ONEMASS', 'INN-ONEMASS-2KG-VAINILLA', 2, 'Vainilla', '2 kg', 100.00),
        ('INN-LADYGAIN', 'INN-LADYGAIN-2KG-VAINILLA', 1, 'Vainilla', '2 kg', 100.00),
        ('INN-BCAA12K', 'INN-BCAA12K-1KG-FRUITPUNCH', 1, 'Fruit Punch', '1 kg', 110.00),
        ('INN-MULTIONE', 'INN-MULTIONE-90CAPSULAS', 1, NULL, '90 cápsulas', 60.00),
        ('SUP-HYDRO', 'SUP-HYDRO-2.5LB-CHOCOLATE', 1, 'Chocolate', '2.5 lb', 220.00),
        ('SUP-HYDRO', 'SUP-HYDRO-2.5LB-VAINILLA', 2, 'Vainilla', '2.5 lb', 220.00),
        ('SUP-HYDRO', 'SUP-HYDRO-5.5LB-CHOCOLATE', 3, 'Chocolate', '5.5 lb', 320.00),
        ('SUP-HYDRO', 'SUP-HYDRO-5.5LB-VAINILLA', 4, 'Vainilla', '5.5 lb', 320.00),
        ('SUP-WHEYPLAT', 'SUP-WHEYPLAT-2LB-CHOCOLATE', 1, 'Chocolate', '2 lb', 150.00),
        ('SUP-WHEYPLAT', 'SUP-WHEYPLAT-2LB-VAINILLA', 2, 'Vainilla', '2 lb', 150.00),
        ('SUP-MASS', 'SUP-MASS-3KG-CHOCOLATE', 1, 'Chocolate', '3 kg', 180.00),
        ('SUP-MASS', 'SUP-MASS-3KG-VAINILLA', 2, 'Vainilla', '3 kg', 180.00),
        ('SUP-CREA', 'SUP-CREA-300G', 1, NULL, '300 g', 70.00),
        ('SUP-BCAA8000', 'SUP-BCAA8000-60SERV-FRUITPUNCH', 1, 'Fruit Punch', '60 serv', 90.00),
        ('SUP-OMEGAKR', 'SUP-OMEGAKR-60SOFTGELS', 1, NULL, '60 softgels', 80.00),
        ('SUP-AGRESS', 'SUP-AGRESS-473ML-FRUITPUNCH', 1, 'Fruit Punch', '473 ml', 110.00),
        ('LVL-ISOGOLD', 'LVL-ISOGOLD-2LB-CHOCOLATE', 1, 'Chocolate', '2 lb', 160.00),
        ('LVL-ISOGOLD', 'LVL-ISOGOLD-2LB-VAINILLA', 2, 'Vainilla', '2 lb', 160.00),
        ('LVL-ISOGOLD', 'LVL-ISOGOLD-2LB-COOKIES', 3, 'Cookies', '2 lb', 160.00),
        ('LVL-ISOGOLD', 'LVL-ISOGOLD-5LB-CHOCOLATE', 4, 'Chocolate', '5 lb', 300.00),
        ('LVL-ISOGOLD', 'LVL-ISOGOLD-5LB-VAINILLA', 5, 'Vainilla', '5 lb', 300.00),
        ('LVL-ISOGOLD', 'LVL-ISOGOLD-5LB-COOKIES', 6, 'Cookies', '5 lb', 300.00),
        ('LVL-WHEYGOLD', 'LVL-WHEYGOLD-2LB-CHOCOLATE', 1, 'Chocolate', '2 lb', 130.00),
        ('LVL-WHEYGOLD', 'LVL-WHEYGOLD-2LB-VAINILLA', 2, 'Vainilla', '2 lb', 130.00),
        ('LVL-WHEYGOLD', 'LVL-WHEYGOLD-2LB-COOKIES', 3, 'Cookies', '2 lb', 130.00),
        ('LVL-WHEYGOLD', 'LVL-WHEYGOLD-5LB-CHOCOLATE', 4, 'Chocolate', '5 lb', 250.00),
        ('LVL-WHEYGOLD', 'LVL-WHEYGOLD-5LB-VAINILLA', 5, 'Vainilla', '5 lb', 250.00),
        ('LVL-WHEYGOLD', 'LVL-WHEYGOLD-5LB-COOKIES', 6, 'Cookies', '5 lb', 250.00),
        ('LVL-MASSPRO', 'LVL-MASSPRO-3KG-COOKIES', 1, 'Cookies', '3 kg', 150.00),
        ('LVL-MASSPRO', 'LVL-MASSPRO-3KG-CHOCOLATE', 2, 'Chocolate', '3 kg', 150.00),
        ('LVL-MASSPRO', 'LVL-MASSPRO-3KG-VAINILLA', 3, 'Vainilla', '3 kg', 150.00),
        ('LVL-CREA1K', 'LVL-CREA1K-1KG', 1, NULL, '1 kg (200 serv)', 190.00),
        ('LVL-BCAA8', 'LVL-BCAA8-60SERV-CITRUSPUNCH', 1, 'Citrus Punch', '60 serv', 90.00),
        ('LVL-BCAA8', 'LVL-BCAA8-60SERV-FRUITPUNCH', 2, 'Fruit Punch', '60 serv', 90.00),
        ('LVL-ASHWA', 'LVL-ASHWA-60GOMITAS', 1, NULL, '60 gomitas', 80.00),
        ('LVL-RESVE', 'LVL-RESVE-60GOMITAS', 1, NULL, '60 gomitas', 80.00),
        ('LVL-RIPPED', 'LVL-RIPPED-60CAPSULAS', 1, NULL, '60 cápsulas', 100.00),
        ('BH-RICECREAM', 'BH-RICECREAM-1.2KG-VAINILLA', 1, 'Vainilla', '1.2 kg', 60.00),
        ('BH-RICECREAM', 'BH-RICECREAM-1.2KG-COOKIES', 2, 'Cookies', '1.2 kg', 60.00),
        ('BH-RICECREAM', 'BH-RICECREAM-1.2KG-CHOCOLATE', 3, 'Chocolate', '1.2 kg', 60.00),
        ('BH-RICECREAM', 'BH-RICECREAM-2.5KG-VAINILLA', 4, 'Vainilla', '2.5 kg', 110.00),
        ('BH-RICECREAM', 'BH-RICECREAM-2.5KG-COOKIES', 5, 'Cookies', '2.5 kg', 110.00),
        ('BH-RICECREAM', 'BH-RICECREAM-2.5KG-CHOCOLATE', 6, 'Chocolate', '2.5 kg', 110.00),
        ('YAVA-EAA', 'YAVA-EAA-300G-GREENAPPLE', 1, 'Green Apple', '300 g', 90.00),
        ('ON-GSWHEY', 'ON-GSWHEY-5LB-DOUBLERICHCHOCOLATE', 1, 'Double Rich Chocolate', '5 lb', 330.00),
        ('ON-GSWHEY', 'ON-GSWHEY-5LB-COOKIESCREAM', 2, 'Cookies & Cream', '5 lb', 330.00),
        ('ON-GSWHEY', 'ON-GSWHEY-5LB-VANILLAICECREAM', 3, 'Vanilla Ice Cream', '5 lb', 330.00),
        ('ON-SERIOUS', 'ON-SERIOUS-6LB-CHOCOLATE', 1, 'Chocolate', '6 lb', 280.00),
        ('ON-SERIOUS', 'ON-SERIOUS-6LB-VAINILLA', 2, 'Vainilla', '6 lb', 280.00),
        ('ON-SERIOUS', 'ON-SERIOUS-12LB-CHOCOLATE', 3, 'Chocolate', '12 lb', 450.00),
        ('ON-SERIOUS', 'ON-SERIOUS-12LB-VAINILLA', 4, 'Vainilla', '12 lb', 450.00),
        ('ON-OPTIMEN', 'ON-OPTIMEN-240TABLETAS', 1, NULL, '240 tabletas', 240.00),
        ('DYM-ISO100', 'DYM-ISO100-5LB-GOURMETVANILLA', 1, 'Gourmet Vanilla', '5 lb', 380.00),
        ('DYM-ISO100', 'DYM-ISO100-5LB-GOURMETCHOCOLATE', 2, 'Gourmet Chocolate', '5 lb', 380.00),
        ('DYM-ISO100', 'DYM-ISO100-5LB-FUDGEBROWNIE', 3, 'Fudge Brownie', '5 lb', 380.00),
        ('ULT-PROSTAR', 'ULT-PROSTAR-2LB-VANILLACREME', 1, 'Vanilla Creme', '2 lb', 90.00),
        ('ULT-PROSTAR', 'ULT-PROSTAR-2LB-CHOCOLATE', 2, 'Chocolate', '2 lb', 90.00),
        ('ULT-PROSTAR', 'ULT-PROSTAR-5LB-VANILLACREME', 3, 'Vanilla Creme', '5 lb', 150.00),
        ('ULT-PROSTAR', 'ULT-PROSTAR-5LB-CHOCOLATE', 4, 'Chocolate', '5 lb', 150.00),
        ('ULT-ISOSENS', 'ULT-ISOSENS-2LB-VANILLABEAN', 1, 'Vanilla Bean', '2 lb', 160.00),
        ('ULT-ISOSENS', 'ULT-ISOSENS-2LB-CHOCOLATE', 2, 'Chocolate', '2 lb', 160.00),
        ('ULT-ISOSENS', 'ULT-ISOSENS-5LB-VANILLABEAN', 3, 'Vanilla Bean', '5 lb', 330.00),
        ('ULT-ISOSENS', 'ULT-ISOSENS-5LB-CHOCOLATE', 4, 'Chocolate', '5 lb', 330.00),
        ('ULT-ISOCOOL', 'ULT-ISOCOOL-5LB-VAINILLA', 1, 'Vainilla', '5 lb', 320.00),
        ('ULT-ISOCOOL', 'ULT-ISOCOOL-5LB-CHOCOLATE', 2, 'Chocolate', '5 lb', 320.00),
        ('SCI-ANAISO', 'SCI-ANAISO-2KG-VAINILLA', 1, 'Vainilla', '2 kg', 280.00),
        ('SCI-WHEYISO', 'SCI-WHEYISO-2KG-COOKIESCREAM', 1, 'Cookies & Cream', '2 kg', 280.00),
        ('SCI-WHEYISO', 'SCI-WHEYISO-2KG-CHOCOLATE', 2, 'Chocolate', '2 kg', 280.00),
        ('SCI-HOTBLOOD', 'SCI-HOTBLOOD-700G-PINKLEMONADE', 1, 'Pink Lemonade', '700 g', 150.00),
        ('PS-DIESEL', 'PS-DIESEL-5LB-STRAWBERRY', 1, 'Strawberry', '5 lb', 330.00),
        ('PS-DIESEL', 'PS-DIESEL-5LB-CHOCOLATE', 2, 'Chocolate', '5 lb', 330.00),
        ('PS-DIESEL', 'PS-DIESEL-5LB-VANILLA', 3, 'Vanilla', '5 lb', 330.00),
        ('PS-CREA', 'PS-CREA-400G', 1, NULL, '400 g (80 serv)', 110.00),
        ('PS-CREA', 'PS-CREA-1KG', 2, NULL, '1 kg (200 serv)', 190.00),
        ('BSN-SYNTHA6', 'BSN-SYNTHA6-5LB-CHOCOLATEMILKSHAKE', 1, 'Chocolate Milkshake', '5 lb', 300.00),
        ('BSN-SYNTHA6', 'BSN-SYNTHA6-5LB-VANILLAICECREAM', 2, 'Vanilla Ice Cream', '5 lb', 300.00),
        ('APP-ISOXP', 'APP-ISOXP-1KG-CHOCOLATEDESSERT', 1, 'Chocolate Dessert', '1 kg', 190.00),
        ('APP-ISOXP', 'APP-ISOXP-1.8KG-VANILLA', 2, 'Vanilla', '1.8 kg', 300.00),
        ('APP-ISOXP', 'APP-ISOXP-1.8KG-CHOCOLATEDESSERT', 3, 'Chocolate Dessert', '1.8 kg', 300.00),
        ('APP-RICE', 'APP-RICE-1KG-TOFFEEBISCUIT', 1, 'Toffee Biscuit', '1 kg', 90.00),
        ('APP-RICE', 'APP-RICE-1KG-RASPBERRYRIPPLE', 2, 'Raspberry Ripple', '1 kg', 90.00),
        ('APP-GLUTA', 'APP-GLUTA-500G', 1, NULL, '500 g', 120.00),
        ('APP-BETA', 'APP-BETA-500G', 1, NULL, '500 g', 120.00),
        ('OS-ISOGOLD', 'OS-ISOGOLD-5LB-VANILLASWIRL', 1, 'Vanilla Swirl', '5 lb', 300.00),
        ('OS-ISOGOLD', 'OS-ISOGOLD-5LB-CHOCOLATE', 2, 'Chocolate', '5 lb', 300.00),
        ('ISOPURE-ZC', 'ISOPURE-ZC-3LB-CREAMYVANILLA', 1, 'Creamy Vanilla', '3 lb', 280.00),
        ('ISOPURE-ZC', 'ISOPURE-ZC-3LB-DUTCHCHOCOLATE', 2, 'Dutch Chocolate', '3 lb', 280.00),
        ('KL-LEVROWHEY', 'KL-LEVROWHEY-2KG-CHOCOLATE', 1, 'Chocolate', '2 kg', 230.00),
        ('KL-LEVROWHEY', 'KL-LEVROWHEY-2KG-VAINILLA', 2, 'Vainilla', '2 kg', 230.00),
        ('KL-MMM', 'KL-MMM-385G', 1, NULL, '385 g', 140.00),
        ('KL-SCATTER', 'KL-SCATTER-270G-ICYBLUERAZZ', 1, 'Icy Blue Razz', '270 g', 120.00),
        ('KL-ALPHATX9', 'KL-ALPHATX9-270G', 1, NULL, '270 g', 180.00),
        ('MM-CARNIVOR', 'MM-CARNIVOR-6LB-CHOCOLATEFUDGE', 1, 'Chocolate Fudge', '6 lb', 300.00),
        ('MM-CARNIVOR', 'MM-CARNIVOR-6LB-VANILLACARAMEL', 2, 'Vanilla Caramel', '6 lb', 300.00),
        ('MUT-MASS', 'MUT-MASS-5LB-TRIPLECHOCOLATE', 1, 'Triple Chocolate', '5 lb', 220.00),
        ('MUT-MASS', 'MUT-MASS-5LB-VANILLAICECREAM', 2, 'Vanilla Ice Cream', '5 lb', 220.00),
        ('MUT-MADNESS', 'MUT-MADNESS-270G-PEACHMANGO', 1, 'Peach Mango', '270 g (30 serv)', 140.00),
        ('RC-KINGMASS', 'RC-KINGMASS-15LB-VANILLAICECREAM', 1, 'Vanilla Ice Cream', '15 lb', 420.00),
        ('RC-KINGMASS', 'RC-KINGMASS-15LB-CHOCOLATE', 2, 'Chocolate', '15 lb', 420.00),
        ('RC-VITAXS', 'RC-VITAXS-120TABLETAS', 1, NULL, '120 tabletas', 90.00),
        ('EVO-CREA', 'EVO-CREA-300G', 1, NULL, '300 g', 110.00),
        ('EVO-EVPAQ', 'EVO-EVPAQ-473ML-WATERMELON', 1, 'Watermelon', '473 ml', 150.00),
        ('EVO-EVPAQ', 'EVO-EVPAQ-473ML-GRAPE', 2, 'Grape', '473 ml', 150.00),
        ('INS-CREA300', 'INS-CREA300-300G', 1, NULL, '300 g (60 serv)', 80.00),
        ('INS-PSYCHOTIC', 'INS-PSYCHOTIC-30SERV-FRUITPUNCH', 1, 'Fruit Punch', '30 serv', 150.00),
        ('INS-PSYCHOTIC', 'INS-PSYCHOTIC-30SERV-GRAPE', 2, 'Grape', '30 serv', 150.00),
        ('INS-PSYCHOTIC', 'INS-PSYCHOTIC-60SERV-GRAPE', 3, 'Grape', '60 serv', 230.00),
        ('DP-CREA500', 'DP-CREA500-500G', 1, NULL, '500 g (100 serv)', 120.00),
        ('MET-CREA', 'MET-CREA-1KG', 1, NULL, '1 kg', 160.00),
        ('MET-CITRU', 'MET-CITRU-300G', 1, NULL, '300 g', 100.00),
        ('MET-NAC', 'MET-NAC-90CAPSULAS', 1, NULL, '90 cápsulas', 80.00),
        ('TL-JOKER', 'TL-JOKER-300G-BLOODYORANGE', 1, 'Bloody Orange', '300 g (30 serv)', 125.00),
        ('TL-JOKER', 'TL-JOKER-300G-MANGO', 2, 'Mango', '300 g (30 serv)', 125.00),
        ('TL-MANIAC', 'TL-MANIAC-50SERV-WATERMELON', 1, 'Watermelon', '50 serv', 120.00),
        ('FTX-FOCKUZ', 'FTX-FOCKUZ-30SERV-FRUITPASSION', 1, 'Fruit Passion', '30 serv', 100.00),
        ('NC-MAGGLY', 'NC-MAGGLY-250G', 1, NULL, '250 g', 90.00),
        ('NC-CITRU', 'NC-CITRU-180CAPSULAS', 1, NULL, '180 cápsulas', 110.00),
        ('NC-MELA', 'NC-MELA-180GOMITAS', 1, NULL, '180 gomitas', 60.00),
        ('WM-OMEGA3', 'WM-OMEGA3-90SOFTGELS', 1, NULL, '90 softgels', 60.00),
        ('WM-B12', 'WM-B12-100TABLETAS', 1, NULL, '100 tabletas', 50.00),
        ('WM-SELENIO', 'WM-SELENIO-100TABLETAS', 1, NULL, '100 tabletas', 45.00),
        ('WM-GLUCOS', 'WM-GLUCOS-60TABLETAS', 1, NULL, '60 tabletas', 70.00),
        ('WM-MAGCIT', 'WM-MAGCIT-60TABLETAS', 1, NULL, '60 tabletas', 55.00),
        ('WM-CALMAG', 'WM-CALMAG-100TABLETAS', 1, NULL, '100 tabletas', 50.00),
        ('WM-C1000', 'WM-C1000-100TABLETAS', 1, NULL, '100 tabletas', 55.00),
        ('WM-C500', 'WM-C500-250TABLETAS', 1, NULL, '250 tabletas', 55.00),
        ('VD-KIDSC', 'VD-KIDSC-60GOMITAS', 1, NULL, '60 gomitas', 50.00);

    CREATE TEMP TABLE t_reemplaza (producto text, legacy_id int) ON COMMIT DROP;
    INSERT INTO t_reemplaza VALUES
        ('UN-NITRO', 63),
        ('UN-NITRO', 64),
        ('UN-NITRO', 65),
        ('UN-ISO90', 60),
        ('UN-ISO90', 61),
        ('UN-ISO90', 62),
        ('UN-WHEYPRO', 66),
        ('UN-WHEYPRO', 67),
        ('UN-WHEYPRO', 68),
        ('UN-BIGM', 56),
        ('UN-BIGM', 57),
        ('UN-BIGM', 58),
        ('UN-BCAA6000', 84),
        ('UN-BCAA6000', 85),
        ('ADN-ISOPRO', 91),
        ('ADN-ISOPRO', 92),
        ('ADN-WHEYPRO', 89),
        ('ADN-WHEYPRO', 90),
        ('ADN-PROMASS', 74),
        ('ADN-PROMASS', 75),
        ('ADN-PROMASS', 88),
        ('FF-FEMPRO', 69),
        ('INN-ONEWHEY', 80),
        ('INN-WHEYPOW', 81),
        ('INN-ONEISO', 79),
        ('INN-ONEMASS', 82),
        ('INN-LADYGAIN', 76),
        ('SUP-HYDRO', 93),
        ('SUP-HYDRO', 94),
        ('SUP-MASS', 95),
        ('SUP-AGRESS', 50),
        ('ULT-PROSTAR', 97),
        ('INS-PSYCHOTIC', 41),
        ('TL-JOKER', 51),
        ('TL-MANIAC', 52);

    -- Categorías y marcas
    FOR r IN SELECT DISTINCT categoria AS nombre FROM t_prod LOOP
        IF NOT EXISTS (SELECT 1 FROM categorias WHERE empresa_id = v_empresa AND f_normalizar(nombre) = f_normalizar(r.nombre) AND deleted_at IS NULL) THEN
            INSERT INTO categorias (empresa_id, nombre) VALUES (v_empresa, r.nombre);
        END IF;
    END LOOP;
    FOR r IN SELECT DISTINCT marca AS nombre FROM t_prod LOOP
        IF NOT EXISTS (SELECT 1 FROM marcas WHERE empresa_id = v_empresa AND f_normalizar(nombre) = f_normalizar(r.nombre) AND deleted_at IS NULL) THEN
            INSERT INTO marcas (empresa_id, nombre) VALUES (v_empresa, r.nombre);
        END IF;
    END LOOP;

    -- Atributos Sabor y Presentación con sus valores
    SELECT id INTO v_sabor FROM atributos WHERE empresa_id = v_empresa AND f_normalizar(nombre) = f_normalizar('Sabor') AND deleted_at IS NULL LIMIT 1;
    IF v_sabor IS NULL THEN
        INSERT INTO atributos (empresa_id, nombre, orden) VALUES (v_empresa, 'Sabor', 1) RETURNING id INTO v_sabor;
    END IF;
    SELECT id INTO v_pres FROM atributos WHERE empresa_id = v_empresa AND f_normalizar(nombre) = f_normalizar('Presentación') AND deleted_at IS NULL LIMIT 1;
    IF v_pres IS NULL THEN
        INSERT INTO atributos (empresa_id, nombre, orden) VALUES (v_empresa, 'Presentación', 2) RETURNING id INTO v_pres;
    END IF;
    FOR r IN SELECT DISTINCT sabor AS valor FROM t_var WHERE sabor IS NOT NULL LOOP
        IF NOT EXISTS (SELECT 1 FROM atributo_valores WHERE atributo_id = v_sabor AND f_normalizar(valor) = f_normalizar(r.valor)) THEN
            INSERT INTO atributo_valores (empresa_id, atributo_id, valor) VALUES (v_empresa, v_sabor, r.valor);
        END IF;
    END LOOP;
    FOR r IN SELECT DISTINCT presentacion AS valor FROM t_var LOOP
        IF NOT EXISTS (SELECT 1 FROM atributo_valores WHERE atributo_id = v_pres AND f_normalizar(valor) = f_normalizar(r.valor)) THEN
            INSERT INTO atributo_valores (empresa_id, atributo_id, valor) VALUES (v_empresa, v_pres, r.valor);
        END IF;
    END LOOP;

    -- Productos (se reconocen por el código de su primera variante)
    FOR r IN SELECT * FROM t_prod LOOP
        SELECT v.producto_id INTO v_prod
          FROM producto_variantes v JOIN t_var t ON t.codigo = v.codigo
         WHERE v.empresa_id = v_empresa AND t.producto = r.codigo AND v.deleted_at IS NULL LIMIT 1;

        IF v_prod IS NULL THEN
            SELECT id INTO v_cat FROM categorias WHERE empresa_id = v_empresa AND f_normalizar(nombre) = f_normalizar(r.categoria) AND deleted_at IS NULL LIMIT 1;
            SELECT id INTO v_marca FROM marcas WHERE empresa_id = v_empresa AND f_normalizar(nombre) = f_normalizar(r.marca) AND deleted_at IS NULL LIMIT 1;
            SELECT count(*) INTO v_nvar FROM t_var WHERE producto = r.codigo;
            INSERT INTO productos (empresa_id, categoria_id, marca_id, tipo, nombre, nombre_corto, unidad_medida, tiene_variantes, procedencia)
            VALUES (v_empresa, v_cat, v_marca, 'BIEN', r.nombre, left(r.nombre, 40), 'UND', v_nvar > 1, r.procedencia)
            RETURNING id INTO v_prod;
            v_nuevos := v_nuevos + 1;

            FOR x IN SELECT * FROM t_var WHERE producto = r.codigo ORDER BY orden LOOP
                INSERT INTO skus (empresa_id, codigo, nombre, unidad_base, es_compartido, controla_lotes)
                VALUES (v_empresa, x.codigo, r.nombre || ' · ' || concat_ws(' · ', x.sabor, x.presentacion), 'UND', false, false)
                RETURNING id INTO v_sku;
                INSERT INTO producto_variantes (empresa_id, producto_id, sku_id, factor_sku, codigo, nombre, precio_venta, es_principal, orden)
                VALUES (v_empresa, v_prod, v_sku, 1, x.codigo, concat_ws(' · ', x.sabor, x.presentacion), x.precio, x.orden = 1, x.orden)
                RETURNING id INTO v_var;
                IF x.sabor IS NOT NULL THEN
                    SELECT id INTO v_val FROM atributo_valores WHERE atributo_id = v_sabor AND f_normalizar(valor) = f_normalizar(x.sabor) LIMIT 1;
                    INSERT INTO variante_valores (empresa_id, variante_id, atributo_id, atributo_valor_id) VALUES (v_empresa, v_var, v_sabor, v_val);
                END IF;
                SELECT id INTO v_val FROM atributo_valores WHERE atributo_id = v_pres AND f_normalizar(valor) = f_normalizar(x.presentacion) LIMIT 1;
                INSERT INTO variante_valores (empresa_id, variante_id, atributo_id, atributo_valor_id) VALUES (v_empresa, v_var, v_pres, v_val);
            END LOOP;
        END IF;

        -- Imagen: se agrega si el producto aún no tiene ninguna
        IF r.img_url IS NOT NULL AND NOT EXISTS (SELECT 1 FROM producto_imagenes WHERE producto_id = v_prod) THEN
            INSERT INTO producto_imagenes (empresa_id, producto_id, origen, url, r2_key, mime_type, ancho, alto, peso_bytes, orden)
            VALUES (v_empresa, v_prod, 'LOCAL', r.img_url, r.img_key, 'image/webp', r.ancho, r.alto, r.peso_bytes, 1);
        END IF;
    END LOOP;

    -- Productos del sistema anterior que estos reemplazan
    FOR r IN
        SELECT t.producto, t.legacy_id, p.id AS producto_id, p.nombre
          FROM t_reemplaza t
          JOIN producto_variantes v ON v.codigo = 'CF-REAL-' || lpad(t.legacy_id::text, 3, '0') AND v.empresa_id = v_empresa AND v.deleted_at IS NULL
          JOIN productos p ON p.id = v.producto_id AND p.deleted_at IS NULL
    LOOP
        IF EXISTS (SELECT 1 FROM producto_variantes v JOIN stock s ON s.sku_id = v.sku_id
                    WHERE v.producto_id = r.producto_id AND s.cantidad <> 0)
           OR EXISTS (SELECT 1 FROM venta_detalles d WHERE d.producto_id = r.producto_id) THEN
            RAISE NOTICE 'Se mantiene "%" (tiene stock o ventas); pase su stock a las variantes de % y desactívelo.', r.nombre, r.producto;
        ELSE
            UPDATE producto_variantes SET deleted_at = now(), activo = false, es_principal = false WHERE producto_id = r.producto_id;
            UPDATE productos SET deleted_at = now(), activo = false WHERE id = r.producto_id;
        END IF;
    END LOOP;

    RAISE NOTICE 'Seed productos fotografiados: % productos nuevos (empresa %)', v_nuevos, v_empresa;
END;
$$;
