package handlers

import (
	"bytes"
	"encoding/csv"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"

	app "culturafit/backend/internal/application/reportes"
	domain "culturafit/backend/internal/domain/reportes"
	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

type Reportes struct {
	Svc *app.Servicio
}

// FiltrosComunes lee los filtros que comparten todos los reportes (sedes del
// consolidado, categoría y producto) y los deja en el contexto de la petición.
// sucursal_ids admite "a,b" o el parámetro repetido.
func (h Reportes) FiltrosComunes(c *gin.Context) {
	var f app.FiltrosComunes
	for _, v := range c.QueryArray("sucursal_ids") {
		for _, p := range strings.Split(v, ",") {
			if p = strings.TrimSpace(p); p == "" {
				continue
			}
			id, err := uuid.Parse(p)
			if err != nil {
				respuesta.Error(c, shared.Validacion("Sede inválida",
					shared.ErrorCampo{Campo: "query.sucursal_ids", Mensaje: "debe ser una lista de UUID separados por coma"}))
				c.Abort()
				return
			}
			f.Sucursales = append(f.Sucursales, id)
		}
	}
	f.CategoriaID = queryID(c, "categoria_id")
	f.ProductoID = queryID(c, "producto_id")
	c.Request = c.Request.WithContext(app.ConFiltros(c.Request.Context(), f))
	c.Next()
}

func celdaCSVSegura(v string) string {
	if v == "" {
		return v
	}
	first := v[0]
	if first == '=' || first == '+' || first == '@' || first == '\t' || first == '\r' || first == '\n' {
		return "'" + v
	}
	if first == '-' {
		// Mantener números negativos legítimos (-12.50), neutralizar fórmulas (=/-SUM...)
		esNum := len(v) > 1
		punto := false
		for i := 1; i < len(v); i++ {
			c := v[i]
			if c >= '0' && c <= '9' {
				continue
			}
			if c == '.' && !punto && i < len(v)-1 {
				punto = true
				continue
			}
			esNum = false
			break
		}
		if !esNum {
			return "'" + v
		}
	}
	return v
}

func responderCSV(c *gin.Context, archivo string, cabeceras []string, filas [][]string) {
	var buf bytes.Buffer
	buf.Write([]byte{0xEF, 0xBB, 0xBF})
	w := csv.NewWriter(&buf)
	safeHead := make([]string, len(cabeceras))
	for i, h := range cabeceras {
		safeHead[i] = celdaCSVSegura(h)
	}
	if err := w.Write(safeHead); err != nil {
		respuesta.Error(c, err)
		return
	}
	for _, f := range filas {
		safeRow := make([]string, len(f))
		for i, cell := range f {
			safeRow[i] = celdaCSVSegura(cell)
		}
		if err := w.Write(safeRow); err != nil {
			respuesta.Error(c, err)
			return
		}
	}
	w.Flush()
	if err := w.Error(); err != nil {
		respuesta.Error(c, err)
		return
	}
	c.Header("Content-Disposition", `attachment; filename="`+archivo+`"`)
	c.Data(http.StatusOK, "text/csv; charset=utf-8", buf.Bytes())
}

func esCSV(c *gin.Context) bool {
	return c.Query("formato") == "csv"
}

func (h Reportes) VentasDiarias(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.VentasDiarias(c.Request.Context(), desde, hasta)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{x.Fecha.Format(time.DateOnly), x.Sucursal, enteroaStr(x.CantidadVentas),
				dinero(x.TotalVentas), dinero(x.Devoluciones), dinero(x.VentasNetas),
				dinero(x.TicketPromedio), enteroaStr(x.VentasAnuladas), dinero(x.TotalCredito)}
		}
		responderCSV(c, "ventas-diarias.csv", []string{"Fecha", "Sucursal", "Cantidad", "Total", "Devoluciones", "Neto", "Ticket Promedio", "Anuladas", "Credito"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteVentasDiarias{
		Desde:          fechaOut(r.Desde),
		Hasta:          fechaOut(r.Hasta),
		TotalVentas:    dinero(r.TotalVentas),
		CantidadVentas: r.CantidadVentas,
		Devoluciones:   dinero(r.Devoluciones),
		VentasNetas:    dinero(r.VentasNetas),
		Anuladas:       r.Anuladas,
		Items: mapear(r.Items, func(x domain.VentaDiariaItem) openapi.ReporteVentaDiariaItem {
			return openapi.ReporteVentaDiariaItem{
				Fecha:          fechaOut(x.Fecha),
				SucursalId:     x.SucursalID,
				Sucursal:       opcional(x.Sucursal),
				CantidadVentas: x.CantidadVentas,
				TotalVentas:    dinero(x.TotalVentas),
				Devoluciones:   dinero(x.Devoluciones),
				VentasNetas:    dinero(x.VentasNetas),
				TicketPromedio: dinero(x.TicketPromedio),
				VentasAnuladas: x.VentasAnuladas,
				TotalCredito:   dinero(x.TotalCredito),
			}
		}),
	})
}

func (h Reportes) VentasPorProducto(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.VentasPorProducto(c.Request.Context(), desde, hasta, queryEntero(c, "limit", 100))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{x.Descripcion, cantidad(x.Cantidad), dinero(x.TotalVendido),
				dineroOpt(x.Costo), dineroOpt(x.UtilidadBruta)}
		}
		responderCSV(c, "ventas-por-producto.csv", []string{"Producto", "Cantidad", "Total", "Costo", "Utilidad Bruta"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteVentasPorProducto{
		Desde:        fechaOut(r.Desde),
		Hasta:        fechaOut(r.Hasta),
		TotalVendido: dinero(r.TotalVendido),
		Items: mapear(r.Items, func(x domain.VentaProductoItem) openapi.ReporteVentaProductoItem {
			return openapi.ReporteVentaProductoItem{
				ProductoId:    x.ProductoID,
				VarianteId:    x.VarianteID,
				Descripcion:   x.Descripcion,
				Cantidad:      cantidad(x.Cantidad),
				TotalVendido:  dinero(x.TotalVendido),
				Costo:         dineroP(x.Costo),
				UtilidadBruta: dineroP(x.UtilidadBruta),
			}
		}),
	})
}

func (h Reportes) VentasPorMetodo(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.VentasPorMetodo(c.Request.Context(), desde, hasta)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{x.Metodo, x.Tipo, enteroaStr(x.Operaciones), dinero(x.Total)}
		}
		responderCSV(c, "ventas-por-metodo.csv", []string{"Metodo", "Tipo", "Operaciones", "Total"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteVentasPorMetodo{
		Desde:        fechaOut(r.Desde),
		Hasta:        fechaOut(r.Hasta),
		TotalCobrado: dinero(r.TotalCobrado),
		Items: mapear(r.Items, func(x domain.VentaMetodoItem) openapi.ReporteVentaMetodoItem {
			return openapi.ReporteVentaMetodoItem{
				MetodoPagoId: x.MetodoPagoID,
				Metodo:       x.Metodo,
				Tipo:         openapi.TipoMetodoPago(x.Tipo),
				Operaciones:  x.Operaciones,
				Total:        dinero(x.Total),
			}
		}),
	})
}

func (h Reportes) VentasPorEmpleado(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.VentasPorEmpleado(c.Request.Context(), desde, hasta)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{x.Empleado, enteroaStr(x.CantidadVentas), dinero(x.TotalVentas), dinero(x.TicketPromedio)}
		}
		responderCSV(c, "ventas-por-empleado.csv", []string{"Empleado", "Cantidad", "Total", "Ticket Promedio"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteVentasPorEmpleado{
		Desde:       fechaOut(r.Desde),
		Hasta:       fechaOut(r.Hasta),
		TotalVentas: dinero(r.TotalVentas),
		Items: mapear(r.Items, func(x domain.VentaEmpleadoItem) openapi.ReporteVentaEmpleadoItem {
			return openapi.ReporteVentaEmpleadoItem{
				UsuarioId:      x.UsuarioID,
				Empleado:       x.Empleado,
				CantidadVentas: x.CantidadVentas,
				TotalVentas:    dinero(x.TotalVentas),
				TicketPromedio: dinero(x.TicketPromedio),
			}
		}),
	})
}

func (h Reportes) VentasPorCliente(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.VentasPorCliente(c.Request.Context(), desde, hasta, queryEntero(c, "limit", 100))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{x.Cliente, x.TipoDocumento, x.NumeroDocumento, enteroaStr(x.Compras),
				dinero(x.TotalComprado), dinero(x.SaldoPendiente), x.UltimaCompra.In(shared.ZonaNegocio).Format("2006-01-02 15:04")}
		}
		responderCSV(c, "ventas-por-cliente.csv", []string{"Cliente", "Tipo Doc", "Numero", "Compras", "Total", "Saldo", "Ultima Compra"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteVentasPorCliente{
		Desde:       fechaOut(r.Desde),
		Hasta:       fechaOut(r.Hasta),
		TotalVentas: dinero(r.TotalVentas),
		Items: mapear(r.Items, func(x domain.VentaClienteItem) openapi.ReporteVentaClienteItem {
			return openapi.ReporteVentaClienteItem{
				ClienteId:       x.ClienteID,
				Cliente:         x.Cliente,
				TipoDocumento:   opcional(x.TipoDocumento),
				NumeroDocumento: opcional(x.NumeroDocumento),
				Compras:         x.Compras,
				TotalComprado:   dinero(x.TotalComprado),
				SaldoPendiente:  dinero(x.SaldoPendiente),
				UltimaCompra:    x.UltimaCompra,
			}
		}),
	})
}

func (h Reportes) Jornadas(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.Jornadas(c.Request.Context(), desde, hasta)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{x.FechaOperacion.Format(time.DateOnly), x.Sucursal, x.Estado, x.AbiertaPor, x.CerradaPor,
				dinero(x.MontoInicial), enteroaStr(x.CantidadVentas), dinero(x.TotalVentas)}
		}
		responderCSV(c, "jornadas.csv", []string{"Fecha", "Sucursal", "Estado", "Abierta Por", "Cerrada Por", "Inicial", "Ventas", "Total"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteJornadas{
		Desde:       fechaOut(r.Desde),
		Hasta:       fechaOut(r.Hasta),
		TotalVentas: dinero(r.TotalVentas),
		Items: mapear(r.Items, func(x domain.JornadaItem) openapi.ReporteJornadaItem {
			return openapi.ReporteJornadaItem{
				JornadaId:      x.JornadaID,
				SucursalId:     x.SucursalID,
				Sucursal:       x.Sucursal,
				FechaOperacion: fechaOut(x.FechaOperacion),
				Estado:         x.Estado,
				AbiertaPor:     x.AbiertaPor,
				CerradaPor:     opcional(x.CerradaPor),
				AbiertaEn:      x.AbiertaEn,
				CerradaEn:      x.CerradaEn,
				MontoInicial:   dinero(x.MontoInicial),
				CantidadVentas: x.CantidadVentas,
				TotalVentas:    dinero(x.TotalVentas),
			}
		}),
	})
}

func (h Reportes) TurnosArqueos(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.TurnosArqueos(c.Request.Context(), desde, hasta)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{x.Sucursal, x.Caja, x.AbiertoPor, x.Estado, x.AbiertoEn.In(shared.ZonaNegocio).Format("2006-01-02 15:04"),
				dinero(x.MontoInicial), dineroOpt(x.MontoEsperado), dineroOpt(x.MontoFinal), dineroOpt(x.Diferencia),
				dinero(x.Ingresos), dinero(x.Egresos)}
		}
		responderCSV(c, "turnos-arqueos.csv", []string{"Sucursal", "Caja", "Cajero", "Estado", "Abierto", "Inicial", "Esperado", "Declarado", "Diferencia", "Ingresos", "Egresos"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteTurnosArqueos{
		Desde: fechaOut(r.Desde),
		Hasta: fechaOut(r.Hasta),
		Items: mapear(r.Items, func(x domain.TurnoArqueoItem) openapi.ReporteTurnoArqueoItem {
			return openapi.ReporteTurnoArqueoItem{
				TurnoId:       x.TurnoID,
				SucursalId:    x.SucursalID,
				Sucursal:      x.Sucursal,
				Caja:          x.Caja,
				AbiertoPor:    x.AbiertoPor,
				Estado:        x.Estado,
				AbiertoEn:     x.AbiertoEn,
				CerradoEn:     x.CerradoEn,
				MontoInicial:  dinero(x.MontoInicial),
				MontoEsperado: dineroP(x.MontoEsperado),
				MontoFinal:    dineroP(x.MontoFinal),
				Diferencia:    dineroP(x.Diferencia),
				Ingresos:      dinero(x.Ingresos),
				Egresos:       dinero(x.Egresos),
			}
		}),
	})
}

func (h Reportes) InventarioValorizado(c *gin.Context) {
	r, err := h.Svc.InventarioValorizado(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			cp := ""
			if x.CostoPromedio != nil {
				cp = decimalTxt(*x.CostoPromedio)
			}
			filas[i] = []string{x.Sucursal, x.Sku, x.Nombre, x.UnidadBase, cantidad(x.Cantidad), cp, dineroOpt(x.ValorTotal)}
		}
		responderCSV(c, "inventario-valorizado.csv", []string{"Sucursal", "SKU", "Nombre", "Unidad", "Cantidad", "Costo Promedio", "Valor Total"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteInventarioValorizado{
		TotalUnidades:   cantidad(r.TotalUnidades),
		TotalValorizado: dineroP(r.TotalValorizado),
		Items: mapear(r.Items, func(x domain.InventarioValorizadoItem) openapi.ReporteInventarioValorizadoItem {
			return openapi.ReporteInventarioValorizadoItem{
				SucursalId:    x.SucursalID,
				Sucursal:      x.Sucursal,
				SkuId:         x.SkuID,
				Sku:           x.Sku,
				Nombre:        x.Nombre,
				UnidadBase:    x.UnidadBase,
				Cantidad:      cantidad(x.Cantidad),
				CostoPromedio: decimalP(x.CostoPromedio),
				ValorTotal:    dineroP(x.ValorTotal),
			}
		}),
	})
}

func (h Reportes) BajoStock(c *gin.Context) {
	r, err := h.Svc.BajoStock(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			maxStr := ""
			if x.StockMaximo != nil {
				maxStr = cantidad(*x.StockMaximo)
			}
			filas[i] = []string{x.Sucursal, x.Sku, x.Nombre, x.UnidadBase, cantidad(x.Cantidad),
				cantidad(x.StockMinimo), maxStr, cantidad(x.CantidadSugerida)}
		}
		responderCSV(c, "bajo-stock.csv", []string{"Sucursal", "SKU", "Nombre", "Unidad", "Actual", "Minimo", "Maximo", "Sugerido"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteBajoStock{
		Items: mapear(r.Items, func(x domain.BajoStockItem) openapi.ReporteBajoStockItem {
			return openapi.ReporteBajoStockItem{
				SucursalId:       x.SucursalID,
				Sucursal:         x.Sucursal,
				SkuId:            x.SkuID,
				Sku:              x.Sku,
				Nombre:           x.Nombre,
				UnidadBase:       x.UnidadBase,
				Cantidad:         cantidad(x.Cantidad),
				StockMinimo:      cantidad(x.StockMinimo),
				StockMaximo:      cantidadP(x.StockMaximo),
				CantidadSugerida: cantidad(x.CantidadSugerida),
			}
		}),
	})
}

func (h Reportes) LotesPorVencer(c *gin.Context) {
	var dias *int
	if c.Query("dias") != "" {
		v := queryEntero(c, "dias", 30)
		dias = &v
	}
	r, err := h.Svc.LotesPorVencer(c.Request.Context(), dias)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{x.Sucursal, x.Lote, x.FechaVencimiento.Format(time.DateOnly), enteroaStr(x.DiasRestantes),
				x.Sku, x.Nombre, cantidad(x.Cantidad), x.Estado}
		}
		responderCSV(c, "lotes-por-vencer.csv", []string{"Sucursal", "Lote", "Vencimiento", "Dias Restantes", "SKU", "Producto", "Cantidad", "Estado"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteLotesPorVencer{
		Items: mapear(r.Items, func(x domain.LotePorVencerItem) openapi.ReporteLotePorVencerItem {
			return openapi.ReporteLotePorVencerItem{
				SucursalId:       x.SucursalID,
				Sucursal:         x.Sucursal,
				LoteId:           x.LoteID,
				Lote:             x.Lote,
				FechaVencimiento: fechaOut(x.FechaVencimiento),
				DiasRestantes:    x.DiasRestantes,
				SkuId:            x.SkuID,
				Sku:              x.Sku,
				Nombre:           x.Nombre,
				Cantidad:         cantidad(x.Cantidad),
				Estado:           x.Estado,
			}
		}),
	})
}

func (h Reportes) Compras(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.Compras(c.Request.Context(), desde, hasta, queryID(c, "proveedor_id"))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{x.Sucursal, x.FechaEmision.Format(time.DateOnly), x.TipoDocumento, x.Serie, x.Numero,
				x.Proveedor, x.Estado, x.CondicionPago, dinero(x.Total)}
		}
		responderCSV(c, "compras.csv", []string{"Sucursal", "Fecha", "Documento", "Serie", "Numero", "Proveedor", "Estado", "Condicion", "Total"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteCompras{
		Desde:        fechaOut(r.Desde),
		Hasta:        fechaOut(r.Hasta),
		TotalCompras: dinero(r.TotalCompras),
		Items: mapear(r.Items, func(x domain.CompraReporteItem) openapi.ReporteCompraItem {
			return openapi.ReporteCompraItem{
				CompraId:      x.CompraID,
				SucursalId:    x.SucursalID,
				Sucursal:      x.Sucursal,
				FechaEmision:  fechaOut(x.FechaEmision),
				TipoDocumento: x.TipoDocumento,
				Serie:         opcional(x.Serie),
				Numero:        opcional(x.Numero),
				Proveedor:     opcional(x.Proveedor),
				Estado:        x.Estado,
				CondicionPago: x.CondicionPago,
				Total:         dinero(x.Total),
			}
		}),
	})
}

func (h Reportes) ResumenFinanciero(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.ResumenFinanciero(c.Request.Context(), desde, hasta, queryID(c, "usuario_id"), queryID(c, "metodo_pago_id"), esCSV(c))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Tickets))
		for i, x := range r.Tickets {
			fLocal := x.FechaEmision.In(shared.ZonaNegocio)
			doc := x.DocumentoCliente
			if doc == "" {
				doc = "-"
			}
			filas[i] = []string{
				x.NumeroCompleto,
				fLocal.Format("02/01/2006"),
				fLocal.Format("15:04:05"),
				x.Sucursal,
				x.Cajero,
				x.RolCajero,
				x.Cliente,
				doc,
				x.MetodoPago,
				dinero(x.Subtotal),
				dinero(x.Descuento),
				dinero(x.Total),
				cantidad(x.CantidadArticulos),
				x.DetalleProductos,
			}
		}
		responderCSV(c, "resumen-financiero.csv", []string{
			"NRO TICKET", "FECHA", "HORA", "SUCURSAL", "CAJERO", "ROL CAJERO",
			"CLIENTE", "DNI CLIENTE", "METODO DE PAGO", "SUBTOTAL", "DESCUENTO",
			"TOTAL NETO", "CANT. ARTICULOS", "DETALLE DE PRODUCTOS",
		}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteResumenFinanciero{
		Desde:              fechaOut(r.Desde),
		Hasta:              fechaOut(r.Hasta),
		VentasBrutas:       dinero(r.VentasBrutas),
		TotalDescuentos:    dinero(r.TotalDescuentos),
		VentasNetas:        dinero(r.VentasNetas),
		CantidadVentas:     r.CantidadVentas,
		TicketPromedio:     dinero(r.TicketPromedio),
		GastosOperativos:   dinero(r.GastosOperativos),
		GastosDescuentos:   dinero(r.GastosDescuentos),
		TotalGastos:        dinero(r.TotalGastos),
		UtilidadNeta:       dinero(r.UtilidadNeta),
		MargenRentabilidad: float32(r.MargenRentabilidad),
		ClientesActivos:    r.ClientesActivos,
		TicketsTruncados:   &r.TicketsTruncados,
		TendenciaDiaria: mapear(r.TendenciaDiaria, func(x domain.TendenciaDiaItem) openapi.ReporteFinancieroTendenciaItem {
			return openapi.ReporteFinancieroTendenciaItem{Fecha: fechaOut(x.Fecha), Total: dinero(x.Total)}
		}),
		PorMetodo: mapear(r.PorMetodo, func(x domain.VentaMetodoItem) openapi.ReporteVentaMetodoItem {
			return openapi.ReporteVentaMetodoItem{
				MetodoPagoId: x.MetodoPagoID,
				Metodo:       x.Metodo,
				Tipo:         openapi.TipoMetodoPago(x.Tipo),
				Operaciones:  x.Operaciones,
				Total:        dinero(x.Total),
			}
		}),
		PorCajero: mapear(r.PorCajero, func(x domain.CajeroRendimientoItem) openapi.ReporteFinancieroCajeroItem {
			return openapi.ReporteFinancieroCajeroItem{
				UsuarioId:         x.UsuarioID,
				Nombre:            x.Nombre,
				Email:             x.Email,
				Rol:               x.Rol,
				CantidadVentas:    x.CantidadVentas,
				TotalRecaudado:    dinero(x.TotalRecaudado),
				TicketPromedio:    dinero(x.TicketPromedio),
				Efectivo:          dinero(x.Efectivo),
				Tarjeta:           dinero(x.Tarjeta),
				YapePlin:          dinero(x.YapePlin),
				Transferencia:     dinero(x.Transferencia),
				Otros:             dinero(x.Otros),
				ParticipacionPorc: float32(x.ParticipacionPorc),
			}
		}),
		Tickets: mapear(r.Tickets, func(x domain.TicketReporteItem) openapi.ReporteFinancieroTicketItem {
			return openapi.ReporteFinancieroTicketItem{
				Id:                x.ID,
				NumeroCompleto:    x.NumeroCompleto,
				FechaEmision:      x.FechaEmision,
				Sucursal:          x.Sucursal,
				Cajero:            x.Cajero,
				RolCajero:         x.RolCajero,
				Cliente:           x.Cliente,
				DocumentoCliente:  x.DocumentoCliente,
				MetodoPago:        x.MetodoPago,
				Subtotal:          dinero(x.Subtotal),
				Descuento:         dinero(x.Descuento),
				Total:             dinero(x.Total),
				CantidadArticulos: cantidad(x.CantidadArticulos),
				DetalleProductos:  x.DetalleProductos,
			}
		}),
	})
}

func dineroOpt(d *shared.Decimal) string {
	if d == nil {
		return ""
	}
	return dinero(*d)
}

func cantidadOpt(d *shared.Decimal) string {
	if d == nil {
		return ""
	}
	return cantidad(*d)
}

func decimalOpt(d *shared.Decimal) string {
	if d == nil {
		return ""
	}
	return decimalTxt(*d)
}

func enteroaStr(n int) string {
	return shared.DecimalEntero(n).String()
}

func (h Reportes) BitacoraMovimientos(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.BitacoraMovimientos(c.Request.Context(), desde, hasta, c.Query("categoria"),
		queryID(c, "usuario_id"), c.Query("q"), queryEntero(c, "limit", 200))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{
				x.Fecha.In(shared.ZonaNegocio).Format("2006-01-02 15:04:05"),
				x.Sucursal, x.Categoria, x.Subtipo, x.Referencia, x.Descripcion,
				x.Usuario, dineroOpt(x.Monto), cantidadOpt(x.Cantidad), x.Estado,
			}
		}
		responderCSV(c, "bitacora-movimientos.csv",
			[]string{"Fecha", "Sucursal", "Categoría", "Subtipo", "Referencia", "Descripción", "Usuario", "Monto", "Cantidad", "Estado"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteBitacoraMovimientos{
		Desde:          fechaOut(r.Desde),
		Hasta:          fechaOut(r.Hasta),
		TotalRegistros: r.TotalRegistros,
		ResumenCategorias: mapear(r.ResumenCategorias, func(x domain.BitacoraResumenItem) openapi.ReporteBitacoraResumenItem {
			return openapi.ReporteBitacoraResumenItem{Categoria: x.Categoria, Cantidad: x.Cantidad, MontoTotal: dinero(x.MontoTotal)}
		}),
		Items: mapear(r.Items, func(x domain.BitacoraItem) openapi.ReporteBitacoraItem {
			return openapi.ReporteBitacoraItem{
				Id: x.ID, Fecha: x.Fecha, Sucursal: x.Sucursal, Categoria: x.Categoria, Subtipo: x.Subtipo,
				Referencia: x.Referencia, Descripcion: x.Descripcion, Usuario: x.Usuario,
				Monto: dineroP(x.Monto), Cantidad: decimalP(x.Cantidad), Estado: x.Estado,
			}
		}),
	})
}

func (h Reportes) MovimientosInventario(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.MovimientosInventario(c.Request.Context(), desde, hasta, c.Query("tipo"),
		queryID(c, "sku_id"), queryID(c, "usuario_id"), c.Query("q"), queryEntero(c, "limit", 200))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{
				x.Fecha.In(shared.ZonaNegocio).Format("2006-01-02 15:04:05"),
				x.Sucursal, x.Sku, x.Producto, x.Lote, x.Tipo,
				cantidadOpt(x.Entrada), cantidadOpt(x.Salida), cantidad(x.SaldoCantidad),
				decimalOpt(x.CostoUnitario), dineroOpt(x.CostoTotal),
				x.DocumentoTipo, x.Documento, x.Usuario, x.Observacion,
			}
		}
		responderCSV(c, "movimientos-inventario.csv",
			[]string{"Fecha", "Sucursal", "SKU", "Producto", "Lote", "Tipo", "Entrada", "Salida", "Saldo", "Costo Unit.", "Costo Total", "Doc. Tipo", "Documento", "Usuario", "Observación"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteMovimientosInventario{
		Desde:           fechaOut(r.Desde),
		Hasta:           fechaOut(r.Hasta),
		TotalEntradas:   decimalTxt(r.TotalEntradas),
		TotalSalidas:    decimalTxt(r.TotalSalidas),
		TotalValorizado: dineroP(r.TotalValorizado),
		Items: mapear(r.Items, func(x domain.MovimientoInventarioItem) openapi.ReporteMovimientoInventarioItem {
			return openapi.ReporteMovimientoInventarioItem{
				Id: x.ID, Fecha: x.Fecha, Sucursal: x.Sucursal, Sku: x.Sku, Producto: x.Producto,
				Lote: opcional(x.Lote), Tipo: x.Tipo, Entrada: cantidadP(x.Entrada), Salida: cantidadP(x.Salida),
				SaldoCantidad: decimalTxt(x.SaldoCantidad), CostoUnitario: decimalP(x.CostoUnitario), CostoTotal: decimalP(x.CostoTotal),
				DocumentoTipo: opcional(x.DocumentoTipo), Documento: opcional(x.Documento),
				Usuario: opcional(x.Usuario), Observacion: opcional(x.Observacion),
			}
		}),
	})
}

func (h Reportes) MovimientosCaja(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.MovimientosCaja(c.Request.Context(), desde, hasta, c.Query("tipo"),
		queryID(c, "concepto_id"), queryID(c, "metodo_pago_id"), queryID(c, "usuario_id"),
		c.Query("estado"), queryEntero(c, "limit", 200))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{
				x.Fecha.In(shared.ZonaNegocio).Format("2006-01-02 15:04:05"),
				x.Sucursal, x.Tipo, x.Concepto, x.MetodoPago, dinero(x.Monto),
				x.Estado, x.Descripcion, x.DocumentoRef, x.Usuario,
			}
		}
		responderCSV(c, "movimientos-caja.csv",
			[]string{"Fecha", "Sucursal", "Tipo", "Concepto", "Método Pago", "Monto", "Estado", "Descripción", "Doc. Ref.", "Usuario"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteMovimientosCaja{
		Desde:         fechaOut(r.Desde),
		Hasta:         fechaOut(r.Hasta),
		TotalIngresos: dinero(r.TotalIngresos),
		TotalEgresos:  dinero(r.TotalEgresos),
		Neto:          dinero(r.Neto),
		PorConcepto: mapear(r.PorConcepto, func(x domain.ConceptoCajaResumenItem) openapi.ReporteConceptoCajaItem {
			return openapi.ReporteConceptoCajaItem{
				Concepto: x.Concepto, Tipo: openapi.TipoMovimientoCaja(x.Tipo), Operaciones: x.Operaciones, Total: dinero(x.Total),
			}
		}),
		Items: mapear(r.Items, func(x domain.MovimientoCajaReporteItem) openapi.ReporteMovimientoCajaItem {
			return openapi.ReporteMovimientoCajaItem{
				Id: x.ID, Fecha: x.Fecha, Sucursal: x.Sucursal, Tipo: openapi.TipoMovimientoCaja(x.Tipo),
				Concepto: x.Concepto, MetodoPago: x.MetodoPago, Monto: dinero(x.Monto), Estado: x.Estado,
				Descripcion: opcional(x.Descripcion), DocumentoRef: opcional(x.DocumentoRef), Usuario: x.Usuario,
			}
		}),
	})
}

func (h Reportes) Devoluciones(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.Devoluciones(c.Request.Context(), desde, hasta, c.Query("tipo"),
		queryID(c, "usuario_id"), queryEntero(c, "limit", 200))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			reint := "NO"
			if x.ReintegraStock {
				reint = "SI"
			}
			filas[i] = []string{
				x.Fecha.In(shared.ZonaNegocio).Format("2006-01-02 15:04:05"),
				x.Sucursal, x.Tipo, x.NumeroVenta, x.Cliente, x.Motivo, reint,
				dinero(x.Total), dinero(x.MontoReembolsado), x.Usuario,
			}
		}
		responderCSV(c, "devoluciones.csv",
			[]string{"Fecha", "Sucursal", "Tipo", "Ticket", "Cliente", "Motivo", "Reintegra Stock", "Total", "Reembolsado", "Usuario"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteDevoluciones{
		Desde:            fechaOut(r.Desde),
		Hasta:            fechaOut(r.Hasta),
		TotalDevuelto:    dinero(r.TotalDevuelto),
		TotalReembolsado: dinero(r.TotalReembolsado),
		Cantidad:         r.Cantidad,
		Items: mapear(r.Items, func(x domain.DevolucionReporteItem) openapi.ReporteDevolucionItem {
			return openapi.ReporteDevolucionItem{
				Id: x.ID, Fecha: x.Fecha, Sucursal: x.Sucursal, Tipo: x.Tipo, NumeroVenta: x.NumeroVenta,
				Cliente: x.Cliente, Motivo: x.Motivo, ReintegraStock: x.ReintegraStock,
				Total: dinero(x.Total), MontoReembolsado: dinero(x.MontoReembolsado), Usuario: x.Usuario,
			}
		}),
	})
}

func (h Reportes) AjustesTransferencias(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.AjustesTransferencias(c.Request.Context(), desde, hasta, c.Query("clase"),
		c.Query("subtipo"), c.Query("estado"), queryEntero(c, "limit", 200))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{
				x.Fecha.In(shared.ZonaNegocio).Format("2006-01-02 15:04:05"),
				x.Clase, enteroaStr(x.Numero), x.Subtipo, x.SucursalOrigen, x.SucursalDestino,
				x.Estado, enteroaStr(x.CantidadLineas), x.Usuario, x.Motivo,
			}
		}
		responderCSV(c, "ajustes-transferencias.csv",
			[]string{"Fecha", "Clase", "Número", "Subtipo", "Origen", "Destino", "Estado", "Líneas", "Usuario", "Motivo"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteAjustesTransferencias{
		Desde:               fechaOut(r.Desde),
		Hasta:               fechaOut(r.Hasta),
		TotalAjustes:        r.TotalAjustes,
		TotalTransferencias: r.TotalTransferencias,
		Items: mapear(r.Items, func(x domain.AjusteTransferenciaItem) openapi.ReporteAjusteTransferenciaItem {
			return openapi.ReporteAjusteTransferenciaItem{
				Id: x.ID, Clase: x.Clase, Fecha: x.Fecha, SucursalOrigen: x.SucursalOrigen,
				SucursalDestino: opcional(x.SucursalDestino), Numero: x.Numero, Subtipo: x.Subtipo,
				Estado: x.Estado, Usuario: x.Usuario, Motivo: opcional(x.Motivo), CantidadLineas: x.CantidadLineas,
			}
		}),
	})
}

func (h Reportes) Producciones(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.Producciones(c.Request.Context(), desde, hasta, queryID(c, "usuario_id"), queryEntero(c, "limit", 200))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{
				x.Fecha.In(shared.ZonaNegocio).Format("2006-01-02 15:04:05"),
				x.Sucursal, x.Producto, cantidad(x.Cantidad),
				decimalOpt(x.CostoUnitario), dineroOpt(x.CostoTotal), x.Usuario, x.Observacion,
			}
		}
		responderCSV(c, "producciones.csv",
			[]string{"Fecha", "Sucursal", "Producto", "Cantidad", "Costo Unit.", "Costo Total", "Usuario", "Observación"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteProducciones{
		Desde:         fechaOut(r.Desde),
		Hasta:         fechaOut(r.Hasta),
		TotalTandas:   r.TotalTandas,
		TotalUnidades: decimalTxt(r.TotalUnidades),
		CostoTotal:    dineroP(r.CostoTotal),
		Items: mapear(r.Items, func(x domain.ProduccionReporteItem) openapi.ReporteProduccionItem {
			return openapi.ReporteProduccionItem{
				Id: x.ID, Fecha: x.Fecha, Sucursal: x.Sucursal, Producto: x.Producto,
				Cantidad: decimalTxt(x.Cantidad), CostoUnitario: decimalP(x.CostoUnitario), CostoTotal: dineroP(x.CostoTotal),
				Usuario: x.Usuario, Observacion: opcional(x.Observacion),
			}
		}),
	})
}

func (h Reportes) CuentasPorPagar(c *gin.Context) {
	desde, hasta := queryFecha(c, "desde"), queryFecha(c, "hasta")
	r, err := h.Svc.CuentasPorPagar(c.Request.Context(), desde, hasta, c.Query("estado"),
		queryID(c, "proveedor_id"), queryEntero(c, "limit", 200))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if esCSV(c) {
		filas := make([][]string, len(r.Items))
		for i, x := range r.Items {
			filas[i] = []string{
				x.Sucursal, x.Proveedor, x.Documento,
				x.FechaEmision.Format("2006-01-02"), x.FechaVencimiento.Format("2006-01-02"),
				x.Estado, dinero(x.MontoTotal), dinero(x.MontoPagado), dinero(x.Saldo),
			}
		}
		responderCSV(c, "cuentas-por-pagar.csv",
			[]string{"Sucursal", "Proveedor", "Documento", "Emisión", "Vencimiento", "Estado", "Monto Total", "Pagado", "Saldo"}, filas)
		return
	}
	c.JSON(http.StatusOK, openapi.ReporteCuentasPorPagar{
		Desde:          fechaOut(r.Desde),
		Hasta:          fechaOut(r.Hasta),
		TotalFacturado: dinero(r.TotalFacturado),
		TotalPagado:    dinero(r.TotalPagado),
		SaldoPendiente: dinero(r.SaldoPendiente),
		Items: mapear(r.Items, func(x domain.CuentaPorPagarReporteItem) openapi.ReporteCuentaPorPagarItem {
			return openapi.ReporteCuentaPorPagarItem{
				Id: x.ID, Sucursal: x.Sucursal, Proveedor: x.Proveedor, Documento: opcional(x.Documento),
				FechaEmision: fechaOut(x.FechaEmision), FechaVencimiento: fechaOut(x.FechaVencimiento),
				Estado: x.Estado, MontoTotal: dinero(x.MontoTotal), MontoPagado: dinero(x.MontoPagado), Saldo: dinero(x.Saldo),
			}
		}),
	})
}
