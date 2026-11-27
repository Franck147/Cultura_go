package handlers

import (
	"net/http"

	"github.com/gin-gonic/gin"
	openapi_types "github.com/oapi-codegen/runtime/types"

	"culturafit/backend/internal/application/rbac"
	domain "culturafit/backend/internal/domain/auth"
	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

type RBAC struct {
	Svc *rbac.Servicio
}

func (h RBAC) Permisos(c *gin.Context) {
	ps, err := h.Svc.Permisos(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(ps, func(p domain.Permiso) openapi.Permiso {
		return openapi.Permiso{Codigo: p.Codigo, Modulo: p.Modulo, Accion: p.Accion, Descripcion: p.Descripcion}
	})})
}

func (h RBAC) Roles(c *gin.Context) {
	rs, err := h.Svc.Roles(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(rs, aRol)})
}

func (h RBAC) CrearRol(c *gin.Context) {
	var req openapi.RolInput
	if !leer(c, &req) {
		return
	}
	r, err := h.Svc.CrearRol(c.Request.Context(), aCambiosRol(req))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusCreated, aRol(r))
}

func (h RBAC) ActualizarRol(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.RolInput
	if !ok || !leer(c, &req) {
		return
	}
	r, err := h.Svc.ActualizarRol(c.Request.Context(), id, aCambiosRol(req))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aRol(r))
}

func (h RBAC) Empleados(c *gin.Context) {
	p, err := h.Svc.Empleados(c.Request.Context(), c.Query("q"), queryEntero(c, "limit", 50), c.Query("cursor"))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaEmpleados{Data: mapear(p.Items, aEmpleado), NextCursor: siguiente(p.Siguiente)})
}

func (h RBAC) CrearEmpleado(c *gin.Context) {
	var req openapi.EmpleadoCrear
	if !leer(c, &req) {
		return
	}
	cmd := rbac.CrearEmpleado{
		Email: string(req.Email), Nombres: req.Nombres, Apellidos: texto(req.Apellidos), Telefono: texto(req.Telefono),
		Password: texto(req.Password), RolID: req.RolId, Cargo: texto(req.Cargo), Pin: texto(req.Pin),
		SucursalPredeterminadaID: req.SucursalPredeterminadaId,
	}
	if req.TodasSucursales != nil {
		cmd.TodasSucursales = *req.TodasSucursales
	}
	if req.Sucursales != nil {
		cmd.Sucursales = *req.Sucursales
	}
	e, err := h.Svc.CrearEmpleado(c.Request.Context(), cmd)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusCreated, aEmpleado(e))
}

func (h RBAC) ActualizarEmpleado(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.EmpleadoActualizar
	if !ok || !leer(c, &req) {
		return
	}
	e, err := h.Svc.ActualizarEmpleado(c.Request.Context(), id, rbac.ActualizarEmpleado{
		RolID: req.RolId, Cargo: req.Cargo, TodasSucursales: req.TodasSucursales, Sucursales: req.Sucursales,
		SucursalPredeterminadaID: req.SucursalPredeterminadaId, Pin: req.Pin, Activo: req.Activo,
	})
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aEmpleado(e))
}

func (h RBAC) ListarInvitaciones(c *gin.Context) {
	items, err := h.Svc.ListarInvitaciones(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(items, func(x domain.Invitacion) openapi.InvitacionEmpleado {
		return aInvitacion(x, "")
	})})
}

func (h RBAC) InvitarEmpleado(c *gin.Context) {
	var req openapi.InvitarEmpleadoRequest
	if !leer(c, &req) {
		return
	}
	cmd := rbac.InvitarEmpleadoCmd{
		Email:                    string(req.Email),
		Nombres:                  req.Nombres,
		Apellidos:                texto(req.Apellidos),
		RolID:                    req.RolId,
		Cargo:                    texto(req.Cargo),
		TodasSucursales:          req.TodasSucursales != nil && *req.TodasSucursales,
		SucursalPredeterminadaID: req.SucursalPredeterminadaId,
	}
	if req.Sucursales != nil {
		cmd.Sucursales = *req.Sucursales
	}
	out, err := h.Svc.InvitarEmpleado(c.Request.Context(), cmd)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusCreated, aInvitacion(out.Invitacion, out.EnlaceDev))
}

func (h RBAC) RevocarInvitacion(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		sinContenido(c, h.Svc.RevocarInvitacion(c.Request.Context(), id))
	}
}

func aInvitacion(x domain.Invitacion, enlaceDev string) openapi.InvitacionEmpleado {
	return openapi.InvitacionEmpleado{
		Id:                       x.ID,
		Email:                    openapi_types.Email(x.Email),
		Nombres:                  x.Nombres,
		Apellidos:                opcional(x.Apellidos),
		Rol:                      openapi.RolResumen{Id: x.RolID, Codigo: x.RolCodigo, Nombre: x.RolNombre},
		Cargo:                    opcional(x.Cargo),
		TodasSucursales:          x.TodasSucursales,
		Sucursales:               lista(x.SucursalesIDs),
		SucursalPredeterminadaId: x.SucursalPredeterminadaID,
		Estado:                   openapi.InvitacionEmpleadoEstado(x.Estado),
		ExpiraEn:                 x.ExpiraEn,
		AceptadaEn:               x.AceptadaEn,
		CreatedAt:                x.CreatedAt,
		EnlaceDev:                opcional(enlaceDev),
	}
}

// ---------------------------------------------------------------- Mapeo

func aCambiosRol(r openapi.RolInput) domain.CambiosRol {
	return domain.CambiosRol{Codigo: r.Codigo, Nombre: r.Nombre, Descripcion: r.Descripcion, Activo: r.Activo, Permisos: r.Permisos}
}

func aRol(r domain.Rol) openapi.Rol {
	empleados := r.Empleados
	return openapi.Rol{
		Id: r.ID, Codigo: r.Codigo, Nombre: r.Nombre, Descripcion: opcional(r.Descripcion), EsSistema: r.EsSistema,
		Activo: r.Activo, Permisos: lista(r.Permisos), Empleados: &empleados,
	}
}

func aEmpleado(e domain.EmpleadoConUsuario) openapi.Empleado {
	sucursales := e.Sucursales
	if e.TodasSucursales {
		sucursales = []shared.ID{}
	}
	return openapi.Empleado{
		Id: e.ID, Usuario: aUsuarioResumen(e.Usuario),
		Rol:   openapi.RolResumen{Id: e.RolID, Codigo: e.RolCodigo, Nombre: e.RolNombre},
		Cargo: opcional(e.Cargo), EsPropietario: e.EsPropietario, TodasSucursales: e.TodasSucursales,
		Sucursales: lista(sucursales), SucursalPredeterminadaId: e.SucursalPredeterminadaID,
		TienePin: e.PinHash != "", Activo: e.Activo,
	}
}
