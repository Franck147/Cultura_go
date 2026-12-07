// Package auth modela identidad, pertenencia a empresas, sesiones y permisos (RBAC).
package auth

import (
	"context"
	"slices"
	"time"

	"culturafit/backend/internal/domain/shared"
)

const RolAdministrador = "ADMINISTRADOR"

type Usuario struct {
	ID           shared.ID
	Email        string
	PasswordHash string
	Nombres      string
	Apellidos    string
	Telefono     string
	AvatarURL    string
	Activo       bool
	Preferencias Preferencias
}

type Preferencias struct {
	ModoOscuro bool   `json:"modo_oscuro"`
	Idioma     string `json:"idioma,omitempty"`
}

type Empleado struct {
	ID              shared.ID
	EmpresaID       shared.ID
	UsuarioID       shared.ID
	RolID           shared.ID
	RolCodigo       string
	RolNombre       string
	RolActivo       bool
	Cargo           string
	EsPropietario   bool
	TodasSucursales bool
	// Sucursales es la lista efectiva: si TodasSucursales, todas las activas de la empresa.
	Sucursales               []shared.ID
	SucursalPredeterminadaID *shared.ID
	PinHash                  string
	Activo                   bool
}

// PuedeOperar indica si el empleado puede trabajar en la sucursal del contexto.
func (e Empleado) PuedeOperar(sucursalID shared.ID) bool {
	return e.Habilitado() && slices.Contains(e.Sucursales, sucursalID)
}

// Habilitado: empleado y rol activos.
func (e Empleado) Habilitado() bool { return e.Activo && e.RolActivo }

// SucursalInicial es la sucursal con la que arranca el selector de contexto.
func (e Empleado) SucursalInicial() *shared.ID {
	if e.SucursalPredeterminadaID != nil && slices.Contains(e.Sucursales, *e.SucursalPredeterminadaID) {
		return e.SucursalPredeterminadaID
	}
	if len(e.Sucursales) > 0 {
		s := e.Sucursales[0]
		return &s
	}
	return nil
}

type EmpleadoConUsuario struct {
	Empleado
	Usuario Usuario
}

// Membresia es el acceso de un usuario a una empresa (selector de empresas).
type Membresia struct {
	EmpleadoID      shared.ID
	EmpresaID       shared.ID
	NombreComercial string
	LogoURL         string
	Rol             string
}

type Sesion struct {
	ID               shared.ID
	UsuarioID        shared.ID
	EmpresaID        shared.ID
	DispositivoID    *shared.ID
	RefreshTokenHash string
	IP               string
	UserAgent        string
	ExpiraEn         time.Time
	RevocadaEn       *time.Time
}

func (s Sesion) Vigente(ahora time.Time) bool {
	return s.RevocadaEn == nil && ahora.Before(s.ExpiraEn)
}

// ContextoSesion es lo necesario para autorizar una petición en una sola consulta.
type ContextoSesion struct {
	Sesion        Sesion
	UsuarioActivo bool
	Empleado      Empleado
	Permisos      []string
}

// Claims es lo que viaja firmado en el access token.
type Claims struct {
	SesionID      shared.ID
	UsuarioID     shared.ID
	EmpresaID     shared.ID
	EmpleadoID    shared.ID
	DispositivoID *shared.ID
	ExpiraEn      time.Time
}

type Permiso struct {
	Codigo      string
	Modulo      string
	Accion      string
	Descripcion string
}

type Rol struct {
	ID          shared.ID
	EmpresaID   shared.ID
	Codigo      string
	Nombre      string
	Descripcion string
	EsSistema   bool
	Activo      bool
	Permisos    []string
	Empleados   int
}

// CambiosRol son los campos editables de un rol (nil = sin cambio).
type CambiosRol struct {
	Codigo      *string
	Nombre      *string
	Descripcion *string
	Activo      *bool
	Permisos    *[]string
}

// Aplicar valida y aplica cambios. Los roles de sistema no cambian de código y
// el ADMINISTRADOR conserva siempre todos los permisos y su estado activo, para
// que ninguna empresa quede sin quien la administre.
func (r Rol) Aplicar(c CambiosRol, catalogo []string) (Rol, error) {
	if c.Codigo != nil && *c.Codigo != r.Codigo {
		if r.EsSistema {
			return r, shared.ReglaNegocio(shared.CodigoReglaNegocio, "No se puede cambiar el código de un rol del sistema")
		}
		r.Codigo = *c.Codigo
	}
	if c.Nombre != nil {
		r.Nombre = *c.Nombre
	}
	if c.Descripcion != nil {
		r.Descripcion = *c.Descripcion
	}
	if c.Activo != nil {
		if !*c.Activo && r.Codigo == RolAdministrador {
			return r, shared.ReglaNegocio(shared.CodigoReglaNegocio, "El rol ADMINISTRADOR no se puede desactivar")
		}
		r.Activo = *c.Activo
	}
	if c.Permisos != nil {
		if err := ValidarPermisos(*c.Permisos, catalogo); err != nil {
			return r, err
		}
		if r.Codigo == RolAdministrador && len(normalizar(*c.Permisos)) != len(catalogo) {
			return r, shared.ReglaNegocio(shared.CodigoReglaNegocio, "El rol ADMINISTRADOR debe conservar todos los permisos")
		}
		r.Permisos = normalizar(*c.Permisos)
	}
	return r, nil
}

