package e2e

import (
	"bytes"
	"net/http"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

func TestReportesJSONYCSV(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	cajero := login(t, cajeroEmail, passwordDemo, nil)
	almacen := login(t, "almacen@culturafit.test", passwordDemo, nil)

	s3 := sucursalPorCodigo(t, admin.Perfil, "S03")
	ka := como(admin, "")
	ka3 := como(admin, s3)
	kc := como(cajero, "")
	kal := como(almacen, "")

	// Permisos: cajero no ve reportes; almacenero ve operativos pero no financieros
	esperarError(t, kc.llamar(t, http.MethodGet, "/reportes/ventas-diarias", nil), http.StatusForbidden, "SIN_PERMISO")
	esperarError(t, kc.llamar(t, http.MethodGet, "/reportes/inventario-valorizado", nil), http.StatusForbidden, "SIN_PERMISO")
	esperarError(t, kal.llamar(t, http.MethodGet, "/reportes/ventas-diarias", nil), http.StatusForbidden, "SIN_PERMISO")
	esperar(t, kal.llamar(t, http.MethodGet, "/reportes/bajo-stock", nil), http.StatusOK)

	// Preparar una venta y una compra en Sucursal 3 para poblar reportes
	var cajas3 struct{ Data []openapi.Caja }
	ka3.llamar(t, http.MethodGet, "/cajas", nil).json(t, &cajas3)
	caja3 := cajas3.Data[0].Id
	j3 := nuevoID()
	esperar(t, ka3.llamar(t, http.MethodPost, "/jornadas", map[string]any{"id": j3}), http.StatusCreated)
	t3 := nuevoID()
	esperar(t, ka3.llamar(t, http.MethodPost, "/turnos", map[string]any{"id": t3, "caja_id": caja3, "monto_inicial": "40.00"}), http.StatusCreated)

	prot3 := productoParaVender(t, ka3, map[string]any{
		"nombre": "Proteína Reporte S3",
		"variantes": []map[string]any{{
			"codigo": "REP-S3", "precio_venta": "150.00", "costo_referencial": "90",
			"inventario_inicial": []map[string]any{{"sucursal_id": s3, "cantidad": "4", "costo_unitario": "90"}},
		}},
	})
	efec3 := idMetodo(t, ka3, "EFECTIVO")
	rVenta := ka3.llamar(t, http.MethodPost, "/ventas", map[string]any{
		"id":             nuevoID(),
		"lineas":         []map[string]any{{"variante_id": prot3, "cantidad": "2", "precio_unitario": "150.00"}},
		"pagos":          []map[string]any{{"metodo_pago_id": efec3, "monto": "300.00"}},
		"total_esperado": "300.00",
	})
	esperar(t, rVenta, http.StatusCreated)
	v := ventaDe(t, rVenta)
	if v.Sucursal.Direccion == nil || *v.Sucursal.Direccion == "" {
		t.Errorf("venta debe incluir dirección de sucursal para ticket térmico: %+v", v.Sucursal)
	}
	esperar(t, ka3.llamar(t, http.MethodPost, "/turnos/"+t3+"/cerrar", map[string]any{
		"tipo_cierre": "CIEGO", "declarado": []map[string]any{{"metodo_pago_id": efec3, "monto": "340.00"}},
	}), http.StatusOK)
	esperar(t, ka3.llamar(t, http.MethodPost, "/jornadas/"+j3+"/cerrar", nil), http.StatusOK)

	// Verificar Dashboard por sucursal y consolidado global (resumen_mes + 6 meses)
	var dashSuc, dashGlobal openapi.Dashboard
	rDashSuc := ka3.llamar(t, http.MethodGet, "/dashboard", nil)
	esperar(t, rDashSuc, http.StatusOK)
	rDashSuc.json(t, &dashSuc)
	if dashSuc.Consolidado || dashSuc.SucursalId == nil || len(dashSuc.TendenciaMensual) != 6 {
		t.Errorf("dashboard sucursal inesperado: consolidado=%v suc=%v meses=%d", dashSuc.Consolidado, dashSuc.SucursalId, len(dashSuc.TendenciaMensual))
	}
	rDashGlobal := ka.llamar(t, http.MethodGet, "/dashboard", nil)
	esperar(t, rDashGlobal, http.StatusOK)
	rDashGlobal.json(t, &dashGlobal)
	if !dashGlobal.Consolidado || dashGlobal.SucursalId != nil || len(dashGlobal.TendenciaMensual) != 6 || dashGlobal.ResumenMes.Ingresos == "0.00" {
		t.Errorf("dashboard global inesperado: %+v", dashGlobal)
	}

	// Verificar los reportes en JSON (consolidado sin X-Sucursal-Id y filtrado en S03)
	var rf openapi.ReporteResumenFinanciero
	rRf := ka3.llamar(t, http.MethodGet, "/reportes/resumen-financiero", nil)
	esperar(t, rRf, http.StatusOK)
	rRf.json(t, &rf)
	if rf.CantidadVentas == 0 || rf.VentasNetas != "300.00" || len(rf.PorCajero) == 0 || len(rf.Tickets) == 0 {
		t.Errorf("resumen financiero S3 inesperado: %+v", rf)
	}
	esperar(t, ka3.llamar(t, http.MethodGet, "/reportes/resumen-financiero?usuario_id="+admin.Perfil.Usuario.Id.String()+"&metodo_pago_id="+efec3, nil), http.StatusOK)

	var vd openapi.ReporteVentasDiarias
	ka3.llamar(t, http.MethodGet, "/reportes/ventas-diarias", nil).json(t, &vd)
	if vd.CantidadVentas == 0 || vd.TotalVentas != "300.00" {
		t.Errorf("reporte ventas diarias S3: %+v", vd)
	}
	var vp openapi.ReporteVentasPorProducto
	ka.llamar(t, http.MethodGet, "/reportes/ventas-por-producto", nil).json(t, &vp)
	if len(vp.Items) == 0 || vp.Items[0].UtilidadBruta == nil {
		t.Errorf("reporte por producto debe incluir utilidad bruta para admin: %+v", vp)
	}
	var ivSinCostos openapi.ReporteInventarioValorizado
	kal.llamar(t, http.MethodGet, "/reportes/inventario-valorizado", nil).json(t, &ivSinCostos)
	if ivSinCostos.TotalValorizado == nil {
		t.Errorf("almacenero con ver_costos debe ver TotalValorizado")
	}

	rutas := []string{
		"/reportes/resumen-financiero",
		"/reportes/ventas-diarias",
		"/reportes/ventas-por-producto",
		"/reportes/ventas-por-metodo",
		"/reportes/ventas-por-empleado",
		"/reportes/ventas-por-cliente",
		"/reportes/jornadas",
		"/reportes/turnos-arqueos",
		"/reportes/inventario-valorizado",
		"/reportes/bajo-stock",
		"/reportes/lotes-por-vencer",
		"/reportes/compras",
		"/reportes/bitacora-movimientos",
		"/reportes/movimientos-inventario",
		"/reportes/movimientos-caja",
		"/reportes/devoluciones",
		"/reportes/ajustes-transferencias",
		"/reportes/producciones",
		"/reportes/cuentas-por-pagar",
	}
	for _, ruta := range rutas {
		esperar(t, ka.llamar(t, http.MethodGet, ruta, nil), http.StatusOK)
		rCSV := ka.llamar(t, http.MethodGet, ruta+"?formato=csv", nil)
		esperar(t, rCSV, http.StatusOK)
		if !bytes.HasPrefix(rCSV.cuerpo, []byte{0xEF, 0xBB, 0xBF}) {
			t.Errorf("%s CSV debe incluir BOM UTF-8", ruta)
		}
	}

	// Stock global multi-sucursal y stock detallado por producto
	var sg openapi.PaginaStockGlobal
	rSG := ka.llamar(t, http.MethodGet, "/inventario/stock-global", nil)
	esperar(t, rSG, http.StatusOK)
	rSG.json(t, &sg)
	if len(sg.Data) == 0 || len(sg.Data[0].PorSucursal) < 2 {
		t.Errorf("stock-global debe devolver variantes con desglose por sucursal: %+v", sg)
	}
	var sp openapi.StockProductoSucursales
	rSP := ka.llamar(t, http.MethodGet, "/productos/"+sg.Data[0].ProductoId.String()+"/stock-sucursales", nil)
	esperar(t, rSP, http.StatusOK)
	rSP.json(t, &sp)
	if len(sp.Variantes) == 0 || len(sp.Variantes[0].PorSucursal) < 2 {
		t.Errorf("stock-sucursales del producto debe listar variantes y sedes: %+v", sp)
	}
}
