package e2e

import (
	"net/http"
	"net/url"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

// El buscador del catálogo encuentra productos por parte del nombre, del código
// interno (sin distinguir mayúsculas) y del código de barras.
func TestBusquedaProductosPorCodigoParcial(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	k := como(admin, sucursalPorCodigo(t, admin.Perfil, "S01"))
	p := crearProducto(t, k, map[string]any{"nombre": "Termo buscador E2E", "variantes": []map[string]any{{
		"precio_venta": "30.00", "codigo": "BUSQ-ABC-777", "codigos_barra": []string{"7759998887775"},
	}}})

	encontrado := func(q string) bool {
		t.Helper()
		var pg openapi.PaginaProductos
		r := k.llamar(t, http.MethodGet, "/productos?q="+url.QueryEscape(q), nil)
		esperar(t, r, http.StatusOK)
		r.json(t, &pg)
		for _, x := range pg.Data {
			if x.Id == p.Id {
				return true
			}
		}
		return false
	}

	for _, q := range []string{
		"termo busc",    // parte del nombre
		"7759998887775", // código de barras completo
		"99988877",      // parte del código de barras
		"busq-abc",      // parte del código interno, en minúsculas
		"BUSQ-ABC-777",  // código interno completo
		" 9998887775 ",  // con espacios al escanear o pegar
	} {
		if !encontrado(q) {
			t.Errorf("la búsqueda %q debe encontrar el producto", q)
		}
	}
	for _, q := range []string{"123123999", "BUSQ-XYZ"} {
		if encontrado(q) {
			t.Errorf("la búsqueda %q no debe encontrar el producto", q)
		}
	}
}
