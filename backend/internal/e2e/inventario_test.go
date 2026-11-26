package e2e

import (
	"context"
	"net/http"
	"testing"
	"time"

	"culturafit/backend/internal/presentation/http/openapi"
)

func hoyMas(dias int) string { return time.Now().AddDate(0, 0, dias).Format(time.DateOnly) }

func idVariante(t *testing.T, codigo string) string {
	t.Helper()
	var id string
	if err := bd.QueryRow(context.Background(),
		`SELECT v.id::text FROM producto_variantes v JOIN empresas e ON e.id = v.empresa_id
		  WHERE e.ruc = '20000000001' AND v.codigo = $1`, codigo).Scan(&id); err != nil {
		t.Fatalf("variante %s: %v", codigo, err)
	}
	return id
}

func idCategoria(t *testing.T, k cliente, nombre string) string {
	t.Helper()
	r := k.llamar(t, http.MethodGet, "/categorias", nil)
	esperar(t, r, http.StatusOK)
	var cs struct{ Data []openapi.Categoria }
	r.json(t, &cs)
	for _, c := range cs.Data {
		if c.Nombre == nombre {
			return c.Id.String()
		}
	}
	t.Fatalf("categoría %s no encontrada", nombre)
	return ""
}

func crearProducto(t *testing.T, k cliente, cuerpo map[string]any) openapi.Producto {
	t.Helper()
	r := k.llamar(t, http.MethodPost, "/productos", cuerpo)
	esperar(t, r, http.StatusCreated)
	var p openapi.Producto
	r.json(t, &p)
	return p
}

func obtenerProducto(t *testing.T, k cliente, id string) openapi.Producto {
	t.Helper()
	r := k.llamar(t, http.MethodGet, "/productos/"+id, nil)
	esperar(t, r, http.StatusOK)
	var p openapi.Producto
	r.json(t, &p)
	return p
}

func stockDe(t *testing.T, v openapi.Variante) string {
	t.Helper()
	if v.Stock == nil {
		t.Fatalf("la variante %s no trae stock", v.Id)
	}
	return v.Stock.Disponible
}

