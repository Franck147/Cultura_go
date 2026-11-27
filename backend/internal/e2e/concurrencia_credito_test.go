package e2e

import (
	"net/http"
	"sync"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

func TestDevolucionCreditoYConcurrenciaAPI(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s2 := sucursalPorCodigo(t, admin.Perfil, "S02")
	k := como(admin, s2)

	rc := k.llamar(t, http.MethodPost, "/cajas", map[string]any{"codigo": "CCRE", "nombre": "Caja Crédito S02"})
	esperar(t, rc, http.StatusCreated)
	var caja openapi.Caja
	rc.json(t, &caja)
	cajaID := caja.Id.String()

	rs := k.llamar(t, http.MethodPost, "/series", map[string]any{"serie": "TCRE", "caja_id": cajaID})
	esperar(t, rs, http.StatusCreated)
	var serie openapi.Serie
	rs.json(t, &serie)
	serieID := serie.Id.String()

	jID := nuevoID()
	esperar(t, k.llamar(t, http.MethodPost, "/jornadas", map[string]any{"id": jID, "monto_inicial": "0.00"}), http.StatusCreated)

	turnoID := nuevoID()
	esperar(t, k.llamar(t, http.MethodPost, "/turnos", map[string]any{"id": turnoID, "caja_id": cajaID, "monto_inicial": "50.00"}), http.StatusCreated)

	varID := productoParaVender(t, k, map[string]any{
		"nombre": "Aminoácido Crédito E2E",
		"variantes": []map[string]any{{
			"codigo": "AMIN-CRED-E2E", "precio_venta": "100.00",
			"inventario_inicial": []map[string]any{{"sucursal_id": s2, "cantidad": "10", "costo_unitario": "50"}},
		}},
	})
	efectivo := idMetodo(t, k, "EFECTIVO")

	// 1. Devolución sobre venta a crédito reduce saldo_pendiente automáticamente
	vCredID := nuevoID()
	rCred := k.llamar(t, http.MethodPost, "/ventas", map[string]any{
		"id":             vCredID,
		"serie_id":       serieID,
		"turno_caja_id":  turnoID,
		"cliente":        map[string]any{"tipo_documento": "1", "numero_documento": "44551122", "nombre": "Cliente Crédito E2E", "guardar": true},
		"lineas":         []map[string]any{{"variante_id": varID, "cantidad": "2", "precio_unitario": "100.00"}},
		"pagos":          []map[string]any{{"metodo_pago_id": efectivo, "monto": "50.00"}},
		"total_esperado": "200.00",
	})
	esperar(t, rCred, http.StatusCreated)
	vc := ventaDe(t, rCred)
	if vc.SaldoPendiente != "150.00" || vc.EstadoPago != "PARCIAL" {
		t.Fatalf("venta a crédito inicial: %+v", vc)
	}

	rDev := k.llamar(t, http.MethodPost, "/ventas/"+vCredID+"/devoluciones", map[string]any{
		"id":              nuevoID(),
		"tipo":            "DEVOLUCION_PARCIAL",
		"motivo":          "Devuelve 1 pote a cuenta del saldo",
		"reintegra_stock": true,
		"lineas":          []map[string]any{{"venta_detalle_id": vc.Lineas[0].Id, "cantidad": "1"}},
	})
	esperar(t, rDev, http.StatusCreated)

	rAct := k.llamar(t, http.MethodGet, "/ventas/"+vCredID, nil)
	esperar(t, rAct, http.StatusOK)
	vcAct := ventaDe(t, rAct)
	if vcAct.SaldoPendiente != "50.00" || vcAct.EstadoPago != "PARCIAL" {
		t.Fatalf("saldo pendiente esperado 50.00 tras devolución sin reembolso, obtuvo %s (%s)", vcAct.SaldoPendiente, vcAct.EstadoPago)
	}

	// 2. Concurrencia en POST /ventas con el mismo ID (idempotencia en carrera)
	vConcID := nuevoID()
	const n = 4
	var wg sync.WaitGroup
	codigos := make([]int, n)
	for i := 0; i < n; i++ {
		wg.Add(1)
		go func(idx int) {
			defer wg.Done()
			r := k.llamar(t, http.MethodPost, "/ventas", map[string]any{
				"id":             vConcID,
				"serie_id":       serieID,
				"turno_caja_id":  turnoID,
				"lineas":         []map[string]any{{"variante_id": varID, "cantidad": "1", "precio_unitario": "100.00"}},
				"pagos":          []map[string]any{{"metodo_pago_id": efectivo, "monto": "100.00"}},
				"total_esperado": "100.00",
			})
			codigos[idx] = r.status
		}(i)
	}
	wg.Wait()
	creadas := 0
	for _, st := range codigos {
		if st != http.StatusCreated && st != http.StatusOK {
			t.Errorf("status inesperado en concurrencia POST /ventas: %d (codigos=%v)", st, codigos)
		}
		if st == http.StatusCreated {
			creadas++
		}
	}
	if creadas == 0 {
		t.Errorf("ninguna petición devolvió 201: %v", codigos)
	}

	p := obtenerProducto(t, k, productoDe(t, varID))
	if stockDe(t, p.Variantes[0]) != "8" {
		t.Errorf("stock tras concurrencia esperado 8, obtuvo %s", stockDe(t, p.Variantes[0]))
	}

	// Cerrar turno y jornada en S02 para no interferir con otras pruebas E2E
	esperar(t, k.llamar(t, http.MethodPost, "/turnos/"+turnoID+"/cerrar", map[string]any{
		"tipo_cierre": "CIEGO",
		"declarado":   []map[string]any{{"metodo_pago_id": efectivo, "monto": "200.00"}},
	}), http.StatusOK)
	esperar(t, k.llamar(t, http.MethodPost, "/jornadas/"+jID+"/cerrar", nil), http.StatusOK)
	esperar(t, k.llamar(t, http.MethodPatch, "/cajas/"+cajaID, map[string]any{"activo": false}), http.StatusOK)
}
