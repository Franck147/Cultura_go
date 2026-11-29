package e2e

import (
	"net/http"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

// Venta real en caja de un batido (receta en g/ml) y de un combo: cada línea
// descuenta del Kardex sus insumos o productos. Usa una caja propia en S02 y
// cierra todo al final para no interferir con las demás pruebas.
func TestVentaDeBatidoYCombo(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s2 := sucursalPorCodigo(t, admin.Perfil, "S02")
	k := como(admin, s2)
	efectivo := idMetodo(t, k, "EFECTIVO")

	rc := k.llamar(t, http.MethodPost, "/cajas", map[string]any{"codigo": "CBAT", "nombre": "Barra de batidos S02"})
	esperar(t, rc, http.StatusCreated)
	var caja openapi.Caja
	rc.json(t, &caja)
	cajaID := caja.Id.String()
	rs := k.llamar(t, http.MethodPost, "/series", map[string]any{"serie": "TBAT", "caja_id": cajaID})
	esperar(t, rs, http.StatusCreated)
	var serie openapi.Serie
	rs.json(t, &serie)

	jID, turnoID := nuevoID(), nuevoID()
	esperar(t, k.llamar(t, http.MethodPost, "/jornadas", map[string]any{"id": jID, "monto_inicial": "0.00"}), http.StatusCreated)
	esperar(t, k.llamar(t, http.MethodPost, "/turnos", map[string]any{"id": turnoID, "caja_id": cajaID, "monto_inicial": "0.00"}),
		http.StatusCreated)

	// Insumos en S02 y un producto de tienda
	mani := crearProducto(t, k, map[string]any{"nombre": "Maní tostado E2E", "linea": "INSUMO", "unidad_medida": "G",
		"variantes": []map[string]any{{"precio_venta": "0.00", "inventario_inicial": []map[string]any{
			{"sucursal_id": s2, "cantidad": "500", "costo_unitario": "0.02"}}}}})
	leche := crearProducto(t, k, map[string]any{"nombre": "Leche entera E2E", "linea": "INSUMO", "unidad_medida": "ML",
		"variantes": []map[string]any{{"precio_venta": "0.00", "inventario_inicial": []map[string]any{
			{"sucursal_id": s2, "cantidad": "3000", "costo_unitario": "0.004"}}}}})
	shaker := crearProducto(t, k, map[string]any{"nombre": "Shaker E2E", "variantes": []map[string]any{{"precio_venta": "15.00",
		"inventario_inicial": []map[string]any{{"sucursal_id": s2, "cantidad": "10", "costo_unitario": "6"}}}}})
	mv, lv, sv := mani.Variantes[0].Id, leche.Variantes[0].Id, shaker.Variantes[0].Id

	batido := crearProducto(t, k, map[string]any{"nombre": "Batido de maní E2E", "tipo": "COMBO", "linea": "BATIDO",
		"variantes": []map[string]any{{"precio_venta": "12.00", "componentes": []map[string]any{
			{"variante_id": mv, "cantidad": "40"}, {"variante_id": lv, "cantidad": "350"}}}}})
	combo := crearProducto(t, k, map[string]any{"nombre": "Pack 2 shakers E2E", "tipo": "COMBO",
		"variantes": []map[string]any{{"precio_venta": "25.00", "componentes": []map[string]any{{"variante_id": sv, "cantidad": "2"}}}}})
	bv, cv := batido.Variantes[0].Id, combo.Variantes[0].Id
	// Un combo no puede llevar un batido (ambos son de tipo COMBO)
	esperarError(t, k.llamar(t, http.MethodPost, "/productos", map[string]any{"nombre": "Combo con batido", "tipo": "COMBO",
		"variantes": []map[string]any{{"precio_venta": "1.00", "componentes": []map[string]any{{"variante_id": bv, "cantidad": "1"}}}}}),
		http.StatusUnprocessableEntity, "CF004")

	// Venta: 2 batidos + 1 pack, en efectivo
	r := k.llamar(t, http.MethodPost, "/ventas", map[string]any{
		"id": nuevoID(), "serie_id": serie.Id, "turno_caja_id": turnoID, "total_esperado": "49.00",
		"lineas": []map[string]any{
			{"variante_id": bv, "cantidad": "2", "precio_unitario": "12.00"},
			{"variante_id": cv, "cantidad": "1", "precio_unitario": "25.00"},
		},
		"pagos": []map[string]any{{"metodo_pago_id": efectivo, "monto": "49.00"}},
	})
	esperar(t, r, http.StatusCreated)
	if v := ventaDe(t, r); v.Total != "49.00" || v.Estado != "COMPLETADA" {
		t.Errorf("venta de batidos: %+v", v)
	}

	// Kardex: 2 × (40 g de maní + 350 ml de leche) y 2 shakers del pack
	for _, c := range []struct {
		id     openapi.Uuid
		quedan string
	}{{mani.Id, "420"}, {leche.Id, "2300"}, {shaker.Id, "8"}} {
		if s := stockDe(t, obtenerProducto(t, k, c.id.String()).Variantes[0]); s != c.quedan {
			t.Errorf("stock de %s tras vender: %s, se esperaba %s", c.id, s, c.quedan)
		}
	}
	// Disponibilidad del batido = min(420/40, 2300/350) = 6
	if s := stockDe(t, obtenerProducto(t, k, batido.Id.String()).Variantes[0]); s != "6" {
		t.Errorf("batidos que alcanzan tras la venta: %s", s)
	}

	// Cerrar turno y jornada en S02 para no interferir con otras pruebas E2E
	esperar(t, k.llamar(t, http.MethodPost, "/turnos/"+turnoID+"/cerrar", map[string]any{
		"tipo_cierre": "CIEGO",
		"declarado":   []map[string]any{{"metodo_pago_id": efectivo, "monto": "49.00"}},
	}), http.StatusOK)
	esperar(t, k.llamar(t, http.MethodPost, "/jornadas/"+jID+"/cerrar", nil), http.StatusOK)
	esperar(t, k.llamar(t, http.MethodPatch, "/cajas/"+cajaID, map[string]any{"activo": false}), http.StatusOK)
}
