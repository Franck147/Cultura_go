package handlers

import (
	"io"
	"net/http"

	"github.com/gin-gonic/gin"

	app "culturafit/backend/internal/application/caja"
	domain "culturafit/backend/internal/domain/caja"
	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

// Caja: cajas registradoras, jornadas, turnos con arqueo y movimientos.
type Caja struct {
	Svc *app.Servicio
}

// leerOpcional decodifica un cuerpo que el contrato declara opcional.
func leerOpcional(c *gin.Context, v any) bool {
	if c.Request.Body == nil || c.Request.ContentLength == 0 {
		return true
	}
	if err := c.ShouldBindJSON(v); err != nil && err != io.EOF {
		respuesta.Error(c, shared.Validacion("Cuerpo JSON inválido", shared.ErrorCampo{Campo: "cuerpo", Mensaje: err.Error()}))
		return false
	}
	return true
}

// ---------------------------------------------------------------- Cajas

func (h Caja) Cajas(c *gin.Context) {
	cs, err := h.Svc.Cajas(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": lista(mapear(cs, aCaja))})
}

func (h Caja) CrearCaja(c *gin.Context) {
	var req openapi.CajaInput
	if !leer(c, &req) {
		return
	}
	r, err := h.Svc.CrearCaja(c.Request.Context(), app.CajaCmd{Codigo: req.Codigo, Nombre: req.Nombre, Activo: req.Activo})
	responder(c, http.StatusCreated, r, err, aCaja)
}

func (h Caja) ActualizarCaja(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.CajaInput
	if !ok || !leer(c, &req) {
		return
	}
	r, err := h.Svc.ActualizarCaja(c.Request.Context(), id, app.CajaCmd{Codigo: req.Codigo, Nombre: req.Nombre, Activo: req.Activo})
	responder(c, http.StatusOK, r, err, aCaja)
}

func (h Caja) Kpis(c *gin.Context) {
	k, err := h.Svc.Kpis(c.Request.Context())
	responder(c, http.StatusOK, k, err, func(x domain.Kpis) openapi.CajasKpis {
		return openapi.CajasKpis{CajasTotales: x.CajasTotales, AperturasHoy: x.AperturasHoy, EfectivoHoy: dinero(x.EfectivoHoy),
			EfectivoMes: dinero(x.EfectivoMes)}
	})
}

// ---------------------------------------------------------------- Jornadas

func (h Caja) Jornadas(c *gin.Context) {
	p, err := h.Svc.Jornadas(c.Request.Context(), domain.FiltroJornadas{Desde: queryFecha(c, "desde"), Hasta: queryFecha(c, "hasta"),
		Limite: queryEntero(c, "limit", 50), Cursor: c.Query("cursor")})
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaJornadas{Data: mapear(p.Items, aJornada), NextCursor: siguiente(p.Siguiente)})
}

func (h Caja) AbrirJornada(c *gin.Context) {
	var req openapi.JornadaAbrir
	if !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := app.AbrirJornada{ID: req.Id, MontoInicial: k.decP("monto_inicial", req.MontoInicial), FechaOperacion: fechaP(req.FechaOperacion)}
	if k.fallo(c) {
		return
	}
	j, existente, err := h.Svc.AbrirJornada(c.Request.Context(), cmd)
	responder(c, estadoCreacion(existente), j, err, aJornada)
}

func (h Caja) JornadaActual(c *gin.Context) {
	j, err := h.Svc.JornadaActual(c.Request.Context())
	responder(c, http.StatusOK, j, err, aJornada)
}

func (h Caja) CerrarJornada(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.ObservacionesRequest
	if !ok || !leerOpcional(c, &req) {
		return
	}
	j, err := h.Svc.CerrarJornada(c.Request.Context(), id, texto(req.Observaciones))
	responder(c, http.StatusOK, j, err, aJornada)
}

// ---------------------------------------------------------------- Turnos

func (h Caja) Turnos(c *gin.Context) {
	p, err := h.Svc.Turnos(c.Request.Context(), domain.FiltroTurnos{CajaID: queryID(c, "caja_id"), Estado: c.Query("estado"),
		Desde: queryFecha(c, "desde"), Hasta: queryFecha(c, "hasta"), Limite: queryEntero(c, "limit", 50), Cursor: c.Query("cursor")})
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaTurnos{Data: mapear(p.Items, aTurno), NextCursor: siguiente(p.Siguiente)})
}

