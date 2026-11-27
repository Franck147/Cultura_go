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

type Repositorio interface {
	Ventas(ctx context.Context, empresaID, sucursalID shared.ID, fecha time.Time) (Ventas, error)
	Cobros(ctx context.Context, empresaID, sucursalID shared.ID, fecha time.Time) ([]CobroMetodo, error)
	Tendencia(ctx context.Context, empresaID, sucursalID shared.ID, desde, hasta time.Time) ([]PuntoTendencia, error)
	TopProductos(ctx context.Context, empresaID, sucursalID shared.ID, fecha time.Time, limite int) ([]TopProducto, error)
	SinStock(ctx context.Context, empresaID, sucursalID shared.ID) (int, error)
	ClientesNuevos(ctx context.Context, empresaID, sucursalID shared.ID, fecha time.Time) (int, error)
}
