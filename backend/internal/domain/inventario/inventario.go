// Package inventario modela stock multi-sucursal, lotes, Kardex, ajustes,
// transferencias y compras. Toda mutación de stock la ejecutan las funciones
// transaccionales de la base (fn_aplicar_ajuste, fn_despachar_transferencia,
// fn_registrar_compra...), que garantizan stock = suma del Kardex.
package inventario

import (
	"context"
	"time"

	"github.com/shopspring/decimal"

	"culturafit/backend/internal/domain/shared"
)

type EstadoStock string

const (
	StockOK   EstadoStock = "OK"
	StockBajo EstadoStock = "BAJO"
	SinStock  EstadoStock = "SIN_STOCK"
)

type TipoAjuste string

const (
	AjusteStockInicial   TipoAjuste = "STOCK_INICIAL"
	AjusteConteoFisico   TipoAjuste = "CONTEO_FISICO"
	AjusteManual         TipoAjuste = "AJUSTE"
	AjusteMerma          TipoAjuste = "MERMA"
	AjusteVencimiento    TipoAjuste = "VENCIMIENTO"
	AjusteConsumoInterno TipoAjuste = "CONSUMO_INTERNO"
)

// SoloSalidas: estos tipos únicamente pueden retirar stock.
func (t TipoAjuste) SoloSalidas() bool {
	return t == AjusteMerma || t == AjusteVencimiento || t == AjusteConsumoInterno
}

// ---------------------------------------------------------------- Lectura

type StockVariante struct {
	VarianteID    shared.ID
	ProductoID    shared.ID
	Producto      string
	Variante      string
	SkuID         *shared.ID
	Sku           string
	Disponible    shared.Decimal
	CantidadBase  shared.Decimal
	StockMinimo   shared.Decimal
	CostoPromedio *shared.Decimal
	Estado        EstadoStock
}

type StockSucursal struct {
	SucursalID    shared.ID
	Sucursal      string
	Disponible    shared.Decimal
	StockMinimo   shared.Decimal
	Estado        EstadoStock
	Ubicacion     string
	CostoPromedio *shared.Decimal
	// PrecioVenta vigente en la sucursal (especial o general); nil si no se consultó
	PrecioVenta *shared.Decimal
}

type StockGlobalItem struct {
	VarianteID       shared.ID
	ProductoID       shared.ID
	SkuID            *shared.ID
	Sku              string
	Producto         string
	Variante         string
	Categoria        string
	Marca            string
	Codigo           string
	CodigosBarra     []string
	Linea            string
	Tipo             string
	PrecioVenta      shared.Decimal
	ImagenURL        string
	UnidadMedida     string
	TotalDisponible  shared.Decimal
	StockMinimoTotal shared.Decimal
	EstadoGlobal     EstadoStock
	ValorTotal       *shared.Decimal
	PorSucursal      []StockSucursal
}

type StockVarianteSucursales struct {
	VarianteID      shared.ID
	Variante        string
	SkuID           *shared.ID
	Sku             string
	TotalDisponible shared.Decimal
	EstadoGlobal    EstadoStock
	PorSucursal     []StockSucursal
}

type StockProductoSucursales struct {
	ProductoID shared.ID
	Producto   string
	ImagenURL  string
	Variantes  []StockVarianteSucursales
}

type FiltroStockGlobal struct {
	EmpresaID    shared.ID
	Sucursales   []shared.ID
	Texto        string
	CategoriaID  *shared.ID
	MarcaID      *shared.ID
	Estado       *EstadoStock
	SoloConStock bool
	Limite       int
	Cursor       string
}

type StockConfig struct {
	StockMinimo shared.Decimal
	StockMaximo *shared.Decimal
	Ubicacion   string
}

type MovimientoKardex struct {
	ID                 shared.ID
	Secuencia          int64
	Fecha              time.Time
	Tipo               string
	Lote               string
	FechaVencimiento   *time.Time
	Entrada            *shared.Decimal
	Salida             *shared.Decimal
	CostoUnitario      *shared.Decimal
	CostoTotal         *shared.Decimal
	SaldoCantidad      shared.Decimal
	SaldoCostoPromedio *shared.Decimal
	SaldoValorizado    *shared.Decimal
	DocumentoTipo      string
	Documento          string
	Usuario            string
	Observacion        string
}

// SinCostos oculta la valorización a quien no tiene productos.ver_costos.
func (m MovimientoKardex) SinCostos() MovimientoKardex {
	m.CostoUnitario, m.CostoTotal, m.SaldoCostoPromedio, m.SaldoValorizado = nil, nil, nil, nil
	return m
}

type LotePorVencer struct {
	LoteID           shared.ID
	Lote             string
	FechaVencimiento time.Time
	DiasRestantes    int
	SkuID            shared.ID
	Sku              string
	Nombre           string
	Cantidad         shared.Decimal
	Estado           string
}