func TestCatalogoMaestros(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	k := como(admin, sucursalPorCodigo(t, admin.Perfil, "S01"))

	r := k.llamar(t, http.MethodPost, "/categorias", map[string]any{"nombre": "Snacks proteicos", "favorito": true})
	esperar(t, r, http.StatusCreated)
	var cat openapi.Categoria
	r.json(t, &cat)
	esperarError(t, k.llamar(t, http.MethodPost, "/categorias", map[string]any{"nombre": "SNACKS PROTÉICOS"}),
		http.StatusConflict, "DUPLICADO")
	r = k.llamar(t, http.MethodPatch, "/categorias/"+cat.Id.String(), map[string]any{"orden": 10})
	esperar(t, r, http.StatusOK)
	r.json(t, &cat)
	if cat.Orden != 10 || !cat.Favorito {
		t.Errorf("la edición parcial debe conservar el resto: %+v", cat)
	}
	esperar(t, k.llamar(t, http.MethodDelete, "/categorias/"+cat.Id.String(), nil), http.StatusNoContent)
	esperarError(t, k.llamar(t, http.MethodDelete, "/categorias/"+cat.Id.String(), nil), http.StatusNotFound, "NO_ENCONTRADO")

	r = k.llamar(t, http.MethodPost, "/marcas", map[string]any{"nombre": "BSN"})
	esperar(t, r, http.StatusCreated)
	var marca openapi.Marca
	r.json(t, &marca)
	r = k.llamar(t, http.MethodPatch, "/marcas/"+marca.Id.String(), map[string]any{"descripcion": "Syntha-6", "activo": false})
	esperar(t, r, http.StatusOK)
	r = k.llamar(t, http.MethodGet, "/marcas?activo=false", nil)
	var inactivas struct{ Data []openapi.Marca }
	r.json(t, &inactivas)
	if len(inactivas.Data) != 1 || *inactivas.Data[0].Descripcion != "Syntha-6" {
		t.Errorf("marcas inactivas: %+v", inactivas.Data)
	}
	esperar(t, k.llamar(t, http.MethodDelete, "/marcas/"+marca.Id.String(), nil), http.StatusNoContent)

	r = k.llamar(t, http.MethodPost, "/atributos", map[string]any{"nombre": "Tamaño",
		"valores": []map[string]any{{"valor": "S"}, {"valor": "M"}}})
	esperar(t, r, http.StatusCreated)
	var tam openapi.Atributo
	r.json(t, &tam)
	if len(tam.Valores) != 2 {
		t.Fatalf("valores: %+v", tam.Valores)
	}
	s, m := tam.Valores[0], tam.Valores[1]
	if s.Valor != "S" {
		s, m = m, s
	}
	r = k.llamar(t, http.MethodPatch, "/atributos/"+tam.Id.String(), map[string]any{
		"valores": []map[string]any{{"id": m.Id, "valor": "M"}, {"valor": "L"}}, "valores_eliminar": []string{s.Id.String()}})
	esperar(t, r, http.StatusOK)
	r.json(t, &tam)
	if len(tam.Valores) != 2 || tam.Valores[0].Valor == "S" && tam.Valores[1].Valor == "S" {
		t.Errorf("se esperaba M y L: %+v", tam.Valores)
	}

	r = k.llamar(t, http.MethodGet, "/atributos", nil)
	var as struct{ Data []openapi.Atributo }
	r.json(t, &as)
	for _, a := range as.Data {
		if a.Nombre != "Sabor" {
			continue
		}
		var choco string
		for _, v := range a.Valores {
			if v.Valor == "Chocolate" {
				choco = v.Id.String()
			}
		}
		esperarError(t, k.llamar(t, http.MethodPatch, "/atributos/"+a.Id.String(),
			map[string]any{"valores_eliminar": []string{choco}}), http.StatusConflict, "DUPLICADO")
		esperarError(t, k.llamar(t, http.MethodDelete, "/atributos/"+a.Id.String(), nil), http.StatusConflict, "DUPLICADO")
	}
	esperar(t, k.llamar(t, http.MethodDelete, "/atributos/"+tam.Id.String(), nil), http.StatusNoContent)

	r = k.llamar(t, http.MethodPost, "/skus", map[string]any{"codigo": "CREATINA-GEN-300", "nombre": "Creatina genérica", "controla_lotes": true})
	esperar(t, r, http.StatusCreated)
	var sku openapi.Sku
	r.json(t, &sku)
	if !sku.EsCompartido || !sku.ControlaLotes {
		t.Errorf("un SKU creado en su módulo es compartido: %+v", sku)
	}
	r = k.llamar(t, http.MethodGet, "/skus?q=creatina", nil)
	var skus openapi.PaginaSkus
	r.json(t, &skus)
	if len(skus.Data) != 1 {
		t.Errorf("búsqueda de SKUs compartidos: %+v", skus.Data)
	}
	r = k.llamar(t, http.MethodPatch, "/skus/"+sku.Id.String(), map[string]any{"nombre": "Creatina genérica 300 g"})
	esperar(t, r, http.StatusOK)
	r.json(t, &sku)
	if sku.Nombre != "Creatina genérica 300 g" || sku.Codigo != "CREATINA-GEN-300" {
		t.Errorf("edición de SKU: %+v", sku)
	}
	r = k.llamar(t, http.MethodGet, "/skus?compartidos=false&limit=2", nil)
	r.json(t, &skus)
	if len(skus.Data) != 2 || skus.NextCursor == nil {
		t.Errorf("SKUs propios paginados: %+v", skus)
	}

	r = k.llamar(t, http.MethodPost, "/proveedores", map[string]any{
		"tipo_documento": "6", "numero_documento": "20100000009", "razon_social": "Importadora Andina SAC"})
	esperar(t, r, http.StatusCreated)
	var prov openapi.Proveedor
	r.json(t, &prov)
	r = k.llamar(t, http.MethodPatch, "/proveedores/"+prov.Id.String(), map[string]any{"telefono": "066-312345", "email": "ventas@andina.test"})
	esperar(t, r, http.StatusOK)
	r.json(t, &prov)
	if *prov.Telefono != "066-312345" || prov.RazonSocial != "Importadora Andina SAC" {
		t.Errorf("edición de proveedor: %+v", prov)
	}
	esperarError(t, k.llamar(t, http.MethodPost, "/proveedores", map[string]any{
		"tipo_documento": "6", "numero_documento": "20100000001", "razon_social": "RUC inválido"}), http.StatusBadRequest, "VALIDACION")
	r = k.llamar(t, http.MethodGet, "/proveedores?q=andina", nil)
	var ps openapi.PaginaProveedores
	r.json(t, &ps)
	if len(ps.Data) != 1 {
		t.Errorf("búsqueda de proveedores: %+v", ps.Data)
	}
}

