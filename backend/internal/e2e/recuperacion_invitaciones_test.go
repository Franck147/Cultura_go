package e2e

import (
	"net/http"
	"strings"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

func TestRecuperacionClaveYInvitacionEmpleado(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	ka := como(admin, "")

	var roles struct{ Data []openapi.Rol }
	esperar(t, ka.llamar(t, http.MethodGet, "/roles", nil), http.StatusOK)
	ka.llamar(t, http.MethodGet, "/roles", nil).json(t, &roles)
	var rolCajero string
	for _, r := range roles.Data {
		if r.Codigo == "CAJERO" {
			rolCajero = r.Id.String()
			break
		}
	}

	// 1. Invitar empleado y aceptar invitación
	rInv := ka.llamar(t, http.MethodPost, "/empleados/invitar", map[string]any{
		"email":            "nuevo.invitado@culturafit.test",
		"nombres":          "Carlos",
		"apellidos":        "Invitado",
		"rol_id":           rolCajero,
		"todas_sucursales": true,
	})
	esperar(t, rInv, http.StatusCreated)
	var inv openapi.InvitacionEmpleado
	rInv.json(t, &inv)
	if inv.EnlaceDev == nil || !strings.Contains(*inv.EnlaceDev, "token=") {
		t.Fatalf("se esperaba enlace_dev en modo desarrollo: %+v", inv)
	}
	tokenInv := strings.Split(*inv.EnlaceDev, "token=")[1]

	rAcc := cliente{}.llamar(t, http.MethodPost, "/auth/aceptar-invitacion", map[string]any{
		"token":    tokenInv,
		"password": "ClaveInvitado#2026",
		"telefono": "966000111",
	})
	esperar(t, rAcc, http.StatusOK)
	var ses openapi.LoginResponse
	rAcc.json(t, &ses)
	if ses.Perfil.Usuario.Email != "nuevo.invitado@culturafit.test" {
		t.Fatalf("usuario autenticado inesperado: %+v", ses.Perfil.Usuario)
	}

	// No se puede reutilizar invitación
	esperarError(t, cliente{}.llamar(t, http.MethodPost, "/auth/aceptar-invitacion", map[string]any{
		"token": tokenInv, "password": "OtraClave#2026",
	}), http.StatusUnprocessableEntity, "CF004")

	// 2. Recuperar y restablecer contraseña
	rRec := cliente{}.llamar(t, http.MethodPost, "/auth/recuperar-clave", map[string]any{
		"email": "nuevo.invitado@culturafit.test",
	})
	esperar(t, rRec, http.StatusOK)
	var rec openapi.RecuperarClaveResponse
	rRec.json(t, &rec)
	if rec.TokenDev == nil || *rec.TokenDev == "" {
		t.Fatalf("se esperaba token_dev en modo desarrollo: %+v", rec)
	}

	rReset := cliente{}.llamar(t, http.MethodPost, "/auth/restablecer-clave", map[string]any{
		"token":          *rec.TokenDev,
		"password_nueva": "NuevaClave#2026",
	})
	esperar(t, rReset, http.StatusNoContent)

	// Inicia sesión con la nueva clave
	login(t, "nuevo.invitado@culturafit.test", "NuevaClave#2026", nil)
}
