package handlers

import (
	"net/http"

	"github.com/gin-gonic/gin"

	app "culturafit/backend/internal/application/ventas"
	"culturafit/backend/internal/domain/shared"
	domain "culturafit/backend/internal/domain/ventas"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

// Ventas: POS e historial. Descargar PDF/XML/CDR, enviar por WhatsApp y
// reintentar el envío a SUNAT responden 501 hasta integrar APIsPERU y WhatsApp.
type Ventas struct {
	Svc *app.Servicio
}

func (h Ventas) Listar(c *gin.Context) {
	f := domain.FiltroVentas{Desde: queryFecha(c, "desde"), Hasta: queryFecha(c, "hasta"), ClienteID: queryID(c, "cliente_id"),
		UsuarioID: queryID(c, "usuario_id"), Texto: c.Query("q"), Limite: queryEntero(c, "limit", 50), Cursor: c.Query("cursor")}
	if e := queryTexto(c, "estado"); e != nil {
		estado := domain.Estado(*e)
		f.Estado = &estado
	}
	if t := queryTexto(c, "tipo_comprobante"); t != nil {
		tipo := domain.TipoComprobante(*t)
		f.TipoComprobante = &tipo
	}
	if b := queryBool(c, "con_saldo"); b != nil {
		f.ConSaldo = *b
	}
	p, err := h.Svc.Listar(c.Request.Context(), f)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaVentas{NextCursor: siguiente(p.Siguiente), Data: mapear(p.Items, aVentaResumen)})
}

func (h Ventas) Resumen(c *gin.Context) {
	r, err := h.Svc.Resumen(c.Request.Context(), queryFecha(c, "desde"), queryFecha(c, "hasta"))
	responder(c, http.StatusOK, r, err, func(x domain.Resumen) openapi.VentasResumen {
		return openapi.VentasResumen{CantidadVentas: x.CantidadVentas, Ingresos: dinero(x.Ingresos), TicketPromedio: dinero(x.TicketPromedio),
			ProductosVendidos: cantidad(x.ProductosVendidos), Devoluciones: dinero(x.Devoluciones), VentasNetas: dinero(x.VentasNetas),
			Anuladas: entero(x.Anuladas)}
	})
}

func (h Ventas) Crear(c *gin.Context) {
	var req openapi.VentaCrear
	if !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := ventaCmd(k, req)
	if k.fallo(c) {
		return
	}
	v, existente, err := h.Svc.Registrar(c.Request.Context(), cmd)
	responder(c, estadoCreacion(existente), v, err, aVenta)
}

// ventaCmd: VentaCrear del contrato → comando del caso de uso (online y sync).
func ventaCmd(k *conv, req openapi.VentaCrear) app.RegistrarVenta {
	cmd := app.RegistrarVenta{ID: req.Id, TipoComprobante: domain.TipoComprobante(req.TipoComprobante), SerieID: req.SerieId,
		Numero: req.Numero, TurnoID: req.TurnoCajaId, ClienteID: req.ClienteId, VendedorID: req.VendedorId,
		EsOffline: req.EsOffline != nil && *req.EsOffline, FechaEmision: req.FechaEmision, Observaciones: texto(req.Observaciones),
		TotalEsperado: k.dec("total_esperado", req.TotalEsperado)}
	if req.Origen != nil {
		cmd.Origen = string(*req.Origen)
	}
	if d := k.decP("descuento_global", req.DescuentoGlobal); d != nil {
		cmd.DescuentoGlobal = *d
	}
	if cl := req.Cliente; cl != nil {
		cmd.Cliente = &app.ClienteCmd{TipoDocumento: string(cl.TipoDocumento), NumeroDocumento: cl.NumeroDocumento, Nombre: cl.Nombre,
			Direccion: texto(cl.Direccion), Guardar: cl.Guardar == nil || *cl.Guardar}
	}
	for _, l := range req.Lineas {
		lc := app.LineaCmd{VarianteID: l.VarianteId, Descripcion: texto(l.Descripcion), Cantidad: k.dec("lineas.cantidad", l.Cantidad),
			PrecioUnitario: k.dec("lineas.precio_unitario", l.PrecioUnitario), UnidadMedida: texto(l.UnidadMedida)}
		if d := k.decP("lineas.descuento", l.Descuento); d != nil {
			lc.Descuento = *d
		}
		if l.AfectacionIgv != nil {
			lc.Afectacion = string(*l.AfectacionIgv)
		}
		cmd.Lineas = append(cmd.Lineas, lc)
	}
	for _, p := range req.Pagos {
		cmd.Pagos = append(cmd.Pagos, pagoCmd(k, p))
	}
	return cmd
}

