package e2e

import (
	"net/http"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

// Clientes como CRUD: sus compras se ven desde cualquier sucursal permitida
// (con la sucursal donde se hizo cada una) y se pueden eliminar.
func TestClienteComprasYEliminacion(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s2 := sucursalPorCodigo(t, admin.Perfil, "S02")
	k := como(admin, s2)
	efectivo := idMetodo(t, k, "EFECTIVO")

	cli := clienteDe(t, k.llamar(t, http.MethodPost, "/clientes", map[string]any{
		"id": nuevoID(), "tipo_documento": "0", "nombre_razon_social": "Cliente CRUD E2E", "telefono": "999111222"}))

	// Una venta en S02 a nombre del cliente
	rc := k.llamar(t, http.MethodPost, "/cajas", map[string]any{"codigo": "CCLI", "nombre": "Caja clientes E2E"})
	esperar(t, rc, http.StatusCreated)
	var caja openapi.Caja
	rc.json(t, &caja)
	cajaID := caja.Id.String()
	rs := k.llamar(t, http.MethodPost, "/series", map[string]any{"serie": "TCLI", "caja_id": cajaID})
	esperar(t, rs, http.StatusCreated)
	var serie openapi.Serie
	rs.json(t, &serie)
	jID, turnoID := nuevoID(), nuevoID()
	esperar(t, k.llamar(t, http.MethodPost, "/jornadas", map[string]any{"id": jID, "monto_inicial": "0.00"}), http.StatusCreated)
	esperar(t, k.llamar(t, http.MethodPost, "/turnos", map[string]any{"id": turnoID, "caja_id": cajaID, "monto_inicial": "0.00"}),
		http.StatusCreated)
	p := crearProducto(t, k, map[string]any{"nombre": "Barra CRUD E2E", "variantes": []map[string]any{{"precio_venta": "7.50",
		"inventario_inicial": []map[string]any{{"sucursal_id": s2, "cantidad": "10", "costo_unitario": "3"}}}}})
	rv := k.llamar(t, http.MethodPost, "/ventas", map[string]any{
		"id": nuevoID(), "serie_id": serie.Id, "turno_caja_id": turnoID, "total_esperado": "15.00", "cliente_id": cli.Id,
		"lineas": []map[string]any{{"variante_id": p.Variantes[0].Id, "cantidad": "2", "precio_unitario": "7.50"}},
		"pagos":  []map[string]any{{"metodo_pago_id": efectivo, "monto": "15.00"}},
	})
	esperar(t, rv, http.StatusCreated)
	venta := ventaDe(t, rv)

	// El administrador (todas las sucursales) la ve sin indicar sucursal activa
	var compras openapi.PaginaVentas
	cliente{token: admin.Tokens.AccessToken}.llamar(t, http.MethodGet, "/clientes/"+cli.Id.String()+"/compras", nil).json(t, &compras)
	if len(compras.Data) != 1 || compras.Data[0].Id != venta.Id || texto(compras.Data[0].Sucursal) == "" ||
		compras.Data[0].SucursalId == nil || compras.Data[0].SucursalId.String() != s2 || compras.Data[0].CantidadItems != 1 {
		t.Fatalf("compras del cliente: %+v", compras.Data)
	}

	// Un cajero asignado solo a S01 no ve compras de otras sucursales
	cajero := login(t, cajeroEmail, passwordDemo, nil)
	var delCajero openapi.PaginaVentas
	cliente{token: cajero.Tokens.AccessToken}.llamar(t, http.MethodGet, "/clientes/"+cli.Id.String()+"/compras", nil).json(t, &delCajero)
	if len(delCajero.Data) != 0 {
		t.Errorf("el cajero de S01 no debe ver la venta de S02: %+v", delCajero.Data)
	}

	// Eliminar: desaparece de la lista y del detalle; la venta conserva su cliente
	esperar(t, k.llamar(t, http.MethodDelete, "/clientes/"+cli.Id.String(), nil), http.StatusNoContent)
	esperarError(t, k.llamar(t, http.MethodGet, "/clientes/"+cli.Id.String(), nil), http.StatusNotFound, "NO_ENCONTRADO")
	esperarError(t, k.llamar(t, http.MethodDelete, "/clientes/"+cli.Id.String(), nil), http.StatusNotFound, "NO_ENCONTRADO")
	var lista openapi.PaginaClientes
	k.llamar(t, http.MethodGet, "/clientes?q=Cliente%20CRUD%20E2E", nil).json(t, &lista)
	if len(lista.Data) != 0 {
		t.Errorf("el cliente eliminado no debe listarse: %+v", lista.Data)
	}
	var reimpresa openapi.Venta
	k.llamar(t, http.MethodGet, "/ventas/"+venta.Id.String(), nil).json(t, &reimpresa)
	if reimpresa.Cliente == nil || texto(reimpresa.Cliente.Nombre) != "CLIENTE CRUD E2E" {
		t.Errorf("la venta debe conservar al cliente eliminado: %+v", reimpresa.Cliente)
	}

	// Un cajero sin clientes.editar no puede eliminar
	otro := clienteDe(t, k.llamar(t, http.MethodPost, "/clientes", map[string]any{
		"id": nuevoID(), "tipo_documento": "0", "nombre_razon_social": "Cliente protegido E2E"}))
	kc := como(cajero, sucursalPorCodigo(t, cajero.Perfil, "S01"))
	esperarError(t, kc.llamar(t, http.MethodDelete, "/clientes/"+otro.Id.String(), nil), http.StatusForbidden, "SIN_PERMISO")

	// Cerrar la caja de la prueba
	esperar(t, k.llamar(t, http.MethodPost, "/turnos/"+turnoID+"/cerrar", map[string]any{
		"tipo_cierre": "CIEGO",
		"declarado":   []map[string]any{{"metodo_pago_id": efectivo, "monto": "15.00"}},
	}), http.StatusOK)
	esperar(t, k.llamar(t, http.MethodPost, "/jornadas/"+jID+"/cerrar", nil), http.StatusOK)
	esperar(t, k.llamar(t, http.MethodPatch, "/cajas/"+cajaID, map[string]any{"activo": false}), http.StatusOK)
}
