package handlers

import (
	"net/http"

	"github.com/gin-gonic/gin"

	"culturafit/backend/internal/application/contexto"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

type Contexto struct {
	Svc *contexto.Servicio
}

func (h Contexto) Empresa(c *gin.Context) {
	e, err := h.Svc.Empresa(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	k := e.Configuracion
	icbper := k.ICBPERMonto.StringFixed(2)
	dias := k.DiasAlertaVencimiento
	c.JSON(http.StatusOK, openapi.Empresa{
		Id: e.ID, Ruc: opcional(e.RUC), RazonSocial: e.RazonSocial, NombreComercial: e.NombreComercial,
		Rubro: opcional(e.Rubro), Descripcion: opcional(e.Descripcion), LogoUrl: opcional(e.LogoURL),
		Moneda: e.Moneda, SimboloMoneda: e.SimboloMoneda, Whatsapp: opcional(e.Whatsapp), Email: opcional(e.Email),
		SitioWeb: opcional(e.SitioWeb), DireccionFiscal: opcional(e.DireccionFiscal), TotalSucursales: e.TotalSucursales,
		Configuracion: openapi.Configuracion{
			ModoOperacion:          openapi.ConfiguracionModoOperacion(k.ModoOperacion),
			RequiereCajaAbierta:    k.RequiereCajaAbierta,
			PermitirStockNegativo:  k.PermitirStockNegativo,
			TipoComprobanteDefecto: openapi.TipoComprobante(k.TipoComprobanteDefecto),
			UsarNombreCorto:        k.UsarNombreCorto,
			UsarVariantes:          k.UsarVariantes,
			FacturadorHabilitado:   k.FacturadorHabilitado,
			IgvPorcentaje:          k.IGVPorcentaje.StringFixed(2),
			IcbperMonto:            &icbper,
			MontoBoletaIdentificar: k.MontoBoletaIdentificar.StringFixed(2),
			DiasAlertaVencimiento:  &dias,
			TicketNotaPie:          opcional(k.TicketNotaPie),
			TicketMostrarTerminos:  &k.TicketMostrarTerminos,
			TicketTerminos:         opcional(k.TicketTerminos),
		},
		CuentasCobro: mapear(e.CuentasCobro, func(k contexto.CuentaCobro) openapi.CuentaCobro {
			return openapi.CuentaCobro{
				Id: k.ID, Tipo: openapi.CuentaCobroTipo(k.Tipo), Entidad: k.Entidad, Titular: k.Titular,
				NumeroCuenta: opcional(k.NumeroCuenta), Cci: opcional(k.CCI), Telefono: opcional(k.Telefono), QrUrl: opcional(k.QRURL),
			}
		}),
	})
}

func (h Contexto) Sucursales(c *gin.Context) {
	ss, err := h.Svc.Sucursales(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(ss, aSucursal)})
}

func (h Contexto) MetodosPago(c *gin.Context) {
	ms, err := h.Svc.MetodosPago(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(ms, func(m contexto.MetodoPago) openapi.MetodoPago {
		orden := m.Orden
		return openapi.MetodoPago{
			Id: m.ID, Codigo: m.Codigo, Nombre: m.Nombre, Tipo: openapi.TipoMetodoPago(m.Tipo),
			RequiereReferencia: m.RequiereReferencia, PermiteVuelto: m.PermiteVuelto, Habilitado: m.Habilitado, Orden: &orden,
		}
	})})
}

func (h Contexto) Series(c *gin.Context) {
	ss, err := h.Svc.Series(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(ss, aSerie)})
}

func (h Contexto) RegistrarDispositivo(c *gin.Context) {
	var req openapi.DispositivoRegistro
	if !leer(c, &req) {
		return
	}
	d, err := h.Svc.RegistrarDispositivo(c.Request.Context(), contexto.Dispositivo{
		Identificador: req.Identificador, Nombre: req.Nombre, Plataforma: string(req.Plataforma),
		VersionApp: texto(req.VersionApp), CajaID: req.CajaId,
	})
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aDispositivo(d))
}

func aSerie(s contexto.Serie) openapi.Serie {
	return openapi.Serie{
		Id: s.ID, TipoComprobante: openapi.SerieTipoComprobante(s.TipoComprobante), Serie: s.Serie,
		CorrelativoActual: s.CorrelativoActual, CajaId: s.CajaID, Activo: s.Activo,
	}
}

func aDispositivo(d contexto.Dispositivo) openapi.Dispositivo {
	return openapi.Dispositivo{
		Id: d.ID, Nombre: d.Nombre, Plataforma: d.Plataforma, SucursalId: d.SucursalID, CajaId: d.CajaID,
		Series: mapear(d.Series, aSerie),
	}
}
