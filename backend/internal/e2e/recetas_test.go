package e2e

import (
	"net/http"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

// Combos, batidos (receta que se descuenta al vender), postres (producción por
// lote) e insumos (fuera del POS).
func TestCombosBatidosPostres(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s1, s2 := sucursalPorCodigo(t, admin.Perfil, "S01"), sucursalPorCodigo(t, admin.Perfil, "S02")
	k, k2 := como(admin, s1), como(admin, s2)

	// Insumos en gramos y mililitros con su costo por unidad base
	avena := crearProducto(t, k, map[string]any{"nombre": "Avena en hojuelas", "linea": "INSUMO", "unidad_medida": "G",
		"variantes": []map[string]any{{"precio_venta": "0.00", "inventario_inicial": []map[string]any{
			{"sucursal_id": s1, "cantidad": "1000", "costo_unitario": "0.01"}}}}})
	leche := crearProducto(t, k, map[string]any{"nombre": "Leche descremada", "linea": "INSUMO", "unidad_medida": "ML",
		"variantes": []map[string]any{{"precio_venta": "0.00", "inventario_inicial": []map[string]any{
			{"sucursal_id": s1, "cantidad": "2000", "costo_unitario": "0.005"}}}}})
	if avena.Linea == nil || *avena.Linea != "INSUMO" || avena.UnidadMedida != "G" {
		t.Errorf("insumo: %+v", avena)
	}
	av, le := avena.Variantes[0].Id, leche.Variantes[0].Id

	// Batido: tipo COMBO de línea BATIDO; su receta se descuenta al vender
	batido := crearProducto(t, k, map[string]any{"nombre": "Batido de avena", "tipo": "COMBO", "linea": "BATIDO",
		"preparacion": "Licuar la avena con la leche fría 40 segundos.",
		"variantes": []map[string]any{{"precio_venta": "12.00", "componentes": []map[string]any{
			{"variante_id": av, "cantidad": "50"}, {"variante_id": le, "cantidad": "300"}}}}})
	if bv := batido.Variantes[0]; bv.Componentes == nil || len(*bv.Componentes) != 2 || stockDe(t, bv) != "6" ||
		batido.Preparacion == nil || *batido.Preparacion == "" {
		t.Errorf("batido: disponibilidad = min(1000/50, 2000/300) = 6 y receta: %+v", batido)
	}
	esperarError(t, k.llamar(t, http.MethodPost, "/productos", map[string]any{"nombre": "Batido suelto", "linea": "BATIDO",
		"variantes": []map[string]any{{"precio_venta": "10.00"}}}), http.StatusBadRequest, "VALIDACION")

	// Postre: tipo BIEN con receta por tanda de 12 unidades
	esperarError(t, k.llamar(t, http.MethodPost, "/productos", map[string]any{"nombre": "Galleta", "variantes": []map[string]any{
		{"precio_venta": "3.00", "receta": []map[string]any{{"variante_id": av, "cantidad": "10"}}}}}),
		http.StatusBadRequest, "VALIDACION")
	alfajor := crearProducto(t, k, map[string]any{"nombre": "Alfajor proteico", "linea": "POSTRE", "rendimiento": "12",
		"variantes": []map[string]any{{"precio_venta": "4.50", "receta": []map[string]any{
			{"variante_id": av, "cantidad": "240"}, {"variante_id": le, "cantidad": "100"}}}}})
	alf := alfajor.Variantes[0]
	if alf.Receta == nil || len(*alf.Receta) != 2 || alfajor.Rendimiento == nil || *alfajor.Rendimiento != "12" || alf.SkuId == nil {
		t.Errorf("postre con receta: %+v", alfajor)
	}

	// Filtros: por línea y "vendibles" (el POS no ofrece insumos)
	var pag openapi.PaginaProductos
	k.llamar(t, http.MethodGet, "/productos?linea=BATIDO", nil).json(t, &pag)
	if len(pag.Data) != 1 || pag.Data[0].Id != batido.Id {
		t.Errorf("filtro por línea: %+v", pag.Data)
	}
	k.llamar(t, http.MethodGet, "/productos?vendibles=true&limit=200", nil).json(t, &pag)
	for _, p := range pag.Data {
		if p.Linea != nil && *p.Linea == "INSUMO" {
			t.Errorf("vendibles no incluye insumos: %s", p.Nombre)
		}
	}

	// Producción de 6 alfajores = media tanda: 120 g de avena y 50 ml de leche
	prod := map[string]any{"id": nuevoID(), "variante_id": alf.Id, "cantidad": "6", "observacion": "Tanda de la mañana"}
	r := k.llamar(t, http.MethodPost, "/producciones", prod)
	esperar(t, r, http.StatusCreated)
	var pr openapi.Produccion
	r.json(t, &pr)
	// Costo: (120 × 0.01 + 50 × 0.005) / 6 = 0.241667
	if pr.Cantidad != "6" || pr.CostoUnitario == nil || *pr.CostoUnitario != "0.241667" || pr.Producto != "Alfajor proteico" {
		t.Errorf("producción: %+v", pr)
	}
	esperar(t, k.llamar(t, http.MethodPost, "/producciones", prod), http.StatusOK)
	if s := stockDe(t, obtenerProducto(t, k, alfajor.Id.String()).Variantes[0]); s != "6" {
		t.Errorf("stock del postre tras producir: %s", s)
	}
	if s := stockDe(t, obtenerProducto(t, k, avena.Id.String()).Variantes[0]); s != "880" {
		t.Errorf("avena tras producir: %s", s)
	}
	if s := stockDe(t, obtenerProducto(t, k, leche.Id.String()).Variantes[0]); s != "1950" {
		t.Errorf("leche tras producir: %s", s)
	}

	// Kardex del postre: entrada PRODUCCION
	var kx openapi.PaginaKardex
	k.llamar(t, http.MethodGet, "/inventario/kardex?sku_id="+alf.SkuId.String(), nil).json(t, &kx)
	if len(kx.Data) != 1 || kx.Data[0].Tipo != "PRODUCCION" {
		t.Errorf("kardex del postre: %+v", kx.Data)
	}

	// Sin insumos en la otra sucursal no se puede producir; sin receta tampoco
	esperarError(t, k2.llamar(t, http.MethodPost, "/producciones", map[string]any{"id": nuevoID(), "variante_id": alf.Id,
		"cantidad": "12"}), http.StatusConflict, "CF002")
	esperarError(t, k.llamar(t, http.MethodPost, "/producciones", map[string]any{"id": nuevoID(), "variante_id": av,
		"cantidad": "1"}), http.StatusUnprocessableEntity, "CF004")

	var lista openapi.PaginaProducciones
	k.llamar(t, http.MethodGet, "/producciones", nil).json(t, &lista)
	if len(lista.Data) != 1 || lista.Data[0].Id != pr.Id {
		t.Errorf("producciones de la sucursal: %+v", lista.Data)
	}
	k2.llamar(t, http.MethodGet, "/producciones", nil).json(t, &lista)
	if len(lista.Data) != 0 {
		t.Errorf("la otra sucursal no ve producciones ajenas: %+v", lista.Data)
	}
}