func TestProductosYEscaneo(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s1, s2 := sucursalPorCodigo(t, admin.Perfil, "S01"), sucursalPorCodigo(t, admin.Perfil, "S02")
	k := como(admin, s1)
	proteinas := idCategoria(t, k, "Proteínas")

	pv := crearProducto(t, k, map[string]any{
		"nombre": "Proteína Vegana 2 lb", "categoria_id": proteinas,
		"variantes": []map[string]any{{
			"codigo": "PV-2LB-CHOC", "nombre": "Chocolate", "precio_venta": "199.00", "costo_referencial": "120",
			"codigos_barra": []string{"2000000000059"}, "controla_lotes": true,
			"precios_sucursal": []map[string]any{{"sucursal_id": s2, "precio_venta": "209.00"}},
			"inventario_inicial": []map[string]any{{"sucursal_id": s1, "cantidad": "10", "costo_unitario": "120",
				"stock_minimo": "3", "lote": map[string]any{"codigo": "pv-2701", "fecha_vencimiento": hoyMas(20)}}},
		}},
	})
	v := pv.Variantes[0]
	if stockDe(t, v) != "10" || v.Stock.Estado != "OK" || *v.PrecioSucursal != "199.00" || v.CostoReferencial == nil ||
		v.MargenPorcentaje == nil || *v.MargenPorcentaje != "28.84" || v.SkuId == nil || !v.EsPrincipal {
		t.Errorf("variante creada: %+v (margen %v)", v, v.MargenPorcentaje)
	}

	enS2 := obtenerProducto(t, cliente{token: k.token, sucursal: s2}, pv.Id.String())
	if *enS2.Variantes[0].PrecioSucursal != "209.00" || stockDe(t, enS2.Variantes[0]) != "0" || enS2.Variantes[0].Stock.Estado != "SIN_STOCK" {
		t.Errorf("en Sucursal 2 debe regir el precio propio y sin stock: %+v", enS2.Variantes[0])
	}

	escanear := func(codigo string) openapi.VarianteEscaneada {
		r := k.llamar(t, http.MethodGet, "/variantes/codigo/"+codigo, nil)
		esperar(t, r, http.StatusOK)
		var e openapi.VarianteEscaneada
		r.json(t, &e)
		return e
	}
	if e := escanear("2000000000059"); e.Producto.Nombre != "Proteína Vegana 2 lb" || stockDe(t, e.Variante) != "10" {
		t.Errorf("escaneo: %+v", e)
	}
	if e := escanear("2000000000011"); stockDe(t, e.Variante) != "8" {
		t.Errorf("pote 5 lb: 592 servicios / 74 = 8 potes, se obtuvo %s", stockDe(t, e.Variante))
	}
	if e := escanear("on-gs-choc-scoop"); stockDe(t, e.Variante) != "592" {
		t.Errorf("scoop por código interno: %s", stockDe(t, e.Variante))
	}
	esperarError(t, k.llamar(t, http.MethodGet, "/variantes/codigo/0000000000000", nil), http.StatusNotFound, "NO_ENCONTRADO")

	esperarError(t, k.llamar(t, http.MethodPost, "/productos", map[string]any{"nombre": "Copia",
		"variantes": []map[string]any{{"precio_venta": "1.00", "codigos_barra": []string{"2000000000059"}}}}),
		http.StatusConflict, "DUPLICADO")
	var skuSeed string
	_ = bd.QueryRow(context.Background(), `SELECT id::text FROM skus WHERE codigo = 'SHAKER-CF-600'`).Scan(&skuSeed)
	esperarError(t, k.llamar(t, http.MethodPost, "/productos", map[string]any{"nombre": "Batido raro", "tipo": "SERVICIO",
		"variantes": []map[string]any{{"precio_venta": "5.00", "sku_id": skuSeed}}}), http.StatusBadRequest, "VALIDACION")

	combo := crearProducto(t, k, map[string]any{"nombre": "Combo Recuperación", "tipo": "COMBO",
		"variantes": []map[string]any{{"precio_venta": "250.00", "componentes": []map[string]any{
			{"variante_id": v.Id, "cantidad": "1"}, {"variante_id": idVariante(t, "CF-SHAKER-600"), "cantidad": "1"}}}}})
	if cv := combo.Variantes[0]; cv.Componentes == nil || len(*cv.Componentes) != 2 || stockDe(t, cv) != "10" || cv.SkuId != nil {
		t.Errorf("combo: componentes y disponibilidad = min(10 proteínas, 20 shakers): %+v", cv)
	}

	r := k.llamar(t, http.MethodPost, "/skus", map[string]any{"codigo": "CREA-GEN-SERV", "nombre": "Creatina genérica (servicios)"})
	esperar(t, r, http.StatusCreated)
	var compartido openapi.Sku
	r.json(t, &compartido)
	crea := crearProducto(t, k, map[string]any{"nombre": "Creatina Genérica", "variantes": []map[string]any{
		{"nombre": "Pote 300 g", "sku_id": compartido.Id, "factor_sku": "60", "precio_venta": "89.00",
			"inventario_inicial": []map[string]any{{"sucursal_id": s1, "cantidad": "2", "costo_unitario": "54"}}},
		{"nombre": "Servicio", "sku_id": compartido.Id, "factor_sku": "1", "precio_venta": "2.50"}}})
	if stockDe(t, crea.Variantes[0]) != "2" || stockDe(t, crea.Variantes[1]) != "120" || !crea.TieneVariantes {
		t.Errorf("SKU compartido: 2 potes = 120 servicios: %+v", crea.Variantes)
	}
	r = k.llamar(t, http.MethodGet, "/inventario/kardex?sku_id="+compartido.Id.String(), nil)
	esperar(t, r, http.StatusOK)
	var kx openapi.PaginaKardex
	r.json(t, &kx)
	if len(kx.Data) != 1 || kx.Data[0].Tipo != "STOCK_INICIAL" || *kx.Data[0].Entrada != "120" || *kx.Data[0].CostoUnitario != "0.9" {
		t.Errorf("Kardex del stock inicial en unidad base (54 / 60 = 0.9): %+v", kx.Data)
	}

	cajero := login(t, cajeroEmail, passwordDemo, nil)
	r = como(cajero, s1).llamar(t, http.MethodGet, "/productos?q=vegana", nil)
	esperar(t, r, http.StatusOK)
	var pg openapi.PaginaProductos
	r.json(t, &pg)
	if len(pg.Data) != 1 || pg.Data[0].Variantes[0].CostoReferencial != nil || pg.Data[0].Variantes[0].MargenPorcentaje != nil {
		t.Errorf("el cajero encuentra el producto pero sin costos ni margen: %+v", pg.Data)
	}

	vistos, paginas, cursor := map[string]bool{}, 0, ""
	for {
		ruta := "/productos?limit=3"
		if cursor != "" {
			ruta += "&cursor=" + cursor
		}
		r = k.llamar(t, http.MethodGet, ruta, nil)
		var p openapi.PaginaProductos
		r.json(t, &p)
		for _, x := range p.Data {
			if vistos[x.Id.String()] {
				t.Fatalf("producto repetido entre páginas: %s", x.Nombre)
			}
			vistos[x.Id.String()] = true
		}
		paginas++
		if p.NextCursor == nil || paginas > 20 {
			break
		}
		cursor = *p.NextCursor
	}
	for _, filtro := range []string{"categoria_id=" + proteinas, "tipo=COMBO", "estado_stock=SIN_STOCK", "activo=true",
		"marca_id=" + idVariante(t, "ON-GS-CHOC-5LB")} {
		r = k.llamar(t, http.MethodGet, "/productos?"+filtro, nil)
		esperar(t, r, http.StatusOK)
	}
	r = k.llamar(t, http.MethodGet, "/productos?tipo=COMBO", nil)
	var combos openapi.PaginaProductos
	r.json(t, &combos)
	if len(combos.Data) != 2 {
		t.Errorf("filtro por tipo COMBO (seed + nuevo): %d", len(combos.Data))
	}

	r = k.llamar(t, http.MethodGet, "/productos/kpis", nil)
	var kpis openapi.ProductosKpis
	r.json(t, &kpis)
	if len(vistos) != kpis.Total || paginas < 3 {
		t.Errorf("paginación: %d productos en %d páginas, KPI total %d", len(vistos), paginas, kpis.Total)
	}

	r = k.llamar(t, http.MethodPatch, "/productos/"+pv.Id.String(), map[string]any{"nombre": "Proteína Vegana 2 lb Choco",
		"variantes": []map[string]any{
			{"id": v.Id, "precio_venta": "205.00"},
			{"nombre": "Vainilla", "codigo": "PV-2LB-VAIN", "precio_venta": "205.00", "controla_lotes": true}}})
	esperar(t, r, http.StatusOK)
	var editado openapi.Producto
	r.json(t, &editado)
	if len(editado.Variantes) != 2 || !editado.TieneVariantes || editado.Variantes[0].PrecioVenta != "205.00" ||
		len(editado.Variantes[0].CodigosBarra) != 1 || stockDe(t, editado.Variantes[0]) != "10" {
		t.Fatalf("edición con variante nueva: %+v", editado)
	}
	vainilla := editado.Variantes[1].Id
	esperarError(t, k.llamar(t, http.MethodPatch, "/productos/"+pv.Id.String(), map[string]any{
		"variantes": []map[string]any{{"id": v.Id, "precio_venta": "205.00", "factor_sku": "2"}}}),
		http.StatusUnprocessableEntity, "CF004")
	r = k.llamar(t, http.MethodPatch, "/productos/"+pv.Id.String(), map[string]any{"variantes_eliminar": []string{vainilla.String()}})
	esperar(t, r, http.StatusOK)
	r.json(t, &editado)
	if len(editado.Variantes) != 1 {
		t.Errorf("la variante eliminada no debe listarse: %+v", editado.Variantes)
	}

	r = k.llamar(t, http.MethodPost, "/productos/"+pv.Id.String()+"/imagenes", map[string]any{"url": "https://example.com/pv.webp"})
	esperar(t, r, http.StatusCreated)
	var img openapi.Imagen
	r.json(t, &img)
	if img.Orden != 1 || img.Origen != "URL_EXTERNA" {
		t.Errorf("imagen: %+v", img)
	}
	esperar(t, k.llamar(t, http.MethodDelete, "/productos/"+pv.Id.String()+"/imagenes/"+img.Id.String(), nil), http.StatusNoContent)

	tmp := crearProducto(t, k, map[string]any{"nombre": "Producto temporal", "variantes": []map[string]any{{"precio_venta": "1.00"}}})
	esperar(t, k.llamar(t, http.MethodDelete, "/productos/"+tmp.Id.String(), nil), http.StatusNoContent)
	esperarError(t, k.llamar(t, http.MethodGet, "/productos/"+tmp.Id.String(), nil), http.StatusNotFound, "NO_ENCONTRADO")
}

