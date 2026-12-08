package reportes

import (
	"context"
	"time"

	"culturafit/backend/internal/domain/shared"
)

type FiltroRango struct {
	EmpresaID    shared.ID
	Sucursales   []shared.ID
	Desde        time.Time
	Hasta        time.Time
	Limite       int
	ProveedorID  *shared.ID
	UsuarioID    *shared.ID
	MetodoPagoID *shared.ID
	ConceptoID   *shared.ID
	SkuID        *shared.ID
	Categoria    string
	Tipo         string
	Estado       string
	Texto        string
	Dias         *int
	VerCostos    bool
	// Filtros de catálogo (reportes por producto/SKU): categoría del producto y producto puntual.
	CategoriaID *shared.ID
	ProductoID  *shared.ID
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

type TendenciaDiaItem struct {
	Fecha time.Time
	Total shared.Decimal
}

type CajeroRendimientoItem struct {
	UsuarioID         shared.ID
	Nombre            string
	Email             string
	Rol               string
	CantidadVentas    int
	TotalRecaudado    shared.Decimal
	TicketPromedio    shared.Decimal
	Efectivo          shared.Decimal
	Tarjeta           shared.Decimal
	YapePlin          shared.Decimal
	Transferencia     shared.Decimal
	Otros             shared.Decimal
	ParticipacionPorc float64
}

type TicketReporteItem struct {
	ID                shared.ID
	NumeroCompleto    string
	FechaEmision      time.Time
	Sucursal          string
	Cajero            string
	RolCajero         string
	Cliente           string
	DocumentoCliente  string
	MetodoPago        string
	Subtotal          shared.Decimal
	Descuento         shared.Decimal
	Total             shared.Decimal
	CantidadArticulos shared.Decimal
	DetalleProductos  string
}

type ReporteResumenFinanciero struct {
	Desde              time.Time
	Hasta              time.Time
	VentasBrutas       shared.Decimal
	TotalDescuentos    shared.Decimal
	VentasNetas        shared.Decimal
	CantidadVentas     int
	TicketPromedio     shared.Decimal
	GastosOperativos   shared.Decimal
	GastosDescuentos   shared.Decimal
	TotalGastos        shared.Decimal
	UtilidadNeta       shared.Decimal
	MargenRentabilidad float64
	ClientesActivos    int
	TendenciaDiaria    []TendenciaDiaItem
	PorMetodo          []VentaMetodoItem
	PorCajero          []CajeroRendimientoItem
	Tickets            []TicketReporteItem
	TicketsTruncados   bool // hay más tickets que el límite pedido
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
	ResumenFinanciero(ctx context.Context, f FiltroRango) (ReporteResumenFinanciero, error)
	BitacoraMovimientos(ctx context.Context, f FiltroRango) (ReporteBitacoraMovimientos, error)
	MovimientosInventario(ctx context.Context, f FiltroRango) (ReporteMovimientosInventario, error)
	MovimientosCaja(ctx context.Context, f FiltroRango) (ReporteMovimientosCaja, error)
	Devoluciones(ctx context.Context, f FiltroRango) (ReporteDevoluciones, error)
	AjustesTransferencias(ctx context.Context, f FiltroRango) (ReporteAjustesTransferencias, error)
	Producciones(ctx context.Context, f FiltroRango) (ReporteProducciones, error)
	CuentasPorPagar(ctx context.Context, f FiltroRango) (ReporteCuentasPorPagar, error)
}

type BitacoraResumenItem struct {
	Categoria  string
	Cantidad   int
	MontoTotal shared.Decimal
}

type BitacoraItem struct {
	ID          shared.ID
	Fecha       time.Time
	Sucursal    string
	Categoria   string
	Subtipo     string
	Referencia  string
	Descripcion string
	Usuario     string
	Monto       *shared.Decimal
	Cantidad    *shared.Decimal
	Estado      string
}

type ReporteBitacoraMovimientos struct {
	Desde             time.Time
	Hasta             time.Time
	TotalRegistros    int
	ResumenCategorias []BitacoraResumenItem
	Items             []BitacoraItem
}

type MovimientoInventarioItem struct {
	ID            shared.ID
	Fecha         time.Time
	Sucursal      string
	Sku           string
	Producto      string
	Lote          string
	Tipo          string
	Entrada       *shared.Decimal
	Salida        *shared.Decimal
	SaldoCantidad shared.Decimal
	CostoUnitario *shared.Decimal
	CostoTotal    *shared.Decimal
	DocumentoTipo string
	Documento     string
	Usuario       string
	Observacion   string
}

type ReporteMovimientosInventario struct {
	Desde           time.Time
	Hasta           time.Time
	TotalEntradas   shared.Decimal
	TotalSalidas    shared.Decimal
	TotalValorizado *shared.Decimal
	Items           []MovimientoInventarioItem
}

type ConceptoCajaResumenItem struct {
	Concepto    string
	Tipo        string
	Operaciones int
	Total       shared.Decimal
}

type MovimientoCajaReporteItem struct {
	ID           shared.ID
	Fecha        time.Time
	Sucursal     string
	Tipo         string
	Concepto     string
	MetodoPago   string
	Monto        shared.Decimal
	Estado       string
	Descripcion  string
	DocumentoRef string
	Usuario      string
}

type ReporteMovimientosCaja struct {
	Desde         time.Time
	Hasta         time.Time
	TotalIngresos shared.Decimal
	TotalEgresos  shared.Decimal
	Neto          shared.Decimal
	PorConcepto   []ConceptoCajaResumenItem
	Items         []MovimientoCajaReporteItem
}

type DevolucionReporteItem struct {
	ID               shared.ID
	Fecha            time.Time
	Sucursal         string
	Tipo             string
	NumeroVenta      string
	Cliente          string
	Motivo           string
	ReintegraStock   bool
	Total            shared.Decimal
	MontoReembolsado shared.Decimal
	Usuario          string
}

type ReporteDevoluciones struct {
	Desde            time.Time
	Hasta            time.Time
	TotalDevuelto    shared.Decimal
	TotalReembolsado shared.Decimal
	Cantidad         int
	Items            []DevolucionReporteItem
}

type AjusteTransferenciaItem struct {
	ID              shared.ID
	Clase           string
	Fecha           time.Time
	SucursalOrigen  string
	SucursalDestino string
	Numero          int
	Subtipo         string
	Estado          string
	Usuario         string
	Motivo          string
	CantidadLineas  int
}

type ReporteAjustesTransferencias struct {
	Desde               time.Time
	Hasta               time.Time
	TotalAjustes        int
	TotalTransferencias int
	Items               []AjusteTransferenciaItem
}

type ProduccionReporteItem struct {
	ID            shared.ID
	Fecha         time.Time
	Sucursal      string
	Producto      string
	Cantidad      shared.Decimal
	CostoUnitario *shared.Decimal
	CostoTotal    *shared.Decimal
	Usuario       string
	Observacion   string
}

type ReporteProducciones struct {
	Desde         time.Time
	Hasta         time.Time
	TotalTandas   int
	TotalUnidades shared.Decimal
	CostoTotal    *shared.Decimal
	Items         []ProduccionReporteItem
}

type CuentaPorPagarReporteItem struct {
	ID               shared.ID
	Sucursal         string
	Proveedor        string
	Documento        string
	FechaEmision     time.Time
	FechaVencimiento time.Time
	Estado           string
	MontoTotal       shared.Decimal
	MontoPagado      shared.Decimal
	Saldo            shared.Decimal
}

type ReporteCuentasPorPagar struct {
	Desde          time.Time
	Hasta          time.Time
	TotalFacturado shared.Decimal
	TotalPagado    shared.Decimal
	SaldoPendiente shared.Decimal
	Items          []CuentaPorPagarReporteItem
}
