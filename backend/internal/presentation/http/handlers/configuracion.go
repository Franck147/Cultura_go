package handlers

import (
	"io"
	"net/http"
	"regexp"
	"strings"

	"github.com/gin-gonic/gin"

	"culturafit/backend/internal/application/contexto"
	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

func (h Contexto) ActualizarEmpresa(c *gin.Context) {
	var req openapi.EmpresaActualizar
	if !leer(c, &req) {
		return
	}
	var email *string
	if req.Email != nil {
		s := string(*req.Email)
		email = &s
	}
	e, err := h.Svc.ActualizarEmpresa(c.Request.Context(), contexto.ActualizarEmpresaCmd{
		RUC:             req.Ruc,
		RazonSocial:     req.RazonSocial,
		NombreComercial: req.NombreComercial,
		Rubro:           req.Rubro,
		Descripcion:     req.Descripcion,
		LogoURL:         req.LogoUrl,
		Whatsapp:        req.Whatsapp,
		Email:           email,
		SitioWeb:        req.SitioWeb,
		DireccionFiscal: req.DireccionFiscal,
		Ubigeo:          req.Ubigeo,
	})
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aEmpresa(e))
}

func (h Contexto) SubirLogoEmpresa(c *gin.Context) {
	fh, err := c.FormFile("archivo")
	if err != nil {
		respuesta.Error(c, shared.Validacion("Debe adjuntar el archivo del logo", shared.ErrorCampo{Campo: "archivo", Mensaje: "requerido"}))
		return
	}
	if fh.Size > 5<<20 {
		respuesta.Error(c, shared.ArchivoMuyGrande("La imagen supera el límite de 5 MB"))
		return
	}
	f, err := fh.Open()
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	defer f.Close()
	datos, err := io.ReadAll(io.LimitReader(f, 5<<20+1))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	if len(datos) > 5<<20 {
		respuesta.Error(c, shared.ArchivoMuyGrande("La imagen supera el límite de 5 MB"))
		return
	}
	e, err := h.Svc.SubirLogo(c.Request.Context(), datos)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aEmpresa(e))
}

func (h Contexto) ActualizarConfiguracion(c *gin.Context) {
	var req openapi.ConfiguracionActualizar
	if !leer(c, &req) {
		return
	}
	var modo *string
	if req.ModoOperacion != nil {
		s := string(*req.ModoOperacion)
		modo = &s
	}
	cfg, err := h.Svc.ActualizarConfiguracion(c.Request.Context(), contexto.ActualizarConfiguracionCmd{
		ModoOperacion:         modo,
		RequiereCajaAbierta:   req.RequiereCajaAbierta,
		PermitirStockNegativo: req.PermitirStockNegativo,
		UsarNombreCorto:       req.UsarNombreCorto,
		UsarVariantes:         req.UsarVariantes,
		DiasAlertaVencimiento: req.DiasAlertaVencimiento,
		TicketNotaPie:         req.TicketNotaPie,
		TicketMostrarTerminos: req.TicketMostrarTerminos,
		TicketTerminos:        req.TicketTerminos,
	})
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aConfiguracion(cfg, cfg.DiasAlertaVencimiento))
}

func (h Contexto) ListarIntegraciones(c *gin.Context) {
	list, err := h.Svc.ListarIntegraciones(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(list, aIntegracion)})
}

func (h Contexto) GuardarIntegracion(c *gin.Context) {
	var req openapi.IntegracionGuardar
	if !leer(c, &req) {
		return
	}
	var cfgMap map[string]any
	if req.Configuracion != nil {
		cfgMap = *req.Configuracion
	}
	var credMap map[string]string
	if req.Credenciales != nil {
		credMap = *req.Credenciales
	}
	it, err := h.Svc.GuardarIntegracion(c.Request.Context(), c.Param("proveedor"), req.Activo, cfgMap, credMap)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aIntegracion(it))
}

func (h Contexto) ListarCuentasCobro(c *gin.Context) {
	list, err := h.Svc.ListarCuentasCobro(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(list, aCuentaCobro)})
}

