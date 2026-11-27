package handlers

import (
	"bytes"
	"encoding/csv"
	"net/http"
	"time"

	"github.com/gin-gonic/gin"

	app "culturafit/backend/internal/application/reportes"
	domain "culturafit/backend/internal/domain/reportes"
	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

type Reportes struct {
	Svc *app.Servicio
}

func responderCSV(c *gin.Context, archivo string, cabeceras []string, filas [][]string) {
	var buf bytes.Buffer
	buf.Write([]byte{0xEF, 0xBB, 0xBF})
	w := csv.NewWriter(&buf)
	_ = w.Write(cabeceras)
	for _, f := range filas {
		_ = w.Write(f)
	}
	w.Flush()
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
				dinero(x.TotalComprado), dinero(x.SaldoPendiente), x.UltimaCompra.Format("2006-01-02 15:04")}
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
			filas[i] = []string{x.Sucursal, x.Caja, x.AbiertoPor, x.Estado, x.AbiertoEn.Format("2006-01-02 15:04"),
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

func dineroOpt(d *shared.Decimal) string {
	if d == nil {
		return ""
	}
	return dinero(*d)
}

func enteroaStr(n int) string {
	return shared.DecimalEntero(n).String()
}
