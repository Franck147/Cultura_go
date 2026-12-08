package e2e

import (
	"net/http"
	"strings"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

// Filtros comunes de reportes: sedes del consolidado (sucursal_ids) y
// catálogo (categoria_id, producto_id) en los reportes por producto/SKU.
func TestReportesFiltrosSedesYCatalogo(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s1 := sucursalPorCodigo(t, admin.Perfil, "S01")
	s3 := sucursalPorCodigo(t, admin.Perfil, "S03")
	k1 := como(admin, s1)
	ka := como(admin, "") // consolidado

	// Categoría y producto propios con stock inicial en dos sedes
	r := k1.llamar(t, http.MethodPost, "/categorias", map[string]any{"nombre": "Categoría filtro reportes"})
	esperar(t, r, http.StatusCreated)
	var cat openapi.Categoria
	r.json(t, &cat)
	prod := crearProducto(t, k1, map[string]any{
		"nombre":       "Creatina Filtro Reportes",
		"categoria_id": cat.Id,
		"variantes": []map[string]any{{
			"codigo": "FILT-REP", "precio_venta": "80.00", "costo_referencial": "40",
			"inventario_inicial": []map[string]any{
				{"sucursal_id": s1, "cantidad": "5", "costo_unitario": "40"},
				{"sucursal_id": s3, "cantidad": "3", "costo_unitario": "40"},
			},
		}},
	})
	pid := prod.Id.String()

	// Inventario valorizado: por producto en todas las sedes, y acotado a S03
	var iv openapi.ReporteInventarioValorizado
	ka.llamar(t, http.MethodGet, "/reportes/inventario-valorizado?producto_id="+pid, nil).json(t, &iv)
	if len(iv.Items) != 2 || iv.TotalUnidades != "8" && iv.TotalUnidades != "8.000" {
		t.Errorf("por producto se esperaban 2 sedes y 8 unidades: %+v", iv)
	}
	ka.llamar(t, http.MethodGet, "/reportes/inventario-valorizado?producto_id="+pid+"&sucursal_ids="+s3, nil).json(t, &iv)
	if len(iv.Items) != 1 || iv.Items[0].SucursalId.String() != s3 {
		t.Errorf("acotado a S03 se esperaba una fila de S03: %+v", iv.Items)
	}
	// Dos sedes en la lista separada por coma
	ka.llamar(t, http.MethodGet, "/reportes/inventario-valorizado?producto_id="+pid+"&sucursal_ids="+s3+","+s1, nil).json(t, &iv)
	if len(iv.Items) != 2 {
		t.Errorf("con S01 y S03 se esperaban 2 filas: %+v", iv.Items)
	}
	// Por categoría: solo el producto creado
	ka.llamar(t, http.MethodGet, "/reportes/inventario-valorizado?categoria_id="+cat.Id.String(), nil).json(t, &iv)
	for _, it := range iv.Items {
		if !strings.HasPrefix(it.Sku, "FILT-REP") {
			t.Errorf("la categoría solo tiene FILT-REP, llegó %s", it.Sku)
		}
	}
	if len(iv.Items) != 2 {
		t.Errorf("por categoría se esperaban 2 filas: %+v", iv.Items)
	}

	// Movimientos de inventario (stock inicial) filtrados por categoría
	var mi openapi.ReporteMovimientosInventario
	ka.llamar(t, http.MethodGet, "/reportes/movimientos-inventario?categoria_id="+cat.Id.String(), nil).json(t, &mi)
	if len(mi.Items) != 2 {
		t.Errorf("se esperaban 2 movimientos de stock inicial: %+v", mi.Items)
	}
	for _, it := range mi.Items {
		if !strings.HasPrefix(it.Sku, "FILT-REP") {
			t.Errorf("movimiento ajeno a la categoría: %+v", it)
		}
	}

	// Una categoría sin productos deja vacíos los reportes por producto
	vacia := nuevoID()
	for _, ruta := range []string{
		"/reportes/ventas-por-producto", "/reportes/inventario-valorizado", "/reportes/bajo-stock",
		"/reportes/lotes-por-vencer", "/reportes/movimientos-inventario", "/reportes/producciones",
	} {
		r := ka.llamar(t, http.MethodGet, ruta+"?categoria_id="+vacia+"&producto_id="+pid, nil)
		esperar(t, r, http.StatusOK)
		var cuerpo struct{ Items []map[string]any }
		r.json(t, &cuerpo)
		if len(cuerpo.Items) != 0 {
			t.Errorf("%s con categoría inexistente debe venir vacío: %d filas", ruta, len(cuerpo.Items))
		}
		esperar(t, ka.llamar(t, http.MethodGet, ruta+"?formato=csv&categoria_id="+cat.Id.String(), nil), http.StatusOK)
	}

	// Ventas por producto: el filtro de producto deja solo ese producto
	var vp openapi.ReporteVentasPorProducto
	ka.llamar(t, http.MethodGet, "/reportes/ventas-por-producto", nil).json(t, &vp)
	if len(vp.Items) > 0 {
		uno := vp.Items[0].ProductoId.String()
		ka.llamar(t, http.MethodGet, "/reportes/ventas-por-producto?producto_id="+uno, nil).json(t, &vp)
		for _, it := range vp.Items {
			if it.ProductoId.String() != uno {
				t.Errorf("ventas-por-producto filtrado trajo otro producto: %+v", it)
			}
		}
	}

	// Todas las rutas aceptan sucursal_ids (JSON y CSV)
	for _, ruta := range []string{
		"/reportes/resumen-financiero", "/reportes/ventas-diarias", "/reportes/ventas-por-metodo",
		"/reportes/ventas-por-empleado", "/reportes/ventas-por-cliente", "/reportes/jornadas",
		"/reportes/turnos-arqueos", "/reportes/compras", "/reportes/bitacora-movimientos",
		"/reportes/movimientos-caja", "/reportes/devoluciones", "/reportes/ajustes-transferencias",
		"/reportes/cuentas-por-pagar",
	} {
		esperar(t, ka.llamar(t, http.MethodGet, ruta+"?sucursal_ids="+s1+","+s3, nil), http.StatusOK)
		esperar(t, ka.llamar(t, http.MethodGet, ruta+"?formato=csv&sucursal_ids="+s3, nil), http.StatusOK)
	}
	var vd openapi.ReporteVentasDiarias
	ka.llamar(t, http.MethodGet, "/reportes/ventas-diarias?sucursal_ids="+s3, nil).json(t, &vd)
	for _, it := range vd.Items {
		if it.SucursalId == nil || it.SucursalId.String() != s3 {
			t.Errorf("ventas diarias acotadas a S03 trajeron otra sede: %+v", it)
		}
	}

	// Pedir solo una sede no asignada es un error de validación
	esperarError(t, ka.llamar(t, http.MethodGet, "/reportes/ventas-diarias?sucursal_ids="+nuevoID(), nil), http.StatusBadRequest, "VALIDACION")
}
