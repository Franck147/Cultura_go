// Package ventas modela ventas del POS, pagos mixtos y devoluciones.
// Las reglas puras (cálculo de totales, preparación de devoluciones) viven
// aquí; los puertos de persistencia se implementan en infrastructure/postgres.
package ventas

import (
	"context"
	"fmt"
	"time"

	"culturafit/backend/internal/domain/shared"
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
	Telefono        string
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
	Descuento      shared.Decimal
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

type Venta struct {
	ID                shared.ID
	EmpresaID         shared.ID
	SucursalID        shared.ID
	Sucursal          string
	SucursalDireccion string
	SucursalTelefono  string
	SucursalEmail     string
	SucursalLocalidad string
	CajaID            *shared.ID
	TurnoCajaID       *shared.ID
	JornadaID         *shared.ID
	DispositivoID     *shared.ID
	UsuarioID         shared.ID
	Usuario           string
	VendedorID        *shared.ID
	Vendedor          string
	Cliente           *Cliente
	SerieID           shared.ID
	Serie             string
	Numero            int
	Origen            string
	EsOffline         bool
	FechaEmision      time.Time
	FechaNegocio      time.Time
	Moneda            string
	Subtotal          shared.Decimal
	DescuentoItems    shared.Decimal
	DescuentoGlobal   shared.Decimal
	DescuentoCaja     shared.Decimal
	Redondeo          shared.Decimal
	Total             shared.Decimal
	TotalPagado       shared.Decimal
	Vuelto            shared.Decimal
	SaldoPendiente    shared.Decimal
	EstadoPago        string
	Estado            Estado
	AnuladaEn         *time.Time
	MotivoAnulacion   string
	Observaciones     string
	Lineas            []Linea
	Pagos             []Pago
	Devoluciones      []Devolucion

	CantidadItems int // listados
}

// NumeroCompleto: serie y correlativo con 6 dígitos (T001-000123).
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
	Motivo            string
	ReintegraStock    bool
	Total             shared.Decimal
	MetodoReembolsoID *shared.ID
	MontoReembolsado  shared.Decimal
	Estado            string
	Fecha             time.Time
	Lineas            []LineaDevolucion
	Documento         string // T001-000123 (descripción del egreso de caja)
}

// VarianteVenta es lo que el POS necesita de una variante para venderla.
type VarianteVenta struct {
	ID           shared.ID
	ProductoID   shared.ID
	Linea        string
	Codigo       string
	Descripcion  string
	UnidadMedida string
	PrecioLista  shared.Decimal
	Activa       bool
}

type Serie struct {
	ID         shared.ID
	SucursalID shared.ID
	CajaID     *shared.ID
	Serie      string
	Activa     bool
}

type FiltroVentas struct {
	EmpresaID    shared.ID
	SucursalID   shared.ID
	// Sucursales (si no es nil) amplía el listado a varias sucursales, p. ej.
	// el historial de un cliente en todas las sucursales del usuario.
	Sucursales   []shared.ID
	Desde, Hasta *time.Time
	Estado       *Estado
	ClienteID    *shared.ID
	UsuarioID    *shared.ID
	TurnoID      *shared.ID // solo las ventas de esa apertura de caja
	ConSaldo     bool
	Texto        string
	Limite       int
	Cursor       string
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
	// turnoID/usuarioID (opcionales) acotan el resumen a una apertura de caja y a quien vendió
	Resumen(ctx context.Context, empresaID, sucursalID shared.ID, desde, hasta time.Time, turnoID, usuarioID *shared.ID) (Resumen, error)
	InsertarPago(ctx context.Context, empresaID, sucursalID, ventaID shared.ID, p Pago) error
	Anular(ctx context.Context, ventaID, usuarioID shared.ID, motivo string, turnoID *shared.ID) error
	InsertarDevolucion(ctx context.Context, d Devolucion) error
	AplicarInventarioDevolucion(ctx context.Context, devolucionID shared.ID) error
	Devolucion(ctx context.Context, empresaID, id shared.ID) (Devolucion, error)

	SiguienteNumero(ctx context.Context, serieID shared.ID) (int, error)
	Serie(ctx context.Context, empresaID, id shared.ID) (Serie, error)
	SerieDeCaja(ctx context.Context, sucursalID shared.ID, cajaID *shared.ID) (Serie, error)

	Variantes(ctx context.Context, empresaID, sucursalID shared.ID, ids []shared.ID) (map[shared.ID]VarianteVenta, error)
	Cliente(ctx context.Context, empresaID, id shared.ID) (Cliente, error)
	GuardarCliente(ctx context.Context, empresaID, sucursalID shared.ID, c Cliente) (shared.ID, error)
	EsEmpleado(ctx context.Context, empresaID, usuarioID shared.ID) (nombre string, ok bool, err error)
}
