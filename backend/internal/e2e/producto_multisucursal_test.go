package e2e

import (
	"context"
	"net/http"
	"testing"

	"github.com/shopspring/decimal"

	"culturafit/backend/internal/presentation/http/openapi"
)

// Un producto creado desde cualquier sucursal queda en el catálogo de toda la
// empresa; el stock inicial de cada sucursal es independiente y las que no
// reciben stock lo ven con 0.
func TestProductoNuevoEnTodasLasSucursalesConStockIndependiente(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s1 := sucursalPorCodigo(t, admin.Perfil, "S01")
	s2 := sucursalPorCodigo(t, admin.Perfil, "S02")
	s3 := sucursalPorCodigo(t, admin.Perfil, "S03")
	k1 := como(admin, s1)

	p := crearProducto(t, k1, map[string]any{"nombre": "Shaker multisede E2E", "variantes": []map[string]any{{
		"precio_venta": "25.00", "costo_referencial": "10", "codigo": "SHK-MULTI", "codigos_barra": []string{"7751112223339"},
		"inventario_inicial": []map[string]any{
			{"sucursal_id": s1, "cantidad": "12", "stock_minimo": "3"},
			{"sucursal_id": s2, "cantidad": "5", "stock_minimo": "2"},
		},
	}}})

	var stock struct {
		Variantes []struct {
			TotalDisponible string `json:"total_disponible"`
			PorSucursal     []struct {
				SucursalID  string `json:"sucursal_id"`
				Disponible  string `json:"disponible"`
				StockMinimo string `json:"stock_minimo"`
			} `json:"por_sucursal"`
		}
	}
	r := cliente{token: admin.Tokens.AccessToken}.llamar(t, http.MethodGet, "/productos/"+p.Id.String()+"/stock-sucursales", nil)
	esperar(t, r, http.StatusOK)
	r.json(t, &stock)
	if len(stock.Variantes) != 1 {
		t.Fatalf("variantes: %+v", stock.Variantes)
	}
	esperado := map[string][2]string{s1: {"12", "3"}, s2: {"5", "2"}, s3: {"0", "0"}}
	vistas := 0
	for _, s := range stock.Variantes[0].PorSucursal {
		e, ok := esperado[s.SucursalID]
		if !ok {
			continue
		}
		vistas++
		if !mismoNumero(s.Disponible, e[0]) || !mismoNumero(s.StockMinimo, e[1]) {
			t.Errorf("sucursal %s: disponible=%s mínimo=%s, se esperaba %v", s.SucursalID, s.Disponible, s.StockMinimo, e)
		}
	}
	if vistas != 3 || !mismoNumero(stock.Variantes[0].TotalDisponible, "17") {
		t.Errorf("el producto debe verse en las 3 sucursales con total 17: %+v", stock.Variantes[0])
	}

	// En S03 (sin stock inicial) el producto aparece en el inventario con 0
	k3 := como(admin, s3)
	if got := stockDe(t, obtenerProducto(t, k3, p.Id.String()).Variantes[0]); !mismoNumero(got, "0") {
		t.Errorf("stock en S03: %s", got)
	}
	if got := stockDe(t, obtenerProducto(t, como(admin, s2), p.Id.String()).Variantes[0]); !mismoNumero(got, "5") {
		t.Errorf("stock en S02: %s", got)
	}

	// Reporte de productos por sucursal (stock global): precio vigente en cada sede,
	// código, códigos de barra, línea y tipo; se busca por parte del código de barras.
	esperar(t, como(admin, s2).llamar(t, http.MethodPatch, "/productos/"+p.Id.String(), map[string]any{
		"variantes": []map[string]any{{"id": p.Variantes[0].Id, "precio_venta": "25.00",
			"precios_sucursal": []map[string]any{{"sucursal_id": s2, "precio_venta": "22.00"}}}},
	}), http.StatusOK)
	var global openapi.PaginaStockGlobal
	cliente{token: admin.Tokens.AccessToken}.llamar(t, http.MethodGet, "/inventario/stock-global?q=1112223", nil).json(t, &global)
	if len(global.Data) != 1 {
		t.Fatalf("búsqueda por parte del código de barras en stock global: %+v", global.Data)
	}
	g := global.Data[0]
	if texto(g.Codigo) != "SHK-MULTI" || g.CodigosBarra == nil || len(*g.CodigosBarra) != 1 || g.Linea == nil || *g.Linea != "GENERAL" ||
		g.Tipo == nil || *g.Tipo != "BIEN" || g.PrecioVenta == nil || !mismoNumero(*g.PrecioVenta, "25") || !mismoNumero(g.TotalDisponible, "17") {
		t.Errorf("fila del reporte: %+v", g)
	}
	precios := map[string]string{s1: "25", s2: "22", s3: "25"}
	for _, s := range g.PorSucursal {
		if want, ok := precios[s.SucursalId.String()]; ok && (s.PrecioVenta == nil || !mismoNumero(*s.PrecioVenta, want)) {
			t.Errorf("precio en %s: %v, se esperaba %s", s.Sucursal, s.PrecioVenta, want)
		}
	}
	var otraMarca openapi.PaginaStockGlobal
	cliente{token: admin.Tokens.AccessToken}.llamar(t, http.MethodGet, "/inventario/stock-global?q=SHK-MULTI&marca_id="+nuevoID(), nil).json(t, &otraMarca)
	if len(otraMarca.Data) != 0 {
		t.Errorf("el filtro por marca debe excluirlo: %+v", otraMarca.Data)
	}
}

