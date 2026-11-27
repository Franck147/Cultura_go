package cotizaciones

import (
	"context"
	"time"

	"github.com/shopspring/decimal"

	"culturafit/backend/internal/domain/shared"
)

type Estado string

const (
	EstadoBorrador   Estado = "BORRADOR"
	EstadoEnviada    Estado = "ENVIADA"
	EstadoAceptada   Estado = "ACEPTADA"
	EstadoRechazada  Estado = "RECHAZADA"
	EstadoConvertida Estado = "CONVERTIDA"
	EstadoVencida    Estado = "VENCIDA"
	EstadoAnulada    Estado = "ANULADA"
)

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
}

type Cliente struct {
	ID              *shared.ID
	TipoDocumento   string
	NumeroDocumento string
	Nombre          string
	Telefono        string
}

type Cotizacion struct {
	ID               shared.ID
	EmpresaID        shared.ID
	SucursalID       shared.ID
	SucursalNombre   string
	UsuarioID        shared.ID
	UsuarioNombre    string
	VendedorID       *shared.ID
	Cliente          *Cliente
	Numero           string
	FechaEmision     time.Time
	FechaVencimiento *time.Time
	Moneda           string
	Subtotal         shared.Decimal
	DescuentoItems   shared.Decimal
	DescuentoGlobal  shared.Decimal
	Total            shared.Decimal
	Estado           Estado
	VentaID          *shared.ID
	Observaciones    string
	Terminos         string
	Lineas           []Linea
}

type Resumen struct {
	ID               shared.ID
	Numero           string
	Estado           Estado
	FechaEmision     time.Time
	FechaVencimiento *time.Time
	SucursalID       shared.ID
	SucursalNombre   string
	UsuarioNombre    string
	ClienteNombre    string
	ClienteTelefono  string
	Total            shared.Decimal
	VentaID          *shared.ID
}

type Filtro struct {
	EmpresaID  shared.ID
	SucursalID shared.ID
	Estado     *Estado
	Texto      string
	Desde      *time.Time
	Hasta      *time.Time
	Limite     int
	Cursor     string
}

func (c *Cotizacion) CalcularTotales() error {
	if len(c.Lineas) == 0 {
		return shared.Validacion("La cotización no tiene líneas", shared.ErrorCampo{Campo: "lineas", Mensaje: "al menos una"})
	}
	c.Subtotal = decimal.Zero
	c.DescuentoItems = decimal.Zero
	for i := range c.Lineas {
		l := &c.Lineas[i]
		l.Item = i + 1
		if !l.Cantidad.IsPositive() || l.PrecioUnitario.IsNegative() || l.Descuento.IsNegative() {
			return shared.Validacion("Línea inválida", shared.ErrorCampo{Campo: "lineas", Mensaje: "cantidad > 0, precio y descuento ≥ 0"})
		}
		bruto := shared.RedondearMoneda(l.Cantidad.Mul(l.PrecioUnitario))
		if l.Descuento.GreaterThan(bruto) {
			return shared.Validacion("El descuento supera el importe de la línea", shared.ErrorCampo{Campo: "lineas.descuento", Mensaje: "excede importe"})
		}
		l.Total = shared.RedondearMoneda(bruto.Sub(l.Descuento))
		c.Subtotal = c.Subtotal.Add(l.Total)
		c.DescuentoItems = c.DescuentoItems.Add(l.Descuento)
	}
	if c.DescuentoGlobal.IsNegative() || c.DescuentoGlobal.GreaterThan(c.Subtotal) {
		return shared.Validacion("Descuento global inválido", shared.ErrorCampo{Campo: "descuento_global", Mensaje: "entre 0 y subtotal"})
	}
	c.Total = shared.RedondearMoneda(c.Subtotal.Sub(c.DescuentoGlobal))
	return nil
}

type Repositorio interface {
	SiguienteNumero(ctx context.Context, empresaID shared.ID) (string, error)
	Insertar(ctx context.Context, c Cotizacion) error
	Actualizar(ctx context.Context, c Cotizacion) error
	ActualizarEstado(ctx context.Context, empresaID, id shared.ID, estado Estado, ventaID *shared.ID) error
	PorID(ctx context.Context, empresaID, id shared.ID) (Cotizacion, error)
	Listar(ctx context.Context, f Filtro) ([]Resumen, string, error)
}