func (h Contexto) CrearCuentaCobro(c *gin.Context) {
	var req openapi.CuentaCobroInput
	if !leer(c, &req) {
		return
	}
	mostrar := true
	if req.MostrarEnTickets != nil {
		mostrar = *req.MostrarEnTickets
	}
	activo := true
	if req.Activo != nil {
		activo = *req.Activo
	}
	orden := 0
	if req.Orden != nil {
		orden = *req.Orden
	}
	out, err := h.Svc.CrearCuentaCobro(c.Request.Context(), contexto.CuentaCobroCmd{
		Tipo: string(req.Tipo), Entidad: req.Entidad, Titular: req.Titular,
		NumeroCuenta: texto(req.NumeroCuenta), CCI: texto(req.Cci),
		Telefono: texto(req.Telefono), QRURL: texto(req.QrUrl),
		MostrarEnTickets: mostrar, Orden: orden, Activo: activo,
	})
	responder(c, http.StatusCreated, out, err, aCuentaCobro)
}

func (h Contexto) ActualizarCuentaCobro(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.CuentaCobroActualizar
	if !ok || !leer(c, &req) {
		return
	}
	var tipo *string
	if req.Tipo != nil {
		s := string(*req.Tipo)
		tipo = &s
	}
	out, err := h.Svc.ActualizarCuentaCobro(c.Request.Context(), id, contexto.CuentaCobroActualizarCmd{
		Tipo: tipo, Entidad: req.Entidad, Titular: req.Titular,
		NumeroCuenta: req.NumeroCuenta, CCI: req.Cci, Telefono: req.Telefono, QRURL: req.QrUrl,
		MostrarEnTickets: req.MostrarEnTickets, Orden: req.Orden, Activo: req.Activo,
	})
	responder(c, http.StatusOK, out, err, aCuentaCobro)
}

func (h Contexto) EliminarCuentaCobro(c *gin.Context) {
	id, ok := paramID(c, "id")
	if ok {
		sinContenido(c, h.Svc.EliminarCuentaCobro(c.Request.Context(), id))
	}
}

func (h Contexto) CrearSucursal(c *gin.Context) {
	var req openapi.SucursalCrear
	if !leer(c, &req) {
		return
	}
	email := ""
	if req.Email != nil {
		email = string(*req.Email)
	}
	principal := req.EsPrincipal != nil && *req.EsPrincipal
	out, err := h.Svc.CrearSucursal(c.Request.Context(), contexto.SucursalCrearCmd{
		Codigo: req.Codigo, Nombre: req.Nombre, Direccion: texto(req.Direccion),
		Ubigeo: texto(req.Ubigeo), Telefono: texto(req.Telefono), Email: email, EsPrincipal: principal,
	})
	responder(c, http.StatusCreated, out, err, aSucursal)
}

// correoValido: chequeo simple de formato (el alta usa format: email del contrato).
var correoValido = regexp.MustCompile(`^[^@\s]+@[^@\s]+\.[^@\s]+$`)

func (h Contexto) ActualizarSucursal(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.SucursalActualizar
	if !ok || !leer(c, &req) {
		return
	}
	// Correo: "" lo quita; si viene con texto debe ser un correo válido
	if req.Email != nil {
		e := strings.TrimSpace(*req.Email)
		if e != "" && !correoValido.MatchString(e) {
			respuesta.Error(c, shared.Validacion("Correo no válido", shared.ErrorCampo{Campo: "email", Mensaje: "formato de correo inválido"}))
			return
		}
		req.Email = &e
	}
	out, err := h.Svc.ActualizarSucursal(c.Request.Context(), id, contexto.SucursalActualizarCmd{
		Codigo: req.Codigo, Nombre: req.Nombre, Direccion: req.Direccion,
		Ubigeo: req.Ubigeo, Telefono: req.Telefono, Email: req.Email, EsPrincipal: req.EsPrincipal, Activo: req.Activo,
	})
	responder(c, http.StatusOK, out, err, aSucursal)
}