func pagoCmd(k *conv, p openapi.PagoInput) app.PagoCmd {
	return app.PagoCmd{ID: p.Id, MetodoPagoID: p.MetodoPagoId, Monto: k.dec("pagos.monto", p.Monto),
		MontoRecibido: k.decP("pagos.monto_recibido", p.MontoRecibido), Referencia: texto(p.Referencia)}
}

func (h Ventas) Obtener(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		v, err := h.Svc.Obtener(c.Request.Context(), id)
		responder(c, http.StatusOK, v, err, aVenta)
	}
}

func (h Ventas) Abonar(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.PagoInput
	if !ok || !leer(c, &req) {
		return
	}
	k := &conv{}
	p := pagoCmd(k, req)
	if k.fallo(c) {
		return
	}
	v, err := h.Svc.Abonar(c.Request.Context(), id, p)
	responder(c, http.StatusCreated, v, err, aVenta)
}

func (h Ventas) Anular(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.AnularVentaRequest
	if !ok || !leer(c, &req) {
		return
	}
	v, err := h.Svc.Anular(c.Request.Context(), id, req.Motivo, texto(req.MotivoCodigo), req.Reembolsar == nil || *req.Reembolsar)
	responder(c, http.StatusOK, v, err, aVenta)
}

func (h Ventas) Devolver(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.DevolucionCrear
	if !ok || !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := devolucionCmd(k, req)
	if k.fallo(c) {
		return
	}
	d, existente, err := h.Svc.Devolver(c.Request.Context(), id, cmd)
	responder(c, estadoCreacion(existente), d, err, aDevolucion)
}

func devolucionCmd(k *conv, req openapi.DevolucionCrear) app.DevolucionCmd {
	cmd := app.DevolucionCmd{ID: req.Id, Tipo: string(req.Tipo), MotivoCodigo: texto(req.MotivoCodigo), Motivo: req.Motivo,
		ReintegraStock: req.ReintegraStock == nil || *req.ReintegraStock}
	for _, l := range req.Lineas {
		cmd.Lineas = append(cmd.Lineas, domain.LineaDevolucion{VentaDetalleID: l.VentaDetalleId,
			Cantidad: k.dec("lineas.cantidad", l.Cantidad), Monto: k.decP("lineas.monto", l.Monto)})
	}
	if r := req.Reembolso; r != nil {
		cmd.Reembolso = &app.ReembolsoCmd{MetodoPagoID: r.MetodoPagoId, Monto: k.dec("reembolso.monto", r.Monto)}
	}
	return cmd
}

// ---------------------------------------------------------------- Salida

// precio: 2 decimales si alcanzan ("389.00"), hasta 4 si no ("3.3333").
func precio(d shared.Decimal) string {
	if d.Round(2).Equal(d) {
		return d.StringFixed(2)
	}
	return d.Round(4).String()
}

func aVentaResumen(v domain.Venta) openapi.VentaResumen {
	r := openapi.VentaResumen{Id: v.ID, NumeroCompleto: v.NumeroCompleto(), TipoComprobante: openapi.TipoComprobante(v.TipoComprobante),
		FechaEmision: v.FechaEmision, Total: dinero(v.Total), SaldoPendiente: dineroP(&v.SaldoPendiente),
		Estado: openapi.EstadoVenta(v.Estado), EstadoPago: openapi.EstadoPago(v.EstadoPago), ComprobanteEstado: opcional(v.ComprobanteEstado),
		Usuario: v.Usuario, CantidadItems: v.CantidadItems, EsOffline: &v.EsOffline}
	if v.Cliente != nil {
		r.ClienteNombre = opcional(v.Cliente.Nombre)
	}
	return r
}

