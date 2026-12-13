// Package dashboard define los widgets de Inicio: ventas del día, cobros por
// método, tendencia de 7 días, productos más vendidos, reposición y clientes.
package dashboard

import (
	"context"
	"time"

	"culturafit/backend/internal/domain/shared"
)

type CobroMetodo struct {
	Metodo      string
	Tipo        string
	Total       shared.Decimal
	Operaciones int
}

type PuntoTendencia struct {
	Fecha time.Time
	Total shared.Decimal
}

type TopProducto struct {
	VarianteID  shared.ID
	Descripcion string
	Cantidad    shared.Decimal
	Total       shared.Decimal
}

type Ventas struct {
	TotalVendido   shared.Decimal
	CantidadVentas int
	TicketPromedio shared.Decimal
}

type ResumenMes struct {
	Ingresos         shared.Decimal
	GastosOperativos shared.Decimal
	Descuentos       shared.Decimal
	Utilidad         shared.Decimal
	ClientesActivos  int
}

type PuntoMensual struct {
	Mes      string
	Etiqueta string
	Total    shared.Decimal
}

var mesesCortos = [12]string{"Ene", "Feb", "Mar", "Abr", "May", "Jun", "Jul", "Ago", "Sep", "Oct", "Nov", "Dic"}

// CompletarTendencia devuelve exactamente `dias` puntos terminando en `hasta`
// (los días sin ventas valen 0), en orden cronológico.
func CompletarTendencia(puntos []PuntoTendencia, hasta time.Time, dias int) []PuntoTendencia {
	porDia := map[string]shared.Decimal{}
	for _, p := range puntos {
		porDia[p.Fecha.Format(time.DateOnly)] = p.Total
	}
	res := make([]PuntoTendencia, dias)
	for i := range dias {
		f := hasta.AddDate(0, 0, i-dias+1)
		res[i] = PuntoTendencia{Fecha: f, Total: porDia[f.Format(time.DateOnly)]}
	}
	return res
}

// CompletarTendenciaMensual devuelve exactamente `meses` puntos mensuales
// terminando en el mes de `hasta` (los meses sin ventas valen 0).
func CompletarTendenciaMensual(puntos []PuntoMensual, hasta time.Time, meses int) []PuntoMensual {
	porMes := map[string]shared.Decimal{}
	for _, p := range puntos {
		porMes[p.Mes] = p.Total
	}
	base := time.Date(hasta.Year(), hasta.Month(), 1, 0, 0, 0, 0, time.UTC)
	res := make([]PuntoMensual, meses)
	for i := range meses {
		m := base.AddDate(0, i-meses+1, 0)
		clave := m.Format("2006-01")
		etiqueta := mesesCortos[m.Month()-1] + " " + m.Format("2006")
		res[i] = PuntoMensual{Mes: clave, Etiqueta: etiqueta, Total: porMes[clave]}
	}
	return res
}

type Repositorio interface {
	Ventas(ctx context.Context, empresaID shared.ID, sucursales []shared.ID, fecha time.Time) (Ventas, error)
	// VentasTurno: lo vendido por un usuario en una apertura de caja
	VentasTurno(ctx context.Context, empresaID, turnoID, usuarioID shared.ID) (Ventas, error)
	Cobros(ctx context.Context, empresaID shared.ID, sucursales []shared.ID, fecha time.Time) ([]CobroMetodo, error)
	Tendencia(ctx context.Context, empresaID shared.ID, sucursales []shared.ID, desde, hasta time.Time) ([]PuntoTendencia, error)
	TendenciaMensual(ctx context.Context, empresaID shared.ID, sucursales []shared.ID, desde, hasta time.Time) ([]PuntoMensual, error)
	ResumenMes(ctx context.Context, empresaID shared.ID, sucursales []shared.ID, fecha time.Time) (ResumenMes, error)
	TopProductos(ctx context.Context, empresaID shared.ID, sucursales []shared.ID, fecha time.Time, limite int) ([]TopProducto, error)
	SinStock(ctx context.Context, empresaID shared.ID, sucursales []shared.ID) (int, error)
	ClientesNuevos(ctx context.Context, empresaID shared.ID, sucursales []shared.ID, fecha time.Time) (int, error)
}