func (h Contexto) MetodosPagoSucursal(c *gin.Context) {
	id, ok := paramID(c, "id")
	if !ok {
		return
	}
	ms, err := h.Svc.MetodosPagoSucursal(c.Request.Context(), id)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(ms, aMetodoPago)})
}

func (h Contexto) ActualizarMetodosPagoSucursal(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.SucursalMetodosPagoInput
	if !ok || !leer(c, &req) {
		return
	}
	items := make([]contexto.SucursalMetodoItem, len(req.Metodos))
	for i, m := range req.Metodos {
		items[i] = contexto.SucursalMetodoItem{MetodoPagoID: m.MetodoPagoId, Habilitado: m.Habilitado}
	}
	ms, err := h.Svc.ActualizarMetodosPagoSucursal(c.Request.Context(), id, items)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(ms, aMetodoPago)})
}

func (h Contexto) CrearMetodoPago(c *gin.Context) {
	var req openapi.MetodoPagoCrear
	if !leer(c, &req) {
		return
	}
	k := &conv{}
	comision := shared.Cero
	if req.ComisionPorcentaje != nil {
		comision = k.dec("comision_porcentaje", *req.ComisionPorcentaje)
	}
	if k.fallo(c) {
		return
	}
	orden := 10
	if req.Orden != nil {
		orden = *req.Orden
	}
	activo := true
	if req.Activo != nil {
		activo = *req.Activo
	}
	out, err := h.Svc.CrearMetodoPago(c.Request.Context(), contexto.MetodoPagoCrearCmd{
		Codigo: req.Codigo, Nombre: req.Nombre, Tipo: string(req.Tipo),
		RequiereReferencia: req.RequiereReferencia != nil && *req.RequiereReferencia,
		PermiteVuelto:      req.PermiteVuelto != nil && *req.PermiteVuelto,
		CuentaCobroID:      req.CuentaCobroId,
		ComisionPorcentaje: comision,
		Orden:              orden,
		Activo:             activo,
	})
	responder(c, http.StatusCreated, out, err, aMetodoPago)
}

func (h Contexto) ActualizarMetodoPago(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.MetodoPagoActualizar
	if !ok || !leer(c, &req) {
		return
	}
	k := &conv{}
	comision := k.decP("comision_porcentaje", req.ComisionPorcentaje)
	if k.fallo(c) {
		return
	}
	var tipo *string
	if req.Tipo != nil {
		s := string(*req.Tipo)
		tipo = &s
	}
	out, err := h.Svc.ActualizarMetodoPago(c.Request.Context(), id, contexto.MetodoPagoActualizarCmd{
		Nombre: req.Nombre, Tipo: tipo, RequiereReferencia: req.RequiereReferencia,
		PermiteVuelto: req.PermiteVuelto, CuentaCobroID: req.CuentaCobroId,
		ComisionPorcentaje: comision, Orden: req.Orden, Activo: req.Activo,
	})
	responder(c, http.StatusOK, out, err, aMetodoPago)
}

func (h Contexto) CrearSerie(c *gin.Context) {
	var req openapi.SerieCrear
	if !leer(c, &req) {
		return
	}
	corr := 0
	if req.CorrelativoActual != nil {
		corr = *req.CorrelativoActual
	}
	activo := true
	if req.Activo != nil {
		activo = *req.Activo
	}
	out, err := h.Svc.CrearSerie(c.Request.Context(), contexto.SerieCrearCmd{
		Serie: req.Serie, CajaID: req.CajaId, CorrelativoActual: corr, Activo: activo,
	})
	responder(c, http.StatusCreated, out, err, aSerie)
}

func (h Contexto) ActualizarSerie(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.SerieActualizar
	if !ok || !leer(c, &req) {
		return
	}
	out, err := h.Svc.ActualizarSerie(c.Request.Context(), id, contexto.SerieActualizarCmd{
		CajaID: req.CajaId, CorrelativoActual: req.CorrelativoActual, Activo: req.Activo,
	})
	responder(c, http.StatusOK, out, err, aSerie)
}

