package handlers

import (
	"net/http"

	"github.com/gin-gonic/gin"

	app "culturafit/backend/internal/application/dashboard"
	"culturafit/backend/internal/presentation/http/openapi"
)

// Dashboard: widgets de Inicio de la sucursal activa.
type Dashboard struct {
	Svc *app.Servicio
}

func (h Dashboard) Obtener(c *gin.Context) {
	r, err := h.Svc.Obtener(c.Request.Context(), queryFecha(c, "fecha"))
	responder(c, http.StatusOK, r, err, func(x app.Resultado) openapi.Dashboard {
		d := openapi.Dashboard{Fecha: fechaOut(x.Fecha), SucursalId: x.SucursalID, Consolidado: x.Consolidado,
			TotalVendido: dinero(x.Ventas.TotalVendido), CantidadVentas: x.Ventas.CantidadVentas,
			TicketPromedio: dinero(x.Ventas.TicketPromedio), SinStock: x.SinStock,
			ClientesNuevos: x.ClientesNuevos, ReponerPronto: lista(mapear(x.ReponerPronto, aReposicion))}
		d.ResumenMes.Ingresos = dinero(x.ResumenMes.Ingresos)
		d.ResumenMes.GastosOperativos = dinero(x.ResumenMes.GastosOperativos)
		d.ResumenMes.Descuentos = dinero(x.ResumenMes.Descuentos)
		d.ResumenMes.Utilidad = dinero(x.ResumenMes.Utilidad)
		d.ResumenMes.ClientesActivos = x.ResumenMes.ClientesActivos
		if x.Jornada != nil {
			j := aJornada(*x.Jornada)
			d.Jornada = &j
		}
		d.CobrosPorMetodo = lista(d.CobrosPorMetodo)
		for _, c := range x.Cobros {
			v := agregar(&d.CobrosPorMetodo)
			v.Metodo, v.Tipo, v.Total, v.Operaciones = c.Metodo, openapi.TipoMetodoPago(c.Tipo), dinero(c.Total), c.Operaciones
		}
		d.Tendencia = lista(d.Tendencia)
		for _, p := range x.Tendencia {
			v := agregar(&d.Tendencia)
			v.Fecha, v.Total = fechaOut(p.Fecha), dinero(p.Total)
		}
		d.TendenciaMensual = lista(d.TendenciaMensual)
		for _, p := range x.TendenciaMensual {
			v := agregar(&d.TendenciaMensual)
			v.Mes, v.Etiqueta, v.Total = p.Mes, p.Etiqueta, dinero(p.Total)
		}
		d.TopProductos = lista(d.TopProductos)
		for _, t := range x.TopProductos {
			v := agregar(&d.TopProductos)
			v.VarianteId, v.Descripcion, v.Cantidad, v.Total = t.VarianteID, t.Descripcion, cantidad(t.Cantidad), dinero(t.Total)
		}
		return d
	})
}
