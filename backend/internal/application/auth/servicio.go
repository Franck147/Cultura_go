// Package auth implementa los casos de uso de autenticación: login, rotación
// de refresh tokens, cierre de sesión, cambio de empresa, cambio de cajero por
// PIN, perfil y la autenticación de cada petición (Actor + permisos).
package auth

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"strings"
	"time"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/application/contexto"
	domain "culturafit/backend/internal/domain/auth"
	"culturafit/backend/internal/domain/shared"
)

// GraciaRefresh es cuánto se acepta el refresh token anterior tras rotarlo
// (reintentos del POS cuando la respuesta se pierde por la red).
const GraciaRefresh = 30 * time.Second

type Limitador interface {
	Permitido(clave string) bool
	RegistrarFallo(clave string)
	Reiniciar(clave string)
}

type EnviadorCorreo interface {
	Enviar(ctx context.Context, para, asunto, cuerpoTexto string) error
}

type Dependencias struct {
	Tx           application.TxManager
	Usuarios     domain.UsuarioRepositorio
	Empleados    domain.EmpleadoRepositorio
	Sesiones     domain.SesionRepositorio
	Roles        domain.RolRepositorio
	Recuperacion domain.RecuperacionRepositorio
	Invitaciones domain.InvitacionRepositorio
	Contexto     contexto.Consultas
	Correo       EnviadorCorreo
	Hasher       domain.HasherPassword
	Tokens       domain.EmisorTokens
	// Limitador cuenta fallos por cuenta (correo, PIN, contraseña); LimitadorIP,
	// con un tope mayor, por IP: los cajeros de una tienda comparten IP.
	Limitador   Limitador
	LimitadorIP Limitador
	Reloj       application.Reloj
	AccesoTTL   time.Duration
	RefreshTTL  time.Duration
	AppPublicURL string
	Produccion   bool
}

type Servicio struct{ d Dependencias }

func NuevoServicio(d Dependencias) *Servicio {
	if d.Reloj == nil {
		d.Reloj = application.RelojSistema{}
	}
	return &Servicio{d: d}
}

// ---------------------------------------------------------------- Comandos y resultados

type Dispositivo struct {
	Identificador string
	Nombre        string
	Plataforma    string
	VersionApp    string
	CajaID        *shared.ID
}

type IniciarSesion struct {
	Email       string
	Password    string
	EmpresaID   *shared.ID
	Dispositivo *Dispositivo
	IP          string
	UserAgent   string
}

type Tokens struct {
	Acceso          string
	Refresh         string
	AccesoExpiraEn  time.Duration
	RefreshExpiraEn time.Duration
}

type Perfil struct {
	Usuario    domain.Usuario
	Empleado   domain.Empleado
	Empresa    domain.Membresia
	Permisos   []string
	Sucursales []contexto.Sucursal
}

type SesionIniciada struct {
	Tokens      Tokens
	Perfil      Perfil
	Empresas    []domain.Membresia
	Dispositivo *contexto.Dispositivo
}

// ---------------------------------------------------------------- Login

func (s *Servicio) IniciarSesion(ctx context.Context, cmd IniciarSesion) (SesionIniciada, error) {
	email := strings.ToLower(strings.TrimSpace(cmd.Email))
	claveEmail, claveIP := "login:"+email, "login-ip:"+cmd.IP
	if !s.d.Limitador.Permitido(claveEmail) || (s.d.LimitadorIP != nil && !s.d.LimitadorIP.Permitido(claveIP)) {
		return SesionIniciada{}, demasiadosIntentos()
	}

	u, err := s.d.Usuarios.PorEmail(ctx, email)
	if err != nil && !esNoEncontrado(err) {
		return SesionIniciada{}, err
	}
	if !s.d.Hasher.Verificar(u.PasswordHash, cmd.Password) || !u.Activo {
		s.d.Limitador.RegistrarFallo(claveEmail)
		if s.d.LimitadorIP != nil {
			s.d.LimitadorIP.RegistrarFallo(claveIP)
		}
		return SesionIniciada{}, shared.NoAutenticado(shared.CodigoNoAutenticado, "Correo o contraseña incorrectos")
	}
	s.d.Limitador.Reiniciar(claveEmail)
	return s.abrirSesion(ctx, u, cmd.EmpresaID, cmd.Dispositivo, cmd.IP, cmd.UserAgent, nil)
}

