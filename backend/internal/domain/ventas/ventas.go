// Package ventas modela ventas del POS/facturador, pagos mixtos y devoluciones.
// Las reglas puras (cálculo de impuestos, preparación de devoluciones) viven
// aquí; los puertos de persistencia se implementan en infrastructure/postgres.
package ventas

import (
	"context"
	"fmt"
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

// Afectacion es el catálogo 07 de SUNAT (tipo de afectación al IGV).
type Afectacion string

const (
	Gravado     Afectacion = "10"
	Exonerado   Afectacion = "20"
	Inafecto    Afectacion = "30"
	Exportacion Afectacion = "40"
)

func (a Afectacion) Valida() bool {
	switch a {
	case Gravado, Exonerado, Inafecto, Exportacion:
		return true
	}
	return false
}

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
	PrecioUnitario shared.Decimal // con IGV
	ValorUnitario  shared.Decimal // sin IGV
	Descuento      shared.Decimal // total de la línea, con IGV
	Afectacion     Afectacion
	AplicaICBPER   bool
	ValorVenta     shared.Decimal
	IGV            shared.Decimal
	ICBPER         shared.Decimal
	Total          shared.Decimal

	CantidadDevuelta shared.Decimal // solo lectura
}

type Pago struct {
	ID            shared.ID
	MetodoPagoID  shared.ID
	Metodo        string
	TipoMetodo    string
	Monto         shared.Decimal
	MontoRecibido *shared.Decimal
	Vuelto        shared.Decimal
	Referencia    string
	TurnoCajaID   *shared.ID
	UsuarioID     shared.ID
	Fecha         time.Time
	FechaNegocio  time.Time
}

type Comprobante struct {
	ID            shared.ID
	TipoDocumento string
	Serie         string
	Numero        int
	Estado        string
	SunatCodigo   string
	SunatMensaje  string
	Hash          string
	PDFURL        string
	XMLURL        string
	CDRURL        string
}

type Venta struct {
	ID               shared.ID
	EmpresaID        shared.ID
	SucursalID       shared.ID
	Sucursal         string
	CajaID           *shared.ID
	TurnoCajaID      *shared.ID
	JornadaID        *shared.ID
	DispositivoID    *shared.ID
	UsuarioID        shared.ID
	Usuario          string
	VendedorID       *shared.ID
	Vendedor         string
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
	Moneda           string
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
	TotalPagado      shared.Decimal
	Vuelto           shared.Decimal
	SaldoPendiente   shared.Decimal
	EstadoPago       string
	Estado           Estado
	AnuladaEn        *time.Time
	MotivoAnulacion  string
	Observaciones    string
	Lineas           []Linea
	Pagos            []Pago
	Devoluciones     []Devolucion
	Comprobante      *Comprobante

	CantidadItems     int    // listados
	ComprobanteEstado string // listados
}

// NumeroCompleto: serie y correlativo con 6 dígitos (B001-000123).
func (v Venta) NumeroCompleto() string {
	if v.Serie == "" {
		return v.ID.String()
	}
	return fmt.Sprintf("%s-%06d", v.Serie, v.Numero)
}

// TotalDevuelto suma las devoluciones registradas (no anuladas).
func (v Venta) TotalDevuelto() (total, reembolsado shared.Decimal) {
	for _, d := range v.Devoluciones {
		if d.Estado == "REGISTRADA" {
			total = total.Add(d.Total)
			reembolsado = reembolsado.Add(d.MontoReembolsado)
		}
	}
	return total, reembolsado
}

type LineaDevolucion struct {
	VentaDetalleID shared.ID
	Cantidad       shared.Decimal
	Monto          *shared.Decimal // nil = proporcional a la línea original
}

type Devolucion struct {
	ID                shared.ID
	EmpresaID         shared.ID
	VentaID           shared.ID
	SucursalID        shared.ID
	TurnoCajaID       *shared.ID
	JornadaID         *shared.ID
	UsuarioID         shared.ID
	Tipo              string
	MotivoCodigo      string
	Motivo            string
	ReintegraStock    bool
	Total             shared.Decimal
	MetodoReembolsoID *shared.ID
	MontoReembolsado  shared.Decimal
	Estado            string
	Fecha             time.Time
	Lineas            []LineaDevolucion
	Comprobante       *Comprobante
	Documento         string // B001-000123 (descripción del egreso de caja)
}

// VarianteVenta es lo que el POS necesita de una variante para venderla.
type VarianteVenta struct {
	ID           shared.ID
	ProductoID   shared.ID
	Codigo       string
	Descripcion  string
	UnidadMedida string
	Afectacion   Afectacion
	AplicaICBPER bool
	PrecioLista  shared.Decimal
	Activa       bool
}

type Serie struct {
	ID              shared.ID
	SucursalID      shared.ID
	CajaID          *shared.ID
	TipoComprobante string
	Serie           string
	Activa          bool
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

type Resumen struct {
	CantidadVentas    int
	Ingresos          shared.Decimal
	TicketPromedio    shared.Decimal
	ProductosVendidos shared.Decimal
	Devoluciones      shared.Decimal
	VentasNetas       shared.Decimal
	Anuladas          int
}

// Repositorio persiste ventas. Insertar deja la venta en BORRADOR y Confirmar
// llama a fn_confirmar_venta: ambos deben ocurrir en la misma transacción.
type Repositorio interface {
	Insertar(ctx context.Context, v Venta) error
	Confirmar(ctx context.Context, id shared.ID, permitirNegativo bool) error
	PorID(ctx context.Context, empresaID, id shared.ID) (Venta, error)
	Listar(ctx context.Context, f FiltroVentas) ([]Venta, string, error)
	Resumen(ctx context.Context, empresaID, sucursalID shared.ID, desde, hasta time.Time) (Resumen, error)
	InsertarPago(ctx context.Context, empresaID, sucursalID, ventaID shared.ID, p Pago) error
	Anular(ctx context.Context, ventaID, usuarioID shared.ID, motivo, motivoCodigo string, turnoID *shared.ID) error
	InsertarDevolucion(ctx context.Context, d Devolucion) error
	AplicarInventarioDevolucion(ctx context.Context, devolucionID shared.ID) error
	Devolucion(ctx context.Context, empresaID, id shared.ID) (Devolucion, error)

	SiguienteNumero(ctx context.Context, serieID shared.ID) (int, error)
	Serie(ctx context.Context, empresaID, id shared.ID) (Serie, error)
	SerieDeCaja(ctx context.Context, sucursalID shared.ID, cajaID *shared.ID, tipo TipoComprobante) (Serie, error)

	Variantes(ctx context.Context, empresaID, sucursalID shared.ID, ids []shared.ID) (map[shared.ID]VarianteVenta, error)
	Cliente(ctx context.Context, empresaID, id shared.ID) (Cliente, error)
	GuardarCliente(ctx context.Context, empresaID, sucursalID shared.ID, c Cliente) (shared.ID, error)
	EsEmpleado(ctx context.Context, empresaID, usuarioID shared.ID) (nombre string, ok bool, err error)
}