func TestInventarioOperaciones(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s1, s2 := sucursalPorCodigo(t, admin.Perfil, "S01"), sucursalPorCodigo(t, admin.Perfil, "S02")
	k1, k2 := como(admin, s1), como(admin, s2)

	glu := crearProducto(t, k1, map[string]any{"nombre": "Glutamina 300 g", "variantes": []map[string]any{{
		"codigo": "GLU-300", "precio_venta": "95.00", "costo_referencial": "60", "controla_lotes": true,
		"inventario_inicial": []map[string]any{{"sucursal_id": s1, "cantidad": "10", "costo_unitario": "60",
			"lote": map[string]any{"codigo": "GL-01", "fecha_vencimiento": hoyMas(20)}}}}}})
	sku := glu.Variantes[0].SkuId.String()

	r := k1.llamar(t, http.MethodPatch, "/inventario/stock/"+sku, map[string]any{"stock_minimo": "20", "ubicacion": "Estante A"})
	esperar(t, r, http.StatusOK)
	r = k1.llamar(t, http.MethodPatch, "/inventario/stock/"+sku, map[string]any{"stock_maximo": "40"})
	var cfg openapi.StockConfig
	r.json(t, &cfg)
	if *cfg.StockMinimo != "20" || *cfg.StockMaximo != "40" || *cfg.Ubicacion != "Estante A" {
		t.Errorf("la configuración parcial debe conservar los demás campos: %+v", cfg)
	}

	r = k1.llamar(t, http.MethodGet, "/inventario/stock?q=glutamina", nil)
	var st openapi.PaginaStock
	r.json(t, &st)
	if len(st.Data) != 1 || st.Data[0].Disponible != "10" || st.Data[0].EstadoStock != "BAJO" {
		t.Errorf("stock: %+v", st.Data)
	}
	r = k1.llamar(t, http.MethodGet, "/inventario/reposicion", nil)
	var rep struct{ Data []openapi.Reposicion }
	r.json(t, &rep)
	enReposicion := false
	for _, x := range rep.Data {
		enReposicion = enReposicion || (x.SkuId.String() == sku && x.CantidadSugerida == "30")
	}
	if !enReposicion {
		t.Errorf("la glutamina debe sugerir reponer 40 - 10 = 30: %+v", rep.Data)
	}

	idAjuste := "019a3000-0000-7000-8000-00000000a001"
	conteo := map[string]any{"id": idAjuste, "tipo": "CONTEO_FISICO", "motivo": "Inventario mensual",
		"detalles": []map[string]any{{"sku_id": sku, "cantidad_fisica": "8"}}}
	r = k1.llamar(t, http.MethodPost, "/inventario/ajustes", conteo)
	esperar(t, r, http.StatusCreated)
	var aj openapi.Ajuste
	r.json(t, &aj)
	if aj.Estado != "APLICADO" || len(aj.Detalles) != 1 || aj.Detalles[0].Diferencia != "-2" || *aj.Detalles[0].CantidadSistema != "10" {
		t.Errorf("conteo físico: %+v", aj)
	}
	r = k1.llamar(t, http.MethodPost, "/inventario/ajustes", conteo)
	esperar(t, r, http.StatusOK)
	var repetido openapi.Ajuste
	r.json(t, &repetido)
	if repetido.Numero != aj.Numero {
		t.Error("reenviar el mismo id no debe crear otro ajuste")
	}
	esperarError(t, k1.llamar(t, http.MethodPost, "/inventario/ajustes", map[string]any{"tipo": "MERMA",
		"detalles": []map[string]any{{"sku_id": sku, "diferencia": "2"}}}), http.StatusUnprocessableEntity, "CF004")
	esperarError(t, k1.llamar(t, http.MethodPost, "/inventario/ajustes", map[string]any{"tipo": "AJUSTE",
		"detalles": []map[string]any{{"sku_id": sku, "diferencia": "5"}}}), http.StatusBadRequest, "VALIDACION")
	esperarError(t, k1.llamar(t, http.MethodPost, "/inventario/ajustes", map[string]any{"tipo": "MERMA",
		"detalles": []map[string]any{{"sku_id": sku, "diferencia": "-50"}}}), http.StatusConflict, "CF002")

	esperarError(t, k1.llamar(t, http.MethodPost, "/inventario/ajustes/"+aj.Id.String()+"/aplicar", nil), http.StatusConflict, "CF005")
	esperar(t, k1.llamar(t, http.MethodGet, "/inventario/ajustes/"+aj.Id.String(), nil), http.StatusOK)
	r = k1.llamar(t, http.MethodGet, "/inventario/ajustes?desde="+hoyMas(-1)+"&hasta="+hoyMas(1), nil)
	var ajustes openapi.PaginaAjustes
	r.json(t, &ajustes)
	if len(ajustes.Data) < 2 {
		t.Errorf("ajustes del día en S01 (stock inicial + conteo): %d", len(ajustes.Data))
	}
	r = k1.llamar(t, http.MethodGet, "/inventario/stock?estado_stock=BAJO&categoria_id="+idCategoria(t, k1, "Proteínas"), nil)
	esperar(t, r, http.StatusOK)

	r = k1.llamar(t, http.MethodPost, "/inventario/transferencias", map[string]any{"sucursal_destino_id": s2, "despachar": true,
		"detalles": []map[string]any{{"sku_id": sku, "cantidad": "3"}}})
	esperar(t, r, http.StatusCreated)
	var tr openapi.Transferencia
	r.json(t, &tr)
	if tr.Estado != "EN_TRANSITO" || tr.Detalles[0].CostoUnitario == nil || *tr.Detalles[0].CostoUnitario != "60" {
		t.Errorf("transferencia despachada con costo de origen: %+v", tr)
	}
	esperarError(t, k1.llamar(t, http.MethodPost, "/inventario/transferencias/"+tr.Id.String()+"/recibir", nil),
		http.StatusForbidden, "SUCURSAL_NO_PERMITIDA")
	r = k2.llamar(t, http.MethodPost, "/inventario/transferencias/"+tr.Id.String()+"/recibir", map[string]any{
		"recibidos": []map[string]any{{"detalle_id": tr.Detalles[0].Id, "cantidad_recibida": "2"}}})
	esperar(t, r, http.StatusOK)
	r.json(t, &tr)
	if tr.Estado != "RECIBIDA_PARCIAL" {
		t.Errorf("recepción parcial: %+v", tr)
	}
	r = k1.llamar(t, http.MethodGet, "/inventario/transferencias?direccion=ENVIADAS&estado=RECIBIDA_PARCIAL", nil)
	var trs openapi.PaginaTransferencias
	r.json(t, &trs)
	if len(trs.Data) != 1 || trs.Data[0].Id != tr.Id {
		t.Errorf("transferencias enviadas recibidas parcialmente: %+v", trs.Data)
	}
	r = k2.llamar(t, http.MethodGet, "/inventario/transferencias?direccion=ENVIADAS", nil)
	var trs2 openapi.PaginaTransferencias
	r.json(t, &trs2)
	if len(trs2.Data) != 0 {
		t.Error("la Sucursal 2 no envió transferencias")
	}
	esperar(t, k2.llamar(t, http.MethodGet, "/inventario/transferencias/"+tr.Id.String(), nil), http.StatusOK)
	if s := obtenerProducto(t, k2, glu.Id.String()); stockDe(t, s.Variantes[0]) != "2" {
		t.Errorf("Sucursal 2 recibió 2: %s", stockDe(t, s.Variantes[0]))
	}
	if s := obtenerProducto(t, k1, glu.Id.String()); stockDe(t, s.Variantes[0]) != "5" {
		t.Errorf("Sucursal 1: 10 - 2 (conteo) - 3 (envío) = 5, quedó %s", stockDe(t, s.Variantes[0]))
	}

	r = k1.llamar(t, http.MethodGet, "/inventario/kardex?sku_id="+sku, nil)
	var kx openapi.PaginaKardex
	r.json(t, &kx)
	if len(kx.Data) != 3 || kx.Data[0].Tipo != "TRANSFERENCIA_SALIDA" || *kx.Data[0].Documento != "TR-"+itoa(tr.Numero) ||
		kx.Data[1].Tipo != "AJUSTE_SALIDA" || kx.Data[2].SaldoCantidad != "10" || kx.Data[0].SaldoValorizado == nil {
		t.Errorf("Kardex (más reciente primero): %+v", kx.Data)
	}
	cajero := como(login(t, cajeroEmail, passwordDemo, nil), s1)
	r = cajero.llamar(t, http.MethodGet, "/inventario/kardex?sku_id="+sku, nil)
	var kxCajero openapi.PaginaKardex // variable nueva: Unmarshal no borra campos ausentes
	r.json(t, &kxCajero)
	if kxCajero.Data[0].CostoUnitario != nil || kxCajero.Data[0].SaldoValorizado != nil {
		t.Error("el cajero no debe ver la valorización del Kardex")
	}

	r = k1.llamar(t, http.MethodGet, "/inventario/lotes-por-vencer?dias=30", nil)
	var lotes struct{ Data []openapi.LotePorVencer }
	r.json(t, &lotes)
	porVencer := false
	for _, l := range lotes.Data {
		porVencer = porVencer || (l.Lote == "GL-01" && l.Estado == "POR_VENCER")
	}
	if !porVencer {
		t.Errorf("el lote GL-01 vence en 20 días: %+v", lotes.Data)
	}
}