// abrirSesion elige la empresa, registra el dispositivo, crea la sesión y arma el perfil.
func (s *Servicio) abrirSesion(ctx context.Context, u domain.Usuario, empresaID *shared.ID, disp *Dispositivo,
	ip, userAgent string, dispositivoID *shared.ID) (SesionIniciada, error) {

	membresias, err := s.d.Empleados.Membresias(ctx, u.ID)
	if err != nil {
		return SesionIniciada{}, err
	}
	if len(membresias) == 0 {
		return SesionIniciada{}, shared.SinPermiso(shared.CodigoSinPermiso, "El usuario no pertenece a ninguna empresa activa")
	}
	elegida := membresias[0]
	if empresaID != nil {
		encontrada := false
		for _, m := range membresias {
			if m.EmpresaID == *empresaID {
				elegida, encontrada = m, true
			}
		}
		if !encontrada {
			return SesionIniciada{}, shared.SinPermiso(shared.CodigoSinPermiso, "No tiene acceso a esa empresa")
		}
	}

	empleado, err := s.d.Empleados.PorUsuarioYEmpresa(ctx, u.ID, elegida.EmpresaID)
	if err != nil {
		return SesionIniciada{}, err
	}
	if !empleado.Habilitado() {
		return SesionIniciada{}, shared.SinPermiso(shared.CodigoSinPermiso, "Su usuario o rol está desactivado en esta empresa")
	}

	ahora := s.d.Reloj.Ahora()
	ctx = application.ConActor(ctx, shared.Actor{UsuarioID: u.ID, EmpresaID: elegida.EmpresaID, EmpleadoID: empleado.ID, IP: ip})

	var r SesionIniciada
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if disp != nil {
			sucursal := empleado.SucursalInicial()
			if sucursal == nil {
				return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El empleado no tiene sucursales asignadas para registrar el dispositivo")
			}
			d, err := contexto.RegistrarDispositivo(ctx, s.d.Contexto, contexto.Dispositivo{
				EmpresaID: elegida.EmpresaID, SucursalID: *sucursal, CajaID: disp.CajaID, Nombre: disp.Nombre,
				Plataforma: disp.Plataforma, Identificador: disp.Identificador, VersionApp: disp.VersionApp, RegistradoPor: u.ID,
			})
			if err != nil {
				return err
			}
			r.Dispositivo, dispositivoID = &d, &d.ID
		}

		tokens, err := s.crearSesion(ctx, u.ID, empleado, dispositivoID, ip, userAgent, ahora)
		if err != nil {
			return err
		}
		r.Tokens = tokens
		return s.d.Usuarios.RegistrarAcceso(ctx, u.ID, ahora)
	})
	if err != nil {
		return SesionIniciada{}, err
	}

	r.Perfil, err = s.perfil(ctx, u, empleado, elegida)
	r.Empresas = membresias
	return r, err
}

func (s *Servicio) crearSesion(ctx context.Context, usuarioID shared.ID, e domain.Empleado, dispositivoID *shared.ID,
	ip, userAgent string, ahora time.Time) (Tokens, error) {

	refresh, hash, err := s.d.Tokens.NuevoRefresh()
	if err != nil {
		return Tokens{}, err
	}
	sesion := domain.Sesion{
		ID: shared.NuevoID(), UsuarioID: usuarioID, EmpresaID: e.EmpresaID, DispositivoID: dispositivoID,
		RefreshTokenHash: hash, IP: ip, UserAgent: userAgent, ExpiraEn: ahora.Add(s.d.RefreshTTL),
	}
	if err := s.d.Sesiones.Crear(ctx, sesion); err != nil {
		return Tokens{}, err
	}
	acceso, err := s.d.Tokens.EmitirAcceso(domain.Claims{
		SesionID: sesion.ID, UsuarioID: usuarioID, EmpresaID: e.EmpresaID, EmpleadoID: e.ID, DispositivoID: dispositivoID,
	})
	if err != nil {
		return Tokens{}, err
	}
	return Tokens{Acceso: acceso, Refresh: refresh, AccesoExpiraEn: s.d.AccesoTTL, RefreshExpiraEn: s.d.RefreshTTL}, nil
}

// ---------------------------------------------------------------- Refresh / logout

