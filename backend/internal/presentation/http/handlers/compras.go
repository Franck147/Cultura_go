package handlers

import (
	"net/http"

	"github.com/gin-gonic/gin"

	app "culturafit/backend/internal/application/inventario"
	domain "culturafit/backend/internal/domain/inventario"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

type Compras struct {
	Svc *app.Servicio
}

func (h Compras) Listar(c *gin.Context) {
	p, err := h.Svc.Compras(c.Request.Context(), domain.FiltroDocumentos{ProveedorID: queryID(c, "proveedor_id"),
		Desde: queryFecha(c, "desde"), Hasta: queryFecha(c, "hasta"), Limite: queryEntero(c, "limit", 50), Cursor: c.Query("cursor")})
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaCompras{Data: mapear(p.Items, aCompra), NextCursor: siguiente(p.Siguiente)})
}

func (h Compras) Crear(c *gin.Context) {
	var req openapi.CompraCrear
	if !leer(c, &req) {
		return
	}
	k := &conv{}
	compra := domain.Compra{
		ProveedorID: req.ProveedorId, TipoDocumento: string(req.TipoDocumento), Serie: texto(req.Serie), Numero: texto(req.Numero),
		FechaEmision: req.FechaEmision.Time, FechaVencimiento: fechaP(req.FechaVencimiento), Moneda: "PEN",
		CondicionPago: "CONTADO", Origen: "MANUAL", ArchivoURL: texto(req.ArchivoUrl), Observaciones: texto(req.Observaciones),
	}
	if req.Id != nil {
		compra.ID = *req.Id
	}
	if req.Moneda != nil {
		compra.Moneda = string(*req.Moneda)
	}
	if req.CondicionPago != nil {
		compra.CondicionPago = string(*req.CondicionPago)
	}
	if req.Origen != nil {
		compra.Origen = string(*req.Origen)
	}
	if req.DatosOcr != nil {
		compra.DatosOCR = *req.DatosOcr
	}
	if tc := k.decP("tipo_cambio", req.TipoCambio); tc != nil {
		compra.TipoCambio = *tc
	}
	if oc := k.decP("otros_cargos", req.OtrosCargos); oc != nil {
		compra.OtrosCargos = *oc
	}
	for _, d := range req.Detalles {
		dc := domain.DetalleCompra{VarianteID: d.VarianteId, Cantidad: k.dec("detalles.cantidad", d.Cantidad),
			CostoUnitario: k.dec("detalles.costo_unitario", d.CostoUnitario), CodigoLote: texto(d.CodigoLote),
			FechaVencimiento: fechaP(d.FechaVencimiento), ActualizarCosto: d.ActualizarCosto == nil || *d.ActualizarCosto,
			PrecioVentaSugerido: k.decP("detalles.precio_venta_sugerido", d.PrecioVentaSugerido)}
		if desc := k.decP("detalles.descuento", d.Descuento); desc != nil {
			dc.Descuento = *desc
		}
		compra.Detalles = append(compra.Detalles, dc)
	}
	if k.fallo(c) {
		return
	}
	r, existente, err := h.Svc.CrearCompra(c.Request.Context(), app.CompraCmd{
		Compra:                compra,
		Registrar:             req.Registrar == nil || *req.Registrar,
		GenerarCuentaPorPagar: req.GenerarCuentaPorPagar,
	})
	responder(c, estadoCreacion(existente), r, err, aCompra)
}

func (h Compras) Obtener(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		r, err := h.Svc.Compra(c.Request.Context(), id)
		responder(c, http.StatusOK, r, err, aCompra)
	}
}

func (h Compras) Registrar(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		r, err := h.Svc.RegistrarCompra(c.Request.Context(), id)
		responder(c, http.StatusOK, r, err, aCompra)
	}
}

func (h Compras) Anular(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.MotivoRequest
	if !ok || !leer(c, &req) {
		return
	}
	r, err := h.Svc.AnularCompra(c.Request.Context(), id, req.Motivo)
	responder(c, http.StatusOK, r, err, aCompra)
}

func aCompra(x domain.Compra) openapi.Compra {
	condicion := openapi.CompraCondicionPago(x.CondicionPago)
	origen := openapi.CompraOrigen(x.Origen)
	return openapi.Compra{Id: x.ID, SucursalId: x.SucursalID, Proveedor: refP(x.ProveedorID, x.Proveedor),
		TipoDocumento: openapi.CompraTipoDocumento(x.TipoDocumento), Serie: opcional(x.Serie), Numero: opcional(x.Numero),
		FechaEmision: fechaOut(x.FechaEmision), FechaVencimiento: fechaOutP(x.FechaVencimiento), Moneda: x.Moneda,
		TipoCambio: decimalP(&x.TipoCambio), CondicionPago: &condicion, Subtotal: dinero(x.Subtotal),
		OtrosCargos: dineroP(&x.OtrosCargos), Total: dinero(x.Total), MontoPagado: dineroP(&x.MontoPagado),
		Estado: openapi.CompraEstado(x.Estado), Origen: &origen, ArchivoUrl: opcional(x.ArchivoURL),
		Observaciones: opcional(x.Observaciones), RegistradaEn: x.RegistradaEn,
		Detalles: mapear(x.Detalles, func(d domain.DetalleCompra) openapi.CompraDetalle {
			return openapi.CompraDetalle{Id: d.ID, Item: d.Item, VarianteId: d.VarianteID, Descripcion: d.Descripcion,
				Cantidad: cantidad(d.Cantidad), CostoUnitario: decimalTxt(d.CostoUnitario), Descuento: dineroP(&d.Descuento),
				Subtotal: dinero(d.Subtotal), Total: dinero(d.Total), Lote: opcional(d.CodigoLote),
				FechaVencimiento: fechaOutP(d.FechaVencimiento)}
		})}
}
