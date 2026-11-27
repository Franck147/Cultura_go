package e2e

import (
	"net/http"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

func TestCotizacionesYConversionAVenta(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s2 := sucursalPorCodigo(t, admin.Perfil, "S02")
	k := como(admin, s2)

	rc := k.llamar(t, http.MethodPost, "/cajas", map[string]any{"codigo": "CCOT", "nombre": "Caja Cotización S02"})
	esperar(t, rc, http.StatusCreated)
	var caja openapi.Caja
	rc.json(t, &caja)
	cajaID := caja.Id.String()

	rs := k.llamar(t, http.MethodPost, "/series", map[string]any{"serie": "TCOT", "caja_id": cajaID})
	esperar(t, rs, http.StatusCreated)
	var serie openapi.Serie
	rs.json(t, &serie)
	serieID := serie.Id.String()

	jID := nuevoID()
	esperar(t, k.llamar(t, http.MethodPost, "/jornadas", map[string]any{"id": jID, "monto_inicial": "0.00"}), http.StatusCreated)

	turnoID := nuevoID()
	rt := k.llamar(t, http.MethodPost, "/turnos", map[string]any{"id": turnoID, "caja_id": cajaID, "monto_inicial": "20.00"})
	esperar(t, rt, http.StatusCreated)

	varID := productoParaVender(t, k, map[string]any{
		"nombre": "Pre-entreno Cotización E2E",
		"variantes": []map[string]any{{
			"codigo": "PRE-COT-E2E", "precio_venta": "120.00",
			"inventario_inicial": []map[string]any{{"sucursal_id": s2, "cantidad": "8", "costo_unitario": "70"}},
		}},
	})
	efectivo := idMetodo(t, k, "EFECTIVO")

	r := k.llamar(t, http.MethodPost, "/cotizaciones", map[string]any{
		"cliente": map[string]any{"tipo_documento": "1", "numero_documento": "41234567", "nombre": "Luis Cotizado", "guardar": false},
		"cliente_telefono": "966111222",
		"descuento_global": "10.00",
		"observaciones":    "Entrega en gimnasio",
		"lineas": []map[string]any{
			{"variante_id": varID, "cantidad": "2", "precio_unitario": "120.00", "descuento": "0.00"},
		},
	})
	esperar(t, r, http.StatusCreated)
	var cot openapi.Cotizacion
	r.json(t, &cot)
	if cot.Total != "230.00" || cot.Estado != "ENVIADA" || cot.Numero == "" {
		t.Fatalf("cotización inesperada: %+v", cot)
	}

	r = k.llamar(t, http.MethodPatch, "/cotizaciones/"+cot.Id.String(), map[string]any{
		"estado":           "ACEPTADA",
		"descuento_global": "0.00",
		"lineas": []map[string]any{
			{"variante_id": varID, "cantidad": "2", "precio_unitario": "120.00"},
		},
	})
	esperar(t, r, http.StatusOK)
	r.json(t, &cot)
	if cot.Total != "240.00" || cot.Estado != "ACEPTADA" {
		t.Fatalf("cotización actualizada inesperada: %+v", cot)
	}

	var pag openapi.PaginaCotizaciones
	rl := k.llamar(t, http.MethodGet, "/cotizaciones?q=Luis", nil)
	esperar(t, rl, http.StatusOK)
	rl.json(t, &pag)
	if len(pag.Data) == 0 || pag.Data[0].Id != cot.Id {
		t.Fatalf("listado de cotizaciones: %+v", pag)
	}

	rcConv := k.llamar(t, http.MethodPost, "/cotizaciones/"+cot.Id.String()+"/convertir-venta", map[string]any{
		"serie_id":      serieID,
		"turno_caja_id": turnoID,
		"pagos":         []map[string]any{{"metodo_pago_id": efectivo, "monto": "240.00"}},
	})
	esperar(t, rcConv, http.StatusCreated)
	venta := ventaDe(t, rcConv)
	if venta.Total != "240.00" || venta.Estado != "COMPLETADA" {
		t.Fatalf("venta convertida: %+v", venta)
	}

	esperarError(t, k.llamar(t, http.MethodPost, "/cotizaciones/"+cot.Id.String()+"/convertir-venta", map[string]any{
		"serie_id": serieID, "turno_caja_id": turnoID,
	}), http.StatusConflict, "CF005")

	// Cerrar turno y jornada en S02 para no interferir con otras pruebas E2E
	esperar(t, k.llamar(t, http.MethodPost, "/turnos/"+turnoID+"/cerrar", map[string]any{
		"tipo_cierre": "CIEGO",
		"declarado":   []map[string]any{{"metodo_pago_id": efectivo, "monto": "260.00"}},
	}), http.StatusOK)
	esperar(t, k.llamar(t, http.MethodPost, "/jornadas/"+jID+"/cerrar", nil), http.StatusOK)
	esperar(t, k.llamar(t, http.MethodPatch, "/cajas/"+cajaID, map[string]any{"activo": false}), http.StatusOK)
}