// Refrescar rota el refresh token (el anterior sigue valiendo GraciaRefresh) y
// emite un access token con el estado actual del empleado.
func (s *Servicio) Refrescar(ctx context.Context, refresh string) (Tokens, error) {
	var t Tokens
	err := s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		ses, err := s.d.Sesiones.PorRefreshHash(ctx, s.d.Tokens.HashRefresh(refresh), GraciaRefresh)
		if esNoEncontrado(err) {
			return sesionInvalida()
		}
		if err != nil {
			return err
		}
		ahora := s.d.Reloj.Ahora()
		if !ses.Vigente(ahora) {
			return sesionInvalida()
		}
		cs, err := s.d.Sesiones.Contexto(ctx, ses.ID)
		if err != nil {
			return err
		}
		if !cs.UsuarioActivo || !cs.Empleado.Habilitado() {
			return sesionInvalida()
		}

		nuevo, hash, err := s.d.Tokens.NuevoRefresh()
		if err != nil {
			return err
		}
		if err := s.d.Sesiones.Rotar(ctx, ses.ID, hash, ahora.Add(s.d.RefreshTTL)); err != nil {
			return err
		}
		acceso, err := s.d.Tokens.EmitirAcceso(domain.Claims{
			SesionID: ses.ID, UsuarioID: ses.UsuarioID, EmpresaID: ses.EmpresaID,
			EmpleadoID: cs.Empleado.ID, DispositivoID: ses.DispositivoID,
		})
		t = Tokens{Acceso: acceso, Refresh: nuevo, AccesoExpiraEn: s.d.AccesoTTL, RefreshExpiraEn: s.d.RefreshTTL}
		return err
	})
	return t, err
}

func (s *Servicio) CerrarSesion(ctx context.Context, refresh string, todas bool) error {
	a, err := requerirActor(ctx)
	if err != nil {
		return err
	}
	ahora := s.d.Reloj.Ahora()
	return s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if todas {
			_, err := s.d.Sesiones.RevocarDeUsuario(ctx, a.UsuarioID, nil, nil, ahora)
			return err
		}
		id := a.SesionID
		if refresh != "" {
			ses, err := s.d.Sesiones.PorRefreshHash(ctx, s.d.Tokens.HashRefresh(refresh), 0)
			if err != nil && !esNoEncontrado(err) {
				return err
			}
			if err == nil && ses.UsuarioID == a.UsuarioID {
				id = ses.ID
			}
		}
		return s.d.Sesiones.Revocar(ctx, id, ahora)
	})
}

// ---------------------------------------------------------------- Contexto y PIN

// CambiarContexto abre una sesión en otra empresa del usuario y cierra la actual.
func (s *Servicio) CambiarContexto(ctx context.Context, empresaID shared.ID, ip, userAgent string) (SesionIniciada, error) {
	a, err := requerirActor(ctx)
	if err != nil {
		return SesionIniciada{}, err
	}
	u, err := s.d.Usuarios.PorID(ctx, a.UsuarioID)
	if err != nil {
		return SesionIniciada{}, err
	}
	r, err := s.abrirSesion(ctx, u, &empresaID, nil, ip, userAgent, nil)
	if err != nil {
		return SesionIniciada{}, err
	}
	return r, s.d.Sesiones.Revocar(ctx, a.SesionID, s.d.Reloj.Ahora())
}

