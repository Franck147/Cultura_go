package reportes

import (
	"context"
	"testing"

	"github.com/google/uuid"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/auth"
	domain "culturafit/backend/internal/domain/reportes"
	"culturafit/backend/internal/domain/shared"
)

type repoDoble struct {
	productos domain.ReporteVentasPorProducto
	valoriz   domain.ReporteInventarioValorizado
}

func (r repoDoble) VentasDiarias(context.Context, domain.FiltroRango) (domain.ReporteVentasDiarias, error) {
	return domain.ReporteVentasDiarias{}, nil
}

func (r repoDoble) VentasPorProducto(context.Context, domain.FiltroRango) (domain.ReporteVentasPorProducto, error) {
	items := make([]domain.VentaProductoItem, len(r.productos.Items))
	copy(items, r.productos.Items)
	res := r.productos
	res.Items = items
	return res, nil
}

func (r repoDoble) VentasPorMetodo(context.Context, domain.FiltroRango) (domain.ReporteVentasPorMetodo, error) {
	return domain.ReporteVentasPorMetodo{}, nil
}

func (r repoDoble) VentasPorEmpleado(context.Context, domain.FiltroRango) (domain.ReporteVentasPorEmpleado, error) {
	return domain.ReporteVentasPorEmpleado{}, nil
}

func (r repoDoble) VentasPorCliente(context.Context, domain.FiltroRango) (domain.ReporteVentasPorCliente, error) {
	return domain.ReporteVentasPorCliente{}, nil
}

func (r repoDoble) Jornadas(context.Context, domain.FiltroRango) (domain.ReporteJornadas, error) {
	return domain.ReporteJornadas{}, nil
}

func (r repoDoble) TurnosArqueos(context.Context, domain.FiltroRango) (domain.ReporteTurnosArqueos, error) {
	return domain.ReporteTurnosArqueos{}, nil
}

func (r repoDoble) InventarioValorizado(context.Context, domain.FiltroRango) (domain.ReporteInventarioValorizado, error) {
	items := make([]domain.InventarioValorizadoItem, len(r.valoriz.Items))
	copy(items, r.valoriz.Items)
	res := r.valoriz
	res.Items = items
	return res, nil
}

func (r repoDoble) BajoStock(context.Context, domain.FiltroRango) (domain.ReporteBajoStock, error) {
	return domain.ReporteBajoStock{}, nil
}

func (r repoDoble) LotesPorVencer(context.Context, domain.FiltroRango) (domain.ReporteLotesPorVencer, error) {
	return domain.ReporteLotesPorVencer{}, nil
}

func (r repoDoble) Compras(context.Context, domain.FiltroRango) (domain.ReporteCompras, error) {
	return domain.ReporteCompras{}, nil
}

func (r repoDoble) ResumenFinanciero(context.Context, domain.FiltroRango) (domain.ReporteResumenFinanciero, error) {
	return domain.ReporteResumenFinanciero{}, nil
}

func (r repoDoble) BitacoraMovimientos(context.Context, domain.FiltroRango) (domain.ReporteBitacoraMovimientos, error) {
	return domain.ReporteBitacoraMovimientos{}, nil
}

func (r repoDoble) MovimientosInventario(context.Context, domain.FiltroRango) (domain.ReporteMovimientosInventario, error) {
	return domain.ReporteMovimientosInventario{}, nil
}

func (r repoDoble) MovimientosCaja(context.Context, domain.FiltroRango) (domain.ReporteMovimientosCaja, error) {
	return domain.ReporteMovimientosCaja{}, nil
}

func (r repoDoble) Devoluciones(context.Context, domain.FiltroRango) (domain.ReporteDevoluciones, error) {
	return domain.ReporteDevoluciones{}, nil
}

func (r repoDoble) AjustesTransferencias(context.Context, domain.FiltroRango) (domain.ReporteAjustesTransferencias, error) {
	return domain.ReporteAjustesTransferencias{}, nil
}

func (r repoDoble) Producciones(context.Context, domain.FiltroRango) (domain.ReporteProducciones, error) {
	return domain.ReporteProducciones{}, nil
}

func (r repoDoble) CuentasPorPagar(context.Context, domain.FiltroRango) (domain.ReporteCuentasPorPagar, error) {
	return domain.ReporteCuentasPorPagar{}, nil
}

type empStub struct{ sucursal shared.ID }

