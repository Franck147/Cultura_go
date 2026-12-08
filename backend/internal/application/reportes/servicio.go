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

// FiltrosComunes son filtros que aceptan todos los reportes y que la capa HTTP
// deja en el contexto (ver ConFiltros), para no repetirlos en cada firma.
type FiltrosComunes struct {
	// Sucursales acota el consolidado a estas sedes (se ignoran las no permitidas).
	Sucursales []shared.ID
	// CategoriaID y ProductoID filtran los reportes por producto o SKU.
	CategoriaID *shared.ID
	ProductoID  *shared.ID
}

type claveFiltros struct{}

// ConFiltros agrega los filtros comunes al contexto de la petición.
func ConFiltros(ctx context.Context, f FiltrosComunes) context.Context {
	return context.WithValue(ctx, claveFiltros{}, f)
}

func filtrosDe(ctx context.Context) FiltrosComunes {
	f, _ := ctx.Value(claveFiltros{}).(FiltrosComunes)
	return f
}

// acotarSucursales deja solo las sedes pedidas que el usuario tiene permitidas.
func acotarSucursales(permitidas, pedidas []shared.ID) ([]shared.ID, error) {
	if len(pedidas) == 0 {
		return permitidas, nil
	}
	ok := make(map[shared.ID]bool, len(permitidas))
	for _, id := range permitidas {
		ok[id] = true
	}
	var res []shared.ID
	vistas := map[shared.ID]bool{}
	for _, id := range pedidas {
		if ok[id] && !vistas[id] {
			res = append(res, id)
			vistas[id] = true
		}
	}
	if len(res) == 0 {
		return nil, shared.Validacion("Sedes no disponibles",
			shared.ErrorCampo{Campo: "query.sucursal_ids", Mensaje: "ninguna de las sedes indicadas está asignada a tu usuario"})
	}
	return res, nil
}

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
	extra := filtrosDe(ctx)
	sucursales, err := acotarSucursales(sucursales, extra.Sucursales)
	if err != nil {
		return domain.FiltroRango{}, err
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
		CategoriaID: extra.CategoriaID,
		ProductoID:  extra.ProductoID,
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

// ResumenFinanciero: con completo (exportación CSV) lista todos los tickets del
// período; si no, los 500 más recientes y marca TicketsTruncados si había más.
func (s *Servicio) ResumenFinanciero(ctx context.Context, desde, hasta *time.Time, usuarioID, metodoPagoID *shared.ID, completo bool) (domain.ReporteResumenFinanciero, error) {
	f, err := s.preparar(ctx, desde, hasta, 500, nil, nil)
	if err != nil {
		return domain.ReporteResumenFinanciero{}, err
	}
	if completo {
		f.Limite = 0
	}
	f.UsuarioID = usuarioID
	f.MetodoPagoID = metodoPagoID
	return s.d.Reportes.ResumenFinanciero(ctx, f)
}

func (s *Servicio) BitacoraMovimientos(ctx context.Context, desde, hasta *time.Time, categoria string, usuarioID *shared.ID, q string, limite int) (domain.ReporteBitacoraMovimientos, error) {
	if limite <= 0 {
		limite = 200
	}
	f, err := s.preparar(ctx, desde, hasta, limite, nil, nil)
	if err != nil {
		return domain.ReporteBitacoraMovimientos{}, err
	}
	f.Categoria, f.UsuarioID, f.Texto = categoria, usuarioID, q
	return s.d.Reportes.BitacoraMovimientos(ctx, f)
}

func (s *Servicio) MovimientosInventario(ctx context.Context, desde, hasta *time.Time, tipo string, skuID, usuarioID *shared.ID, q string, limite int) (domain.ReporteMovimientosInventario, error) {
	if limite <= 0 {
		limite = 200
	}
	f, err := s.preparar(ctx, desde, hasta, limite, nil, nil)
	if err != nil {
		return domain.ReporteMovimientosInventario{}, err
	}
	f.Tipo, f.SkuID, f.UsuarioID, f.Texto = tipo, skuID, usuarioID, q
	r, err := s.d.Reportes.MovimientosInventario(ctx, f)
	if err != nil {
		return r, err
	}
	if !f.VerCostos {
		r.TotalValorizado = nil
		for i := range r.Items {
			r.Items[i].CostoUnitario, r.Items[i].CostoTotal = nil, nil
		}
	}
	return r, nil
}

func (s *Servicio) MovimientosCaja(ctx context.Context, desde, hasta *time.Time, tipo string, conceptoID, metodoPagoID, usuarioID *shared.ID, estado string, limite int) (domain.ReporteMovimientosCaja, error) {
	if limite <= 0 {
		limite = 200
	}
	f, err := s.preparar(ctx, desde, hasta, limite, nil, nil)
	if err != nil {
		return domain.ReporteMovimientosCaja{}, err
	}
	f.Tipo, f.ConceptoID, f.MetodoPagoID, f.UsuarioID, f.Estado = tipo, conceptoID, metodoPagoID, usuarioID, estado
	return s.d.Reportes.MovimientosCaja(ctx, f)
}

func (s *Servicio) Devoluciones(ctx context.Context, desde, hasta *time.Time, tipo string, usuarioID *shared.ID, limite int) (domain.ReporteDevoluciones, error) {
	if limite <= 0 {
		limite = 200
	}
	f, err := s.preparar(ctx, desde, hasta, limite, nil, nil)
	if err != nil {
		return domain.ReporteDevoluciones{}, err
	}
	f.Tipo, f.UsuarioID = tipo, usuarioID
	return s.d.Reportes.Devoluciones(ctx, f)
}

func (s *Servicio) AjustesTransferencias(ctx context.Context, desde, hasta *time.Time, clase, subtipo, estado string, limite int) (domain.ReporteAjustesTransferencias, error) {
	if limite <= 0 {
		limite = 200
	}
	f, err := s.preparar(ctx, desde, hasta, limite, nil, nil)
	if err != nil {
		return domain.ReporteAjustesTransferencias{}, err
	}
	f.Categoria, f.Tipo, f.Estado = clase, subtipo, estado
	return s.d.Reportes.AjustesTransferencias(ctx, f)
}

func (s *Servicio) Producciones(ctx context.Context, desde, hasta *time.Time, usuarioID *shared.ID, limite int) (domain.ReporteProducciones, error) {
	if limite <= 0 {
		limite = 200
	}
	f, err := s.preparar(ctx, desde, hasta, limite, nil, nil)
	if err != nil {
		return domain.ReporteProducciones{}, err
	}
	f.UsuarioID = usuarioID
	r, err := s.d.Reportes.Producciones(ctx, f)
	if err != nil {
		return r, err
	}
	if !f.VerCostos {
		r.CostoTotal = nil
		for i := range r.Items {
			r.Items[i].CostoUnitario, r.Items[i].CostoTotal = nil, nil
		}
	}
	return r, nil
}

func (s *Servicio) CuentasPorPagar(ctx context.Context, desde, hasta *time.Time, estado string, proveedorID *shared.ID, limite int) (domain.ReporteCuentasPorPagar, error) {
	if limite <= 0 {
		limite = 200
	}
	f, err := s.preparar(ctx, desde, hasta, limite, proveedorID, nil)
	if err != nil {
		return domain.ReporteCuentasPorPagar{}, err
	}
	f.Estado = estado
	return s.d.Reportes.CuentasPorPagar(ctx, f)
}