// CambiarCajeroPorPin: en un POS registrado, otro empleado toma el dispositivo
// con su PIN sin escribir correo y contraseña. La sesión anterior se cierra.
func (s *Servicio) CambiarCajeroPorPin(ctx context.Context, empleadoID shared.ID, pin, ip, userAgent string) (SesionIniciada, error) {
	a, err := requerirActor(ctx)
	if err != nil {
		return SesionIniciada{}, err
	}
	if a.DispositivoID == (shared.ID{}) {
		return SesionIniciada{}, shared.ReglaNegocio(shared.CodigoReglaNegocio, "El cambio por PIN solo funciona en un dispositivo POS registrado")
	}
	clave := "pin:" + a.DispositivoID.String() + ":" + empleadoID.String()
	if !s.d.Limitador.Permitido(clave) {
		return SesionIniciada{}, demasiadosIntentos()
	}

	objetivo, err := s.d.Empleados.PorID(ctx, a.EmpresaID, empleadoID)
	if err != nil && !esNoEncontrado(err) {
		return SesionIniciada{}, err
	}
	if err != nil || objetivo.PinHash == "" || !s.d.Hasher.Verificar(objetivo.PinHash, pin) ||
		!objetivo.PuedeOperar(a.SucursalID) || !objetivo.Usuario.Activo {
		s.d.Limitador.RegistrarFallo(clave)
		return SesionIniciada{}, shared.NoAutenticado(shared.CodigoNoAutenticado, "PIN incorrecto o empleado sin acceso a esta sucursal")
	}
	s.d.Limitador.Reiniciar(clave)

	disp := a.DispositivoID
	ahora := s.d.Reloj.Ahora()
	ctxObj := application.ConActor(ctx, shared.Actor{UsuarioID: objetivo.UsuarioID, EmpresaID: a.EmpresaID, EmpleadoID: objetivo.ID, IP: ip})

	var r SesionIniciada
	err = s.d.Tx.EnTransaccion(ctxObj, func(ctx context.Context) error {
		if err := s.d.Sesiones.Revocar(ctx, a.SesionID, ahora); err != nil {
			return err
		}
		t, err := s.crearSesion(ctx, objetivo.UsuarioID, objetivo.Empleado, &disp, ip, userAgent, ahora)
		r.Tokens = t
		if err != nil {
			return err
		}
		return s.d.Usuarios.RegistrarAcceso(ctx, objetivo.UsuarioID, ahora)
	})
	if err != nil {
		return SesionIniciada{}, err
	}
	membresias, err := s.d.Empleados.Membresias(ctx, objetivo.UsuarioID)
	if err != nil {
		return SesionIniciada{}, err
	}
	r.Empresas = membresias
	r.Perfil, err = s.perfil(ctx, objetivo.Usuario, objetivo.Empleado, membresiaDe(membresias, a.EmpresaID))
	return r, err
}

// ---------------------------------------------------------------- Perfil

func (s *Servicio) Perfil(ctx context.Context) (Perfil, error) {
	a, err := requerirActor(ctx)
	if err != nil {
		return Perfil{}, err
	}
	u, err := s.d.Usuarios.PorID(ctx, a.UsuarioID)
	if err != nil {
		return Perfil{}, err
	}
	e, err := s.d.Empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, a.EmpresaID)
	if err != nil {
		return Perfil{}, err
	}
	membresias, err := s.d.Empleados.Membresias(ctx, a.UsuarioID)
	if err != nil {
		return Perfil{}, err
	}
	return s.perfil(ctx, u, e, membresiaDe(membresias, a.EmpresaID))
}

func (s *Servicio) perfil(ctx context.Context, u domain.Usuario, e domain.Empleado, m domain.Membresia) (Perfil, error) {
	rol, err := s.d.Roles.PorID(ctx, e.EmpresaID, e.RolID)
	if err != nil {
		return Perfil{}, err
	}
	sucursales, err := s.d.Contexto.Sucursales(ctx, e.EmpresaID, e.Sucursales)
	if err != nil {
		return Perfil{}, err
	}
	u.PasswordHash = ""
	return Perfil{Usuario: u, Empleado: e, Empresa: m, Permisos: rol.Permisos, Sucursales: sucursales}, nil
}

func (s *Servicio) ActualizarPreferencias(ctx context.Context, p domain.Preferencias) (domain.Preferencias, error) {
	a, err := requerirActor(ctx)
	if err != nil {
		return p, err
	}
	return p, s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		return s.d.Usuarios.ActualizarPreferencias(ctx, a.UsuarioID, p)
	})
}

// DatosPersonales son los campos que el propio usuario puede editar.
type DatosPersonales struct {
	Nombres        string
	Apellidos      string
	Telefono       string
	Email          string // vacío = no cambia
	PasswordActual string // obligatoria solo si cambia el correo
}

