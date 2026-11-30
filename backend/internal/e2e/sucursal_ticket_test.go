package e2e

import (
	"net/http"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

// El administrador edita todos los datos de una sucursal (y puede vaciarlos) y el
// comprobante de venta muestra siempre los vigentes. Usa una caja propia en S02 y
// deja la sucursal como estaba para no interferir con las demás pruebas.
func TestSucursalEditableSeReflejaEnComprobante(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s2 := sucursalPorCodigo(t, admin.Perfil, "S02")
	k := como(admin, s2)
	efectivo := idMetodo(t, k, "EFECTIVO")

	var todas struct{ Data []openapi.Sucursal }
	k.llamar(t, http.MethodGet, "/sucursales?todas=true", nil).json(t, &todas)
	var original openapi.Sucursal
	for _, s := range todas.Data {
		if s.Id.String() == s2 {
			original = s
		}
	}
	if original.Id.String() != s2 {
		t.Fatalf("no se encontró S02 en %+v", todas.Data)
	}

	// 1. Editar todos los atributos; la localidad sale del ubigeo
	r := k.llamar(t, http.MethodPatch, "/sucursales/"+s2, map[string]any{
		"nombre": "Cultura Fit Carmen Alto", "direccion": "Jr. Las Flores 123", "ubigeo": "050104",
		"telefono": "987654321", "email": "carmenalto@culturafit.pe",
	})
	esperar(t, r, http.StatusOK)
	var editada openapi.Sucursal
	r.json(t, &editada)
	if editada.Nombre != "Cultura Fit Carmen Alto" || texto(editada.Direccion) != "Jr. Las Flores 123" ||
		texto(editada.Localidad) != "Carmen Alto - Huamanga - Ayacucho" || texto(editada.Telefono) != "987654321" ||
		texto(editada.Email) != "carmenalto@culturafit.pe" {
		t.Errorf("sucursal editada: %+v", editada)
	}
	esperarError(t, k.llamar(t, http.MethodPatch, "/sucursales/"+s2, map[string]any{"email": "no-es-correo"}),
		http.StatusBadRequest, "VALIDACION")

	// 2. Venta en esa sucursal: el comprobante trae sus datos
	rc := k.llamar(t, http.MethodPost, "/cajas", map[string]any{"codigo": "CSUC", "nombre": "Caja ticket S02"})
	esperar(t, rc, http.StatusCreated)
	var caja openapi.Caja
	rc.json(t, &caja)
	cajaID := caja.Id.String()
	rs := k.llamar(t, http.MethodPost, "/series", map[string]any{"serie": "TSUC", "caja_id": cajaID})
	esperar(t, rs, http.StatusCreated)
	var serie openapi.Serie
	rs.json(t, &serie)
	jID, turnoID := nuevoID(), nuevoID()
	esperar(t, k.llamar(t, http.MethodPost, "/jornadas", map[string]any{"id": jID, "monto_inicial": "0.00"}), http.StatusCreated)
	esperar(t, k.llamar(t, http.MethodPost, "/turnos", map[string]any{"id": turnoID, "caja_id": cajaID, "monto_inicial": "0.00"}),
		http.StatusCreated)
	toalla := crearProducto(t, k, map[string]any{"nombre": "Toalla ticket E2E", "variantes": []map[string]any{{"precio_venta": "20.00",
		"inventario_inicial": []map[string]any{{"sucursal_id": s2, "cantidad": "5", "costo_unitario": "8"}}}}})
	rv := k.llamar(t, http.MethodPost, "/ventas", map[string]any{
		"id": nuevoID(), "serie_id": serie.Id, "turno_caja_id": turnoID, "total_esperado": "20.00",
		"lineas": []map[string]any{{"variante_id": toalla.Variantes[0].Id, "cantidad": "1", "precio_unitario": "20.00"}},
		"pagos":  []map[string]any{{"metodo_pago_id": efectivo, "monto": "20.00"}},
	})
	esperar(t, rv, http.StatusCreated)
	venta := ventaDe(t, rv)
	if su := venta.Sucursal; su.Nombre != "Cultura Fit Carmen Alto" || texto(su.Direccion) != "Jr. Las Flores 123" ||
		texto(su.Localidad) != "Carmen Alto - Huamanga - Ayacucho" || texto(su.Telefono) != "987654321" ||
		texto(su.Email) != "carmenalto@culturafit.pe" {
		t.Errorf("comprobante con datos de sucursal: %+v", su)
	}

	// 3. Vaciar dirección, ubigeo, teléfono y correo: el reimpreso ya no los muestra
	r = k.llamar(t, http.MethodPatch, "/sucursales/"+s2, map[string]any{"direccion": "", "ubigeo": "", "telefono": "", "email": ""})
	esperar(t, r, http.StatusOK)
	var vaciada openapi.Sucursal
	r.json(t, &vaciada)
	if vaciada.Direccion != nil || vaciada.Ubigeo != nil || vaciada.Localidad != nil || vaciada.Telefono != nil || vaciada.Email != nil {
		t.Errorf("los campos vaciados deben quedar nulos: %+v", vaciada)
	}
	var reimpreso openapi.Venta
	k.llamar(t, http.MethodGet, "/ventas/"+venta.Id.String(), nil).json(t, &reimpreso)
	if su := reimpreso.Sucursal; su.Nombre != "Cultura Fit Carmen Alto" || su.Direccion != nil || su.Localidad != nil || su.Telefono != nil || su.Email != nil {
		t.Errorf("reimpreso tras vaciar datos: %+v", su)
	}

	// 4. Restaurar S02 y cerrar la caja de la prueba
	esperar(t, k.llamar(t, http.MethodPatch, "/sucursales/"+s2, map[string]any{
		"nombre": original.Nombre, "direccion": texto(original.Direccion), "ubigeo": texto(original.Ubigeo),
		"telefono": texto(original.Telefono), "email": texto(original.Email),
	}), http.StatusOK)
	esperar(t, k.llamar(t, http.MethodPost, "/turnos/"+turnoID+"/cerrar", map[string]any{
		"tipo_cierre": "CIEGO",
		"declarado":   []map[string]any{{"metodo_pago_id": efectivo, "monto": "20.00"}},
	}), http.StatusOK)
	esperar(t, k.llamar(t, http.MethodPost, "/jornadas/"+jID+"/cerrar", nil), http.StatusOK)
	esperar(t, k.llamar(t, http.MethodPatch, "/cajas/"+cajaID, map[string]any{"activo": false}), http.StatusOK)
}

func texto(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}
