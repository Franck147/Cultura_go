package e2e

import (
	"net/http"
	"testing"
	"time"

	"culturafit/backend/internal/presentation/http/openapi"
)

// Una venta offline que ocurrió durante un turno y se sincroniza después de su
// cierre queda en ese turno (su efectivo ya estaba en el cajón al contar); la
// que ocurrió después del cierre va al turno abierto de la misma caja.
func TestVentaOfflineTardia(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s2 := sucursalPorCodigo(t, admin.Perfil, "S02")
	k := como(admin, s2)
	efectivo := idMetodo(t, k, "EFECTIVO")

	rc := k.llamar(t, http.MethodPost, "/cajas", map[string]any{"codigo": "CTAR", "nombre": "Caja ventas tardías S02"})
	esperar(t, rc, http.StatusCreated)
	var caja openapi.Caja
	rc.json(t, &caja)
	cajaID := caja.Id.String()
	rs := k.llamar(t, http.MethodPost, "/series", map[string]any{"serie": "TTAR", "caja_id": cajaID})
	esperar(t, rs, http.StatusCreated)
	var serie openapi.Serie
	rs.json(t, &serie)

	agua := productoParaVender(t, k, map[string]any{"nombre": "Agua tardía E2E", "variantes": []map[string]any{{
		"precio_venta": "10.00", "inventario_inicial": []map[string]any{{"sucursal_id": s2, "cantidad": "10", "costo_unitario": "4"}}}}})

	jID, turnoA, turnoB := nuevoID(), nuevoID(), nuevoID()
	esperar(t, k.llamar(t, http.MethodPost, "/jornadas", map[string]any{"id": jID, "monto_inicial": "0.00"}), http.StatusCreated)
	esperar(t, k.llamar(t, http.MethodPost, "/turnos", map[string]any{"id": turnoA, "caja_id": cajaID, "monto_inicial": "0.00"}),
		http.StatusCreated)
	duranteA := time.Now().UTC().Truncate(time.Second)

	// El turno A se cierra (desde otro equipo) antes de que llegue la venta offline
	esperar(t, k.llamar(t, http.MethodPost, "/turnos/"+turnoA+"/cerrar", map[string]any{
		"tipo_cierre": "CIEGO", "declarado": []map[string]any{{"metodo_pago_id": efectivo, "monto": "10.00"}},
	}), http.StatusOK)

	vender := func(numero int, fecha time.Time) openapi.Venta {
		t.Helper()
		r := k.llamar(t, http.MethodPost, "/ventas", map[string]any{
			"id": nuevoID(), "es_offline": true, "serie_id": serie.Id, "numero": numero,
			"fecha_emision": fecha.Format(time.RFC3339), "turno_caja_id": turnoA, "total_esperado": "10.00",
			"lineas": []map[string]any{{"variante_id": agua, "cantidad": "1", "precio_unitario": "10.00"}},
			"pagos":  []map[string]any{{"metodo_pago_id": efectivo, "monto": "10.00"}},
		})
		esperar(t, r, http.StatusCreated)
		return ventaDe(t, r)
	}

	// Sin turno abierto en la caja: la venta ocurrida durante A queda en A
	if v := vender(1, duranteA); v.TurnoCajaId == nil || v.TurnoCajaId.String() != turnoA {
		t.Errorf("venta tardía durante el turno A: turno %v, se esperaba %s", v.TurnoCajaId, turnoA)
	}

	// Con el turno B abierto: lo ocurrido antes del cierre sigue en A y lo posterior va a B
	esperar(t, k.llamar(t, http.MethodPost, "/turnos", map[string]any{"id": turnoB, "caja_id": cajaID, "monto_inicial": "0.00"}),
		http.StatusCreated)
	if v := vender(2, duranteA); v.TurnoCajaId == nil || v.TurnoCajaId.String() != turnoA {
		t.Errorf("venta tardía con otro turno abierto: turno %v, se esperaba %s", v.TurnoCajaId, turnoA)
	}
	if v := vender(3, time.Now().UTC().Add(2*time.Second)); v.TurnoCajaId == nil || v.TurnoCajaId.String() != turnoB {
		t.Errorf("venta posterior al cierre: turno %v, se esperaba %s", v.TurnoCajaId, turnoB)
	}

	esperar(t, k.llamar(t, http.MethodPost, "/turnos/"+turnoB+"/cerrar", map[string]any{
		"tipo_cierre": "CIEGO", "declarado": []map[string]any{{"metodo_pago_id": efectivo, "monto": "10.00"}},
	}), http.StatusOK)
	esperar(t, k.llamar(t, http.MethodPost, "/jornadas/"+jID+"/cerrar", nil), http.StatusOK)
	esperar(t, k.llamar(t, http.MethodPatch, "/cajas/"+cajaID, map[string]any{"activo": false}), http.StatusOK)
}
