-- =============================================================================
-- Cultura Fit · 006 · Productos del catálogo mayorista 2026 (CATALOGO FINAL.pdf)
-- 95 productos que faltaban, una variante por presentación, SIN precio (0.00)
-- y SIN stock: se completan desde el panel. Sabores: se agregan al recibir mercadería.
-- También pone foto a 20 productos ya existentes que no tenían ninguna.
-- Imágenes WebP 500x500 recortadas del catálogo en backend/uploads/catalogo/culturafit/mayorista/.
-- Idempotente: no duplica (por código de variante o por nombre) ni pisa cambios.
-- Requiere la migración 024 y los seeds 004/005.
-- =============================================================================
DO $$
DECLARE
    v_empresa uuid;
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
    v_fotos   int := 0;
BEGIN
    SELECT id INTO v_empresa FROM empresas WHERE ruc = '20000000001' AND activo ORDER BY created_at LIMIT 1;
    IF v_empresa IS NULL THEN
        SELECT id INTO v_empresa FROM empresas WHERE activo ORDER BY created_at LIMIT 1;
    END IF;
    IF v_empresa IS NULL THEN
        RAISE NOTICE '006_catalogo_mayorista: no hay empresa activa; omitiendo seed.';
        RETURN;
    END IF;

    CREATE TEMP TABLE t_prod (codigo text, nombre text, categoria text, marca text, procedencia text,
                              img_url text, img_key text, peso_bytes integer) ON COMMIT DROP;
    INSERT INTO t_prod VALUES
        ('UN-COLLAGENPRO', 'Collagen Pro Universe Nutrition', 'VITAMINAS Y SALUD', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/un-collagenpro.webp', 'catalogo/culturafit/mayorista/un-collagenpro.webp', 19934),
        ('UN-XB', 'XB Suplemento Nutricional Universe Nutrition', 'BEBIDAS', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/un-xb.webp', 'catalogo/culturafit/mayorista/un-xb.webp', 30620),
        ('UN-GLUTAMINE', '100% Glutamine Universe Nutrition', 'AMINOÁCIDOS', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/un-glutamine.webp', 'catalogo/culturafit/mayorista/un-glutamine.webp', 22948),
        ('UN-CITRULLINE', 'L-Citrulline Malate 2:1 Universe Nutrition', 'AMINOÁCIDOS', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/un-citrulline.webp', 'catalogo/culturafit/mayorista/un-citrulline.webp', 22898),
        ('UN-BETAALANINE', 'Beta Alanine Universe Nutrition', 'AMINOÁCIDOS', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/un-betaalanine.webp', 'catalogo/culturafit/mayorista/un-betaalanine.webp', 20906),
        ('UN-PROTEINDT', 'Protein DT Universe Nutrition', 'PROTEÍNAS', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/un-proteindt.webp', 'catalogo/culturafit/mayorista/un-proteindt.webp', 19224),
        ('UN-DIABOLUS', 'Diabolus Pre-Workout Universe Nutrition', 'PRE-ENTRENOS', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/un-diabolus.webp', 'catalogo/culturafit/mayorista/un-diabolus.webp', 45456),
        ('ADN-PROWHEY', 'Pro Whey ADN', 'PROTEÍNAS', 'ADN', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/adn-prowhey.webp', 'catalogo/culturafit/mayorista/adn-prowhey.webp', 16286),
        ('ADN-BETAALANINE', 'Beta Alanine ADN', 'AMINOÁCIDOS', 'ADN', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/adn-betaalanine.webp', 'catalogo/culturafit/mayorista/adn-betaalanine.webp', 19640),
        ('ADN-CITRULLINE', '100% Citrulline Malate 2:1 ADN', 'AMINOÁCIDOS', 'ADN', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/adn-citrulline.webp', 'catalogo/culturafit/mayorista/adn-citrulline.webp', 22146),
        ('DP-CREAMYRICE', 'Creamy Rice Cereal Dragon Pharma', 'CARBOHIDRATOS', 'DRAGON PHARMA', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/dp-creamyrice.webp', 'catalogo/culturafit/mayorista/dp-creamyrice.webp', 22902),
        ('SYN-GOLIATH', 'Goliath Mass Gainer Syntrax', 'GANADORES DE PESO', 'SYNTRAX', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/syn-goliath.webp', 'catalogo/culturafit/mayorista/syn-goliath.webp', 22804),
        ('PS-HULK', 'Hulk Clean Mass Gainer Perfect Sports', 'GANADORES DE PESO', 'PERFECT SPORTS', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/ps-hulk.webp', 'catalogo/culturafit/mayorista/ps-hulk.webp', 27222),
        ('USN-NUTRIWHEY', 'Nutri Whey USN', 'PROTEÍNAS', 'USN', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/usn-nutriwhey.webp', 'catalogo/culturafit/mayorista/usn-nutriwhey.webp', 20878),
        ('SYN-MATRIX', 'Matrix Syntrax', 'PROTEÍNAS', 'SYNTRAX', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/syn-matrix.webp', 'catalogo/culturafit/mayorista/syn-matrix.webp', 24260),
        ('SYN-WHEYSHAKE', 'Whey Shake Syntrax', 'PROTEÍNAS', 'SYNTRAX', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/syn-wheyshake.webp', 'catalogo/culturafit/mayorista/syn-wheyshake.webp', 18134),
        ('YL-ELITEWHEY', 'Elite Whey Protein Yava Labs', 'PROTEÍNAS', 'YAVA LABS', NULL, '/uploads/catalogo/culturafit/mayorista/yl-elitewhey.webp', 'catalogo/culturafit/mayorista/yl-elitewhey.webp', 23686),
        ('SYN-NECTAR', 'Nectar Whey Isolate Syntrax', 'PROTEÍNAS', 'SYNTRAX', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/syn-nectar.webp', 'catalogo/culturafit/mayorista/syn-nectar.webp', 22204),
        ('SCI-100WHEY', '100% Whey Protein Professional Scitec Nutrition', 'PROTEÍNAS', 'SCITEC NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/sci-100whey.webp', 'catalogo/culturafit/mayorista/sci-100whey.webp', 19998),
        ('DYM-ELITE', 'Elite 100% Whey Dymatize', 'PROTEÍNAS', 'DYMATIZE', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/dym-elite.webp', 'catalogo/culturafit/mayorista/dym-elite.webp', 21330),
        ('KL-ANABOLICISO', 'Anabolic Iso Whey Kevin Levrone', 'PROTEÍNAS', 'KEVIN LEVRONE', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/kl-anaboliciso.webp', 'catalogo/culturafit/mayorista/kl-anaboliciso.webp', 21040),
        ('MM-CARNIVOR', 'Carnivor Beef Protein MuscleMeds', 'PROTEÍNAS', 'MUSCLEMEDS', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/mm-carnivor.webp', 'catalogo/culturafit/mayorista/mm-carnivor.webp', 22028),
        ('ON-GSISOLATE', 'Gold Standard 100% Isolate Optimum Nutrition', 'PROTEÍNAS', 'OPTIMUM NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/on-gsisolate.webp', 'catalogo/culturafit/mayorista/on-gsisolate.webp', 20384),
        ('AN-BEEFXP', 'Beef-XP Applied Nutrition', 'PROTEÍNAS', 'APPLIED NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/an-beefxp.webp', 'catalogo/culturafit/mayorista/an-beefxp.webp', 26258),
        ('NTX-ISOFIT', 'Isofit Nutrex', 'PROTEÍNAS', 'NUTREX', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/ntx-isofit.webp', 'catalogo/culturafit/mayorista/ntx-isofit.webp', 17772),
        ('AN-PLANT', 'Plant Protein Applied Nutrition', 'PROTEÍNAS', 'APPLIED NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/an-plant.webp', 'catalogo/culturafit/mayorista/an-plant.webp', 28118),
        ('KL-LEVROISO', 'Levro Iso Whey Kevin Levrone', 'PROTEÍNAS', 'KEVIN LEVRONE', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/kl-levroiso.webp', 'catalogo/culturafit/mayorista/kl-levroiso.webp', 20572),
        ('MUT-HARDCOREISO', 'Hard Core Iso Mutant', 'PROTEÍNAS', 'MUTANT', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/mut-hardcoreiso.webp', 'catalogo/culturafit/mayorista/mut-hardcoreiso.webp', 24214),
        ('LAP-ISOTRIPLE', 'Iso Triple Zero Laperva', 'PROTEÍNAS', 'LAPERVA', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/lap-isotriple.webp', 'catalogo/culturafit/mayorista/lap-isotriple.webp', 19018),
        ('MYP-IMPACT', 'Impact Creatine MyProtein', 'CREATINAS', 'MYPROTEIN', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/myp-impact.webp', 'catalogo/culturafit/mayorista/myp-impact.webp', 15588),
        ('ALX-CREATINE', 'Creatine Allmax', 'CREATINAS', 'ALLMAX', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/alx-creatine.webp', 'catalogo/culturafit/mayorista/alx-creatine.webp', 25252),
        ('GAT-CREATINE', 'Creatine GAT Sport', 'CREATINAS', 'GAT SPORT', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/gat-creatine.webp', 'catalogo/culturafit/mayorista/gat-creatine.webp', 18882),
        ('PSP-CREATINE', 'Creatine Monohydrate ProSupps', 'CREATINAS', 'PROSUPPS', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/psp-creatine.webp', 'catalogo/culturafit/mayorista/psp-creatine.webp', 22862),
        ('NTX-CREATINE', 'Creatine Monohydrate Nutrex', 'CREATINAS', 'NUTREX', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/ntx-creatine.webp', 'catalogo/culturafit/mayorista/ntx-creatine.webp', 30270),
        ('MUT-CREATINE', 'Creatine Mutant', 'CREATINAS', 'MUTANT', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/mut-creatine.webp', 'catalogo/culturafit/mayorista/mut-creatine.webp', 26776),
        ('OS-CREATINE', 'Micronized Creatine One Science', 'CREATINAS', 'ONE SCIENCE', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/os-creatine.webp', 'catalogo/culturafit/mayorista/os-creatine.webp', 25466),
        ('IL-PSYGOLD', 'Psychotic Gold Insane Labz', 'PRE-ENTRENOS', 'INSANE LABS', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/il-psygold.webp', 'catalogo/culturafit/mayorista/il-psygold.webp', 35324),
        ('BT-BLACKBLOOD', 'Black Blood BioTechUSA', 'PRE-ENTRENOS', 'BIOTECHUSA', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/bt-blackblood.webp', 'catalogo/culturafit/mayorista/bt-blackblood.webp', 25930),
        ('KL-SHAABOOM', 'Shaaboom Pump Kevin Levrone', 'PRE-ENTRENOS', 'KEVIN LEVRONE', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/kl-shaaboom.webp', 'catalogo/culturafit/mayorista/kl-shaaboom.webp', 29136),
        ('DP-VENOM', 'Venom Dragon Pharma', 'PRE-ENTRENOS', 'DRAGON PHARMA', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/dp-venom.webp', 'catalogo/culturafit/mayorista/dp-venom.webp', 32846),
        ('DP-VENOMINF', 'Venom Inferno Dragon Pharma', 'PRE-ENTRENOS', 'DRAGON PHARMA', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/dp-venominf.webp', 'catalogo/culturafit/mayorista/dp-venominf.webp', 33902),
        ('AN-ABEPRE', 'ABE Pre-Workout Applied Nutrition', 'PRE-ENTRENOS', 'APPLIED NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/an-abepre.webp', 'catalogo/culturafit/mayorista/an-abepre.webp', 32416),
        ('SN-AGGPUMP', 'Aggressive Pump Supreme Nutrition', 'PRE-ENTRENOS', 'SUPREME NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/sn-aggpump.webp', 'catalogo/culturafit/mayorista/sn-aggpump.webp', 27254),
        ('GAT-CAFFEINE', 'Caffeine GAT Sport', 'PRE-ENTRENOS', 'GAT SPORT', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/gat-caffeine.webp', 'catalogo/culturafit/mayorista/gat-caffeine.webp', 14322),
        ('ON-AMINOENERGY', 'Amino Energy Optimum Nutrition', 'AMINOÁCIDOS', 'OPTIMUM NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/on-aminoenergy.webp', 'catalogo/culturafit/mayorista/on-aminoenergy.webp', 15880),
        ('UL-BCAA12000', 'BCAA 12000 Ultimate Nutrition', 'AMINOÁCIDOS', 'ULTIMATE NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/ul-bcaa12000.webp', 'catalogo/culturafit/mayorista/ul-bcaa12000.webp', 20306),
        ('AN-AAKG', 'AAKG Applied Nutrition', 'AMINOÁCIDOS', 'APPLIED NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/an-aakg.webp', 'catalogo/culturafit/mayorista/an-aakg.webp', 25582),
        ('KL-EAA', 'EAA Kevin Levrone', 'AMINOÁCIDOS', 'KEVIN LEVRONE', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/kl-eaa.webp', 'catalogo/culturafit/mayorista/kl-eaa.webp', 20204),
        ('SCI-BCAAXPRESS', 'BCAA + Glutamine Xpress Scitec Nutrition', 'AMINOÁCIDOS', 'SCITEC NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/sci-bcaaxpress.webp', 'catalogo/culturafit/mayorista/sci-bcaaxpress.webp', 21844),
        ('SCI-EAAXPRESS', 'EAA Xpress Scitec Nutrition', 'AMINOÁCIDOS', 'SCITEC NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/sci-eaaxpress.webp', 'catalogo/culturafit/mayorista/sci-eaaxpress.webp', 20082),
        ('LP-GLUTAMINE', 'L-Glutamine Micronized Level Pro', 'AMINOÁCIDOS', 'LEVEL PRO', NULL, '/uploads/catalogo/culturafit/mayorista/lp-glutamine.webp', 'catalogo/culturafit/mayorista/lp-glutamine.webp', 22230),
        ('NTX-EAA', 'EAA+ Hydration Nutrex', 'AMINOÁCIDOS', 'NUTREX', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/ntx-eaa.webp', 'catalogo/culturafit/mayorista/ntx-eaa.webp', 20514),
        ('BSN-AMINOX', 'Amino X BSN', 'AMINOÁCIDOS', 'BSN', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/bsn-aminox.webp', 'catalogo/culturafit/mayorista/bsn-aminox.webp', 18332),
        ('AN-BCAA', 'BCAA Amino Hydrate Applied Nutrition', 'AMINOÁCIDOS', 'APPLIED NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/an-bcaa.webp', 'catalogo/culturafit/mayorista/an-bcaa.webp', 19658),
        ('WM-ZINC', 'Zinc Gluconate 50 mg Windmill', 'VITAMINAS Y SALUD', 'WINDMILL', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/wm-zinc.webp', 'catalogo/culturafit/mayorista/wm-zinc.webp', 17704),
        ('WM-SAWPALMETTO', 'Saw Palmetto 560 mg Windmill', 'VITAMINAS Y SALUD', 'WINDMILL', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/wm-sawpalmetto.webp', 'catalogo/culturafit/mayorista/wm-sawpalmetto.webp', 19956),
        ('WM-MELATONIN', 'Melatonin 1 mg Windmill', 'VITAMINAS Y SALUD', 'WINDMILL', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/wm-melatonin.webp', 'catalogo/culturafit/mayorista/wm-melatonin.webp', 16208),
        ('WM-BIOTIN', 'Biotin 5000 mcg Windmill', 'VITAMINAS Y SALUD', 'WINDMILL', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/wm-biotin.webp', 'catalogo/culturafit/mayorista/wm-biotin.webp', 14564),
        ('NC-MILKTHISTLE', 'Milk Thistle Nutricost', 'VITAMINAS Y SALUD', 'NUTRICOST', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/nc-milkthistle.webp', 'catalogo/culturafit/mayorista/nc-milkthistle.webp', 16904),
        ('NC-BETAALANINE', 'Beta-Alanine Nutricost', 'AMINOÁCIDOS', 'NUTRICOST', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/nc-betaalanine.webp', 'catalogo/culturafit/mayorista/nc-betaalanine.webp', 20000),
        ('NC-ARGORNITHINE', 'L-Arginine + L-Ornithine Nutricost', 'AMINOÁCIDOS', 'NUTRICOST', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/nc-argornithine.webp', 'catalogo/culturafit/mayorista/nc-argornithine.webp', 14808),
        ('NC-VITAMINE', 'Vitamin E 400 IU Nutricost', 'VITAMINAS Y SALUD', 'NUTRICOST', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/nc-vitamine.webp', 'catalogo/culturafit/mayorista/nc-vitamine.webp', 16518),
        ('NC-ASHWAGANDHA', 'Ashwagandha 600 mg Nutricost', 'VITAMINAS Y SALUD', 'NUTRICOST', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/nc-ashwagandha.webp', 'catalogo/culturafit/mayorista/nc-ashwagandha.webp', 16858),
        ('NC-ARGININE', 'L-Arginine Nutricost', 'AMINOÁCIDOS', 'NUTRICOST', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/nc-arginine.webp', 'catalogo/culturafit/mayorista/nc-arginine.webp', 18440),
        ('NC-MAGCITRATE', 'Magnesium Citrate 420 mg Nutricost', 'VITAMINAS Y SALUD', 'NUTRICOST', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/nc-magcitrate.webp', 'catalogo/culturafit/mayorista/nc-magcitrate.webp', 16034),
        ('NC-PROBIOTIC', 'Probiotic Complex Nutricost', 'VITAMINAS Y SALUD', 'NUTRICOST', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/nc-probiotic.webp', 'catalogo/culturafit/mayorista/nc-probiotic.webp', 15680),
        ('NC-CITRULLINE', 'L-Citrulline Nutricost', 'AMINOÁCIDOS', 'NUTRICOST', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/nc-citrulline.webp', 'catalogo/culturafit/mayorista/nc-citrulline.webp', 18062),
        ('GAS-OMEGA3', 'Omega-3 Gaspari Nutrition', 'VITAMINAS Y SALUD', 'GASPARI NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/gas-omega3.webp', 'catalogo/culturafit/mayorista/gas-omega3.webp', 18268),
        ('EVO-OMEGA3', 'Omega 3 Evogen', 'VITAMINAS Y SALUD', 'EVOGEN', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/evo-omega3.webp', 'catalogo/culturafit/mayorista/evo-omega3.webp', 17164),
        ('YL-OMEGA3', 'Omega 3 Yava Labs', 'VITAMINAS Y SALUD', 'YAVA LABS', NULL, '/uploads/catalogo/culturafit/mayorista/yl-omega3.webp', 'catalogo/culturafit/mayorista/yl-omega3.webp', 21932),
        ('UL-OMEGA3', 'Omega 3 Ultimate Nutrition', 'VITAMINAS Y SALUD', 'ULTIMATE NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/ul-omega3.webp', 'catalogo/culturafit/mayorista/ul-omega3.webp', 17640),
        ('MT-MULTI', 'Multi Vitamin MuscleTech', 'VITAMINAS Y SALUD', 'MUSCLETECH', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/mt-multi.webp', 'catalogo/culturafit/mayorista/mt-multi.webp', 18844),
        ('GAT-MULTITEST', 'Men''s Multi + Test GAT Sport', 'VITAMINAS Y SALUD', 'GAT SPORT', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/gat-multitest.webp', 'catalogo/culturafit/mayorista/gat-multitest.webp', 34000),
        ('ON-OPTIWOMEN', 'Opti-Women Optimum Nutrition', 'VITAMINAS Y SALUD', 'OPTIMUM NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/on-optiwomen.webp', 'catalogo/culturafit/mayorista/on-optiwomen.webp', 18042),
        ('PS-COLLAGEN', 'Collagen Perfect Sports', 'VITAMINAS Y SALUD', 'PERFECT SPORTS', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/ps-collagen.webp', 'catalogo/culturafit/mayorista/ps-collagen.webp', 28472),
        ('SN-FIREXT', 'Fire XT Supreme Nutrition', 'QUEMADORES', 'SUPREME NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/sn-firext.webp', 'catalogo/culturafit/mayorista/sn-firext.webp', 18542),
        ('UL-CARBBLOC', 'Carb Bloc Ultimate Nutrition', 'QUEMADORES', 'ULTIMATE NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/ul-carbbloc.webp', 'catalogo/culturafit/mayorista/ul-carbbloc.webp', 17822),
        ('WAR-CRISP', 'Protein Crisp Bar Warrior', 'SNACKS PROTEICOS', 'WARRIOR', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/war-crisp.webp', 'catalogo/culturafit/mayorista/war-crisp.webp', 34428),
        ('WAR-RAW', 'Raw Protein Bar Warrior', 'SNACKS PROTEICOS', 'WARRIOR', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/war-raw.webp', 'catalogo/culturafit/mayorista/war-raw.webp', 41372),
        ('AN-ABEDRINK', 'ABE Energy Drink Applied Nutrition', 'BEBIDAS', 'APPLIED NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/an-abedrink.webp', 'catalogo/culturafit/mayorista/an-abedrink.webp', 35684),
        ('BU-BLOWUP', 'Blow Up Energy Drink', 'BEBIDAS', 'BLOW UP', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/bu-blowup.webp', 'catalogo/culturafit/mayorista/bu-blowup.webp', 32458),
        ('AN-BODYFUEL', 'Body Fuel Applied Nutrition', 'BEBIDAS', 'APPLIED NUTRITION', 'IMPORTADO', '/uploads/catalogo/culturafit/mayorista/an-bodyfuel.webp', 'catalogo/culturafit/mayorista/an-bodyfuel.webp', 27758),
        ('UN-CAJAISO90', 'Caja Iso Whey 90 Sachets Universe Nutrition', 'SACHETS', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/un-cajaiso90.webp', 'catalogo/culturafit/mayorista/un-cajaiso90.webp', 27794),
        ('UN-CAJANITRO', 'Caja Nitro Whey Sachets Universe Nutrition', 'SACHETS', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/un-cajanitro.webp', 'catalogo/culturafit/mayorista/un-cajanitro.webp', 23442),
        ('UN-CAJABIGM', 'Caja Big M Sachets Universe Nutrition', 'SACHETS', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/un-cajabigm.webp', 'catalogo/culturafit/mayorista/un-cajabigm.webp', 20476),
        ('ADN-SACHETPRE', 'Sachet PreADN Thunder ADN', 'SACHETS', 'ADN', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/adn-sachetpre.webp', 'catalogo/culturafit/mayorista/adn-sachetpre.webp', 32988),
        ('FF-CAJAFEMPRO', 'Caja Fem Pro Sachets FitFem', 'SACHETS', 'FITFEM', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/ff-cajafempro.webp', 'catalogo/culturafit/mayorista/ff-cajafempro.webp', 28958),
        ('UN-SACHETNOX', 'Sachet Nox Rage Universe Nutrition', 'SACHETS', 'UNIVERSE NUTRITION', 'NACIONAL', '/uploads/catalogo/culturafit/mayorista/un-sachetnox.webp', 'catalogo/culturafit/mayorista/un-sachetnox.webp', 20368),
        ('LP-SACHETISO', 'Sachet Iso Gold Whey Level Pro', 'SACHETS', 'LEVEL PRO', NULL, '/uploads/catalogo/culturafit/mayorista/lp-sachetiso.webp', 'catalogo/culturafit/mayorista/lp-sachetiso.webp', 33486),
        ('LP-SACHETWHEY', 'Sachet Whey Gold Pro Level Pro', 'SACHETS', 'LEVEL PRO', NULL, '/uploads/catalogo/culturafit/mayorista/lp-sachetwhey.webp', 'catalogo/culturafit/mayorista/lp-sachetwhey.webp', 31922),
        ('PSP-HYDEJUG', 'Porta Proteína Hyde Nightmare', 'ACCESORIOS', 'PROSUPPS', NULL, '/uploads/catalogo/culturafit/mayorista/psp-hydejug.webp', 'catalogo/culturafit/mayorista/psp-hydejug.webp', 13270),
        ('UN-STRAPS', 'Straps Universe Nutrition', 'ACCESORIOS', 'UNIVERSE NUTRITION', NULL, '/uploads/catalogo/culturafit/mayorista/un-straps.webp', 'catalogo/culturafit/mayorista/un-straps.webp', 13990),
        ('AN-SHAKER', 'Shaker ABE Applied Nutrition', 'ACCESORIOS', 'APPLIED NUTRITION', NULL, '/uploads/catalogo/culturafit/mayorista/an-shaker.webp', 'catalogo/culturafit/mayorista/an-shaker.webp', 19610),
        ('STO-VENDAS', 'Vendas de Potencia Stoic', 'ACCESORIOS', 'STOIC', NULL, '/uploads/catalogo/culturafit/mayorista/sto-vendas.webp', 'catalogo/culturafit/mayorista/sto-vendas.webp', 14926),
        ('DM-CINTURON', 'Cinturón de Potencia DMoose', 'ACCESORIOS', 'DMOOSE', NULL, '/uploads/catalogo/culturafit/mayorista/dm-cinturon.webp', 'catalogo/culturafit/mayorista/dm-cinturon.webp', 18218);

    CREATE TEMP TABLE t_var (producto text, codigo text, orden smallint, presentacion text) ON COMMIT DROP;
    INSERT INTO t_var VALUES
        ('UN-COLLAGENPRO', 'UN-COLLAGENPRO-500G', 1, '500 g'),
        ('UN-XB', 'UN-XB-1PACK', 1, '1 pack'),
        ('UN-GLUTAMINE', 'UN-GLUTAMINE-500G', 1, '500 g'),
        ('UN-CITRULLINE', 'UN-CITRULLINE-300G', 1, '300 g'),
        ('UN-BETAALANINE', 'UN-BETAALANINE-300G', 1, '300 g'),
        ('UN-PROTEINDT', 'UN-PROTEINDT-1.5KG', 1, '1.5 kg'),
        ('UN-DIABOLUS', 'UN-DIABOLUS-28SACHETS', 1, '28 sachets'),
        ('ADN-PROWHEY', 'ADN-PROWHEY-1.1KG', 1, '1.1 kg'),
        ('ADN-BETAALANINE', 'ADN-BETAALANINE-300G', 1, '300 g'),
        ('ADN-CITRULLINE', 'ADN-CITRULLINE-300G', 1, '300 g'),
        ('DP-CREAMYRICE', 'DP-CREAMYRICE-898G', 1, '898 g'),
        ('SYN-GOLIATH', 'SYN-GOLIATH-12LB', 1, '12 lb'),
        ('PS-HULK', 'PS-HULK-10LB', 1, '10 lb'),
        ('USN-NUTRIWHEY', 'USN-NUTRIWHEY-5LB', 1, '5 lb'),
        ('SYN-MATRIX', 'SYN-MATRIX-2LB', 1, '2 lb'),
        ('SYN-MATRIX', 'SYN-MATRIX-5LB', 2, '5 lb'),
        ('SYN-WHEYSHAKE', 'SYN-WHEYSHAKE-2LB', 1, '2 lb'),
        ('SYN-WHEYSHAKE', 'SYN-WHEYSHAKE-5LB', 2, '5 lb'),
        ('YL-ELITEWHEY', 'YL-ELITEWHEY-2LB', 1, '2 lb'),
        ('YL-ELITEWHEY', 'YL-ELITEWHEY-5LB', 2, '5 lb'),
        ('SYN-NECTAR', 'SYN-NECTAR-2LB', 1, '2 lb'),
        ('SCI-100WHEY', 'SCI-100WHEY-5LB', 1, '5 lb'),
        ('DYM-ELITE', 'DYM-ELITE-5LB', 1, '5 lb'),
        ('KL-ANABOLICISO', 'KL-ANABOLICISO-2KG', 1, '2 kg'),
        ('MM-CARNIVOR', 'MM-CARNIVOR-2LB', 1, '2 lb'),
        ('MM-CARNIVOR', 'MM-CARNIVOR-5LB', 2, '5 lb'),
        ('ON-GSISOLATE', 'ON-GSISOLATE-5LB', 1, '5 lb'),
        ('AN-BEEFXP', 'AN-BEEFXP-1.8KG', 1, '1.8 kg'),
        ('NTX-ISOFIT', 'NTX-ISOFIT-2LB', 1, '2 lb'),
        ('NTX-ISOFIT', 'NTX-ISOFIT-5LB', 2, '5 lb'),
        ('AN-PLANT', 'AN-PLANT-1.8KG', 1, '1.8 kg'),
        ('KL-LEVROISO', 'KL-LEVROISO-2KG', 1, '2 kg'),
        ('MUT-HARDCOREISO', 'MUT-HARDCOREISO-5LB', 1, '5 lb'),
        ('LAP-ISOTRIPLE', 'LAP-ISOTRIPLE-4LB', 1, '4 lb'),
        ('MYP-IMPACT', 'MYP-IMPACT-250G', 1, '250 g'),
        ('MYP-IMPACT', 'MYP-IMPACT-500G', 2, '500 g'),
        ('MYP-IMPACT', 'MYP-IMPACT-1KG', 3, '1 kg'),
        ('ALX-CREATINE', 'ALX-CREATINE-400G', 1, '400 g'),
        ('GAT-CREATINE', 'GAT-CREATINE-400G', 1, '400 g'),
        ('PSP-CREATINE', 'PSP-CREATINE-300G', 1, '300 g'),
        ('PSP-CREATINE', 'PSP-CREATINE-1KG', 2, '1 kg'),
        ('NTX-CREATINE', 'NTX-CREATINE-300G', 1, '300 g'),
        ('NTX-CREATINE', 'NTX-CREATINE-1KG', 2, '1 kg'),
        ('MUT-CREATINE', 'MUT-CREATINE-300G', 1, '300 g'),
        ('OS-CREATINE', 'OS-CREATINE-300G', 1, '300 g'),
        ('OS-CREATINE', 'OS-CREATINE-1KG', 2, '1 kg'),
        ('IL-PSYGOLD', 'IL-PSYGOLD-35SERVICIOS', 1, '35 servicios'),
        ('BT-BLACKBLOOD', 'BT-BLACKBLOOD-40SERVICIOS', 1, '40 servicios'),
        ('KL-SHAABOOM', 'KL-SHAABOOM-44SERVICIOS', 1, '44 servicios'),
        ('DP-VENOM', 'DP-VENOM-40SERVICIOS', 1, '40 servicios'),
        ('DP-VENOMINF', 'DP-VENOMINF-40SERVICIOS', 1, '40 servicios'),
        ('AN-ABEPRE', 'AN-ABEPRE-30SERVICIOS', 1, '30 servicios'),
        ('SN-AGGPUMP', 'SN-AGGPUMP-30SERVICIOS', 1, '30 servicios'),
        ('GAT-CAFFEINE', 'GAT-CAFFEINE-100CAPSULAS', 1, '100 cápsulas'),
        ('ON-AMINOENERGY', 'ON-AMINOENERGY-30SERVICIOS', 1, '30 servicios'),
        ('UL-BCAA12000', 'UL-BCAA12000-60SERVICIOS', 1, '60 servicios'),
        ('AN-AAKG', 'AN-AAKG-300G', 1, '300 g'),
        ('KL-EAA', 'KL-EAA-62SERVICIOS', 1, '62 servicios'),
        ('SCI-BCAAXPRESS', 'SCI-BCAAXPRESS-25SERVICIOS', 1, '25 servicios'),
        ('SCI-BCAAXPRESS', 'SCI-BCAAXPRESS-50SERVICIOS', 2, '50 servicios'),
        ('SCI-EAAXPRESS', 'SCI-EAAXPRESS-30SERVICIOS', 1, '30 servicios'),
        ('LP-GLUTAMINE', 'LP-GLUTAMINE-60SERVICIOS', 1, '60 servicios'),
        ('LP-GLUTAMINE', 'LP-GLUTAMINE-200SERVICIOS', 2, '200 servicios'),
        ('NTX-EAA', 'NTX-EAA-30SERVICIOS', 1, '30 servicios'),
        ('BSN-AMINOX', 'BSN-AMINOX-30SERVICIOS', 1, '30 servicios'),
        ('AN-BCAA', 'AN-BCAA-100SERVICIOS', 1, '100 servicios'),
        ('WM-ZINC', 'WM-ZINC-100CAPSULAS', 1, '100 cápsulas'),
        ('WM-SAWPALMETTO', 'WM-SAWPALMETTO-60CAPSULAS', 1, '60 cápsulas'),
        ('WM-MELATONIN', 'WM-MELATONIN-100CAPSULAS', 1, '100 cápsulas'),
        ('WM-BIOTIN', 'WM-BIOTIN-60TABLETAS', 1, '60 tabletas'),
        ('NC-MILKTHISTLE', 'NC-MILKTHISTLE-120CAPSULAS', 1, '120 cápsulas'),
        ('NC-BETAALANINE', 'NC-BETAALANINE-300G', 1, '300 g'),
        ('NC-BETAALANINE', 'NC-BETAALANINE-500G', 2, '500 g'),
        ('NC-ARGORNITHINE', 'NC-ARGORNITHINE-240CAPSULAS', 1, '240 cápsulas'),
        ('NC-VITAMINE', 'NC-VITAMINE-240SOFTGELS', 1, '240 softgels'),
        ('NC-ASHWAGANDHA', 'NC-ASHWAGANDHA-120CAPSULAS', 1, '120 cápsulas'),
        ('NC-ARGININE', 'NC-ARGININE-250G', 1, '250 g'),
        ('NC-ARGININE', 'NC-ARGININE-500G', 2, '500 g'),
        ('NC-MAGCITRATE', 'NC-MAGCITRATE-120CAPSULAS', 1, '120 cápsulas'),
        ('NC-PROBIOTIC', 'NC-PROBIOTIC-60CAPSULAS', 1, '60 cápsulas'),
        ('NC-CITRULLINE', 'NC-CITRULLINE-600G', 1, '600 g'),
        ('GAS-OMEGA3', 'GAS-OMEGA3-60CAPSULAS', 1, '60 cápsulas'),
        ('EVO-OMEGA3', 'EVO-OMEGA3-90CAPSULAS', 1, '90 cápsulas'),
        ('YL-OMEGA3', 'YL-OMEGA3-90CAPSULAS', 1, '90 cápsulas'),
        ('UL-OMEGA3', 'UL-OMEGA3-90SOFTGELS', 1, '90 softgels'),
        ('UL-OMEGA3', 'UL-OMEGA3-180SOFTGELS', 2, '180 softgels'),
        ('MT-MULTI', 'MT-MULTI-90CAPSULAS', 1, '90 cápsulas'),
        ('GAT-MULTITEST', 'GAT-MULTITEST-60TABLETAS', 1, '60 tabletas'),
        ('ON-OPTIWOMEN', 'ON-OPTIWOMEN-120CAPSULAS', 1, '120 cápsulas'),
        ('PS-COLLAGEN', 'PS-COLLAGEN-50SERVICIOS', 1, '50 servicios'),
        ('SN-FIREXT', 'SN-FIREXT-60CAPSULAS', 1, '60 cápsulas'),
        ('UL-CARBBLOC', 'UL-CARBBLOC-90CAPSULAS', 1, '90 cápsulas'),
        ('WAR-CRISP', 'WAR-CRISP-CAJAX12', 1, 'Caja x 12'),
        ('WAR-RAW', 'WAR-RAW-CAJAX12', 1, 'Caja x 12'),
        ('AN-ABEDRINK', 'AN-ABEDRINK-PACKX12LATAS', 1, 'Pack x 12 latas'),
        ('BU-BLOWUP', 'BU-BLOWUP-PACKX24LATAS', 1, 'Pack x 24 latas'),
        ('AN-BODYFUEL', 'AN-BODYFUEL-PACKX12LATAS', 1, 'Pack x 12 latas'),
        ('UN-CAJAISO90', 'UN-CAJAISO90-CAJAX10', 1, 'Caja x 10'),
        ('UN-CAJANITRO', 'UN-CAJANITRO-CAJAX10', 1, 'Caja x 10'),
        ('UN-CAJABIGM', 'UN-CAJABIGM-CAJAX10', 1, 'Caja x 10'),
        ('ADN-SACHETPRE', 'ADN-SACHETPRE-1SACHET', 1, '1 sachet'),
        ('FF-CAJAFEMPRO', 'FF-CAJAFEMPRO-CAJAX10', 1, 'Caja x 10'),
        ('UN-SACHETNOX', 'UN-SACHETNOX-1SACHET', 1, '1 sachet'),
        ('LP-SACHETISO', 'LP-SACHETISO-1SACHET', 1, '1 sachet'),
        ('LP-SACHETWHEY', 'LP-SACHETWHEY-1SACHET', 1, '1 sachet'),
        ('PSP-HYDEJUG', 'PSP-HYDEJUG-1UNIDAD', 1, '1 unidad'),
        ('UN-STRAPS', 'UN-STRAPS-1PAR', 1, '1 par'),
        ('AN-SHAKER', 'AN-SHAKER-1UNIDAD', 1, '1 unidad'),
        ('STO-VENDAS', 'STO-VENDAS-1PAR', 1, '1 par'),
        ('DM-CINTURON', 'DM-CINTURON-1UNIDAD', 1, '1 unidad');

    CREATE TEMP TABLE t_foto (nombre text, img_url text, img_key text, peso_bytes integer) ON COMMIT DROP;
    INSERT INTO t_foto VALUES
        ('Creatina Pure Pharma Grade Metabolic Nutrition', '/uploads/catalogo/culturafit/mayorista/met-creatine.webp', 'catalogo/culturafit/mayorista/met-creatine.webp', 13416),
        ('Citrulline Pure Pharma Grade Metabolic Nutrition', '/uploads/catalogo/culturafit/mayorista/met-citrulline.webp', 'catalogo/culturafit/mayorista/met-citrulline.webp', 13912),
        ('NAC Extra Strength Metabolic Nutrition 90 cápsulas', '/uploads/catalogo/culturafit/mayorista/met-nac.webp', 'catalogo/culturafit/mayorista/met-nac.webp', 16616),
        ('Iso Pro Whey ADN', '/uploads/catalogo/culturafit/mayorista/adn-isoprowhey.webp', 'catalogo/culturafit/mayorista/adn-isoprowhey.webp', 19530),
        ('Fem Pro FitFem', '/uploads/catalogo/culturafit/mayorista/ff-fempro.webp', 'catalogo/culturafit/mayorista/ff-fempro.webp', 14448),
        ('TeaFit Green Tea Powder FitFem', '/uploads/catalogo/culturafit/mayorista/ff-teafit.webp', 'catalogo/culturafit/mayorista/ff-teafit.webp', 16300),
        ('One Whey Pro Innovate Nutrition', '/uploads/catalogo/culturafit/mayorista/inn-onewheypro.webp', 'catalogo/culturafit/mayorista/inn-onewheypro.webp', 20330),
        ('Iso Gold Whey Isolate One Science', '/uploads/catalogo/culturafit/mayorista/os-isogold.webp', 'catalogo/culturafit/mayorista/os-isogold.webp', 23646),
        ('100% Whey Isolate Scitec Nutrition', '/uploads/catalogo/culturafit/mayorista/sci-wheyisolate.webp', 'catalogo/culturafit/mayorista/sci-wheyisolate.webp', 18856),
        ('Anabolic Iso + Hydro Scitec Nutrition', '/uploads/catalogo/culturafit/mayorista/sci-anaboliciso.webp', 'catalogo/culturafit/mayorista/sci-anaboliciso.webp', 15702),
        ('Supreme 100% Creatine Supreme Nutrition', '/uploads/catalogo/culturafit/mayorista/sn-creatine.webp', 'catalogo/culturafit/mayorista/sn-creatine.webp', 18172),
        ('Creatina Essentials Perfect Sports', '/uploads/catalogo/culturafit/mayorista/ps-creatine.webp', 'catalogo/culturafit/mayorista/ps-creatine.webp', 25554),
        ('Gold Maryland Muscle Machine Extreme Kevin Levrone', '/uploads/catalogo/culturafit/mayorista/kl-mmm.webp', 'catalogo/culturafit/mayorista/kl-mmm.webp', 25412),
        ('Scatterbrain Kevin Levrone 270 g', '/uploads/catalogo/culturafit/mayorista/kl-scatterbrain.webp', 'catalogo/culturafit/mayorista/kl-scatterbrain.webp', 35748),
        ('Fockuz Advanced 305 Fortex Clinic', '/uploads/catalogo/culturafit/mayorista/fc-fockuz.webp', 'catalogo/culturafit/mayorista/fc-fockuz.webp', 26672),
        ('Joker Extreme Pre-Workout Terror Labz 300 g', '/uploads/catalogo/culturafit/mayorista/tl-joker.webp', 'catalogo/culturafit/mayorista/tl-joker.webp', 33864),
        ('Selenium 200 mcg Windmill 100 tabletas', '/uploads/catalogo/culturafit/mayorista/wm-selenium.webp', 'catalogo/culturafit/mayorista/wm-selenium.webp', 16018),
        ('Cal-Mag-Zinc Windmill 100 tabletas', '/uploads/catalogo/culturafit/mayorista/wm-calmagzinc.webp', 'catalogo/culturafit/mayorista/wm-calmagzinc.webp', 17340),
        ('Vitamina C 500 mg Windmill 250 tabletas', '/uploads/catalogo/culturafit/mayorista/wm-c500.webp', 'catalogo/culturafit/mayorista/wm-c500.webp', 18936),
        ('Ashwa Boost Gummies Level Pro 60 gomitas', '/uploads/catalogo/culturafit/mayorista/lp-ashwaboost.webp', 'catalogo/culturafit/mayorista/lp-ashwaboost.webp', 17876);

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

    -- Atributo Presentación y sus valores
    SELECT id INTO v_pres FROM atributos WHERE empresa_id = v_empresa AND f_normalizar(nombre) = f_normalizar('Presentación') AND deleted_at IS NULL LIMIT 1;
    IF v_pres IS NULL THEN
        INSERT INTO atributos (empresa_id, nombre, orden) VALUES (v_empresa, 'Presentación', 2) RETURNING id INTO v_pres;
    END IF;
    FOR r IN SELECT DISTINCT presentacion AS valor FROM t_var LOOP
        IF NOT EXISTS (SELECT 1 FROM atributo_valores WHERE atributo_id = v_pres AND f_normalizar(valor) = f_normalizar(r.valor)) THEN
            INSERT INTO atributo_valores (empresa_id, atributo_id, valor) VALUES (v_empresa, v_pres, r.valor);
        END IF;
    END LOOP;

    -- Productos nuevos (se reconocen por el código de su primera variante o por el nombre)
    FOR r IN SELECT * FROM t_prod LOOP
        v_prod := NULL;
        SELECT v.producto_id INTO v_prod
          FROM producto_variantes v JOIN t_var t ON t.codigo = v.codigo
         WHERE v.empresa_id = v_empresa AND t.producto = r.codigo AND v.deleted_at IS NULL LIMIT 1;
        IF v_prod IS NULL THEN
            SELECT id INTO v_prod FROM productos
             WHERE empresa_id = v_empresa AND f_normalizar(nombre) = f_normalizar(r.nombre) AND deleted_at IS NULL LIMIT 1;
        END IF;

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
                VALUES (v_empresa, x.codigo, r.nombre || ' · ' || x.presentacion, 'UND', false, false)
                RETURNING id INTO v_sku;
                INSERT INTO producto_variantes (empresa_id, producto_id, sku_id, factor_sku, codigo, nombre, precio_venta, es_principal, orden)
                VALUES (v_empresa, v_prod, v_sku, 1, x.codigo, x.presentacion, 0, x.orden = 1, x.orden)
                RETURNING id INTO v_var;
                SELECT id INTO v_val FROM atributo_valores WHERE atributo_id = v_pres AND f_normalizar(valor) = f_normalizar(x.presentacion) LIMIT 1;
                INSERT INTO variante_valores (empresa_id, variante_id, atributo_id, atributo_valor_id) VALUES (v_empresa, v_var, v_pres, v_val);
            END LOOP;
        END IF;

        IF NOT EXISTS (SELECT 1 FROM producto_imagenes WHERE producto_id = v_prod) THEN
            INSERT INTO producto_imagenes (empresa_id, producto_id, origen, url, r2_key, mime_type, ancho, alto, peso_bytes, orden)
            VALUES (v_empresa, v_prod, 'LOCAL', r.img_url, r.img_key, 'image/webp', 500, 500, r.peso_bytes, 1);
        END IF;
    END LOOP;

    -- Fotos para productos existentes que no tenían ninguna
    FOR r IN SELECT f.*, p.id AS producto_id FROM t_foto f
               JOIN productos p ON p.empresa_id = v_empresa AND p.nombre = f.nombre AND p.deleted_at IS NULL LOOP
        IF NOT EXISTS (SELECT 1 FROM producto_imagenes WHERE producto_id = r.producto_id) THEN
            INSERT INTO producto_imagenes (empresa_id, producto_id, origen, url, r2_key, mime_type, ancho, alto, peso_bytes, orden)
            VALUES (v_empresa, r.producto_id, 'LOCAL', r.img_url, r.img_key, 'image/webp', 500, 500, r.peso_bytes, 1);
            v_fotos := v_fotos + 1;
        END IF;
    END LOOP;

    RAISE NOTICE 'Seed catálogo mayorista: % productos nuevos, % fotos agregadas (empresa %)', v_nuevos, v_fotos, v_empresa;
END;
$$;
