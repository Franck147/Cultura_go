package reportes

import (
	"context"
	"time"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/auth"
	domain "culturafit/backend/internal/domain/reportes"
	"culturafit/backend/internal/domain/shared"
)

const PermisoVerCostos = "productos.ver_costos"

type Dependencias struct {
	Reportes  domain.Repositorio
	Empleados auth.EmpleadoRepositorio
	Reloj     application.Reloj
}

type Servicio struct{ d Dependencias }

func NuevoServicio(d Dependencias) *Servicio {
	if d.Reloj == nil {
		d.Reloj = application.RelojSistema{}
	}
	return &Servicio{d: d}
}

func (s *Servicio) preparar(ctx context.Context, desde, hasta *time.Time, limite int, provID *shared.ID, dias *int) (domain.FiltroRango, error) {
	a, ok := application.ActorDesde(ctx)
	if !ok || !a.Autenticado() {
		return domain.FiltroRango{}, shared.NoAutenticado(shared.CodigoNoAutenticado, "Se requiere autenticación")
	}

	var sucursales []shared.ID
	if a.SucursalID != (shared.ID{}) {
		sucursales = []shared.ID{a.SucursalID}
	} else {
		emp, err := s.d.Empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, a.EmpresaID)
		if err != nil {
			return domain.FiltroRango{}, err
		}
		sucursales = emp.Sucursales
	}

	hoy := shared.FechaNegocio(s.d.Reloj.Ahora())
	h := hoy
	if hasta != nil {
		h = *hasta
	}
	d := h.AddDate(0, 0, -29)
	if desde != nil {
		d = *desde
	}
	if d.After(h) {
		return domain.FiltroRango{}, shared.Validacion("Rango de fechas inválido",
			shared.ErrorCampo{Campo: "query.desde", Mensaje: "no puede ser posterior a hasta"})
	}
	if h.Sub(d) > 366*24*time.Hour {
		return domain.FiltroRango{}, shared.Validacion("Rango de fechas demasiado amplio",
			shared.ErrorCampo{Campo: "query.hasta", Mensaje: "el rango máximo es 366 días"})
	}

	if limite <= 0 {
		limite = 100
	} else if limite > 500 {
		limite = 500
	}

	return domain.FiltroRango{
		EmpresaID:   a.EmpresaID,
		Sucursales:  sucursales,
		Desde:       d,
		Hasta:       h,
		Limite:      limite,
		ProveedorID: provID,
		Dias:        dias,
		VerCostos:   a.Tiene(PermisoVerCostos),
	}, nil
}

func (s *Servicio) VentasDiarias(ctx context.Context, desde, hasta *time.Time) (domain.ReporteVentasDiarias, error) {
	f, err := s.preparar(ctx, desde, hasta, 100, nil, nil)
	if err != nil {
		return domain.ReporteVentasDiarias{}, err
	}
	return s.d.Reportes.VentasDiarias(ctx, f)
}

func (s *Servicio) VentasPorProducto(ctx context.Context, desde, hasta *time.Time, limite int) (domain.ReporteVentasPorProducto, error) {
	f, err := s.preparar(ctx, desde, hasta, limite, nil, nil)
	if err != nil {
		return domain.ReporteVentasPorProducto{}, err
	}
	r, err := s.d.Reportes.VentasPorProducto(ctx, f)
	if err != nil {
		return r, err
	}
	if !f.VerCostos {
		for i := range r.Items {
			r.Items[i].Costo = nil
			r.Items[i].UtilidadBruta = nil
		}
	}
	return r, nil
}

func (s *Servicio) VentasPorMetodo(ctx context.Context, desde, hasta *time.Time) (domain.ReporteVentasPorMetodo, error) {
	f, err := s.preparar(ctx, desde, hasta, 100, nil, nil)
	if err != nil {
		return domain.ReporteVentasPorMetodo{}, err
	}
	return s.d.Reportes.VentasPorMetodo(ctx, f)
}

func (s *Servicio) VentasPorEmpleado(ctx context.Context, desde, hasta *time.Time) (domain.ReporteVentasPorEmpleado, error) {
	f, err := s.preparar(ctx, desde, hasta, 100, nil, nil)
	if err != nil {
		return domain.ReporteVentasPorEmpleado{}, err
	}
	return s.d.Reportes.VentasPorEmpleado(ctx, f)
}

func (s *Servicio) VentasPorCliente(ctx context.Context, desde, hasta *time.Time, limite int) (domain.ReporteVentasPorCliente, error) {
	f, err := s.preparar(ctx, desde, hasta, limite, nil, nil)
	if err != nil {
		return domain.ReporteVentasPorCliente{}, err
	}
	return s.d.Reportes.VentasPorCliente(ctx, f)
}

func (s *Servicio) Jornadas(ctx context.Context, desde, hasta *time.Time) (domain.ReporteJornadas, error) {
	f, err := s.preparar(ctx, desde, hasta, 100, nil, nil)
	if err != nil {
		return domain.ReporteJornadas{}, err
	}
	return s.d.Reportes.Jornadas(ctx, f)
}

func (s *Servicio) TurnosArqueos(ctx context.Context, desde, hasta *time.Time) (domain.ReporteTurnosArqueos, error) {
	f, err := s.preparar(ctx, desde, hasta, 100, nil, nil)
	if err != nil {
		return domain.ReporteTurnosArqueos{}, err
	}
	return s.d.Reportes.TurnosArqueos(ctx, f)
}

func (s *Servicio) InventarioValorizado(ctx context.Context) (domain.ReporteInventarioValorizado, error) {
	f, err := s.preparar(ctx, nil, nil, 100, nil, nil)
	if err != nil {
		return domain.ReporteInventarioValorizado{}, err
	}
	r, err := s.d.Reportes.InventarioValorizado(ctx, f)
	if err != nil {
		return r, err
	}
	if !f.VerCostos {
		r.TotalValorizado = nil
		for i := range r.Items {
			r.Items[i].CostoPromedio = nil
			r.Items[i].ValorTotal = nil
		}
	}
	return r, nil
}

func (s *Servicio) BajoStock(ctx context.Context) (domain.ReporteBajoStock, error) {
	f, err := s.preparar(ctx, nil, nil, 100, nil, nil)
	if err != nil {
		return domain.ReporteBajoStock{}, err
	}
	return s.d.Reportes.BajoStock(ctx, f)
}

func (s *Servicio) LotesPorVencer(ctx context.Context, dias *int) (domain.ReporteLotesPorVencer, error) {
	f, err := s.preparar(ctx, nil, nil, 100, nil, dias)
	if err != nil {
		return domain.ReporteLotesPorVencer{}, err
	}
	return s.d.Reportes.LotesPorVencer(ctx, f)
}

func (s *Servicio) Compras(ctx context.Context, desde, hasta *time.Time, proveedorID *shared.ID) (domain.ReporteCompras, error) {
	f, err := s.preparar(ctx, desde, hasta, 100, proveedorID, nil)
	if err != nil {
		return domain.ReporteCompras{}, err
	}
	return s.d.Reportes.Compras(ctx, f)
}