func (h Contexto) ListarDispositivos(c *gin.Context) {
	list, err := h.Svc.ListarDispositivos(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(list, aDispositivoDetalle)})
}

func (h Contexto) ActualizarDispositivo(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.DispositivoActualizar
	if !ok || !leer(c, &req) {
		return
	}
	out, err := h.Svc.ActualizarDispositivo(c.Request.Context(), id, contexto.DispositivoActualizarCmd{
		Nombre: req.Nombre, CajaID: req.CajaId, Activo: req.Activo,
	})
	responder(c, http.StatusOK, out, err, aDispositivoDetalle)
}

func (h Contexto) ListarImpresoras(c *gin.Context) {
	list, err := h.Svc.ListarImpresoras(c.Request.Context(), queryID(c, "dispositivo_id"))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(list, aImpresora)})
}

func (h Contexto) CrearImpresora(c *gin.Context) {
	var req openapi.ImpresoraCrear
	if !leer(c, &req) {
		return
	}
	ancho := 80
	if req.AnchoPapelMm != nil {
		ancho = int(*req.AnchoPapelMm)
	}
	var opc map[string]any
	if req.Opciones != nil {
		opc = *req.Opciones
	}
	activo := true
	if req.Activo != nil {
		activo = *req.Activo
	}
	out, err := h.Svc.CrearImpresora(c.Request.Context(), contexto.ImpresoraCrearCmd{
		DispositivoID: req.DispositivoId, Nombre: req.Nombre, TipoConexion: string(req.TipoConexion),
		Direccion: texto(req.Direccion), AnchoPapelMM: ancho, CaracteresPorLinea: req.CaracteresPorLinea,
		EsPredeterminada: req.EsPredeterminada != nil && *req.EsPredeterminada,
		Opciones: opc, Activo: activo,
	})
	responder(c, http.StatusCreated, out, err, aImpresora)
}

func (h Contexto) ActualizarImpresora(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.ImpresoraActualizar
	if !ok || !leer(c, &req) {
		return
	}
	var tipo *string
	if req.TipoConexion != nil {
		s := string(*req.TipoConexion)
		tipo = &s
	}
	var ancho *int
	if req.AnchoPapelMm != nil {
		v := int(*req.AnchoPapelMm)
		ancho = &v
	}
	var opc map[string]any
	if req.Opciones != nil {
		opc = *req.Opciones
	}
	out, err := h.Svc.ActualizarImpresora(c.Request.Context(), id, contexto.ImpresoraActualizarCmd{
		DispositivoID: req.DispositivoId, Nombre: req.Nombre, TipoConexion: tipo,
		Direccion: req.Direccion, AnchoPapelMM: ancho, CaracteresPorLinea: req.CaracteresPorLinea,
		EsPredeterminada: req.EsPredeterminada, Opciones: opc, Activo: req.Activo,
	})
	responder(c, http.StatusOK, out, err, aImpresora)
}

func (h Contexto) EliminarImpresora(c *gin.Context) {
	id, ok := paramID(c, "id")
	if ok {
		sinContenido(c, h.Svc.EliminarImpresora(c.Request.Context(), id))
	}
}