type Reposicion struct {
	SkuID            shared.ID
	Sku              string
	Nombre           string
	UnidadBase       string
	Cantidad         shared.Decimal
	StockMinimo      shared.Decimal
	StockMaximo      *shared.Decimal
	CantidadSugerida shared.Decimal
}

// ---------------------------------------------------------------- Documentos

type DetalleAjuste struct {
	ID              shared.ID
	SkuID           shared.ID
	Sku             string
	LoteID          *shared.ID
	Lote            string
	CantidadSistema *shared.Decimal
	CantidadFisica  *shared.Decimal
	Diferencia      shared.Decimal
	CostoUnitario   *shared.Decimal
	Observacion     string
}

type Ajuste struct {
	ID         shared.ID
	EmpresaID  shared.ID
	SucursalID shared.ID
	Numero     int64
	Tipo       TipoAjuste
	Estado     string
	Motivo     string
	UsuarioID  shared.ID
	Usuario    string
	AplicadoEn *time.Time
	CreatedAt  time.Time
	Detalles   []DetalleAjuste
}

// Admite valida que una diferencia sea coherente con el tipo de ajuste.
func (t TipoAjuste) Admite(diferencia shared.Decimal) error {
	switch {
	case diferencia.IsZero():
		return shared.Validacion("Diferencia en cero", shared.ErrorCampo{Campo: "detalles", Mensaje: "cada línea debe mover stock"})
	case t == AjusteStockInicial && diferencia.IsNegative():
		return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El stock inicial no admite cantidades negativas")
	case t.SoloSalidas() && diferencia.IsPositive():
		return shared.ReglaNegocio(shared.CodigoReglaNegocio, "Un ajuste de tipo "+string(t)+" solo puede retirar stock")
	}
	return nil
}

// Validar exige al menos una línea y que todas sean coherentes con el tipo.
func (a Ajuste) Validar() error {
	if len(a.Detalles) == 0 {
		return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El ajuste no tiene diferencias que aplicar")
	}
	for _, d := range a.Detalles {
		if err := a.Tipo.Admite(d.Diferencia); err != nil {
			return err
		}
	}
	return nil
}

type DetalleTransferencia struct {
	ID               shared.ID
	SkuID            shared.ID
	Sku              string
	Nombre           string
	LoteID           *shared.ID
	Lote             string
	CantidadEnviada  shared.Decimal
	CantidadRecibida *shared.Decimal
	CostoUnitario    *shared.Decimal
}

type Transferencia struct {
	ID                shared.ID
	EmpresaID         shared.ID
	Numero            int64
	SucursalOrigenID  shared.ID
	SucursalOrigen    string
	SucursalDestinoID shared.ID
	SucursalDestino   string
	Estado            string
	CreadoPorID       shared.ID
	CreadoPor         string
	EnviadoEn         *time.Time
	RecibidoEn        *time.Time
	Observaciones     string
	CreatedAt         time.Time
	Detalles          []DetalleTransferencia
}

type DetalleCompra struct {
	ID                  shared.ID
	Item                int
	VarianteID          shared.ID
	Descripcion         string
	Cantidad            shared.Decimal
	CostoUnitario       shared.Decimal
	Descuento           shared.Decimal
	Subtotal            shared.Decimal
	Total               shared.Decimal
	CodigoLote          string
	FechaVencimiento    *time.Time
	ActualizarCosto     bool
	PrecioVentaSugerido *shared.Decimal
}

type Compra struct {
	ID               shared.ID
	EmpresaID        shared.ID
	SucursalID       shared.ID
	ProveedorID      *shared.ID
	Proveedor        string
	TipoDocumento    string
	Serie            string
	Numero           string
	FechaEmision     time.Time
	FechaVencimiento *time.Time
	Moneda           string
	TipoCambio       shared.Decimal
	CondicionPago    string
	Subtotal         shared.Decimal
	OtrosCargos      shared.Decimal
	Total            shared.Decimal
	MontoPagado      shared.Decimal
	Estado           string
	Origen           string
	ArchivoURL       string
	DatosOCR         map[string]any
	Observaciones    string
	UsuarioID        shared.ID
	RegistradaEn     *time.Time
	Detalles         []DetalleCompra
}

