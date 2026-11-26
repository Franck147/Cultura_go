// Package ventas expone los casos de uso del POS: registrar, consultar, anular,
// devolver y abonar ventas.
package ventas

import (
	"context"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/shared"
	domain "culturafit/backend/internal/domain/ventas"
)

// RegistrarVenta llega del POS (online u offline). El servidor recalcula IGV y
// totales desde las líneas y exige que coincidan con TotalEsperado.
type RegistrarVenta struct {
	Venta         domain.Venta
	TotalEsperado shared.Decimal
}

type Resultado struct {
	Venta     domain.Venta
	Existente bool
}

// Servicio son los casos de uso de Ventas (Fase 3).
type Servicio interface {
	Registrar(ctx context.Context, cmd RegistrarVenta) (Resultado, error)
	Obtener(ctx context.Context, id shared.ID) (domain.Venta, error)
	Listar(ctx context.Context, f domain.FiltroVentas) (application.Pagina[domain.Venta], error)
	Abonar(ctx context.Context, ventaID shared.ID, p domain.Pago) (domain.Venta, error)
	Anular(ctx context.Context, ventaID shared.ID, motivo, motivoCodigo string, reembolsar bool) (domain.Venta, error)
	Devolver(ctx context.Context, d domain.Devolucion) (existente bool, err error)
}

// CalculadoraImpuestos es servicio de dominio puro (sin E/S): calcula valor de
// venta, IGV e ICBPER por línea y los totales de cabecera.
type CalculadoraImpuestos interface {
	Calcular(v *domain.Venta, igvPorcentaje, icbper shared.Decimal) error
}
