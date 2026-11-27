package handlers

import (
	"net/http"

	"github.com/gin-gonic/gin"

	app "culturafit/backend/internal/application/clientes"
	domain "culturafit/backend/internal/domain/clientes"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

// Clientes: CRM con métricas de compra y consulta DNI/RUC con caché.
type Clientes struct {
	Svc *app.Servicio
}

func (h Clientes) Listar(c *gin.Context) {
	f := domain.Filtro{Texto: c.Query("q"), Activo: queryBool(c, "activo"), Limite: queryEntero(c, "limit", 50), Cursor: c.Query("cursor")}
	if b := queryBool(c, "con_deuda"); b != nil {
		f.ConDeuda = *b
	}
	p, err := h.Svc.Listar(c.Request.Context(), f)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaClientes{Data: mapear(p.Items, aCliente), NextCursor: siguiente(p.Siguiente)})
}

func clienteCmd(k *conv, req openapi.ClienteInput) app.ClienteCmd {
	cmd := app.ClienteCmd{ID: req.Id, NumeroDocumento: req.NumeroDocumento, NombreRazonSocial: req.NombreRazonSocial,
		NombreComercial: req.NombreComercial, Direccion: req.Direccion, Ubigeo: req.Ubigeo, Telefono: req.Telefono,
		FechaNacimiento: fechaP(req.FechaNacimiento), LimiteCredito: k.decP("limite_credito", req.LimiteCredito),
		Notas: req.Notas, Activo: req.Activo}
	if req.TipoDocumento != nil {
		t := string(*req.TipoDocumento)
		cmd.TipoDocumento = &t
	}
	if req.Email != nil {
		e := string(*req.Email)
		cmd.Email = &e
	}
	if req.FuenteDatos != nil {
		f := string(*req.FuenteDatos)
		cmd.FuenteDatos = &f
	}
	return cmd
}

func (h Clientes) Crear(c *gin.Context) {
	var req openapi.ClienteInput
	if !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := clienteCmd(k, req)
	if k.fallo(c) {
		return
	}
	r, existente, err := h.Svc.Crear(c.Request.Context(), cmd)
	responder(c, estadoCreacion(existente), r, err, aCliente)
}

func (h Clientes) Obtener(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		r, err := h.Svc.Obtener(c.Request.Context(), id)
		responder(c, http.StatusOK, r, err, aCliente)
	}
}

func (h Clientes) Actualizar(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.ClienteInput
	if !ok || !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := clienteCmd(k, req)
	if k.fallo(c) {
		return
	}
	r, err := h.Svc.Actualizar(c.Request.Context(), id, cmd)
	responder(c, http.StatusOK, r, err, aCliente)
}

func (h Clientes) Kpis(c *gin.Context) {
	k, err := h.Svc.Kpis(c.Request.Context())
	responder(c, http.StatusOK, k, err, func(x domain.Kpis) openapi.ClientesKpis {
		return openapi.ClientesKpis{Total: x.Total, NuevosMes: x.NuevosMes, ConDeuda: x.ConDeuda, Recurrentes: x.Recurrentes}
	})
}

func (h Clientes) ConsultarDocumento(c *gin.Context) {
	r, err := h.Svc.ConsultarDocumento(c.Request.Context(), c.Param("tipo"), c.Param("numero"))
	responder(c, http.StatusOK, r, err, func(x domain.ConsultaDocumento) openapi.ConsultaDocumento {
		fuente := "RENIEC"
		if x.Tipo == "RUC" {
			fuente = "SUNAT"
		}
		return openapi.ConsultaDocumento{Tipo: openapi.ConsultaDocumentoTipo(x.Tipo), Numero: x.Numero,
			NombreRazonSocial: x.NombreRazonSocial, Nombres: opcional(x.Nombres), ApellidoPaterno: opcional(x.ApellidoPaterno),
			ApellidoMaterno: opcional(x.ApellidoMaterno), Direccion: opcional(x.Direccion), Ubigeo: opcional(x.Ubigeo),
			EstadoContribuyente: opcional(x.EstadoContribuyente), CondicionDomicilio: opcional(x.CondicionDomicilio),
			Fuente: openapi.ConsultaDocumentoFuente(fuente), DesdeCache: x.DesdeCache, ConsultadoEn: x.ConsultadoEn}
	})
}

func aCliente(x domain.Cliente) openapi.Cliente {
	r := openapi.Cliente{Id: x.ID, TipoDocumento: openapi.TipoDocumentoIdentidad(x.TipoDocumento), NumeroDocumento: opcional(x.NumeroDocumento),
		NombreRazonSocial: x.NombreRazonSocial, NombreComercial: opcional(x.NombreComercial), Direccion: opcional(x.Direccion),
		Ubigeo: opcional(x.Ubigeo), Telefono: opcional(x.Telefono), Email: opcional(x.Email), FechaNacimiento: fechaOutP(x.FechaNacimiento),
		EstadoContribuyente: opcional(x.EstadoContribuyente), CondicionDomicilio: opcional(x.CondicionDomicilio),
		FuenteDatos: openapi.ClienteFuenteDatos(x.FuenteDatos), LimiteCredito: dineroP(&x.LimiteCredito), Notas: opcional(x.Notas),
		Activo: x.Activo, CreatedAt: x.CreatedAt}
	m := nuevo(&r.Metricas)
	compras, recurrente := x.Metricas.Compras, x.Metricas.EsRecurrente
	m.Compras, m.EsRecurrente = &compras, &recurrente
	m.TotalComprado, m.Deuda, m.UltimaCompra = dineroP(&x.Metricas.TotalComprado), dineroP(&x.Metricas.Deuda), x.Metricas.UltimaCompra
	return r
}