func (c *Compra) Calcular() error {
	if len(c.Detalles) == 0 {
		return shared.Validacion("La compra no tiene líneas", shared.ErrorCampo{Campo: "detalles", Mensaje: "vacío"})
	}
	c.Subtotal = decimal.Zero
	for i := range c.Detalles {
		d := &c.Detalles[i]
		d.Item = i + 1
		if !d.Cantidad.IsPositive() || d.CostoUnitario.IsNegative() || d.Descuento.IsNegative() {
			return shared.Validacion("Línea inválida", shared.ErrorCampo{Campo: "detalles", Mensaje: "cantidad > 0, costo y descuento ≥ 0"})
		}
		bruto := d.Cantidad.Mul(d.CostoUnitario)
		if d.Descuento.GreaterThan(bruto) {
			return shared.Validacion("Descuento mayor que la línea", shared.ErrorCampo{Campo: "detalles.descuento", Mensaje: "excede el importe"})
		}
		d.Subtotal = shared.RedondearMoneda(bruto.Sub(d.Descuento))
		d.Total = d.Subtotal
		c.Subtotal = c.Subtotal.Add(d.Subtotal)
	}
	if c.OtrosCargos.IsNegative() {
		return shared.Validacion("Otros cargos negativos", shared.ErrorCampo{Campo: "otros_cargos", Mensaje: "≥ 0"})
	}
	if c.TipoCambio.IsZero() {
		c.TipoCambio = decimal.NewFromInt(1)
	}
	c.Total = c.Subtotal.Add(c.OtrosCargos)
	return nil
}

// ---------------------------------------------------------------- Puertos

type FiltroStock struct {
	EmpresaID   shared.ID
	SucursalID  shared.ID
	Texto       string
	CategoriaID *shared.ID
	Estado      *EstadoStock
	Limite      int
	Cursor      string
}

type FiltroKardex struct {
	EmpresaID  shared.ID
	SucursalID shared.ID
	SkuID      shared.ID
	Desde      *time.Time
	Hasta      *time.Time
	Limite     int
	Cursor     string
}

type FiltroDocumentos struct {
	EmpresaID   shared.ID
	SucursalID  shared.ID
	Desde       *time.Time
	Hasta       *time.Time
	ProveedorID *shared.ID
	Direccion   string
	Estado      string
	Limite      int
	Cursor      string
}

// Produccion de postres por lote: consume la receta y suma unidades al stock.
type Produccion struct {
	ID            shared.ID
	EmpresaID     shared.ID
	SucursalID    shared.ID
	VarianteID    shared.ID
	Producto      string
	Cantidad      shared.Decimal
	CostoTotal    shared.Decimal
	CostoUnitario shared.Decimal
	ConCostos     bool // el actor puede ver costos
	Observacion   string
	Usuario       string
	Fecha         time.Time
}

type Repositorio interface {
	Stock(ctx context.Context, f FiltroStock) ([]StockVariante, string, error)
	StockGlobal(ctx context.Context, f FiltroStockGlobal) ([]StockGlobalItem, string, error)
	StockProductoSucursales(ctx context.Context, empresaID, productoID shared.ID, sucursales []shared.ID) (StockProductoSucursales, error)
	SucursalesActivas(ctx context.Context, empresaID shared.ID) ([]shared.ID, error)
	// ConfigurarStock: un campo nil conserva su valor actual.
	ConfigurarStock(ctx context.Context, empresaID, sucursalID, skuID shared.ID, minimo, maximo *shared.Decimal, ubicacion *string) (StockConfig, error)
	Kardex(ctx context.Context, f FiltroKardex) ([]MovimientoKardex, string, error)
	LotesPorVencer(ctx context.Context, empresaID, sucursalID shared.ID, dias *int) ([]LotePorVencer, error)
	Reposicion(ctx context.Context, empresaID, sucursalID shared.ID) ([]Reposicion, error)
	Saldo(ctx context.Context, sucursalID, skuID shared.ID, loteID *shared.ID) (shared.Decimal, error)
	AsegurarLote(ctx context.Context, empresaID, skuID shared.ID, codigo string, vencimiento, fabricacion *time.Time) (shared.ID, error)

	CrearAjuste(ctx context.Context, a Ajuste) error
	AplicarAjuste(ctx context.Context, id, usuarioID shared.ID) error
	Ajuste(ctx context.Context, empresaID, id shared.ID) (Ajuste, error)
	Ajustes(ctx context.Context, f FiltroDocumentos) ([]Ajuste, string, error)

	CrearTransferencia(ctx context.Context, t Transferencia) error
	DespacharTransferencia(ctx context.Context, id, usuarioID shared.ID) error
	RecibirTransferencia(ctx context.Context, id, usuarioID shared.ID, recibidos map[shared.ID]shared.Decimal) error
	Transferencia(ctx context.Context, empresaID, id shared.ID) (Transferencia, error)
	Transferencias(ctx context.Context, f FiltroDocumentos) ([]Transferencia, string, error)

	CrearCompra(ctx context.Context, c Compra) error
	RegistrarCompra(ctx context.Context, id, usuarioID shared.ID) error
	AnularCompra(ctx context.Context, id, usuarioID shared.ID, motivo string) error
	Compra(ctx context.Context, empresaID, id shared.ID) (Compra, error)
	Compras(ctx context.Context, f FiltroDocumentos) ([]Compra, string, error)

	RegistrarProduccion(ctx context.Context, p Produccion, usuarioID shared.ID) error
	Produccion(ctx context.Context, empresaID, id shared.ID) (Produccion, error)
	Producciones(ctx context.Context, f FiltroDocumentos) ([]Produccion, string, error)
}