func aVenta(v domain.Venta) openapi.Venta {
	r := openapi.Venta{Id: v.ID, NumeroCompleto: v.NumeroCompleto(), TipoComprobante: openapi.TipoComprobante(v.TipoComprobante),
		Serie: opcional(v.Serie), Estado: openapi.EstadoVenta(v.Estado), EstadoPago: openapi.EstadoPago(v.EstadoPago),
		Origen: openapi.VentaOrigen(v.Origen), EsOffline: v.EsOffline, FechaEmision: v.FechaEmision, FechaNegocio: fechaOut(v.FechaNegocio),
		Sucursal: openapi.Referencia{Id: v.SucursalID, Nombre: v.Sucursal}, CajaId: v.CajaID, TurnoCajaId: v.TurnoCajaID,
		Usuario: openapi.Referencia{Id: v.UsuarioID, Nombre: v.Usuario}, Vendedor: refP(v.VendedorID, v.Vendedor), Moneda: v.Moneda,
		OpGravadas: dinero(v.OpGravadas), OpExoneradas: dinero(v.OpExoneradas), OpInafectas: dinero(v.OpInafectas),
		DescuentoItems: dinero(v.DescuentoItems), DescuentoGlobal: dinero(v.DescuentoGlobal), Igv: dinero(v.IGV), Icbper: dinero(v.ICBPER),
		Total: dinero(v.Total), TotalPagado: dinero(v.TotalPagado), Vuelto: dinero(v.Vuelto), SaldoPendiente: dinero(v.SaldoPendiente),
		AnuladaEn: v.AnuladaEn, MotivoAnulacion: opcional(v.MotivoAnulacion), Observaciones: opcional(v.Observaciones),
		Comprobante: aComprobante(v.Comprobante), Devoluciones: lista(mapear(v.Devoluciones, aDevolucion)),
		Lineas: lista(mapear(v.Lineas, func(l domain.Linea) openapi.LineaVenta {
			af := openapi.AfectacionIgv(l.Afectacion)
			return openapi.LineaVenta{Id: l.ID, Item: l.Item, VarianteId: l.VarianteID, ProductoId: l.ProductoID, Codigo: opcional(l.Codigo),
				Descripcion: l.Descripcion, UnidadMedida: l.UnidadMedida, Cantidad: cantidad(l.Cantidad), PrecioUnitario: precio(l.PrecioUnitario),
				Descuento: dinero(l.Descuento), AfectacionIgv: &af, ValorVenta: dinero(l.ValorVenta), Igv: dinero(l.IGV),
				Icbper: dineroP(&l.ICBPER), Total: dinero(l.Total), CantidadDevuelta: cantidadP(&l.CantidadDevuelta)}
		})),
		Pagos: lista(mapear(v.Pagos, func(p domain.Pago) openapi.Pago {
			return openapi.Pago{Id: p.ID, MetodoPagoId: p.MetodoPagoID, Metodo: p.Metodo, Tipo: openapi.TipoMetodoPago(p.TipoMetodo),
				Monto: dinero(p.Monto), MontoRecibido: dineroP(p.MontoRecibido), Vuelto: dinero(p.Vuelto), Referencia: opcional(p.Referencia),
				TurnoCajaId: p.TurnoCajaID, Fecha: p.Fecha}
		}))}
	if v.Serie != "" {
		r.Numero = entero(v.Numero)
	}
	if cl := v.Cliente; cl != nil {
		x := nuevo(&r.Cliente)
		tipo := openapi.TipoDocumentoIdentidad(cl.TipoDocumento)
		x.Id, x.Nombre, x.NumeroDocumento = cl.ID, &cl.Nombre, opcional(cl.NumeroDocumento)
		if cl.TipoDocumento != "" {
			x.TipoDocumento = &tipo
		}
	}
	return r
}

func aDevolucion(d domain.Devolucion) openapi.Devolucion {
	r := openapi.Devolucion{Id: d.ID, VentaId: d.VentaID, Tipo: openapi.DevolucionTipo(d.Tipo), MotivoCodigo: opcional(d.MotivoCodigo),
		Motivo: d.Motivo, ReintegraStock: d.ReintegraStock, Total: dinero(d.Total), MontoReembolsado: dinero(d.MontoReembolsado),
		Estado: openapi.DevolucionEstado(d.Estado), Fecha: d.Fecha, Comprobante: aComprobante(d.Comprobante)}
	r.Lineas = lista(r.Lineas)
	for _, l := range d.Lineas {
		x := agregar(&r.Lineas)
		x.VentaDetalleId, x.Cantidad = l.VentaDetalleID, cantidad(l.Cantidad)
		if l.Monto != nil {
			x.Monto = dinero(*l.Monto)
		} else {
			x.Monto = dinero(shared.Cero)
		}
	}
	return r
}

func aComprobante(c *domain.Comprobante) *openapi.ComprobanteResumen {
	if c == nil {
		return nil
	}
	return &openapi.ComprobanteResumen{Id: c.ID, TipoDocumento: openapi.ComprobanteResumenTipoDocumento(c.TipoDocumento), Serie: c.Serie,
		Numero: c.Numero, Estado: openapi.ComprobanteResumenEstado(c.Estado), SunatCodigo: opcional(c.SunatCodigo),
		SunatMensaje: opcional(c.SunatMensaje), Hash: opcional(c.Hash), PdfUrl: opcional(c.PDFURL), XmlUrl: opcional(c.XMLURL),
		CdrUrl: opcional(c.CDRURL)}
}