// ActualizarMisDatos edita nombre, apellidos, teléfono y correo del usuario
// autenticado. Cambiar el correo (que es el usuario de acceso) exige la
// contraseña actual y cierra las demás sesiones, como un cambio de contraseña.
func (s *Servicio) ActualizarMisDatos(ctx context.Context, d DatosPersonales) (Perfil, error) {
	a, err := requerirActor(ctx)
	if err != nil {
		return Perfil{}, err
	}
	u, err := s.d.Usuarios.PorID(ctx, a.UsuarioID)
	if err != nil {
		return Perfil{}, err
	}
	nombres := strings.TrimSpace(d.Nombres)
	if nombres == "" {
		return Perfil{}, shared.Validacion("Indica tu nombre", shared.ErrorCampo{Campo: "nombres", Mensaje: "obligatorio"})
	}
	email := strings.ToLower(strings.TrimSpace(d.Email))
	if email == "" {
		email = u.Email
	}
	cambiaCorreo := !strings.EqualFold(email, u.Email)
	if cambiaCorreo {
		if !strings.Contains(email, "@") || strings.ContainsAny(email, " \t") {
			return Perfil{}, shared.Validacion("Correo no válido", shared.ErrorCampo{Campo: "email", Mensaje: "formato inválido"})
		}
		clave := "password:" + a.UsuarioID.String()
		if !s.d.Limitador.Permitido(clave) {
			return Perfil{}, demasiadosIntentos()
		}
		if d.PasswordActual == "" || !s.d.Hasher.Verificar(u.PasswordHash, d.PasswordActual) {
			s.d.Limitador.RegistrarFallo(clave)
			return Perfil{}, shared.Validacion("Para cambiar el correo confirma tu contraseña actual",
				shared.ErrorCampo{Campo: "password_actual", Mensaje: "no coincide"})
		}
		if otro, err := s.d.Usuarios.PorEmail(ctx, email); err == nil && otro.ID != u.ID {
			return Perfil{}, shared.Conflicto(shared.CodigoDuplicado, "Ese correo ya lo usa otra cuenta")
		} else if err != nil && !esNoEncontrado(err) {
			return Perfil{}, err
		}
	}

	u.Nombres, u.Apellidos, u.Telefono, u.Email = nombres, strings.TrimSpace(d.Apellidos), strings.TrimSpace(d.Telefono), email
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if err := s.d.Usuarios.ActualizarDatos(ctx, u); err != nil {
			return err
		}
		if !cambiaCorreo {
			return nil
		}
		excepto := a.SesionID
		_, err := s.d.Sesiones.RevocarDeUsuario(ctx, u.ID, nil, &excepto, s.d.Reloj.Ahora())
		return err
	})
	if err != nil {
		return Perfil{}, err
	}
	return s.Perfil(ctx)
}

// CambiarPassword exige la contraseña actual y cierra las demás sesiones.
func (s *Servicio) CambiarPassword(ctx context.Context, actual, nueva string) error {
	a, err := requerirActor(ctx)
	if err != nil {
		return err
	}
	clave := "password:" + a.UsuarioID.String()
	if !s.d.Limitador.Permitido(clave) {
		return demasiadosIntentos()
	}
	u, err := s.d.Usuarios.PorID(ctx, a.UsuarioID)
	if err != nil {
		return err
	}
	if !s.d.Hasher.Verificar(u.PasswordHash, actual) {
		s.d.Limitador.RegistrarFallo(clave)
		return shared.Validacion("La contraseña actual no es correcta",
			shared.ErrorCampo{Campo: "password_actual", Mensaje: "no coincide"})
	}
	if actual == nueva {
		return shared.Validacion("La nueva contraseña debe ser distinta",
			shared.ErrorCampo{Campo: "password_nueva", Mensaje: "igual a la actual"})
	}
	hash, err := s.d.Hasher.Hash(nueva)
	if err != nil {
		return err
	}
	return s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if err := s.d.Usuarios.ActualizarPassword(ctx, u.ID, hash); err != nil {
			return err
		}
		excepto := a.SesionID
		_, err := s.d.Sesiones.RevocarDeUsuario(ctx, u.ID, nil, &excepto, s.d.Reloj.Ahora())
		return err
	})
}

type SolicitudRecuperacion struct {
	Mensaje   string
	TokenDev  string
	EnlaceDev string
}

