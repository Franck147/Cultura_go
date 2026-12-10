package e2e

import (
	"net/http"
	"testing"
)

// El cajero recibe mercadería: puede sumar stock, pero no retirarlo ni
// corregirlo a la baja (eso queda para almacenero y administración).
func TestCajeroSoloIngresaStock(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s1 := sucursalPorCodigo(t, admin.Perfil, "S01")
	ka := como(admin, s1)
	kc := como(loginCajeroPOS(t), s1)

	p := crearProducto(t, ka, map[string]any{"nombre": "Barra ingreso cajero E2E",
		"variantes": []map[string]any{{"precio_venta": "5.00", "inventario_inicial": []map[string]any{
			{"sucursal_id": s1, "cantidad": "10", "costo_unitario": "2.00"}}}}})
	sku := p.Variantes[0].SkuId.String()

	ajuste := func(tipo string, linea map[string]any) map[string]any {
		linea["sku_id"] = sku
		return map[string]any{"id": nuevoID(), "tipo": tipo, "aplicar": true, "detalles": []map[string]any{linea}}
	}

	esperar(t, kc.llamar(t, http.MethodPost, "/inventario/ajustes", ajuste("AJUSTE", map[string]any{"diferencia": "5"})), http.StatusCreated)
	esperarError(t, kc.llamar(t, http.MethodPost, "/inventario/ajustes", ajuste("AJUSTE", map[string]any{"diferencia": "-1"})),
		http.StatusForbidden, "SIN_PERMISO")
	esperarError(t, kc.llamar(t, http.MethodPost, "/inventario/ajustes", ajuste("MERMA", map[string]any{"diferencia": "-1"})),
		http.StatusForbidden, "SIN_PERMISO")
	esperarError(t, kc.llamar(t, http.MethodPost, "/inventario/ajustes", ajuste("CONTEO_FISICO", map[string]any{"cantidad_fisica": "3"})),
		http.StatusForbidden, "SIN_PERMISO")
	// Un conteo que sube sí está permitido
	esperar(t, kc.llamar(t, http.MethodPost, "/inventario/ajustes", ajuste("CONTEO_FISICO", map[string]any{"cantidad_fisica": "20"})), http.StatusCreated)
	// El administrador sí retira
	esperar(t, ka.llamar(t, http.MethodPost, "/inventario/ajustes", ajuste("MERMA", map[string]any{"diferencia": "-2"})), http.StatusCreated)
}
