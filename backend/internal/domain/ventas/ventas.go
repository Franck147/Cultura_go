// Package ventas modela ventas del POS/facturador, pagos mixtos y devoluciones.
package ventas

import (
	"context"
	"time"

	"culturafit/backend/internal/domain/shared"
)

type TipoComprobante string

const (
	Ticket  TipoComprobante = "TICKET"
	Boleta  TipoComprobante = "BOLETA"
	Factura TipoComprobante = "FACTURA"
)

type Estado string

const (
	Borrador   Estado = "BORRADOR"
	Completada Estado = "COMPLETADA"
	Anulada    Estado = "ANULADA"
)

type Cliente struct {
	ID              *shared.ID
	TipoDocumento   string
	NumeroDocumento string
	Nombre          string
	Direccion       string
}

type Linea struct {
	ID             shared.ID
	Item           int
	VarianteID     *shared.ID
	ProductoID     *shared.ID
	Codigo         string
	Descripcion    string
	UnidadMedida   string
	Cantidad       shared.Decimal
	PrecioUnitario shared.Decimal
	ValorUnitario  shared.Decimal
	Descuento      shared.Decimal
	AfectacionIGV  string
	ValorVenta     shared.Decimal
	IGV            shared.Decimal
	ICBPER         shared.Decimal
	Total          shared.Decimal
}

type Pago struct {
	ID            shared.ID
	MetodoPagoID  shared.ID
	Monto         shared.Decimal
	MontoRecibido *shared.Decimal
	Referencia    string
	TurnoCajaID   *shared.ID
}

type Venta struct {
	ID               shared.ID
	EmpresaID        shared.ID
	SucursalID       shared.ID
	CajaID           *shared.ID
	TurnoCajaID      *shared.ID
	JornadaID        *shared.ID
	DispositivoID    *shared.ID
	UsuarioID        shared.ID
	VendedorID       *shared.ID
	Cliente          *Cliente
	TipoComprobante  TipoComprobante
	SerieID          shared.ID
	Serie            string
	Numero           int
	Origen           string
	AfectaInventario bool
	AfectaCaja       bool
	EsOffline        bool
	FechaEmision     time.Time
	FechaNegocio     time.Time
	IGVPorcentaje    shared.Decimal
	OpGravadas       shared.Decimal
	OpExoneradas     shared.Decimal
	OpInafectas      shared.Decimal
	DescuentoItems   shared.Decimal
	DescuentoGlobal  shared.Decimal
	IGV              shared.Decimal
	ICBPER           shared.Decimal
	Redondeo         shared.Decimal
	Total            shared.Decimal
	Estado           Estado
	Observaciones    string
	Lineas           []Linea
	Pagos            []Pago
}

type LineaDevolucion struct {
	VentaDetalleID shared.ID
	Cantidad       shared.Decimal
	Monto          shared.Decimal
}

type Devolucion struct {
	ID             shared.ID
	VentaID        shared.ID
	SucursalID     shared.ID
	TurnoCajaID    *shared.ID
	UsuarioID      shared.ID
	Tipo           string
	MotivoCodigo   string
	Motivo         string
	ReintegraStock bool
	Total          shared.Decimal
	Reembolso      *Pago
	Lineas         []LineaDevolucion
}

type FiltroVentas struct {
	EmpresaID       shared.ID
	SucursalID      shared.ID
	Desde, Hasta    *time.Time
	Estado          *Estado
	TipoComprobante *TipoComprobante
	ClienteID       *shared.ID
	UsuarioID       *shared.ID
	ConSaldo        bool
	Texto           string
	Limite          int
	Cursor          string
}

// Repositorio persiste ventas. Registrar inserta en BORRADOR y confirma con
// fn_confirmar_venta en la misma transacción; si el id ya existe devuelve
// existente=true sin modificar nada (idempotencia del POS offline).
type Repositorio interface {
	Registrar(ctx context.Context, v Venta, permitirNegativo bool) (existente bool, err error)
	PorID(ctx context.Context, empresaID, id shared.ID) (Venta, error)
	Listar(ctx context.Context, f FiltroVentas) ([]Venta, string, error)
	RegistrarAbono(ctx context.Context, ventaID shared.ID, p Pago) error
	Anular(ctx context.Context, ventaID, usuarioID shared.ID, motivo, motivoCodigo string, turnoID *shared.ID) error
	RegistrarDevolucion(ctx context.Context, d Devolucion) (existente bool, err error)
}

type SerieRepositorio interface {
	Siguiente(ctx context.Context, serieID shared.ID) (int, error)
	PredeterminadaDeCaja(ctx context.Context, cajaID shared.ID, tipo TipoComprobante) (id shared.ID, serie string, err error)
}
