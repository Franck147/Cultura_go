// Package dashboard arma los widgets de Inicio de una sucursal para un día de
// negocio a partir de las vistas de la base (v_ventas_diarias,
// v_cobros_por_metodo, v_ventas_por_producto, v_reponer_pronto…).
package dashboard

import (
	"context"
	"time"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/caja"
	domain "culturafit/backend/internal/domain/dashboard"
	"culturafit/backend/internal/domain/inventario"
	"culturafit/backend/internal/domain/shared"
)

const (
	diasTendencia = 7
	topProductos  = 5
	maxReposicion = 10
)

type Dependencias struct {
	Dashboard  domain.Repositorio
	Caja       caja.Repositorio
	Inventario inventario.Repositorio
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
	Fecha          time.Time
	SucursalID     shared.ID
	Jornada        *caja.Jornada
	Ventas         domain.Ventas
	Cobros         []domain.CobroMetodo
	Tendencia      []domain.PuntoTendencia
	TopProductos   []domain.TopProducto
	ReponerPronto  []inventario.Reposicion
	SinStock       int
	ClientesNuevos int
}

// Obtener: `fecha` nil = hoy (America/Lima). La jornada es la abierta si la
// fecha es hoy, o la última jornada de esa fecha.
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
	r := Resultado{Fecha: f, SucursalID: a.SucursalID}
	e, suc := a.EmpresaID, a.SucursalID
	var err error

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
	if r.Ventas, err = s.d.Dashboard.Ventas(ctx, e, suc, f); err != nil {
		return r, err
	}
	if r.Cobros, err = s.d.Dashboard.Cobros(ctx, e, suc, f); err != nil {
		return r, err
	}
	puntos, err := s.d.Dashboard.Tendencia(ctx, e, suc, f.AddDate(0, 0, -(diasTendencia-1)), f)
	if err != nil {
		return r, err
	}
	r.Tendencia = domain.CompletarTendencia(puntos, f, diasTendencia)
	if r.TopProductos, err = s.d.Dashboard.TopProductos(ctx, e, suc, f, topProductos); err != nil {
		return r, err
	}
	if r.ReponerPronto, err = s.d.Inventario.Reposicion(ctx, e, suc); err != nil {
		return r, err
	}
	if len(r.ReponerPronto) > maxReposicion {
		r.ReponerPronto = r.ReponerPronto[:maxReposicion]
	}
	if r.SinStock, err = s.d.Dashboard.SinStock(ctx, e, suc); err != nil {
		return r, err
	}
	r.ClientesNuevos, err = s.d.Dashboard.ClientesNuevos(ctx, e, suc, f)
	return r, err
}
