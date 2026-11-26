package e2e

import (
	"context"
	"net/http"
	"slices"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

func login(t *testing.T, email, password string, extra map[string]any) openapi.LoginResponse {
	t.Helper()
	cuerpo := map[string]any{"email": email, "password": password}
	for k, v := range extra {
		cuerpo[k] = v
	}
	r := cliente{}.llamar(t, http.MethodPost, "/auth/login", cuerpo)
	esperar(t, r, http.StatusOK)
	var l openapi.LoginResponse
	r.json(t, &l)
	return l
}

func como(l openapi.LoginResponse, sucursal string) cliente {
	return cliente{token: l.Tokens.AccessToken, sucursal: sucursal}
}

func sucursalPorCodigo(t *testing.T, p openapi.Perfil, codigo string) string {
	t.Helper()
	for _, s := range p.Sucursales {
		if s.Codigo == codigo {
			return s.Id.String()
		}
	}
	t.Fatalf("sucursal %s no visible para %s", codigo, p.Usuario.Email)
	return ""
}

func idSucursalBD(t *testing.T, codigo string) string {
	t.Helper()
	var id string
	if err := bd.QueryRow(context.Background(),
		`SELECT s.id::text FROM sucursales s JOIN empresas e ON e.id = s.empresa_id
		  WHERE e.ruc = '20000000001' AND s.codigo = $1`, codigo).Scan(&id); err != nil {
		t.Fatal(err)
	}
	return id
}

func TestLoginYPerfil(t *testing.T) {
	l := login(t, adminEmail, passwordDemo, nil)
	if l.Tokens.TokenType != "Bearer" || l.Tokens.ExpiresIn != 900 || len(l.Empresas) != 1 {
		t.Errorf("tokens/empresas inesperados: %+v", l.Tokens)
	}
	if len(l.Perfil.Sucursales) != 3 || l.Perfil.Empleado.Rol.Codigo != "ADMINISTRADOR" ||
		!slices.Contains(l.Perfil.Permisos, "roles.gestionar") || !l.Perfil.Empleado.EsPropietario {
		t.Errorf("perfil del administrador inesperado: %+v", l.Perfil)
	}

	r := como(l, "").llamar(t, http.MethodGet, "/auth/me", nil)
	esperar(t, r, http.StatusOK)
	var p openapi.Perfil
	r.json(t, &p)
	if p.Usuario.Id != l.Perfil.Usuario.Id {
		t.Error("GET /auth/me debe devolver al mismo usuario")
	}

	esperarError(t, cliente{}.llamar(t, http.MethodGet, "/auth/me", nil), http.StatusUnauthorized, "NO_AUTENTICADO")
	esperarError(t, cliente{token: "basura"}.llamar(t, http.MethodGet, "/auth/me", nil), http.StatusUnauthorized, "NO_AUTENTICADO")
}

func TestLoginFallidoYBloqueo(t *testing.T) {
	esperarError(t, cliente{}.llamar(t, http.MethodPost, "/auth/login",
		map[string]any{"email": cajeroEmail, "password": "incorrecta"}), http.StatusUnauthorized, "NO_AUTENTICADO")

	for i := 0; i < 5; i++ {
		esperarError(t, cliente{}.llamar(t, http.MethodPost, "/auth/login",
			map[string]any{"email": "nadie@culturafit.test", "password": "12345678"}), http.StatusUnauthorized, "NO_AUTENTICADO")
	}
	esperarError(t, cliente{}.llamar(t, http.MethodPost, "/auth/login",
		map[string]any{"email": "nadie@culturafit.test", "password": "12345678"}), http.StatusTooManyRequests, "DEMASIADOS_INTENTOS")
}

func TestRefreshRotaYToleraReintento(t *testing.T) {
	l := login(t, cajeroEmail, passwordDemo, nil)

	refrescar := func(token string) (openapi.TokenPar, resp) {
		r := cliente{}.llamar(t, http.MethodPost, "/auth/refresh", map[string]any{"refresh_token": token})
		var tp openapi.TokenPar
		if r.status == http.StatusOK {
			r.json(t, &tp)
		}
		return tp, r
	}

	t2, r := refrescar(l.Tokens.RefreshToken)
	esperar(t, r, http.StatusOK)
	if t2.RefreshToken == l.Tokens.RefreshToken {
		t.Fatal("el refresh token debe rotar")
	}
	_, r = refrescar(l.Tokens.RefreshToken)
	esperar(t, r, http.StatusOK) // reintento con el anterior dentro de la ventana de gracia

	esperar(t, cliente{token: t2.AccessToken}.llamar(t, http.MethodGet, "/auth/me", nil), http.StatusOK)

	_, r = refrescar("token-que-no-existe-0000000000000000")
	esperarError(t, r, http.StatusUnauthorized, "NO_AUTENTICADO")
}

func TestLogoutRevocaDeInmediato(t *testing.T) {
	l := login(t, cajeroEmail, passwordDemo, nil)
	k := como(l, "")
	esperar(t, k.llamar(t, http.MethodGet, "/auth/me", nil), http.StatusOK)
	esperar(t, k.llamar(t, http.MethodPost, "/auth/logout", nil), http.StatusNoContent)
	esperarError(t, k.llamar(t, http.MethodGet, "/auth/me", nil), http.StatusUnauthorized, "NO_AUTENTICADO")
	esperarError(t, cliente{}.llamar(t, http.MethodPost, "/auth/refresh",
		map[string]any{"refresh_token": l.Tokens.RefreshToken}), http.StatusUnauthorized, "NO_AUTENTICADO")
}

func TestCajeroSoloOperaSuSucursal(t *testing.T) {
	l := login(t, cajeroEmail, passwordDemo, nil)
	if len(l.Perfil.Sucursales) != 1 || l.Perfil.Sucursales[0].Codigo != "S01" {
		t.Fatalf("el cajero solo debe ver la Sucursal 1: %+v", l.Perfil.Sucursales)
	}
	s1 := sucursalPorCodigo(t, l.Perfil, "S01")

	r := como(l, s1).llamar(t, http.MethodGet, "/metodos-pago", nil)
	esperar(t, r, http.StatusOK)
	var mp struct{ Data []openapi.MetodoPago }
	r.json(t, &mp)
	if len(mp.Data) != 5 || !mp.Data[0].Habilitado || mp.Data[0].Codigo != "EFECTIVO" {
		t.Errorf("métodos de pago: %+v", mp.Data)
	}

	esperarError(t, como(l, idSucursalBD(t, "S02")).llamar(t, http.MethodGet, "/metodos-pago", nil),
		http.StatusForbidden, "SUCURSAL_NO_PERMITIDA")
	esperarError(t, como(l, "").llamar(t, http.MethodGet, "/roles", nil), http.StatusForbidden, "SIN_PERMISO")

	r = como(l, s1).llamar(t, http.MethodGet, "/series", nil)
	esperar(t, r, http.StatusOK)
	var ss struct{ Data []openapi.Serie }
	r.json(t, &ss)
	if len(ss.Data) != 5 {
		t.Errorf("la Sucursal 1 tiene 5 series, se obtuvieron %d", len(ss.Data))
	}
}

func TestEmpresaYSucursales(t *testing.T) {
	k := como(login(t, adminEmail, passwordDemo, nil), "")
	r := k.llamar(t, http.MethodGet, "/empresa", nil)
	esperar(t, r, http.StatusOK)
	var e openapi.Empresa
	r.json(t, &e)
	if e.Ruc == nil || *e.Ruc != "20000000001" || e.Configuracion.IgvPorcentaje != "18.00" ||
		e.Configuracion.MontoBoletaIdentificar != "700.00" || e.TotalSucursales != 3 || len(e.CuentasCobro) != 1 {
		t.Errorf("empresa inesperada: %+v", e)
	}
	r = k.llamar(t, http.MethodGet, "/sucursales", nil)
	esperar(t, r, http.StatusOK)
}

func TestDispositivoYCambioDeCajeroPorPin(t *testing.T) {
	disp := map[string]any{"dispositivo": map[string]any{
		"identificador": "tablet-caja1-0001", "nombre": "Tablet caja 1", "plataforma": "ANDROID", "version_app": "1.0.0"}}
	admin := login(t, adminEmail, passwordDemo, disp)
	if admin.Dispositivo == nil || admin.Dispositivo.CajaId == nil || len(admin.Dispositivo.Series) != 5 {
		t.Fatalf("el login debe registrar el dispositivo con la caja única de la sucursal y sus 5 series: %+v", admin.Dispositivo)
	}
	s1 := sucursalPorCodigo(t, admin.Perfil, "S01")
	k := como(admin, s1)

	// Reregistrar el mismo equipo no lo duplica
	r := k.llamar(t, http.MethodPost, "/dispositivos", map[string]any{
		"identificador": "tablet-caja1-0001", "nombre": "Tablet caja 1 (renombrada)", "plataforma": "ANDROID"})
	esperar(t, r, http.StatusOK)
	var d openapi.Dispositivo
	r.json(t, &d)
	if d.Id != admin.Dispositivo.Id {
		t.Error("el mismo identificador debe actualizar el dispositivo, no crear otro")
	}

	cajeroID := idEmpleado(t, k, cajeroEmail)
	esperarError(t, k.llamar(t, http.MethodPost, "/auth/pin", map[string]any{"empleado_id": cajeroID, "pin": "9999"}),
		http.StatusUnauthorized, "NO_AUTENTICADO")

	r = k.llamar(t, http.MethodPost, "/auth/pin", map[string]any{"empleado_id": cajeroID, "pin": pinCajero})
	esperar(t, r, http.StatusOK)
	var cajero openapi.LoginResponse
	r.json(t, &cajero)
	if string(cajero.Perfil.Usuario.Email) != cajeroEmail || cajero.Perfil.Empleado.Rol.Codigo != "CAJERO" {
		t.Errorf("el PIN debe abrir sesión del cajero: %+v", cajero.Perfil)
	}
	esperarError(t, k.llamar(t, http.MethodGet, "/auth/me", nil), http.StatusUnauthorized, "NO_AUTENTICADO")
	esperar(t, como(cajero, s1).llamar(t, http.MethodGet, "/auth/me", nil), http.StatusOK)

	sinDispositivo := como(login(t, adminEmail, passwordDemo, nil), s1)
	esperarError(t, sinDispositivo.llamar(t, http.MethodPost, "/auth/pin", map[string]any{"empleado_id": cajeroID, "pin": pinCajero}),
		http.StatusUnprocessableEntity, "CF004")
}

func idEmpleado(t *testing.T, admin cliente, email string) string {
	t.Helper()
	r := admin.llamar(t, http.MethodGet, "/empleados?q="+email, nil)
	esperar(t, r, http.StatusOK)
	var p openapi.PaginaEmpleados
	r.json(t, &p)
	for _, e := range p.Data {
		if string(e.Usuario.Email) == email {
			return e.Id.String()
		}
	}
	t.Fatalf("empleado %s no encontrado", email)
	return ""
}

func TestRolesYEmpleados(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	k := como(admin, "")

	r := k.llamar(t, http.MethodGet, "/permisos", nil)
	esperar(t, r, http.StatusOK)
	var ps struct{ Data []openapi.Permiso }
	r.json(t, &ps)
	if len(ps.Data) < 40 {
		t.Errorf("catálogo de permisos incompleto: %d", len(ps.Data))
	}

	r = k.llamar(t, http.MethodPost, "/roles", map[string]any{
		"codigo": "INVENTARIADOR", "nombre": "Inventariador", "permisos": []string{"productos.ver", "inventario.ver"}})
	esperar(t, r, http.StatusCreated)
	var rol openapi.Rol
	r.json(t, &rol)
	if len(rol.Permisos) != 2 || rol.EsSistema {
		t.Errorf("rol creado: %+v", rol)
	}

	esperarError(t, k.llamar(t, http.MethodPost, "/roles", map[string]any{
		"codigo": "RARO", "nombre": "Raro", "permisos": []string{"volar.alto"}}), http.StatusBadRequest, "VALIDACION")
	esperarError(t, k.llamar(t, http.MethodPost, "/roles", map[string]any{
		"codigo": "INVENTARIADOR", "nombre": "Otro"}), http.StatusConflict, "DUPLICADO")
	esperarError(t, k.llamar(t, http.MethodPatch, "/roles/"+admin.Perfil.Empleado.Rol.Id.String(),
		map[string]any{"permisos": []string{"ventas.ver"}}), http.StatusUnprocessableEntity, "CF004")

	s2 := sucursalPorCodigo(t, admin.Perfil, "S02")
	r = k.llamar(t, http.MethodPost, "/empleados", map[string]any{
		"email": "inventario@culturafit.test", "nombres": "Inventario", "password": "Inventario#2026",
		"rol_id": rol.Id, "sucursales": []string{s2}, "cargo": "Auxiliar"})
	esperar(t, r, http.StatusCreated)
	var emp openapi.Empleado
	r.json(t, &emp)

	esperarError(t, k.llamar(t, http.MethodPost, "/empleados", map[string]any{
		"email": "inventario@culturafit.test", "nombres": "Repetido", "rol_id": rol.Id, "todas_sucursales": true}),
		http.StatusConflict, "DUPLICADO")

	nuevo := login(t, "inventario@culturafit.test", "Inventario#2026", nil)
	if len(nuevo.Perfil.Permisos) != 2 || len(nuevo.Perfil.Sucursales) != 1 || nuevo.Perfil.Sucursales[0].Codigo != "S02" {
		t.Errorf("el nuevo empleado debe heredar permisos y sucursal: %+v", nuevo.Perfil)
	}
	esperar(t, como(nuevo, s2).llamar(t, http.MethodGet, "/series", nil), http.StatusOK)

	r = k.llamar(t, http.MethodPatch, "/empleados/"+emp.Id.String(), map[string]any{"activo": false})
	esperar(t, r, http.StatusOK)
	esperarError(t, como(nuevo, "").llamar(t, http.MethodGet, "/auth/me", nil), http.StatusUnauthorized, "NO_AUTENTICADO")
	esperarError(t, cliente{}.llamar(t, http.MethodPost, "/auth/login",
		map[string]any{"email": "inventario@culturafit.test", "password": "Inventario#2026"}), http.StatusForbidden, "SIN_PERMISO")

	esperarError(t, k.llamar(t, http.MethodPatch, "/empleados/"+admin.Perfil.Empleado.Id.String(), map[string]any{"activo": false}),
		http.StatusUnprocessableEntity, "CF004")

	var auditados int
	if err := bd.QueryRow(context.Background(),
		`SELECT count(*) FROM auditoria WHERE tabla = 'roles' AND accion = 'I' AND usuario_id = $1`,
		admin.Perfil.Usuario.Id).Scan(&auditados); err != nil || auditados == 0 {
		t.Errorf("la auditoría debe registrar al administrador como autor del rol (%d, %v)", auditados, err)
	}
}

func TestPasswordYPreferencias(t *testing.T) {
	admin := como(login(t, adminEmail, passwordDemo, nil), "")
	var vendedor string
	if err := bd.QueryRow(context.Background(),
		`SELECT r.id::text FROM roles r JOIN empresas e ON e.id = r.empresa_id WHERE e.ruc = '20000000001' AND r.codigo = 'VENDEDOR'`).
		Scan(&vendedor); err != nil {
		t.Fatal(err)
	}
	esperar(t, admin.llamar(t, http.MethodPost, "/empleados", map[string]any{
		"email": "vendedora@culturafit.test", "nombres": "Vendedora", "password": "Vendedora#2026",
		"rol_id": vendedor, "todas_sucursales": true}), http.StatusCreated)

	a := como(login(t, "vendedora@culturafit.test", "Vendedora#2026", nil), "")
	b := como(login(t, "vendedora@culturafit.test", "Vendedora#2026", nil), "")

	esperarError(t, a.llamar(t, http.MethodPost, "/auth/password",
		map[string]any{"password_actual": "equivocada", "password_nueva": "Nueva#2026x"}), http.StatusBadRequest, "VALIDACION")
	esperar(t, a.llamar(t, http.MethodPost, "/auth/password",
		map[string]any{"password_actual": "Vendedora#2026", "password_nueva": "Nueva#2026x"}), http.StatusNoContent)
	esperar(t, a.llamar(t, http.MethodGet, "/auth/me", nil), http.StatusOK)
	esperarError(t, b.llamar(t, http.MethodGet, "/auth/me", nil), http.StatusUnauthorized, "NO_AUTENTICADO")
	login(t, "vendedora@culturafit.test", "Nueva#2026x", nil)

	esperar(t, a.llamar(t, http.MethodPatch, "/auth/me/preferencias", map[string]any{"modo_oscuro": true}), http.StatusOK)
	r := a.llamar(t, http.MethodGet, "/auth/me", nil)
	var p openapi.Perfil
	r.json(t, &p)
	if p.Preferencias.ModoOscuro == nil || !*p.Preferencias.ModoOscuro {
		t.Error("modo oscuro debe persistir")
	}
}

// Un usuario con acceso a dos empresas cambia de contexto y queda aislado en la nueva.
func TestCambioDeEmpresaYAislamiento(t *testing.T) {
	// Sentencias separadas: los roles los crea el trigger de provisionamiento y no
	// serían visibles dentro de la misma sentencia (CTE).
	ctx := context.Background()
	var empresa2, sucursal2 string
	if err := bd.QueryRow(ctx, `INSERT INTO empresas (razon_social, nombre_comercial)
		VALUES ('OTRA EMPRESA SAC', 'Otra Tienda') RETURNING id::text`).Scan(&empresa2); err != nil {
		t.Fatal(err)
	}
	if err := bd.QueryRow(ctx, `INSERT INTO sucursales (empresa_id, codigo, nombre, es_principal)
		VALUES ($1, 'P01', 'Principal', true) RETURNING id::text`, empresa2).Scan(&sucursal2); err != nil {
		t.Fatal(err)
	}
	if _, err := bd.Exec(ctx, `INSERT INTO empleados (empresa_id, usuario_id, rol_id, todas_sucursales)
		SELECT $1, u.id, r.id, true FROM usuarios u
		  JOIN roles r ON r.empresa_id = $1 AND r.codigo = 'ADMINISTRADOR'
		 WHERE u.email = 'admin@culturafit.test'`, empresa2); err != nil {
		t.Fatal(err)
	}

	original := login(t, adminEmail, passwordDemo, nil)
	if len(original.Empresas) != 2 {
		t.Fatalf("el administrador debe ver 2 empresas: %+v", original.Empresas)
	}
	r := como(original, "").llamar(t, http.MethodPost, "/auth/contexto", map[string]any{"empresa_id": empresa2})
	esperar(t, r, http.StatusOK)
	var otra openapi.LoginResponse
	r.json(t, &otra)
	if otra.Perfil.Empresa.Id.String() != empresa2 || len(otra.Perfil.Sucursales) != 1 {
		t.Fatalf("contexto nuevo inesperado: %+v", otra.Perfil)
	}
	esperarError(t, como(original, "").llamar(t, http.MethodGet, "/auth/me", nil), http.StatusUnauthorized, "NO_AUTENTICADO")

	k := como(otra, sucursal2)
	r = k.llamar(t, http.MethodGet, "/roles", nil)
	var roles struct{ Data []openapi.Rol }
	r.json(t, &roles)
	for _, x := range roles.Data {
		if x.Codigo == "INVENTARIADOR" {
			t.Error("los roles de otra empresa no deben verse")
		}
	}
	esperarError(t, como(otra, idSucursalBD(t, "S01")).llamar(t, http.MethodGet, "/series", nil),
		http.StatusForbidden, "SUCURSAL_NO_PERMITIDA")
	esperar(t, k.llamar(t, http.MethodGet, "/metodos-pago", nil), http.StatusOK)
}
