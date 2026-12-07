package handlers

import (
	"net/http"

	"github.com/gin-gonic/gin"
	openapi_types "github.com/oapi-codegen/runtime/types"

	authapp "culturafit/backend/internal/application/auth"
	"culturafit/backend/internal/application/contexto"
	domain "culturafit/backend/internal/domain/auth"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

type Auth struct {
	Svc *authapp.Servicio
}

func (h Auth) Login(c *gin.Context) {
	var req openapi.LoginRequest
	if !leer(c, &req) {
		return
	}
	cmd := authapp.IniciarSesion{
		Email: string(req.Email), Password: req.Password, EmpresaID: req.EmpresaId,
		IP: c.ClientIP(), UserAgent: c.Request.UserAgent(),
	}
	if d := req.Dispositivo; d != nil {
		cmd.Dispositivo = &authapp.Dispositivo{Identificador: d.Identificador, Nombre: d.Nombre,
			Plataforma: string(d.Plataforma), VersionApp: texto(d.VersionApp), CajaID: d.CajaId}
	}
	r, err := h.Svc.IniciarSesion(c.Request.Context(), cmd)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aLoginResponse(r))
}

func (h Auth) Refresh(c *gin.Context) {
	var req openapi.RefreshRequest
	if !leer(c, &req) {
		return
	}
	t, err := h.Svc.Refrescar(c.Request.Context(), req.RefreshToken)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aTokenPar(t))
}

func (h Auth) Logout(c *gin.Context) {
	var req openapi.LogoutRequest
	if c.Request.ContentLength > 0 && !leer(c, &req) {
		return
	}
	todas := req.TodasLasSesiones != nil && *req.TodasLasSesiones
	if err := h.Svc.CerrarSesion(c.Request.Context(), texto(req.RefreshToken), todas); err != nil {
		respuesta.Error(c, err)
		return
	}
	c.Status(http.StatusNoContent)
}

func (h Auth) Perfil(c *gin.Context) {
	p, err := h.Svc.Perfil(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aPerfil(p))
}

func (h Auth) Preferencias(c *gin.Context) {
	var req openapi.Preferencias
	if !leer(c, &req) {
		return
	}
	p := domain.Preferencias{}
	if req.ModoOscuro != nil {
		p.ModoOscuro = *req.ModoOscuro
	}
	if req.Idioma != nil {
		p.Idioma = string(*req.Idioma)
	}
	guardadas, err := h.Svc.ActualizarPreferencias(c.Request.Context(), p)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aPreferencias(guardadas))
}

func (h Auth) MisDatos(c *gin.Context) {
	var req openapi.ActualizarMisDatosRequest
	if !leer(c, &req) {
		return
	}
	d := authapp.DatosPersonales{Nombres: req.Nombres}
	if req.Apellidos != nil {
		d.Apellidos = *req.Apellidos
	}
	if req.Telefono != nil {
		d.Telefono = *req.Telefono
	}
	if req.Email != nil {
		d.Email = string(*req.Email)
	}
	if req.PasswordActual != nil {
		d.PasswordActual = *req.PasswordActual
	}
	p, err := h.Svc.ActualizarMisDatos(c.Request.Context(), d)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aPerfil(p))
}

func (h Auth) Password(c *gin.Context) {
	var req openapi.CambiarPasswordRequest
	if !leer(c, &req) {
		return
	}
	if err := h.Svc.CambiarPassword(c.Request.Context(), req.PasswordActual, req.PasswordNueva); err != nil {
		respuesta.Error(c, err)
		return
	}
	c.Status(http.StatusNoContent)
}

func (h Auth) Contexto(c *gin.Context) {
	var req openapi.CambiarContextoRequest
	if !leer(c, &req) {
		return
	}
	r, err := h.Svc.CambiarContexto(c.Request.Context(), req.EmpresaId, c.ClientIP(), c.Request.UserAgent())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aLoginResponse(r))
}

func (h Auth) Pin(c *gin.Context) {
	var req openapi.PinRequest
	if !leer(c, &req) {
		return
	}
	r, err := h.Svc.CambiarCajeroPorPin(c.Request.Context(), req.EmpleadoId, req.Pin, c.ClientIP(), c.Request.UserAgent())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aLoginResponse(r))
}