func (h Contexto) Suscripcion(c *gin.Context) {
	s, err := h.Svc.Suscripcion(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	var out openapi.Suscripcion
	out.Estado = openapi.SuscripcionEstado(s.Estado)
	out.Inicio = fechaOut(s.Inicio)
	out.Fin = fechaOutP(s.Fin)
	out.RenovacionAutomatica = &s.RenovacionAutomatica
	out.Precio = dinero(s.Precio)
	out.Observaciones = opcional(s.Observaciones)
	out.Plan.Id = s.PlanID
	out.Plan.Codigo = s.PlanCodigo
	out.Plan.Nombre = s.PlanNombre
	out.Plan.PrecioMensual = dinero(s.PlanPrecioMensual)
	out.Plan.MaxSucursales = s.MaxSucursales
	out.Plan.MaxUsuarios = s.MaxUsuarios
	out.Plan.MaxProductos = s.MaxProductos
	out.Uso.Sucursales = s.UsoSucursales
	out.Uso.Usuarios = s.UsoUsuarios
	out.Uso.Productos = s.UsoProductos
	c.JSON(http.StatusOK, out)
}

func (h Contexto) ActualizarSuscripcion(c *gin.Context) {
	var req openapi.SuscripcionActualizar
	if !leer(c, &req) {
		return
	}
	var planCod, estado *string
	if req.PlanCodigo != nil {
		v := string(*req.PlanCodigo)
		planCod = &v
	}
	if req.Estado != nil {
		v := string(*req.Estado)
		estado = &v
	}
	s, err := h.Svc.ActualizarSuscripcion(c.Request.Context(), contexto.SuscripcionActualizarCmd{
		PlanCodigo: planCod, Estado: estado, Fin: fechaP(req.Fin),
		RenovacionAutomatica: req.RenovacionAutomatica, Observaciones: req.Observaciones,
	})
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	var out openapi.Suscripcion
	out.Estado = openapi.SuscripcionEstado(s.Estado)
	out.Inicio = fechaOut(s.Inicio)
	out.Fin = fechaOutP(s.Fin)
	out.RenovacionAutomatica = &s.RenovacionAutomatica
	out.Precio = dinero(s.Precio)
	out.Observaciones = opcional(s.Observaciones)
	out.Plan.Id = s.PlanID
	out.Plan.Codigo = s.PlanCodigo
	out.Plan.Nombre = s.PlanNombre
	out.Plan.PrecioMensual = dinero(s.PlanPrecioMensual)
	out.Plan.MaxSucursales = s.MaxSucursales
	out.Plan.MaxUsuarios = s.MaxUsuarios
	out.Plan.MaxProductos = s.MaxProductos
	out.Uso.Sucursales = s.UsoSucursales
	out.Uso.Usuarios = s.UsoUsuarios
	out.Uso.Productos = s.UsoProductos
	c.JSON(http.StatusOK, out)
}

func (h Contexto) Ubigeos(c *gin.Context) {
	list, err := h.Svc.Ubigeos(c.Request.Context(), c.Query("q"), queryEntero(c, "limit", 50))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(list, func(u contexto.Ubigeo) openapi.Ubigeo {
		return openapi.Ubigeo{Codigo: u.Codigo, Departamento: u.Departamento, Provincia: u.Provincia, Distrito: u.Distrito}
	})})
}

func aIntegracion(i contexto.Integracion) openapi.Integracion {
	return openapi.Integracion{
		Proveedor:     openapi.ProveedorIntegracion(i.Proveedor),
		Activo:        i.Activo,
		Configurado:   i.Configurado,
		Configuracion: i.Configuracion,
		UpdatedAt:     i.UpdatedAt,
	}
}

func aDispositivoDetalle(d contexto.DispositivoDetalle) openapi.DispositivoDetalle {
	return openapi.DispositivoDetalle{
		Id: d.ID, SucursalId: d.SucursalID, Sucursal: d.Sucursal,
		CajaId: d.CajaID, Caja: opcional(d.Caja),
		Nombre: d.Nombre, Plataforma: d.Plataforma, Identificador: d.Identificador,
		VersionApp: opcional(d.VersionApp), UltimoSyncEn: d.UltimoSyncEn, Activo: d.Activo,
	}
}

func aImpresora(p contexto.Impresora) openapi.Impresora {
	var opc *map[string]any
	if p.Opciones != nil {
		o := p.Opciones
		opc = &o
	}
	return openapi.Impresora{
		Id: p.ID, SucursalId: p.SucursalID, DispositivoId: p.DispositivoID,
		Nombre: p.Nombre, TipoConexion: openapi.TipoConexionImpresora(p.TipoConexion),
		Direccion: opcional(p.Direccion), AnchoPapelMm: openapi.ImpresoraAnchoPapelMm(p.AnchoPapelMM),
		CaracteresPorLinea: p.CaracteresPorLinea, EsPredeterminada: p.EsPredeterminada,
		Opciones: opc, Activo: p.Activo,
	}
}
