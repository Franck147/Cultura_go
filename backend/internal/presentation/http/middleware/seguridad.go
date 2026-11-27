package middleware

import (
	"context"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/presentation/http/respuesta"
)

// Autenticador es el subconjunto de application/auth.Servicio que usa el middleware.
type Autenticador interface {
	Autenticar(ctx context.Context, accessToken string, sucursalID *shared.ID) (shared.Actor, error)
}

// Seguridad aplica lo que declara el contrato para la operación: si exige
// bearerAuth valida el token y la sucursal (X-Sucursal-Id), coloca el Actor en
// el contexto y comprueba el permiso de `x-permiso`. Debe ir después de Validar.
func Seguridad(auth Autenticador) gin.HandlerFunc {
	return func(c *gin.Context) {
		ruta, ok := RutaContrato(c)
		if !ok || !RequiereAutenticacion(ruta) {
			c.Next()
			return
		}

		cabecera := c.GetHeader("Authorization")
		token, conBearer := strings.CutPrefix(cabecera, "Bearer ")
		if !conBearer || strings.TrimSpace(token) == "" {
			if cookieTok, err := c.Cookie("cf_access_token"); err == nil && strings.TrimSpace(cookieTok) != "" {
				token = strings.TrimSpace(cookieTok)
				conBearer = true
			}
		}
		if !conBearer || strings.TrimSpace(token) == "" {
			respuesta.Error(c, shared.NoAutenticado(shared.CodigoNoAutenticado, "Falta el token Bearer"))
			return
		}

		var sucursal *shared.ID
		if v := c.GetHeader("X-Sucursal-Id"); v != "" {
			id, err := uuid.Parse(v)
			if err != nil {
				respuesta.Error(c, shared.Validacion("X-Sucursal-Id inválido",
					shared.ErrorCampo{Campo: "header.X-Sucursal-Id", Mensaje: "debe ser un UUID"}))
				return
			}
			sucursal = &id
		}

		actor, err := auth.Autenticar(c.Request.Context(), token, sucursal)
		if err != nil {
			respuesta.Error(c, err)
			return
		}
		actor.IP = c.ClientIP()

		if permiso := PermisoRequerido(ruta); permiso != "" && !actor.Tiene(permiso) {
			respuesta.Error(c, shared.SinPermiso(shared.CodigoSinPermiso, "Su rol no tiene el permiso "+permiso))
			return
		}

		c.Request = c.Request.WithContext(application.ConActor(c.Request.Context(), actor))
		c.Next()
	}
}
