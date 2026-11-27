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

func aEmpresa(e contexto.Empresa) openapi.Empresa {
	k := e.Configuracion
	dias := k.DiasAlertaVencimiento
	return openapi.Empresa{
		Id: e.ID, Ruc: opcional(e.RUC), RazonSocial: e.RazonSocial, NombreComercial: e.NombreComercial,
		Rubro: opcional(e.Rubro), Descripcion: opcional(e.Descripcion), LogoUrl: opcional(e.LogoURL),
		Moneda: e.Moneda, SimboloMoneda: e.SimboloMoneda, Whatsapp: opcional(e.Whatsapp), Email: opcional(e.Email),
		SitioWeb: opcional(e.SitioWeb), DireccionFiscal: opcional(e.DireccionFiscal), Ubigeo: opcional(e.Ubigeo),
		TotalSucursales: e.TotalSucursales,
		Configuracion:   aConfiguracion(k, dias),
		CuentasCobro:    mapear(e.CuentasCobro, aCuentaCobro),
	}
}

func aConfiguracion(k contexto.Configuracion, dias int) openapi.Configuracion {
	return openapi.Configuracion{
		ModoOperacion:         openapi.ConfiguracionModoOperacion(k.ModoOperacion),
		RequiereCajaAbierta:   k.RequiereCajaAbierta,
		PermitirStockNegativo: k.PermitirStockNegativo,
		UsarNombreCorto:       k.UsarNombreCorto,
		UsarVariantes:         k.UsarVariantes,
		DiasAlertaVencimiento: &dias,
		TicketNotaPie:         opcional(k.TicketNotaPie),
		TicketMostrarTerminos: &k.TicketMostrarTerminos,
		TicketTerminos:        opcional(k.TicketTerminos),
	}
}

func aCuentaCobro(k contexto.CuentaCobro) openapi.CuentaCobro {
	r := openapi.CuentaCobro{
		Id: k.ID, Tipo: openapi.CuentaCobroTipo(k.Tipo), Entidad: k.Entidad, Titular: k.Titular,
		NumeroCuenta: opcional(k.NumeroCuenta), Cci: opcional(k.CCI), Telefono: opcional(k.Telefono), QrUrl: opcional(k.QRURL),
		MostrarEnTickets: &k.MostrarEnTickets, Orden: &k.Orden, Activo: &k.Activo,
	}
	if k.Moneda != "" {
		r.Moneda = &k.Moneda
	}
	return r
}

func aMetodoPago(m contexto.MetodoPago) openapi.MetodoPago {
	orden := m.Orden
	com := dinero(m.ComisionPorcentaje)
	return openapi.MetodoPago{
		Id: m.ID, Codigo: m.Codigo, Nombre: m.Nombre, Tipo: openapi.TipoMetodoPago(m.Tipo),
		RequiereReferencia: m.RequiereReferencia, PermiteVuelto: m.PermiteVuelto,
		CuentaCobroId: m.CuentaCobroID, ComisionPorcentaje: &com,
		EsSistema: &m.EsSistema, Activo: &m.Activo,
		Habilitado: m.Habilitado, Orden: &orden,
	}
}

func (h Contexto) Empresa(c *gin.Context) {
	e, err := h.Svc.Empresa(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aEmpresa(e))
}

func (h Contexto) Sucursales(c *gin.Context) {
	todas := queryBool(c, "todas")
	ss, err := h.Svc.SucursalesLista(c.Request.Context(), todas != nil && *todas)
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
	c.JSON(http.StatusOK, gin.H{"data": mapear(ms, aMetodoPago)})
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
		Id: s.ID, Serie: s.Serie, CorrelativoActual: s.CorrelativoActual, CajaId: s.CajaID, Activo: s.Activo,
	}
}

func aDispositivo(d contexto.Dispositivo) openapi.Dispositivo {
	return openapi.Dispositivo{
		Id: d.ID, Nombre: d.Nombre, Plataforma: d.Plataforma, SucursalId: d.SucursalID, CajaId: d.CajaID,
		Series: mapear(d.Series, aSerie),
	}
}
