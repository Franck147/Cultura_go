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

// Ventas: POS e historial.
type Ventas struct {
	Svc *app.Servicio
}

func (h Ventas) Listar(c *gin.Context) {
	f := domain.FiltroVentas{Desde: queryFecha(c, "desde"), Hasta: queryFecha(c, "hasta"), ClienteID: queryID(c, "cliente_id"),
		UsuarioID: queryID(c, "usuario_id"), TurnoID: queryID(c, "turno_id"), Texto: c.Query("q"), Limite: queryEntero(c, "limit", 50), Cursor: c.Query("cursor")}
	if e := queryTexto(c, "estado"); e != nil {
		estado := domain.Estado(*e)
		f.Estado = &estado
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

func (h Ventas) ComprasCliente(c *gin.Context) {
	id, ok := paramID(c, "id")
	if !ok {
		return
	}
	p, err := h.Svc.ComprasCliente(c.Request.Context(), id, queryEntero(c, "limit", 50), c.Query("cursor"))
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
	cmd := app.RegistrarVenta{ID: req.Id, SerieID: req.SerieId,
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

func (h Ventas) EnlacePublico(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		token, err := h.Svc.EnlacePublico(c.Request.Context(), id)
		if err != nil {
			respuesta.Error(c, err)
			return
		}
		c.JSON(http.StatusOK, gin.H{"token": token})
	}
}

// TicketPublico lo abre el cliente desde el enlace de WhatsApp, sin sesión.
func (h Ventas) TicketPublico(c *gin.Context) {
	v, e, err := h.Svc.TicketPublico(c.Request.Context(), c.Param("token"))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.Header("Cache-Control", "private, no-store")
	c.Header("X-Robots-Tag", "noindex")
	c.JSON(http.StatusOK, gin.H{"venta": aVenta(v), "empresa": aEmpresa(e)})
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
	v, err := h.Svc.Anular(c.Request.Context(), id, req.Motivo, req.Reembolsar == nil || *req.Reembolsar)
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
	cmd := app.DevolucionCmd{ID: req.Id, Tipo: string(req.Tipo), Motivo: req.Motivo,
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
	r := openapi.VentaResumen{Id: v.ID, NumeroCompleto: v.NumeroCompleto(),
		FechaEmision: v.FechaEmision, Total: dinero(v.Total), SaldoPendiente: dineroP(&v.SaldoPendiente),
		Estado: openapi.EstadoVenta(v.Estado), EstadoPago: openapi.EstadoPago(v.EstadoPago),
		Usuario: v.Usuario, CantidadItems: v.CantidadItems, EsOffline: &v.EsOffline,
		SucursalId: &v.SucursalID, Sucursal: opcional(v.Sucursal)}
	if v.Cliente != nil {
		r.ClienteNombre = opcional(v.Cliente.Nombre)
	}
	return r
}

func aVenta(v domain.Venta) openapi.Venta {
	r := openapi.Venta{Id: v.ID, NumeroCompleto: v.NumeroCompleto(),
		Serie: opcional(v.Serie), Estado: openapi.EstadoVenta(v.Estado), EstadoPago: openapi.EstadoPago(v.EstadoPago),
		Origen: openapi.VentaOrigen(v.Origen), EsOffline: v.EsOffline, FechaEmision: v.FechaEmision, FechaNegocio: fechaOut(v.FechaNegocio),
		Sucursal: openapi.SucursalTicket{
			Id: v.SucursalID, Nombre: v.Sucursal, Direccion: opcional(v.SucursalDireccion), Localidad: opcional(v.SucursalLocalidad),
			Telefono: opcional(v.SucursalTelefono), Email: opcional(v.SucursalEmail),
		}, CajaId: v.CajaID, TurnoCajaId: v.TurnoCajaID,
		Usuario: openapi.Referencia{Id: v.UsuarioID, Nombre: v.Usuario}, Vendedor: refP(v.VendedorID, v.Vendedor), Moneda: v.Moneda,
		Subtotal: dinero(v.Subtotal), DescuentoItems: dinero(v.DescuentoItems), DescuentoGlobal: dinero(v.DescuentoGlobal),
		Total: dinero(v.Total), TotalPagado: dinero(v.TotalPagado), Vuelto: dinero(v.Vuelto), SaldoPendiente: dinero(v.SaldoPendiente),
		AnuladaEn: v.AnuladaEn, MotivoAnulacion: opcional(v.MotivoAnulacion), Observaciones: opcional(v.Observaciones),
		Devoluciones: lista(mapear(v.Devoluciones, aDevolucion)),
		Lineas: lista(mapear(v.Lineas, func(l domain.Linea) openapi.LineaVenta {
			return openapi.LineaVenta{Id: l.ID, Item: l.Item, VarianteId: l.VarianteID, ProductoId: l.ProductoID, Codigo: opcional(l.Codigo),
				Descripcion: l.Descripcion, UnidadMedida: l.UnidadMedida, Cantidad: cantidad(l.Cantidad), PrecioUnitario: precio(l.PrecioUnitario),
				Descuento: dinero(l.Descuento), Total: dinero(l.Total), CantidadDevuelta: cantidadP(&l.CantidadDevuelta)}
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
		x.Id, x.Nombre, x.NumeroDocumento, x.Telefono = cl.ID, &cl.Nombre, opcional(cl.NumeroDocumento), opcional(cl.Telefono)
		if cl.TipoDocumento != "" {
			x.TipoDocumento = &tipo
		}
	}
	return r
}

func aDevolucion(d domain.Devolucion) openapi.Devolucion {
	r := openapi.Devolucion{Id: d.ID, VentaId: d.VentaID, Tipo: openapi.DevolucionTipo(d.Tipo),
		Motivo: d.Motivo, ReintegraStock: d.ReintegraStock, Total: dinero(d.Total), MontoReembolsado: dinero(d.MontoReembolsado),
		Estado: openapi.DevolucionEstado(d.Estado), Fecha: d.Fecha}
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