func (h Caja) AbrirTurno(c *gin.Context) {
	var req openapi.TurnoAbrir
	if !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := app.AbrirTurno{ID: req.Id, CajaID: req.CajaId, MontoInicial: k.decP("monto_inicial", req.MontoInicial)}
	if k.fallo(c) {
		return
	}
	t, existente, err := h.Svc.AbrirTurno(c.Request.Context(), cmd)
	responder(c, estadoCreacion(existente), t, err, aTurno)
}

func (h Caja) Turno(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		t, err := h.Svc.Turno(c.Request.Context(), id)
		responder(c, http.StatusOK, t, err, aTurno)
	}
}

func (h Caja) ResumenTurno(c *gin.Context) {
	id, ok := paramID(c, "id")
	if !ok {
		return
	}
	rs, err := h.Svc.ResumenTurno(c.Request.Context(), id)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	r := openapi.TurnoResumen{TurnoId: id, EsperadoEfectivo: dinero(domain.EsperadoEfectivo(rs))}
	r.Metodos = lista(r.Metodos)
	for _, m := range rs {
		x := agregar(&r.Metodos)
		x.MetodoPagoId, x.Metodo, x.Tipo = m.MetodoPagoID, m.Metodo, openapi.TipoMetodoPago(m.Tipo)
		x.MontoInicial, x.Cobros, x.Ingresos = dinero(m.MontoInicial), dinero(m.Cobros), dinero(m.Ingresos)
		x.Egresos, x.Esperado = dinero(m.Egresos), dinero(m.Esperado)
	}
	c.JSON(http.StatusOK, r)
}

func (h Caja) CerrarTurno(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.TurnoCerrar
	if !ok || !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := cerrarTurnoCmd(k, id, req)
	if k.fallo(c) {
		return
	}
	t, err := h.Svc.CerrarTurno(c.Request.Context(), cmd)
	responder(c, http.StatusOK, t, err, aTurno)
}

func cerrarTurnoCmd(k *conv, id shared.ID, req openapi.TurnoCerrar) app.CerrarTurno {
	cmd := app.CerrarTurno{TurnoID: id, TipoCierre: domain.TipoCierre(req.TipoCierre), Declarado: map[shared.ID]shared.Decimal{},
		Observaciones: texto(req.Observaciones)}
	for _, d := range req.Declarado {
		if _, repetido := cmd.Declarado[d.MetodoPagoId]; repetido {
			k.errs = append(k.errs, shared.ErrorCampo{Campo: "declarado.metodo_pago_id", Mensaje: "método declarado dos veces"})
		}
		cmd.Declarado[d.MetodoPagoId] = k.dec("declarado.monto", d.Monto)
	}
	if req.ConteoDenominaciones != nil {
		cmd.Conteo = *req.ConteoDenominaciones
	}
	return cmd
}

// ---------------------------------------------------------------- Movimientos

func (h Caja) Movimientos(c *gin.Context) {
	p, err := h.Svc.Movimientos(c.Request.Context(), domain.FiltroMovimientos{TurnoID: queryID(c, "turno_id"), VentaID: queryID(c, "venta_id"), Tipo: c.Query("tipo"),
		Desde: queryFecha(c, "desde"), Hasta: queryFecha(c, "hasta"), Limite: queryEntero(c, "limit", 50), Cursor: c.Query("cursor")})
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaMovimientosCaja{Data: mapear(p.Items, aMovimiento), NextCursor: siguiente(p.Siguiente)})
}

func (h Caja) CrearMovimiento(c *gin.Context) {
	var req openapi.MovimientoCajaCrear
	if !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := movimientoCmd(k, req)
	if k.fallo(c) {
		return
	}
	m, existente, err := h.Svc.RegistrarMovimiento(c.Request.Context(), cmd)
	responder(c, estadoCreacion(existente), m, err, aMovimiento)
}

func movimientoCmd(k *conv, req openapi.MovimientoCajaCrear) app.RegistrarMovimiento {
	return app.RegistrarMovimiento{ID: req.Id, Tipo: domain.TipoMovimiento(req.Tipo), ConceptoID: req.ConceptoId,
		MetodoPagoID: req.MetodoPagoId, Monto: k.dec("monto", req.Monto), Descripcion: texto(req.Descripcion),
		DocumentoRef: texto(req.DocumentoRef), TurnoID: req.TurnoCajaId, VentaID: req.VentaId, Fecha: req.Fecha}
}

func (h Caja) AnularMovimiento(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.MotivoRequest
	if !ok || !leer(c, &req) {
		return
	}
	m, err := h.Svc.AnularMovimiento(c.Request.Context(), id, req.Motivo)
	responder(c, http.StatusOK, m, err, aMovimiento)
}

