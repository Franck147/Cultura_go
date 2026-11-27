package handlers

import (
	"net/http"

	"github.com/gin-gonic/gin"

	app "culturafit/backend/internal/application/cxp"
	domain "culturafit/backend/internal/domain/cxp"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

type CXP struct {
	Svc *app.Servicio
}

func (h CXP) Listar(c *gin.Context) {
	f := domain.Filtro{
		ProveedorID:  queryID(c, "proveedor_id"),
		SoloVencidas: queryBool(c, "solo_vencidas") != nil && *queryBool(c, "solo_vencidas"),
		Texto:        c.Query("q"),
		Limite:       queryEntero(c, "limit", 50),
		Cursor:       c.Query("cursor"),
	}
	if e := queryTexto(c, "estado"); e != nil {
		est := domain.Estado(*e)
		f.Estado = &est
	}
	pag, res, err := h.Svc.Listar(c.Request.Context(), f)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaCuentasPorPagar{
		Data:       mapear(pag.Items, aCuentaPorPagar),
		NextCursor: siguiente(pag.Siguiente),
		Resumen: openapi.ResumenCuentasPorPagar{
			TotalPendiente:   dinero(res.TotalPendiente),
			TotalVencido:     dinero(res.TotalVencido),
			TotalPagado:      dinero(res.TotalPagado),
			CantidadAbiertas: res.CantidadAbiertas,
		},
	})
}

func (h CXP) Crear(c *gin.Context) {
	var req openapi.CuentaPorPagarCrear
	if !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := app.CrearCmd{
		ProveedorID:         req.ProveedorId,
		CompraID:            req.CompraId,
		DocumentoReferencia: texto(req.DocumentoReferencia),
		Concepto:            req.Concepto,
		FechaVencimiento:    fechaP(req.FechaVencimiento),
		MontoTotal:          k.dec("monto_total", req.MontoTotal),
		Observaciones:       texto(req.Observaciones),
	}
	if req.FechaEmision != nil {
		cmd.FechaEmision = req.FechaEmision.Time
	}
	if k.fallo(c) {
		return
	}
	cxpItem, err := h.Svc.Crear(c.Request.Context(), cmd)
	responder(c, http.StatusCreated, cxpItem, err, aCuentaPorPagar)
}

func (h CXP) Obtener(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		item, err := h.Svc.Obtener(c.Request.Context(), id)
		responder(c, http.StatusOK, item, err, aCuentaPorPagar)
	}
}

func (h CXP) RegistrarPago(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.PagoCuentaPorPagarCrear
	if !ok || !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := app.RegistrarPagoCmd{
		MetodoPagoID:        req.MetodoPagoId,
		Monto:               k.dec("monto", req.Monto),
		Referencia:          texto(req.Referencia),
		Observacion:         texto(req.Observacion),
		RegistrarEgresoCaja: req.RegistrarEgresoCaja == nil || *req.RegistrarEgresoCaja,
	}
	if k.fallo(c) {
		return
	}
	item, err := h.Svc.RegistrarPago(c.Request.Context(), id, cmd)
	responder(c, http.StatusCreated, item, err, aCuentaPorPagar)
}

func (h CXP) Anular(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.MotivoRequest
	if !ok || !leer(c, &req) {
		return
	}
	item, err := h.Svc.Anular(c.Request.Context(), id, req.Motivo)
	responder(c, http.StatusOK, item, err, aCuentaPorPagar)
}

func aCuentaPorPagar(x domain.CuentaPorPagar) openapi.CuentaPorPagar {
	return openapi.CuentaPorPagar{
		Id:                  x.ID,
		SucursalId:          x.SucursalID,
		Sucursal:            x.SucursalNombre,
		Proveedor:           openapi.Referencia{Id: x.ProveedorID, Nombre: x.ProveedorNombre},
		CompraId:            x.CompraID,
		DocumentoReferencia: opcional(x.DocumentoReferencia),
		Concepto:            x.Concepto,
		FechaEmision:        fechaOut(x.FechaEmision),
		FechaVencimiento:    fechaOutP(x.FechaVencimiento),
		Moneda:              x.Moneda,
		MontoTotal:          dinero(x.MontoTotal),
		MontoPagado:         dinero(x.MontoPagado),
		SaldoPendiente:      dinero(x.SaldoPendiente),
		Estado:              openapi.EstadoCuentaPorPagar(x.Estado),
		Observaciones:       opcional(x.Observaciones),
		AnuladaEn:           x.AnuladaEn,
		MotivoAnulacion:     opcional(x.MotivoAnulacion),
		Pagos: mapear(x.Pagos, func(p domain.Pago) openapi.PagoCuentaPorPagar {
			return openapi.PagoCuentaPorPagar{
				Id:               p.ID,
				MetodoPagoId:     p.MetodoPagoID,
				Metodo:           p.MetodoNombre,
				MovimientoCajaId: p.MovimientoCajaID,
				Monto:            dinero(p.Monto),
				Referencia:       opcional(p.Referencia),
				Observacion:      opcional(p.Observacion),
				Usuario:          p.UsuarioNombre,
				Fecha:            p.Fecha,
			}
		}),
	}
}