func (e empStub) PorUsuarioYEmpresa(context.Context, shared.ID, shared.ID) (auth.Empleado, error) {
	return auth.Empleado{Sucursales: []shared.ID{e.sucursal}}, nil
}
func (empStub) PorID(context.Context, shared.ID, shared.ID) (auth.EmpleadoConUsuario, error) {
	return auth.EmpleadoConUsuario{}, nil
}
func (empStub) Membresias(context.Context, shared.ID) ([]auth.Membresia, error) { return nil, nil }
func (empStub) Listar(context.Context, shared.ID, string, int, string) ([]auth.EmpleadoConUsuario, string, error) {
	return nil, "", nil
}
func (empStub) Crear(context.Context, auth.Empleado) error      { return nil }
func (empStub) Actualizar(context.Context, auth.Empleado) error { return nil }

func decPtr(v int) *shared.Decimal {
	d := shared.DecimalEntero(v)
	return &d
}

func TestRedaccionDeCostosPorPermiso(t *testing.T) {
	empID, sucID, usrID := uuid.New(), uuid.New(), uuid.New()
	costo, util := decPtr(60), decPtr(90)
	costoProm, valorItem, valorTotal := decPtr(50), decPtr(200), decPtr(200)

	svc := NuevoServicio(Dependencias{
		Reportes: repoDoble{
			productos: domain.ReporteVentasPorProducto{
				TotalVendido: shared.DecimalEntero(150),
				Items: []domain.VentaProductoItem{{
					Descripcion:   "Proteína Isolate",
					Cantidad:      shared.DecimalEntero(1),
					TotalVendido:  shared.DecimalEntero(150),
					Costo:         costo,
					UtilidadBruta: util,
				}},
			},
			valoriz: domain.ReporteInventarioValorizado{
				TotalValorizado: valorTotal,
				TotalUnidades:   shared.DecimalEntero(4),
				Items: []domain.InventarioValorizadoItem{{
					SucursalID:    sucID,
					Sucursal:      "Sucursal 1",
					Sku:           "PROT-1",
					Nombre:        "Proteína Isolate",
					UnidadBase:    "UND",
					Cantidad:      shared.DecimalEntero(4),
					CostoPromedio: costoProm,
					ValorTotal:    valorItem,
				}},
			},
		},
		Empleados: empStub{sucursal: sucID},
	})

	ctxSinPermiso := application.ConActor(context.Background(), shared.Actor{
		UsuarioID:  usrID,
		EmpresaID:  empID,
		SucursalID: sucID,
		Permisos:   []string{"reportes.financieros", "reportes.operativos"},
	})

	vpSin, err := svc.VentasPorProducto(ctxSinPermiso, nil, nil, 10)
	if err != nil {
		t.Fatalf("VentasPorProducto sin costos: %v", err)
	}
	if len(vpSin.Items) != 1 || vpSin.Items[0].Costo != nil || vpSin.Items[0].UtilidadBruta != nil {
		t.Fatalf("se esperaba Costo y UtilidadBruta nil sin ver_costos: %+v", vpSin.Items)
	}

	ivSin, err := svc.InventarioValorizado(ctxSinPermiso)
	if err != nil {
		t.Fatalf("InventarioValorizado sin costos: %v", err)
	}
	if ivSin.TotalValorizado != nil || len(ivSin.Items) != 1 || ivSin.Items[0].CostoPromedio != nil || ivSin.Items[0].ValorTotal != nil {
		t.Fatalf("se esperaban campos de costo nil sin ver_costos: %+v", ivSin)
	}

	ctxConPermiso := application.ConActor(context.Background(), shared.Actor{
		UsuarioID:  usrID,
		EmpresaID:  empID,
		SucursalID: sucID,
		Permisos:   []string{"reportes.financieros", "reportes.operativos", PermisoVerCostos},
	})

	vpCon, err := svc.VentasPorProducto(ctxConPermiso, nil, nil, 10)
	if err != nil {
		t.Fatalf("VentasPorProducto con costos: %v", err)
	}
	if vpCon.Items[0].Costo == nil || !vpCon.Items[0].Costo.Equal(*costo) || vpCon.Items[0].UtilidadBruta == nil || !vpCon.Items[0].UtilidadBruta.Equal(*util) {
		t.Fatalf("se esperaban costos preservados con ver_costos: %+v", vpCon.Items)
	}

	ivCon, err := svc.InventarioValorizado(ctxConPermiso)
	if err != nil {
		t.Fatalf("InventarioValorizado con costos: %v", err)
	}
	if ivCon.TotalValorizado == nil || !ivCon.TotalValorizado.Equal(*valorTotal) ||
		ivCon.Items[0].CostoPromedio == nil || !ivCon.Items[0].CostoPromedio.Equal(*costoProm) ||
		ivCon.Items[0].ValorTotal == nil || !ivCon.Items[0].ValorTotal.Equal(*valorItem) {
		t.Fatalf("se esperaba valorizado preservado con ver_costos: %+v", ivCon)
	}
}