func TestCompras(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s1, s2 := sucursalPorCodigo(t, admin.Perfil, "S01"), sucursalPorCodigo(t, admin.Perfil, "S02")
	k := como(admin, s1)

	r := k.llamar(t, http.MethodPost, "/proveedores", map[string]any{"numero_documento": "20100000017", "razon_social": "Nutri Import SAC"})
	esperar(t, r, http.StatusCreated)
	var prov openapi.Proveedor
	r.json(t, &prov)
	bcaa := crearProducto(t, k, map[string]any{"nombre": "BCAA 2:1:1 300 g",
		"variantes": []map[string]any{{"codigo": "BCAA-300", "precio_venta": "120.00", "controla_lotes": true}}})
	variante := bcaa.Variantes[0].Id

	factura := map[string]any{"proveedor_id": prov.Id, "tipo_documento": "FACTURA", "serie": "F001", "numero": "000777",
		"fecha_emision": hoyMas(0), "detalles": []map[string]any{{"variante_id": variante, "cantidad": "5", "costo_unitario": "110",
			"codigo_lote": "bc-2712", "fecha_vencimiento": "2027-12-31"}}}
	r = k.llamar(t, http.MethodPost, "/compras", factura)
	esperar(t, r, http.StatusCreated)
	var compra openapi.Compra
	r.json(t, &compra)
	if compra.Estado != "REGISTRADA" || compra.Subtotal != "550.00" || compra.Igv != "99.00" || compra.Total != "649.00" ||
		compra.Detalles[0].Descripcion != "BCAA 2:1:1 300 g" || *compra.Detalles[0].Lote != "BC-2712" {
		t.Errorf("compra con IGV: %+v", compra)
	}
	p := obtenerProducto(t, k, bcaa.Id.String())
	if stockDe(t, p.Variantes[0]) != "5" || *p.Variantes[0].CostoReferencial != "110" {
		t.Errorf("la compra suma stock y actualiza el costo: %+v", p.Variantes[0])
	}
	esperarError(t, k.llamar(t, http.MethodPost, "/compras", factura), http.StatusConflict, "DUPLICADO")

	r = k.llamar(t, http.MethodPost, "/compras", map[string]any{"proveedor_id": prov.Id, "tipo_documento": "BOLETA",
		"fecha_emision": hoyMas(0), "registrar": false,
		"detalles": []map[string]any{{"variante_id": variante, "cantidad": "1", "costo_unitario": "100", "codigo_lote": "bc-2712"}}})
	esperar(t, r, http.StatusCreated)
	var borrador openapi.Compra
	r.json(t, &borrador)
	if borrador.Estado != "BORRADOR" || borrador.Igv != "0.00" {
		t.Errorf("boleta en borrador sin IGV: %+v", borrador)
	}
	esperarError(t, como(admin, s2).llamar(t, http.MethodPost, "/compras/"+borrador.Id.String()+"/registrar", nil),
		http.StatusForbidden, "SUCURSAL_NO_PERMITIDA")
	esperar(t, k.llamar(t, http.MethodPost, "/compras/"+borrador.Id.String()+"/registrar", nil), http.StatusOK)

	r = k.llamar(t, http.MethodPost, "/compras/"+compra.Id.String()+"/anular", map[string]any{"motivo": "Factura duplicada"})
	esperar(t, r, http.StatusOK)
	r.json(t, &compra)
	if compra.Estado != "ANULADA" {
		t.Errorf("anulación: %+v", compra)
	}
	if p := obtenerProducto(t, k, bcaa.Id.String()); stockDe(t, p.Variantes[0]) != "1" {
		t.Errorf("tras anular queda solo la boleta: %s", stockDe(t, p.Variantes[0]))
	}

	r = k.llamar(t, http.MethodGet, "/compras?proveedor_id="+prov.Id.String(), nil)
	var cs openapi.PaginaCompras
	r.json(t, &cs)
	if len(cs.Data) != 2 {
		t.Errorf("compras del proveedor: %d", len(cs.Data))
	}
	r = k.llamar(t, http.MethodGet, "/inventario/kardex?sku_id="+bcaa.Variantes[0].SkuId.String(), nil)
	var kx openapi.PaginaKardex
	r.json(t, &kx)
	documentos := map[string]bool{}
	for _, m := range kx.Data {
		if m.Documento != nil {
			documentos[*m.Documento] = true
		}
	}
	if !documentos["F001-000777"] || len(kx.Data) != 3 {
		t.Errorf("el Kardex referencia la factura: %+v", kx.Data)
	}
}

// Al final de todo: el stock de cada sucursal y lote coincide con la suma del Kardex.
func TestInvarianteKardex(t *testing.T) {
	var descuadres int
	if err := bd.QueryRow(context.Background(), `
		SELECT (SELECT count(*) FROM stock s WHERE s.cantidad <> coalesce((SELECT sum(m.cantidad) FROM movimientos_stock m
		          WHERE m.sucursal_id = s.sucursal_id AND m.sku_id = s.sku_id), 0))
		     + (SELECT count(*) FROM stock_lotes l WHERE l.cantidad <> coalesce((SELECT sum(m.cantidad) FROM movimientos_stock m
		          WHERE m.sucursal_id = l.sucursal_id AND m.lote_id = l.lote_id), 0))`).Scan(&descuadres); err != nil {
		t.Fatal(err)
	}
	if descuadres != 0 {
		t.Errorf("%d saldos no cuadran con el Kardex", descuadres)
	}
}

func itoa(n int) string {
	if n == 0 {
		return "0"
	}
	s := ""
	for ; n > 0; n /= 10 {
		s = string(rune('0'+n%10)) + s
	}
	return s
}