// Un usuario limitado a una sucursal no puede cargar stock inicial en otra
// (se prueba con el administrador restringido temporalmente a la Sucursal 1).
func TestStockInicialSoloEnSucursalesAsignadas(t *testing.T) {
	ctx := context.Background()
	var empleadoID, empresaID, s1 string
	if err := bd.QueryRow(ctx,
		`SELECT e.id::text, e.empresa_id::text, e.sucursal_predeterminada_id::text
		   FROM empleados e JOIN usuarios u ON u.id = e.usuario_id
		  WHERE u.email = $1`, adminEmail).Scan(&empleadoID, &empresaID, &s1); err != nil {
		t.Fatal(err)
	}
	if _, err := bd.Exec(ctx, `UPDATE empleados SET todas_sucursales = false WHERE id = $1`, empleadoID); err != nil {
		t.Fatal(err)
	}
	if _, err := bd.Exec(ctx, `INSERT INTO empleado_sucursales (empresa_id, empleado_id, sucursal_id) VALUES ($1, $2, $3)
		ON CONFLICT DO NOTHING`, empresaID, empleadoID, s1); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		_, _ = bd.Exec(ctx, `DELETE FROM empleado_sucursales WHERE empleado_id = $1`, empleadoID)
		_, _ = bd.Exec(ctx, `UPDATE empleados SET todas_sucursales = true WHERE id = $1`, empleadoID)
	})

	admin := login(t, adminEmail, passwordDemo, nil)
	k := como(admin, s1)
	s2 := idSucursalBD(t, "S02")
	esperarError(t, k.llamar(t, http.MethodPost, "/productos", map[string]any{"nombre": "Producto ajeno E2E", "variantes": []map[string]any{{
		"precio_venta": "10.00", "inventario_inicial": []map[string]any{{"sucursal_id": s2, "cantidad": "4"}},
	}}}), http.StatusForbidden, "SUCURSAL_NO_PERMITIDA")

	// En su propia sucursal sí puede
	crearProducto(t, k, map[string]any{"nombre": "Producto propio E2E", "variantes": []map[string]any{{
		"precio_venta": "10.00", "inventario_inicial": []map[string]any{{"sucursal_id": s1, "cantidad": "4"}},
	}}})
}

// mismoNumero compara dos decimales en texto ("5" = "5.000").
func mismoNumero(a, b string) bool {
	x, err1 := decimal.NewFromString(a)
	y, err2 := decimal.NewFromString(b)
	return err1 == nil && err2 == nil && x.Equal(y)
}
