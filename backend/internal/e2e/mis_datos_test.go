package e2e

import (
	"context"
	"net/http"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

// Cada usuario edita su nombre, teléfono y correo desde «Mi perfil». El correo
// es su usuario de acceso: cambiarlo pide la contraseña y cierra las demás sesiones.
func TestActualizarMisDatos(t *testing.T) {
	admin := como(login(t, adminEmail, passwordDemo, nil), "")
	var rolAdmin string
	if err := bd.QueryRow(context.Background(),
		`SELECT r.id::text FROM roles r JOIN empresas e ON e.id = r.empresa_id WHERE e.ruc = '20000000001' AND r.codigo = 'ADMINISTRADOR'`).
		Scan(&rolAdmin); err != nil {
		t.Fatal(err)
	}
	esperar(t, admin.llamar(t, http.MethodPost, "/empleados", map[string]any{
		"email": "perfil@culturafit.test", "nombres": "Perfil", "password": "Perfil#2026",
		"rol_id": rolAdmin, "todas_sucursales": true}), http.StatusCreated)

	a := como(login(t, "perfil@culturafit.test", "Perfil#2026", nil), "")
	b := como(login(t, "perfil@culturafit.test", "Perfil#2026", nil), "")

	// Solo nombre y teléfono: no pide contraseña ni cierra otras sesiones.
	r := a.llamar(t, http.MethodPatch, "/auth/me", map[string]any{"nombres": " Piero ", "apellidos": "Quispe", "telefono": "966111222"})
	esperar(t, r, http.StatusOK)
	var p openapi.Perfil
	r.json(t, &p)
	if p.Usuario.Nombres != "Piero" || p.Usuario.Apellidos == nil || *p.Usuario.Apellidos != "Quispe" ||
		p.Usuario.Telefono == nil || *p.Usuario.Telefono != "966111222" {
		t.Errorf("datos no guardados: %+v", p.Usuario)
	}
	esperar(t, b.llamar(t, http.MethodGet, "/auth/me", nil), http.StatusOK)

	esperarError(t, a.llamar(t, http.MethodPatch, "/auth/me", map[string]any{"nombres": "   "}), http.StatusBadRequest, "VALIDACION")

	// Cambiar el correo exige contraseña y no puede ser el de otra cuenta.
	esperarError(t, a.llamar(t, http.MethodPatch, "/auth/me", map[string]any{
		"nombres": "Piero", "email": "piero@culturafit.test"}), http.StatusBadRequest, "VALIDACION")
	esperarError(t, a.llamar(t, http.MethodPatch, "/auth/me", map[string]any{
		"nombres": "Piero", "email": "piero@culturafit.test", "password_actual": "equivocada"}), http.StatusBadRequest, "VALIDACION")
	esperarError(t, a.llamar(t, http.MethodPatch, "/auth/me", map[string]any{
		"nombres": "Piero", "email": adminEmail, "password_actual": "Perfil#2026"}), http.StatusConflict, "DUPLICADO")

	r = a.llamar(t, http.MethodPatch, "/auth/me", map[string]any{
		"nombres": "Piero", "email": "Piero.Nuevo@CulturaFit.test", "password_actual": "Perfil#2026"})
	esperar(t, r, http.StatusOK)
	r.json(t, &p)
	if string(p.Usuario.Email) != "piero.nuevo@culturafit.test" {
		t.Errorf("el correo se guarda en minúsculas: %s", p.Usuario.Email)
	}
	esperar(t, a.llamar(t, http.MethodGet, "/auth/me", nil), http.StatusOK)
	esperarError(t, b.llamar(t, http.MethodGet, "/auth/me", nil), http.StatusUnauthorized, "NO_AUTENTICADO")
	esperar(t, cliente{}.llamar(t, http.MethodPost, "/auth/login",
		map[string]any{"email": "perfil@culturafit.test", "password": "Perfil#2026"}), http.StatusUnauthorized)
	login(t, "piero.nuevo@culturafit.test", "Perfil#2026", nil)
}