func (h Auth) RecuperarClave(c *gin.Context) {
	var req openapi.RecuperarClaveRequest
	if !leer(c, &req) {
		return
	}
	r, err := h.Svc.SolicitarRecuperacion(c.Request.Context(), string(req.Email), c.ClientIP())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.RecuperarClaveResponse{
		Mensaje:   r.Mensaje,
		TokenDev:  opcional(r.TokenDev),
		EnlaceDev: opcional(r.EnlaceDev),
	})
}

func (h Auth) RestablecerClave(c *gin.Context) {
	var req openapi.RestablecerClaveRequest
	if !leer(c, &req) {
		return
	}
	sinContenido(c, h.Svc.RestablecerClave(c.Request.Context(), req.Token, req.PasswordNueva))
}

func (h Auth) AceptarInvitacion(c *gin.Context) {
	var req openapi.AceptarInvitacionRequest
	if !leer(c, &req) {
		return
	}
	r, err := h.Svc.AceptarInvitacion(c.Request.Context(), req.Token, req.Password, texto(req.Telefono), c.ClientIP(), c.Request.UserAgent())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, aLoginResponse(r))
}

// ---------------------------------------------------------------- Mapeo

func aTokenPar(t authapp.Tokens) openapi.TokenPar {
	return openapi.TokenPar{
		AccessToken: t.Acceso, RefreshToken: t.Refresh, TokenType: openapi.TokenParTokenType("Bearer"),
		ExpiresIn: int(t.AccesoExpiraEn.Seconds()), RefreshExpiresIn: int(t.RefreshExpiraEn.Seconds()),
	}
}

func aLoginResponse(r authapp.SesionIniciada) openapi.LoginResponse {
	resp := openapi.LoginResponse{
		Tokens:   aTokenPar(r.Tokens),
		Perfil:   aPerfil(r.Perfil),
		Empresas: mapear(r.Empresas, aEmpresaAcceso),
	}
	if r.Dispositivo != nil {
		d := aDispositivo(*r.Dispositivo)
		resp.Dispositivo = &d
	}
	return resp
}

func aEmpresaAcceso(m domain.Membresia) openapi.EmpresaAcceso {
	return openapi.EmpresaAcceso{Id: m.EmpresaID, NombreComercial: m.NombreComercial, LogoUrl: opcional(m.LogoURL), Rol: m.Rol}
}

func aUsuarioResumen(u domain.Usuario) openapi.UsuarioResumen {
	return openapi.UsuarioResumen{
		Id: u.ID, Email: openapi_types.Email(u.Email), Nombres: u.Nombres, Apellidos: opcional(u.Apellidos),
		Telefono: opcional(u.Telefono), AvatarUrl: opcional(u.AvatarURL),
	}
}

func aPreferencias(p domain.Preferencias) openapi.Preferencias {
	r := openapi.Preferencias{ModoOscuro: &p.ModoOscuro}
	if p.Idioma != "" {
		i := openapi.PreferenciasIdioma(p.Idioma)
		r.Idioma = &i
	}
	return r
}

func aPerfil(p authapp.Perfil) openapi.Perfil {
	e := p.Empleado
	return openapi.Perfil{
		Usuario: aUsuarioResumen(p.Usuario),
		Empresa: aEmpresaAcceso(p.Empresa),
		Empleado: openapi.EmpleadoPerfil{
			Id: e.ID, Cargo: opcional(e.Cargo), EsPropietario: e.EsPropietario,
			Rol: openapi.RolResumen{Id: e.RolID, Codigo: e.RolCodigo, Nombre: e.RolNombre},
		},
		Permisos:                 lista(p.Permisos),
		Sucursales:               mapear(p.Sucursales, aSucursal),
		SucursalPredeterminadaId: e.SucursalInicial(),
		Preferencias:             aPreferencias(p.Usuario.Preferencias),
	}
}

func aSucursal(s contexto.Sucursal) openapi.Sucursal {
	return openapi.Sucursal{
		Id: s.ID, Codigo: s.Codigo, Nombre: s.Nombre, Direccion: opcional(s.Direccion), Ubigeo: opcional(s.Ubigeo),
		Telefono: opcional(s.Telefono), Email: opcional(s.Email), Localidad: opcional(s.Localidad), EsPrincipal: s.EsPrincipal, Activo: s.Activo,
	}
}
