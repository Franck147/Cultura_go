package handlers

import (
	"net/http"

	"github.com/gin-gonic/gin"

	app "culturafit/backend/internal/application/cotizaciones"
	ventasapp "culturafit/backend/internal/application/ventas"
	domain "culturafit/backend/internal/domain/cotizaciones"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

type Cotizaciones struct {
	Svc *app.Servicio
}

func (h Cotizaciones) Listar(c *gin.Context) {
	f := domain.Filtro{
		Desde:  queryFecha(c, "desde"),
		Hasta:  queryFecha(c, "hasta"),
		Texto:  c.Query("q"),
		Limite: queryEntero(c, "limit", 50),
		Cursor: c.Query("cursor"),
	}
	if e := queryTexto(c, "estado"); e != nil {
		est := domain.Estado(*e)
		f.Estado = &est
	}
	p, err := h.Svc.Listar(c.Request.Context(), f)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaCotizaciones{
		Data:       mapear(p.Items, aCotizacionResumen),
		NextCursor: siguiente(p.Siguiente),
	})
}

func (h Cotizaciones) Obtener(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		cot, err := h.Svc.Obtener(c.Request.Context(), id)
		responder(c, http.StatusOK, cot, err, aCotizacion)
	}
}

func (h Cotizaciones) Crear(c *gin.Context) {
	var req openapi.CotizacionGuardar
	if !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := cotizacionCmd(k, req)
	if k.fallo(c) {
		return
	}
	cot, err := h.Svc.Crear(c.Request.Context(), cmd)
	responder(c, http.StatusCreated, cot, err, aCotizacion)
}

func (h Cotizaciones) Actualizar(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.CotizacionGuardar
	if !ok || !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := cotizacionCmd(k, req)
	if k.fallo(c) {
		return
	}
	cot, err := h.Svc.Actualizar(c.Request.Context(), id, cmd)
	responder(c, http.StatusOK, cot, err, aCotizacion)
}

func (h Cotizaciones) ConvertirAVenta(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.ConvertirCotizacionRequest
	if !ok || !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := app.ConvertirCmd{
		SerieID:       req.SerieId,
		TurnoCajaID:   req.TurnoCajaId,
		Observaciones: texto(req.Observaciones),
	}
	if req.Pagos != nil {
		for _, p := range *req.Pagos {
			cmd.Pagos = append(cmd.Pagos, pagoCmd(k, p))
		}
	}
	if k.fallo(c) {
		return
	}
	v, err := h.Svc.ConvertirAVenta(c.Request.Context(), id, cmd)
	responder(c, http.StatusCreated, v, err, aVenta)
}

func cotizacionCmd(k *conv, req openapi.CotizacionGuardar) app.GuardarCmd {
	cmd := app.GuardarCmd{
		ClienteID:        req.ClienteId,
		ClienteTelefono:  texto(req.ClienteTelefono),
		VendedorID:       req.VendedorId,
		FechaVencimiento: fechaP(req.FechaVencimiento),
		Observaciones:    texto(req.Observaciones),
		Terminos:         texto(req.Terminos),
	}
	if req.Estado != nil {
		est := domain.Estado(*req.Estado)
		cmd.Estado = &est
	}
	if d := k.decP("descuento_global", req.DescuentoGlobal); d != nil {
		cmd.DescuentoGlobal = *d
	}
	if cl := req.Cliente; cl != nil {
		cmd.Cliente = &ventasapp.ClienteCmd{
			TipoDocumento:   string(cl.TipoDocumento),
			NumeroDocumento: cl.NumeroDocumento,
			Nombre:          cl.Nombre,
			Direccion:       texto(cl.Direccion),
			Guardar:         cl.Guardar == nil || *cl.Guardar,
		}
	}
	for _, l := range req.Lineas {
		lc := app.LineaCmd{
			VarianteID:     l.VarianteId,
			Descripcion:    texto(l.Descripcion),
			UnidadMedida:   texto(l.UnidadMedida),
			Cantidad:       k.dec("lineas.cantidad", l.Cantidad),
			PrecioUnitario: k.dec("lineas.precio_unitario", l.PrecioUnitario),
		}
		if d := k.decP("lineas.descuento", l.Descuento); d != nil {
			lc.Descuento = *d
		}
		cmd.Lineas = append(cmd.Lineas, lc)
	}
	return cmd
}

func aCotizacionResumen(x domain.Resumen) openapi.CotizacionResumen {
	return openapi.CotizacionResumen{
		Id:               x.ID,
		Numero:           x.Numero,
		Estado:           openapi.EstadoCotizacion(x.Estado),
		FechaEmision:     x.FechaEmision,
		FechaVencimiento: fechaOutP(x.FechaVencimiento),
		SucursalId:       x.SucursalID,
		Sucursal:         x.SucursalNombre,
		Usuario:          x.UsuarioNombre,
		ClienteNombre:    opcional(x.ClienteNombre),
		ClienteTelefono:  opcional(x.ClienteTelefono),
		Total:            dinero(x.Total),
		VentaId:          x.VentaID,
	}
}

func aCotizacion(x domain.Cotizacion) openapi.Cotizacion {
	out := openapi.Cotizacion{
		Id:               x.ID,
		Numero:           x.Numero,
		Estado:           openapi.EstadoCotizacion(x.Estado),
		FechaEmision:     x.FechaEmision,
		FechaVencimiento: fechaOutP(x.FechaVencimiento),
		Sucursal:         openapi.Referencia{Id: x.SucursalID, Nombre: x.SucursalNombre},
		Usuario:          openapi.Referencia{Id: x.UsuarioID, Nombre: x.UsuarioNombre},
		Moneda:           x.Moneda,
		Subtotal:         dinero(x.Subtotal),
		DescuentoItems:   dinero(x.DescuentoItems),
		DescuentoGlobal:  dinero(x.DescuentoGlobal),
		Total:            dinero(x.Total),
		VentaId:          x.VentaID,
		Observaciones:    opcional(x.Observaciones),
		Terminos:         opcional(x.Terminos),
		Lineas: mapear(x.Lineas, func(l domain.Linea) openapi.LineaCotizacion {
			return openapi.LineaCotizacion{
				Id:             l.ID,
				Item:           l.Item,
				VarianteId:     l.VarianteID,
				Codigo:         opcional(l.Codigo),
				Descripcion:    l.Descripcion,
				UnidadMedida:   l.UnidadMedida,
				Cantidad:       cantidad(l.Cantidad),
				PrecioUnitario: decimalTxt(l.PrecioUnitario),
				Descuento:      dinero(l.Descuento),
				Total:          dinero(l.Total),
			}
		}),
	}
	if x.Cliente != nil {
		td := openapi.TipoDocumentoIdentidad(x.Cliente.TipoDocumento)
		out.Cliente = &openapi.ClienteCotizacion{
			Id:              x.Cliente.ID,
			TipoDocumento:   &td,
			NumeroDocumento: opcional(x.Cliente.NumeroDocumento),
			Nombre:          opcional(x.Cliente.Nombre),
			Telefono:        opcional(x.Cliente.Telefono),
		}
	}
	return out
}
