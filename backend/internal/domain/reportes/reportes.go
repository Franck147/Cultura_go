package reportes

import (
	"context"
	"time"

	"culturafit/backend/internal/domain/shared"
)

type FiltroRango struct {
	EmpresaID   shared.ID
	Sucursales  []shared.ID
	Desde       time.Time
	Hasta       time.Time
	Limite      int
	ProveedorID *shared.ID
	Dias        *int
	VerCostos   bool
}

type VentaDiariaItem struct {
	Fecha          time.Time
	SucursalID     *shared.ID
	Sucursal       string
	CantidadVentas int
	TotalVentas    shared.Decimal
	Devoluciones   shared.Decimal
	VentasNetas    shared.Decimal
	TicketPromedio shared.Decimal
	VentasAnuladas int
	TotalCredito   shared.Decimal
}

type ReporteVentasDiarias struct {
	Desde          time.Time
	Hasta          time.Time
	TotalVentas    shared.Decimal
	CantidadVentas int
	Devoluciones   shared.Decimal
	VentasNetas    shared.Decimal
	Anuladas       int
	Items          []VentaDiariaItem
}

type VentaProductoItem struct {
	ProductoID    *shared.ID
	VarianteID    *shared.ID
	Descripcion   string
	Cantidad      shared.Decimal
	TotalVendido  shared.Decimal
	Costo         *shared.Decimal
	UtilidadBruta *shared.Decimal
}

type ReporteVentasPorProducto struct {
	Desde        time.Time
	Hasta        time.Time
	TotalVendido shared.Decimal
	Items        []VentaProductoItem
}

type VentaMetodoItem struct {
	MetodoPagoID shared.ID
	Metodo       string
	Tipo         string
	Operaciones  int
	Total        shared.Decimal
}

type ReporteVentasPorMetodo struct {
	Desde        time.Time
	Hasta        time.Time
	TotalCobrado shared.Decimal
	Items        []VentaMetodoItem
}

type VentaEmpleadoItem struct {
	UsuarioID      shared.ID
	Empleado       string
	CantidadVentas int
	TotalVentas    shared.Decimal
	TicketPromedio shared.Decimal
}

type ReporteVentasPorEmpleado struct {
	Desde       time.Time
	Hasta       time.Time
	TotalVentas shared.Decimal
	Items       []VentaEmpleadoItem
}

type VentaClienteItem struct {
	ClienteID       *shared.ID
	Cliente         string
	TipoDocumento   string
	NumeroDocumento string
	Compras         int
	TotalComprado   shared.Decimal
	SaldoPendiente  shared.Decimal
	UltimaCompra    time.Time
}

type ReporteVentasPorCliente struct {
	Desde       time.Time
	Hasta       time.Time
	TotalVentas shared.Decimal
	Items       []VentaClienteItem
}

type JornadaItem struct {
	JornadaID      shared.ID
	SucursalID     shared.ID
	Sucursal       string
	FechaOperacion time.Time
	Estado         string
	AbiertaPor     string
	CerradaPor     string
	AbiertaEn      time.Time
	CerradaEn      *time.Time
	MontoInicial   shared.Decimal
	CantidadVentas int
	TotalVentas    shared.Decimal
}

type ReporteJornadas struct {
	Desde       time.Time
	Hasta       time.Time
	TotalVentas shared.Decimal
	Items       []JornadaItem
}

type TurnoArqueoItem struct {
	TurnoID       shared.ID
	SucursalID    shared.ID
	Sucursal      string
	Caja          string
	AbiertoPor    string
	Estado        string
	AbiertoEn     time.Time
	CerradoEn     *time.Time
	MontoInicial  shared.Decimal
	MontoEsperado *shared.Decimal
	MontoFinal    *shared.Decimal
	Diferencia    *shared.Decimal
	Ingresos      shared.Decimal
	Egresos       shared.Decimal
}

type ReporteTurnosArqueos struct {
	Desde time.Time
	Hasta time.Time
	Items []TurnoArqueoItem
}

type InventarioValorizadoItem struct {
	SucursalID    shared.ID
	Sucursal      string
	SkuID         shared.ID
	Sku           string
	Nombre        string
	UnidadBase    string
	Cantidad      shared.Decimal
	CostoPromedio *shared.Decimal
	ValorTotal    *shared.Decimal
}

type ReporteInventarioValorizado struct {
	TotalValorizado *shared.Decimal
	TotalUnidades   shared.Decimal
	Items           []InventarioValorizadoItem
}

type BajoStockItem struct {
	SucursalID       shared.ID
	Sucursal         string
	SkuID            shared.ID
	Sku              string
	Nombre           string
	UnidadBase       string
	Cantidad         shared.Decimal
	StockMinimo      shared.Decimal
	StockMaximo      *shared.Decimal
	CantidadSugerida shared.Decimal
}

type ReporteBajoStock struct {
	Items []BajoStockItem
}

type LotePorVencerItem struct {
	SucursalID       shared.ID
	Sucursal         string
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

type ReporteLotesPorVencer struct {
	Items []LotePorVencerItem
}

type CompraReporteItem struct {
	CompraID      shared.ID
	SucursalID    shared.ID
	Sucursal      string
	FechaEmision  time.Time
	TipoDocumento string
	Serie         string
	Numero        string
	Proveedor     string
	Estado        string
	CondicionPago string
	Total         shared.Decimal
}

type ReporteCompras struct {
	Desde        time.Time
	Hasta        time.Time
	TotalCompras shared.Decimal
	Items        []CompraReporteItem
}

type Repositorio interface {
	VentasDiarias(ctx context.Context, f FiltroRango) (ReporteVentasDiarias, error)
	VentasPorProducto(ctx context.Context, f FiltroRango) (ReporteVentasPorProducto, error)
	VentasPorMetodo(ctx context.Context, f FiltroRango) (ReporteVentasPorMetodo, error)
	VentasPorEmpleado(ctx context.Context, f FiltroRango) (ReporteVentasPorEmpleado, error)
	VentasPorCliente(ctx context.Context, f FiltroRango) (ReporteVentasPorCliente, error)
	Jornadas(ctx context.Context, f FiltroRango) (ReporteJornadas, error)
	TurnosArqueos(ctx context.Context, f FiltroRango) (ReporteTurnosArqueos, error)
	InventarioValorizado(ctx context.Context, f FiltroRango) (ReporteInventarioValorizado, error)
	BajoStock(ctx context.Context, f FiltroRango) (ReporteBajoStock, error)
	LotesPorVencer(ctx context.Context, f FiltroRango) (ReporteLotesPorVencer, error)
	Compras(ctx context.Context, f FiltroRango) (ReporteCompras, error)
}
