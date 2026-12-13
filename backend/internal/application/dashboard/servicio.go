// Package dashboard arma los widgets de Inicio de una sucursal para un día de
// negocio a partir de las vistas de la base (v_ventas_diarias,
// v_cobros_por_metodo, v_ventas_por_producto, v_reponer_pronto…).
package dashboard

import (
	"context"
	"time"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/auth"
	"culturafit/backend/internal/domain/caja"
	domain "culturafit/backend/internal/domain/dashboard"
	"culturafit/backend/internal/domain/inventario"
	"culturafit/backend/internal/domain/shared"
)

// permisoSupervisar: quien lo tiene ve el pulso completo de la sucursal; el
// resto (cajero) solo lo que vendió en la caja abierta. Igual que en caja.
const permisoSupervisar = "jornadas.cerrar"

const (
	diasTendencia  = 7
	mesesTendencia = 6
	topProductos   = 5
	maxReposicion  = 10
)

type Dependencias struct {
	Dashboard  domain.Repositorio
	Caja       caja.Repositorio
	Inventario inventario.Repositorio
	Empleados  auth.EmpleadoRepositorio
	Reloj      application.Reloj
}

type Servicio struct{ d Dependencias }

func NuevoServicio(d Dependencias) *Servicio {
	if d.Reloj == nil {
		d.Reloj = application.RelojSistema{}
	}
	return &Servicio{d: d}
}

type Resultado struct {
	Fecha            time.Time
	SucursalID       *shared.ID
	Consolidado      bool
	Jornada          *caja.Jornada
	Ventas           domain.Ventas
	ResumenMes       domain.ResumenMes
	Cobros           []domain.CobroMetodo
	Tendencia        []domain.PuntoTendencia
	TendenciaMensual []domain.PuntoMensual
	TopProductos     []domain.TopProducto
	ReponerPronto    []inventario.Reposicion
	SinStock         int
	ClientesNuevos   int
}

// Obtener: `fecha` nil = hoy (America/Lima). Si el actor no fijó X-Sucursal-Id,
// consolida todas sus sucursales permitidas.
func (s *Servicio) Obtener(ctx context.Context, fecha *time.Time) (Resultado, error) {
	a, ok := application.ActorDesde(ctx)
	if !ok || !a.Autenticado() {
		return Resultado{}, shared.NoAutenticado(shared.CodigoNoAutenticado, "Se requiere autenticación")
	}
	hoy := shared.FechaNegocio(s.d.Reloj.Ahora())
	f := hoy
	if fecha != nil {
		f = *fecha
	}
	e := a.EmpresaID
	r := Resultado{Fecha: f}

	var sucursales []shared.ID
	if a.SucursalID != (shared.ID{}) {
		sucID := a.SucursalID
		r.SucursalID = &sucID
		sucursales = []shared.ID{sucID}
	} else {
		r.Consolidado = true
		if s.d.Empleados != nil {
			emp, err := s.d.Empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, e)
			if err != nil {
				return r, err
			}
			sucursales = emp.Sucursales
		}
	}

	var err error
	if !a.Tiene(permisoSupervisar) {
		return s.soloSuCaja(ctx, a, r, sucursales)
	}
	if !r.Consolidado && r.SucursalID != nil {
		suc := *r.SucursalID
		if f.Equal(hoy) {
			if j, err := s.d.Caja.JornadaAbierta(ctx, suc); err == nil {
				r.Jornada = &j
			} else if shared.Como(err).Tipo != shared.TipoNoEncontrado {
				return r, err
			}
		}
		if r.Jornada == nil {
			js, _, err := s.d.Caja.Jornadas(ctx, caja.FiltroJornadas{EmpresaID: e, SucursalID: suc, Desde: &f, Hasta: &f, Limite: 1})
			if err != nil {
				return r, err
			}
			if len(js) > 0 {
				r.Jornada = &js[0]
			}
		}
	}

	if r.Ventas, err = s.d.Dashboard.Ventas(ctx, e, sucursales, f); err != nil {
		return r, err
	}
	if r.ResumenMes, err = s.d.Dashboard.ResumenMes(ctx, e, sucursales, f); err != nil {
		return r, err
	}
	if r.Cobros, err = s.d.Dashboard.Cobros(ctx, e, sucursales, f); err != nil {
		return r, err
	}
	puntos, err := s.d.Dashboard.Tendencia(ctx, e, sucursales, f.AddDate(0, 0, -(diasTendencia-1)), f)
	if err != nil {
		return r, err
	}
	r.Tendencia = domain.CompletarTendencia(puntos, f, diasTendencia)

	inicio6M := time.Date(f.Year(), f.Month(), 1, 0, 0, 0, 0, time.UTC).AddDate(0, -(mesesTendencia - 1), 0)
	finMes := time.Date(f.Year(), f.Month(), 1, 0, 0, 0, 0, time.UTC).AddDate(0, 1, -1)
	puntosMes, err := s.d.Dashboard.TendenciaMensual(ctx, e, sucursales, inicio6M, finMes)
	if err != nil {
		return r, err
	}
	r.TendenciaMensual = domain.CompletarTendenciaMensual(puntosMes, f, mesesTendencia)

	if r.TopProductos, err = s.d.Dashboard.TopProductos(ctx, e, sucursales, f, topProductos); err != nil {
		return r, err
	}
	for _, sid := range sucursales {
		rep, err := s.d.Inventario.Reposicion(ctx, e, sid)
		if err != nil {
			return r, err
		}
		r.ReponerPronto = append(r.ReponerPronto, rep...)
		if len(r.ReponerPronto) >= maxReposicion {
			r.ReponerPronto = r.ReponerPronto[:maxReposicion]
			break
		}
	}
	if r.SinStock, err = s.d.Dashboard.SinStock(ctx, e, sucursales); err != nil {
		return r, err
	}
	r.ClientesNuevos, err = s.d.Dashboard.ClientesNuevos(ctx, e, sucursales, f)
	return r, err
}

// soloSuCaja: Inicio del cajero. Sin montos del mes, utilidad, tendencias ni
// cobros por método (revelarían el esperado del cierre ciego): solo lo que él
// vendió en la caja abierta y avisos de stock de su sucursal.
func (s *Servicio) soloSuCaja(ctx context.Context, a shared.Actor, r Resultado, sucursales []shared.ID) (Resultado, error) {
	e := a.EmpresaID
	r.Cobros = []domain.CobroMetodo{}
	r.Tendencia = []domain.PuntoTendencia{}
	r.TendenciaMensual = []domain.PuntoMensual{}
	r.TopProductos = []domain.TopProducto{}
	r.ReponerPronto = []inventario.Reposicion{}
	if r.SucursalID == nil {
		return r, nil
	}
	cs, err := s.d.Caja.Cajas(ctx, e, *r.SucursalID)
	if err != nil {
		return r, err
	}
	for _, c := range cs {
		if c.TurnoAbierto == nil {
			continue
		}
		if r.Ventas, err = s.d.Dashboard.VentasTurno(ctx, e, c.TurnoAbierto.ID, a.UsuarioID); err != nil {
			return r, err
		}
		break
	}
	rep, err := s.d.Inventario.Reposicion(ctx, e, *r.SucursalID)
	if err != nil {
		return r, err
	}
	if len(rep) > maxReposicion {
		rep = rep[:maxReposicion]
	}
	r.ReponerPronto = rep
	if r.SinStock, err = s.d.Dashboard.SinStock(ctx, e, sucursales); err != nil {
		return r, err
	}
	return r, nil
}
