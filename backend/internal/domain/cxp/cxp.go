package cxp

import (
	"context"
	"time"

	"culturafit/backend/internal/domain/shared"
)

type Estado string

const (
	EstadoPendiente Estado = "PENDIENTE"
	EstadoParcial   Estado = "PARCIAL"
	EstadoPagada    Estado = "PAGADA"
	EstadoAnulada   Estado = "ANULADA"
)

type Pago struct {
	ID               shared.ID
	CuentaPorPagarID shared.ID
	SucursalID       shared.ID
	MetodoPagoID     shared.ID
	MetodoNombre     string
	TurnoCajaID      *shared.ID
	MovimientoCajaID *shared.ID
	Monto            shared.Decimal
	Referencia       string
	Observacion      string
	UsuarioID        shared.ID
	UsuarioNombre    string
	Fecha            time.Time
}

type CuentaPorPagar struct {
	ID                  shared.ID
	EmpresaID           shared.ID
	SucursalID          shared.ID
	SucursalNombre      string
	ProveedorID         shared.ID
	ProveedorNombre     string
	CompraID            *shared.ID
	DocumentoReferencia string
	Concepto            string
	FechaEmision        time.Time
	FechaVencimiento    *time.Time
	Moneda              string
	MontoTotal          shared.Decimal
	MontoPagado         shared.Decimal
	SaldoPendiente      shared.Decimal
	Estado              Estado
	Observaciones       string
	UsuarioID           shared.ID
	AnuladaEn           *time.Time
	MotivoAnulacion     string
	Pagos               []Pago
}

type ResumenKPI struct {
	TotalPendiente shared.Decimal
	TotalVencido   shared.Decimal
	TotalPagado    shared.Decimal
	CantidadAbiertas int
}

type Filtro struct {
	EmpresaID   shared.ID
	SucursalID  shared.ID
	ProveedorID *shared.ID
	Estado      *Estado
	SoloVencidas bool
	Texto       string
	Limite      int
	Cursor      string
}

type Repositorio interface {
	Crear(ctx context.Context, c CuentaPorPagar) error
	PorID(ctx context.Context, empresaID, id shared.ID) (CuentaPorPagar, error)
	Listar(ctx context.Context, f Filtro) ([]CuentaPorPagar, string, error)
	Resumen(ctx context.Context, empresaID, sucursalID shared.ID) (ResumenKPI, error)
	RegistrarPago(ctx context.Context, empresaID shared.ID, p Pago) error
	Anular(ctx context.Context, empresaID, id, usuarioID shared.ID, motivo string) error
	CompraEnSucursal(ctx context.Context, empresaID, sucursalID, compraID shared.ID) (bool, error)
	MetodoPagoEnSucursal(ctx context.Context, empresaID, sucursalID, metodoID shared.ID) (bool, error)
}