func (s *Servicio) SolicitarRecuperacion(ctx context.Context, email, ip string) (SolicitudRecuperacion, error) {
	normalizado := strings.ToLower(strings.TrimSpace(email))
	clave := "recup:" + normalizado
	if s.d.Limitador != nil && !s.d.Limitador.Permitido(clave) {
		return SolicitudRecuperacion{}, demasiadosIntentos()
	}
	if s.d.Limitador != nil {
		s.d.Limitador.RegistrarFallo(clave)
	}
	resp := SolicitudRecuperacion{Mensaje: "Si el correo existe en Cultura Fit, recibirás instrucciones para restablecer tu contraseña."}
	if s.d.Recuperacion == nil {
		return resp, nil
	}
	u, err := s.d.Usuarios.PorEmail(ctx, normalizado)
	if esNoEncontrado(err) || !u.Activo {
		return resp, nil
	}
	if err != nil {
		return SolicitudRecuperacion{}, err
	}
	b := make([]byte, 32)
	if _, err := rand.Read(b); err != nil {
		return SolicitudRecuperacion{}, err
	}
	token := hex.EncodeToString(b)
	sum := sha256.Sum256([]byte(token))
	reg := domain.RecuperacionToken{
		ID: shared.NuevoID(), UsuarioID: u.ID, TokenHash: hex.EncodeToString(sum[:]),
		ExpiraEn: s.d.Reloj.Ahora().Add(time.Hour), IP: ip,
	}
	if err := s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		return s.d.Recuperacion.Crear(ctx, reg)
	}); err != nil {
		return SolicitudRecuperacion{}, err
	}
	baseURL := strings.TrimRight(s.d.AppPublicURL, "/")
	if baseURL == "" {
		baseURL = "http://localhost:3000"
	}
	enlace := baseURL + "/recuperar-clave?token=" + token
	if s.d.Correo != nil {
		_ = s.d.Correo.Enviar(ctx, u.Email, "Recuperar contraseña · Cultura Fit",
			fmt.Sprintf("Hola %s,\n\nUsa este enlace (válido por 1 hora) para restablecer tu contraseña:\n%s\n\nCódigo: %s\n", u.Nombres, enlace, token))
	}
	if !s.d.Produccion {
		resp.TokenDev = token
		resp.EnlaceDev = enlace
	}
	return resp, nil
}

func (s *Servicio) RestablecerClave(ctx context.Context, token, nuevaPassword string) error {
	if s.d.Recuperacion == nil {
		return shared.NoImplementado("Recuperación de contraseña no disponible")
	}
	sum := sha256.Sum256([]byte(strings.TrimSpace(token)))
	hash := hex.EncodeToString(sum[:])
	pwHash, err := s.d.Hasher.Hash(nuevaPassword)
	if err != nil {
		return err
	}
	ahora := s.d.Reloj.Ahora()
	return s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		reg, err := s.d.Recuperacion.PorTokenHash(ctx, hash)
		if esNoEncontrado(err) {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El token de recuperación es inválido")
		}
		if err != nil {
			return err
		}
		if reg.UsadoEn != nil || !ahora.Before(reg.ExpiraEn) {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El token de recuperación ya fue usado o expiró")
		}
		if err := s.d.Usuarios.ActualizarPassword(ctx, reg.UsuarioID, pwHash); err != nil {
			return err
		}
		if err := s.d.Recuperacion.MarcarUsado(ctx, reg.ID, ahora); err != nil {
			return err
		}
		_, err = s.d.Sesiones.RevocarDeUsuario(ctx, reg.UsuarioID, nil, nil, ahora)
		return err
	})
}

func (s *Servicio) AceptarInvitacion(ctx context.Context, token, password, telefono, ip, ua string) (SesionIniciada, error) {
	if s.d.Invitaciones == nil {
		return SesionIniciada{}, shared.NoImplementado("Invitaciones no disponibles")
	}
	sum := sha256.Sum256([]byte(strings.TrimSpace(token)))
	hash := hex.EncodeToString(sum[:])
	ahora := s.d.Reloj.Ahora()
	var usuario domain.Usuario
	var empresaID shared.ID
	err := s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		inv, err := s.d.Invitaciones.PorTokenHash(ctx, hash)
		if esNoEncontrado(err) {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "Invitación inválida o inexistente")
		}
		if err != nil {
			return err
		}
		if inv.Estado != "PENDIENTE" || !ahora.Before(inv.ExpiraEn) {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "La invitación ya fue utilizada, revocada o expiró")
		}
		u, err := s.d.Usuarios.PorEmail(ctx, inv.Email)
		switch {
		case esNoEncontrado(err):
			pwHash, err := s.d.Hasher.Hash(password)
			if err != nil {
				return err
			}
			u = domain.Usuario{
				ID: shared.NuevoID(), Email: inv.Email, PasswordHash: pwHash,
				Nombres: inv.Nombres, Apellidos: inv.Apellidos, Telefono: telefono, Activo: true,
			}
			if err := s.d.Usuarios.Crear(ctx, u); err != nil {
				return err
			}
		case err != nil:
			return err
		default:
			if !u.Activo {
				return shared.SinPermiso(shared.CodigoSinPermiso, "Tu usuario está inactivo")
			}
			if !s.d.Hasher.Verificar(u.PasswordHash, password) {
				return shared.Validacion("Esta cuenta ya existe: ingresa tu contraseña actual para aceptar la invitación",
					shared.ErrorCampo{Campo: "password", Mensaje: "contraseña actual incorrecta"})
			}
		}
		if _, err := s.d.Empleados.PorUsuarioYEmpresa(ctx, u.ID, inv.EmpresaID); esNoEncontrado(err) {
			emp := domain.Empleado{
				ID: shared.NuevoID(), EmpresaID: inv.EmpresaID, UsuarioID: u.ID, RolID: inv.RolID,
				Cargo: inv.Cargo, TodasSucursales: inv.TodasSucursales, Sucursales: inv.SucursalesIDs,
				SucursalPredeterminadaID: inv.SucursalPredeterminadaID, Activo: true,
			}
			if err := s.d.Empleados.Crear(ctx, emp); err != nil {
				return err
			}
		} else if err != nil {
			return err
		}
		if err := s.d.Invitaciones.MarcarAceptada(ctx, inv.ID, ahora); err != nil {
			return err
		}
		usuario = u
		empresaID = inv.EmpresaID
		return nil
	})
	if err != nil {
		return SesionIniciada{}, err
	}
	return s.abrirSesion(ctx, usuario, &empresaID, nil, ip, ua, nil)
}