func ValidarPermisos(permisos, catalogo []string) error {
	var campos []shared.ErrorCampo
	for _, p := range permisos {
		if !slices.Contains(catalogo, p) {
			campos = append(campos, shared.ErrorCampo{Campo: "permisos", Mensaje: "permiso desconocido: " + p})
		}
	}
	if len(campos) > 0 {
		return shared.Validacion("Hay permisos que no existen", campos...)
	}
	return nil
}

func normalizar(permisos []string) []string {
	r := slices.Clone(permisos)
	slices.Sort(r)
	return slices.Compact(r)
}

// ---------------------------------------------------------------- Puertos

type UsuarioRepositorio interface {
	PorEmail(ctx context.Context, email string) (Usuario, error)
	PorID(ctx context.Context, id shared.ID) (Usuario, error)
	Crear(ctx context.Context, u Usuario) error
	ActualizarPassword(ctx context.Context, id shared.ID, hash string) error
	// ActualizarDatos guarda nombre, apellidos, teléfono y correo; si el correo cambia, deja de estar verificado.
	ActualizarDatos(ctx context.Context, u Usuario) error
	ActualizarPreferencias(ctx context.Context, id shared.ID, p Preferencias) error
	RegistrarAcceso(ctx context.Context, id shared.ID, en time.Time) error
}

type EmpleadoRepositorio interface {
	PorUsuarioYEmpresa(ctx context.Context, usuarioID, empresaID shared.ID) (Empleado, error)
	PorID(ctx context.Context, empresaID, id shared.ID) (EmpleadoConUsuario, error)
	Membresias(ctx context.Context, usuarioID shared.ID) ([]Membresia, error)
	Listar(ctx context.Context, empresaID shared.ID, texto string, limite int, cursor string) ([]EmpleadoConUsuario, string, error)
	Crear(ctx context.Context, e Empleado) error
	Actualizar(ctx context.Context, e Empleado) error
}

type SesionRepositorio interface {
	Crear(ctx context.Context, s Sesion) error
	// PorRefreshHash busca (y bloquea) la sesión del token actual o del anterior
	// si se rotó hace menos de `gracia`.
	PorRefreshHash(ctx context.Context, hash string, gracia time.Duration) (Sesion, error)
	Rotar(ctx context.Context, id shared.ID, nuevoHash string, expira time.Time) error
	Revocar(ctx context.Context, id shared.ID, en time.Time) error
	// RevocarDeUsuario revoca las sesiones del usuario (opcionalmente solo de una empresa
	// y exceptuando una sesión). Devuelve cuántas revocó.
	RevocarDeUsuario(ctx context.Context, usuarioID shared.ID, empresaID, excepto *shared.ID, en time.Time) (int, error)
	Contexto(ctx context.Context, sesionID shared.ID) (ContextoSesion, error)
}

type RolRepositorio interface {
	Catalogo(ctx context.Context) ([]Permiso, error)
	Listar(ctx context.Context, empresaID shared.ID) ([]Rol, error)
	PorID(ctx context.Context, empresaID, id shared.ID) (Rol, error)
	Crear(ctx context.Context, r Rol) error
	Actualizar(ctx context.Context, r Rol) error
}

type HasherPassword interface {
	Hash(plano string) (string, error)
	Verificar(hash, plano string) bool
}

type EmisorTokens interface {
	EmitirAcceso(c Claims) (token string, err error)
	VerificarAcceso(token string) (Claims, error)
	NuevoRefresh() (token, hash string, err error)
	HashRefresh(token string) string
}

type RecuperacionToken struct {
	ID        shared.ID
	UsuarioID shared.ID
	TokenHash string
	ExpiraEn  time.Time
	UsadoEn   *time.Time
	IP        string
}

type Invitacion struct {
	ID                       shared.ID
	EmpresaID                shared.ID
	EmpresaNombre            string
	Email                    string
	Nombres                  string
	Apellidos                string
	RolID                    shared.ID
	RolCodigo                string
	RolNombre                string
	Cargo                    string
	TodasSucursales          bool
	SucursalPredeterminadaID *shared.ID
	SucursalesIDs            []shared.ID
	TokenHash                string
	Estado                   string
	InvitadoPor              shared.ID
	ExpiraEn                 time.Time
	AceptadaEn               *time.Time
	CreatedAt                time.Time
}

type RecuperacionRepositorio interface {
	Crear(ctx context.Context, t RecuperacionToken) error
	PorTokenHash(ctx context.Context, hash string) (RecuperacionToken, error)
	MarcarUsado(ctx context.Context, id shared.ID, en time.Time) error
}

type InvitacionRepositorio interface {
	Listar(ctx context.Context, empresaID shared.ID) ([]Invitacion, error)
	Crear(ctx context.Context, i Invitacion) error
	PorTokenHash(ctx context.Context, hash string) (Invitacion, error)
	MarcarAceptada(ctx context.Context, id shared.ID, en time.Time) error
	Revocar(ctx context.Context, empresaID, id shared.ID) error
}