func (h Caja) Conceptos(c *gin.Context) {
	cs, err := h.Svc.Conceptos(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": lista(mapear(cs, func(x domain.Concepto) openapi.ConceptoCaja {
		return openapi.ConceptoCaja{Id: x.ID, Tipo: openapi.TipoMovimientoCaja(x.Tipo), Codigo: opcional(x.Codigo), Nombre: x.Nombre,
			EsSistema: x.EsSistema}
	}))})
}

// ---------------------------------------------------------------- Salida

func aCaja(x domain.Caja) openapi.Caja {
	r := openapi.Caja{Id: x.ID, SucursalId: x.SucursalID, Codigo: x.Codigo, Nombre: x.Nombre, Activo: x.Activo}
	if x.TurnoAbierto != nil {
		t := aTurno(*x.TurnoAbierto)
		r.TurnoAbierto = &t
	}
	return r
}

func aJornada(j domain.Jornada) openapi.Jornada {
	estado := openapi.JornadaEstado("ABIERTA")
	if !j.Abierta() {
		estado = "CERRADA"
	}
	return openapi.Jornada{Id: j.ID, Sucursal: openapi.Referencia{Id: j.SucursalID, Nombre: j.Sucursal},
		FechaOperacion: fechaOut(j.FechaOperacion), Estado: estado, MontoInicial: dinero(j.MontoInicial),
		AbiertaPor: openapi.Referencia{Id: j.AbiertaPorID, Nombre: j.AbiertaPor}, AbiertaEn: j.AbiertaEn,
		CerradaPor: refP(j.CerradaPorID, j.CerradaPor), CerradaEn: j.CerradaEn, DuracionSegundos: int(j.Duracion.Seconds()),
		CantidadVentas: j.CantidadVentas, TotalVentas: dinero(j.TotalVentas), TotalIngresos: dineroP(&j.TotalIngresos),
		TotalEgresos: dineroP(&j.TotalEgresos)}
}

func aTurno(t domain.Turno) openapi.Turno {
	estado := openapi.TurnoEstado("ABIERTO")
	if !t.Abierto() {
		estado = "CERRADO"
	}
	r := openapi.Turno{Id: t.ID, Caja: openapi.Referencia{Id: t.CajaID, Nombre: t.Caja}, JornadaId: t.JornadaID, Estado: estado,
		MontoInicial: dinero(t.MontoInicial), AbiertoPor: openapi.Referencia{Id: t.AbiertoPorID, Nombre: t.AbiertoPor},
		AbiertoEn: t.AbiertoEn, CerradoPor: refP(t.CerradoPorID, t.CerradoPor), CerradoEn: t.CerradoEn,
		MontoFinal: dineroP(t.MontoFinal), MontoEsperado: dineroP(t.MontoEsperado), Diferencia: dineroP(t.Diferencia)}
	if t.TipoCierre != "" {
		tipo := openapi.TurnoTipoCierre(t.TipoCierre)
		r.TipoCierre = &tipo
	}
	if len(t.Arqueos) > 0 {
		arqueos := nuevo(&r.Arqueos)
		for _, a := range t.Arqueos {
			x := agregar(arqueos)
			x.MetodoPagoId, x.Metodo = a.MetodoPagoID, a.Metodo
			x.MontoEsperado, x.MontoDeclarado, x.Diferencia = dinero(a.Esperado), dinero(a.Declarado), dinero(a.Diferencia)
		}
	}
	return r
}

func aMovimiento(m domain.Movimiento) openapi.MovimientoCaja {
	return openapi.MovimientoCaja{Id: m.ID, TurnoCajaId: m.TurnoCajaID, Tipo: openapi.TipoMovimientoCaja(m.Tipo),
		Concepto: openapi.Referencia{Id: m.ConceptoID, Nombre: m.Concepto}, MetodoPago: openapi.Referencia{Id: m.MetodoPagoID, Nombre: m.MetodoPago},
		Monto: dinero(m.Monto), Descripcion: opcional(m.Descripcion), DocumentoRef: opcional(m.DocumentoRef),
		Estado: openapi.MovimientoCajaEstado(m.Estado), MotivoAnulacion: opcional(m.MotivoAnulacion),
		VentaId: m.VentaID, VentaNumero: opcional(m.VentaNumero),
		Usuario: openapi.Referencia{Id: m.UsuarioID, Nombre: m.Usuario}, Fecha: m.Fecha}
}
