package e2e

import (
	"net/http"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

// Edición de productos: vaciar campos opcionales, precios por sucursal que se
// combinan (no se pisan entre sedes) y códigos de barras liberados al eliminar.
func TestEdicionProductoYBaja(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s1, s2 := sucursalPorCodigo(t, admin.Perfil, "S01"), sucursalPorCodigo(t, admin.Perfil, "S02")
	k1, k2 := como(admin, s1), como(admin, s2)
	proteinas := idCategoria(t, k1, "Proteínas")

	p := crearProducto(t, k1, map[string]any{"nombre": "Proteína Edición E2E", "nombre_corto": "Prot Ed", "categoria_id": proteinas,
		"variantes": []map[string]any{{"precio_venta": "200.00", "codigos_barra": []string{"2000000009991"},
			"precios_sucursal": []map[string]any{{"sucursal_id": s2, "precio_venta": "209.00"}}}}})
	v := p.Variantes[0]
	id := p.Id.String()

	// Precio especial en S1: el de S2 se conserva
	esperar(t, k1.llamar(t, http.MethodPatch, "/productos/"+id, map[string]any{"variantes": []map[string]any{{
		"id": v.Id, "precio_venta": "200.00", "precios_sucursal": []map[string]any{{"sucursal_id": s1, "precio_venta": "195.00"}}}}}),
		http.StatusOK)
	if x := obtenerProducto(t, k1, id).Variantes[0]; x.PrecioSucursal == nil || *x.PrecioSucursal != "195.00" {
		t.Errorf("precio en S1: %v", x.PrecioSucursal)
	}
	if x := obtenerProducto(t, k2, id).Variantes[0]; x.PrecioSucursal == nil || *x.PrecioSucursal != "209.00" {
		t.Errorf("el precio de S2 no debe perderse al editar S1: %v", x.PrecioSucursal)
	}

	// Quitar el precio de S2 y vaciar campos opcionales
	r := k1.llamar(t, http.MethodPatch, "/productos/"+id, map[string]any{"nombre_corto": "", "quitar_categoria": true,
		"variantes": []map[string]any{{"id": v.Id, "precio_venta": "200.00", "quitar_precios_sucursal": []string{s2}}}})
	esperar(t, r, http.StatusOK)
	var editado openapi.Producto
	r.json(t, &editado)
	if editado.NombreCorto != nil || editado.Categoria != nil {
		t.Errorf("nombre corto y categoría vaciados: %+v / %+v", editado.NombreCorto, editado.Categoria)
	}
	if x := obtenerProducto(t, k2, id).Variantes[0]; x.PrecioSucursal == nil || *x.PrecioSucursal != "200.00" {
		t.Errorf("S2 vuelve al precio general: %v", x.PrecioSucursal)
	}

	// Al eliminar el producto su código de barras queda libre
	esperar(t, k1.llamar(t, http.MethodDelete, "/productos/"+id, nil), http.StatusNoContent)
	nuevo := crearProducto(t, k1, map[string]any{"nombre": "Proteína Reemplazo E2E",
		"variantes": []map[string]any{{"precio_venta": "150.00", "codigos_barra": []string{"2000000009991"}}}})
	if len(nuevo.Variantes[0].CodigosBarra) != 1 || nuevo.Variantes[0].CodigosBarra[0] != "2000000009991" {
		t.Errorf("el código liberado se reutiliza: %+v", nuevo.Variantes[0].CodigosBarra)
	}
}