// ---------------------------------------------------------------- Autenticación por petición

// Autenticar valida el access token contra la sesión vigente (revocar una
// sesión surte efecto de inmediato) y arma el Actor con permisos frescos.
func (s *Servicio) Autenticar(ctx context.Context, token string, sucursalID *shared.ID) (shared.Actor, error) {
	c, err := s.d.Tokens.VerificarAcceso(token)
	if err != nil {
		return shared.Actor{}, err
	}
	cs, err := s.d.Sesiones.Contexto(ctx, c.SesionID)
	if esNoEncontrado(err) {
		return shared.Actor{}, sesionInvalida()
	}
	if err != nil {
		return shared.Actor{}, err
	}
	if !cs.Sesion.Vigente(s.d.Reloj.Ahora()) || !cs.UsuarioActivo || !cs.Empleado.Habilitado() ||
		cs.Empleado.ID != c.EmpleadoID || cs.Sesion.UsuarioID != c.UsuarioID {
		return shared.Actor{}, sesionInvalida()
	}

	a := shared.Actor{
		UsuarioID: c.UsuarioID, EmpresaID: c.EmpresaID, EmpleadoID: c.EmpleadoID,
		SesionID: c.SesionID, Permisos: cs.Permisos,
	}
	if cs.Sesion.DispositivoID != nil {
		a.DispositivoID = *cs.Sesion.DispositivoID
	}
	if sucursalID != nil {
		if !cs.Empleado.PuedeOperar(*sucursalID) {
			return shared.Actor{}, shared.SinPermiso(shared.CodigoSucursalNoPermitida, "No tiene acceso a la sucursal seleccionada")
		}
		a.SucursalID = *sucursalID
	}
	return a, nil
}

// ---------------------------------------------------------------- Utilidades

func requerirActor(ctx context.Context) (shared.Actor, error) {
	a, ok := application.ActorDesde(ctx)
	if !ok || !a.Autenticado() {
		return a, shared.NoAutenticado(shared.CodigoNoAutenticado, "Se requiere autenticación")
	}
	return a, nil
}

func membresiaDe(ms []domain.Membresia, empresaID shared.ID) domain.Membresia {
	for _, m := range ms {
		if m.EmpresaID == empresaID {
			return m
		}
	}
	return domain.Membresia{EmpresaID: empresaID}
}

func esNoEncontrado(err error) bool {
	return err != nil && shared.Como(err).Tipo == shared.TipoNoEncontrado
}

func sesionInvalida() error {
	return shared.NoAutenticado(shared.CodigoNoAutenticado, "La sesión no es válida o fue cerrada; inicie sesión de nuevo")
}

func demasiadosIntentos() error {
	return &shared.Error{Tipo: shared.TipoDemasiadosIntentos, Codigo: "DEMASIADOS_INTENTOS",
		Mensaje: "Demasiados intentos fallidos; espere unos minutos"}
}
