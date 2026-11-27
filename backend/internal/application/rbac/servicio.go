// Package rbac implementa la administración de roles, permisos y empleados.
package rbac

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"slices"
	"strings"
	"time"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/application/contexto"
	domain "culturafit/backend/internal/domain/auth"
	"culturafit/backend/internal/domain/shared"
)

type EnviadorCorreo interface {
	Enviar(ctx context.Context, para, asunto, cuerpoTexto string) error
}

type Dependencias struct {
	Tx           application.TxManager
	Roles        domain.RolRepositorio
	Empleados    domain.EmpleadoRepositorio
	Usuarios     domain.UsuarioRepositorio
	Sesiones     domain.SesionRepositorio
	Invitaciones domain.InvitacionRepositorio
	Contexto     contexto.Consultas
	Correo       EnviadorCorreo
	Hasher       domain.HasherPassword
	Reloj        application.Reloj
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

func (s *Servicio) Permisos(ctx context.Context) ([]domain.Permiso, error) {
	return s.d.Roles.Catalogo(ctx)
}

func (s *Servicio) Roles(ctx context.Context) ([]domain.Rol, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	return s.d.Roles.Listar(ctx, a.EmpresaID)
}

func (s *Servicio) CrearRol(ctx context.Context, c domain.CambiosRol) (domain.Rol, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Rol{}, err
	}
	if c.Codigo == nil || c.Nombre == nil {
		return domain.Rol{}, shared.Validacion("Código y nombre son obligatorios",
			shared.ErrorCampo{Campo: "codigo", Mensaje: "obligatorio"}, shared.ErrorCampo{Campo: "nombre", Mensaje: "obligatorio"})
	}
	if c.Permisos == nil {
		c.Permisos = &[]string{}
	}
	catalogo, err := s.codigosPermisos(ctx)
	if err != nil {
		return domain.Rol{}, err
	}
	rol, err := domain.Rol{ID: shared.NuevoID(), EmpresaID: a.EmpresaID, Activo: true}.Aplicar(c, catalogo)
	if err != nil {
		return domain.Rol{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error { return s.d.Roles.Crear(ctx, rol) })
	if err != nil {
		return domain.Rol{}, err
	}
	return s.d.Roles.PorID(ctx, a.EmpresaID, rol.ID)
}

func (s *Servicio) ActualizarRol(ctx context.Context, id shared.ID, c domain.CambiosRol) (domain.Rol, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Rol{}, err
	}
	catalogo, err := s.codigosPermisos(ctx)
	if err != nil {
		return domain.Rol{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		actual, err := s.d.Roles.PorID(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		nuevo, err := actual.Aplicar(c, catalogo)
		if err != nil {
			return err
		}
		return s.d.Roles.Actualizar(ctx, nuevo)
	})
	if err != nil {
		return domain.Rol{}, err
	}
	return s.d.Roles.PorID(ctx, a.EmpresaID, id)
}

func (s *Servicio) codigosPermisos(ctx context.Context) ([]string, error) {
	ps, err := s.d.Roles.Catalogo(ctx)
	if err != nil {
		return nil, err
	}
	codigos := make([]string, len(ps))
	for i, p := range ps {
		codigos[i] = p.Codigo
	}
	return codigos, nil
}

// ---------------------------------------------------------------- Empleados

func (s *Servicio) Empleados(ctx context.Context, texto string, limite int, cursor string) (application.Pagina[domain.EmpleadoConUsuario], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.EmpleadoConUsuario]{}, err
	}
	items, sig, err := s.d.Empleados.Listar(ctx, a.EmpresaID, texto, limite, cursor)
	return application.Pagina[domain.EmpleadoConUsuario]{Items: items, Siguiente: sig}, err
}

type CrearEmpleado struct {
	Email                    string
	Nombres                  string
	Apellidos                string
	Telefono                 string
	Password                 string
	RolID                    shared.ID
	Cargo                    string
	TodasSucursales          bool
	Sucursales               []shared.ID
	SucursalPredeterminadaID *shared.ID
	Pin                      string
}

// CrearEmpleado vincula un usuario existente (mismo correo) o crea uno nuevo.
func (s *Servicio) CrearEmpleado(ctx context.Context, cmd CrearEmpleado) (domain.EmpleadoConUsuario, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.EmpleadoConUsuario{}, err
	}
	e := domain.Empleado{
		ID: shared.NuevoID(), EmpresaID: a.EmpresaID, RolID: cmd.RolID, Cargo: cmd.Cargo,
		TodasSucursales: cmd.TodasSucursales, Sucursales: unicos(cmd.Sucursales),
		SucursalPredeterminadaID: cmd.SucursalPredeterminadaID, Activo: true,
	}
	if err := s.validarAsignacion(ctx, &e); err != nil {
		return domain.EmpleadoConUsuario{}, err
	}
	if cmd.Pin != "" {
		if e.PinHash, err = s.d.Hasher.Hash(cmd.Pin); err != nil {
			return domain.EmpleadoConUsuario{}, err
		}
	}

	email := strings.ToLower(strings.TrimSpace(cmd.Email))
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		u, err := s.d.Usuarios.PorEmail(ctx, email)
		switch {
		case esNoEncontrado(err):
			if cmd.Password == "" {
				return shared.Validacion("El correo no tiene usuario: indique una contraseña inicial",
					shared.ErrorCampo{Campo: "password", Mensaje: "obligatoria para usuarios nuevos"})
			}
			hash, err := s.d.Hasher.Hash(cmd.Password)
			if err != nil {
				return err
			}
			u = domain.Usuario{ID: shared.NuevoID(), Email: email, PasswordHash: hash, Nombres: cmd.Nombres,
				Apellidos: cmd.Apellidos, Telefono: cmd.Telefono, Activo: true}
			if err := s.d.Usuarios.Crear(ctx, u); err != nil {
				return err
			}
		case err != nil:
			return err
		default:
			if _, err := s.d.Empleados.PorUsuarioYEmpresa(ctx, u.ID, a.EmpresaID); err == nil {
				return shared.Conflicto(shared.CodigoDuplicado, "Ese usuario ya es empleado de la empresa")
			} else if !esNoEncontrado(err) {
				return err
			}
		}
		e.UsuarioID = u.ID
		return s.d.Empleados.Crear(ctx, e)
	})
	if err != nil {
		return domain.EmpleadoConUsuario{}, err
	}
	return s.d.Empleados.PorID(ctx, a.EmpresaID, e.ID)
}

type ActualizarEmpleado struct {
	RolID                    *shared.ID
	Cargo                    *string
	TodasSucursales          *bool
	Sucursales               *[]shared.ID
	SucursalPredeterminadaID *shared.ID
	Pin                      *string
	Activo                   *bool
}

func (s *Servicio) ActualizarEmpleado(ctx context.Context, id shared.ID, cmd ActualizarEmpleado) (domain.EmpleadoConUsuario, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.EmpleadoConUsuario{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		actual, err := s.d.Empleados.PorID(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		e := actual.Empleado

		desactiva := cmd.Activo != nil && !*cmd.Activo && e.Activo
		cambiaRol := cmd.RolID != nil && *cmd.RolID != e.RolID
		if desactiva && e.ID == a.EmpleadoID {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "No puede desactivarse a sí mismo")
		}
		if e.EsPropietario && (desactiva || cambiaRol) {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El propietario no se puede desactivar ni cambiar de rol")
		}

		if cmd.RolID != nil {
			e.RolID = *cmd.RolID
		}
		if cmd.Cargo != nil {
			e.Cargo = *cmd.Cargo
		}
		if cmd.TodasSucursales != nil {
			e.TodasSucursales = *cmd.TodasSucursales
		}
		if cmd.Sucursales != nil {
			e.Sucursales = unicos(*cmd.Sucursales)
		}
		if cmd.SucursalPredeterminadaID != nil {
			e.SucursalPredeterminadaID = cmd.SucursalPredeterminadaID
		}
		if cmd.Activo != nil {
			e.Activo = *cmd.Activo
		}
		if cmd.Pin != nil {
			if e.PinHash, err = s.d.Hasher.Hash(*cmd.Pin); err != nil {
				return err
			}
		}
		if err := s.validarAsignacion(ctx, &e); err != nil {
			return err
		}
		if err := s.d.Empleados.Actualizar(ctx, e); err != nil {
			return err
		}
		if desactiva {
			empresa := a.EmpresaID
			_, err = s.d.Sesiones.RevocarDeUsuario(ctx, e.UsuarioID, &empresa, nil, s.d.Reloj.Ahora())
		}
		return err
	})
	if err != nil {
		return domain.EmpleadoConUsuario{}, err
	}
	return s.d.Empleados.PorID(ctx, a.EmpresaID, id)
}

type InvitarEmpleadoCmd struct {
	Email                    string
	Nombres                  string
	Apellidos                string
	RolID                    shared.ID
	Cargo                    string
	TodasSucursales          bool
	Sucursales               []shared.ID
	SucursalPredeterminadaID *shared.ID
}

type InvitacionCreada struct {
	domain.Invitacion
	EnlaceDev string
}

func (s *Servicio) ListarInvitaciones(ctx context.Context) ([]domain.Invitacion, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	if s.d.Invitaciones == nil {
		return nil, nil
	}
	return s.d.Invitaciones.Listar(ctx, a.EmpresaID)
}

func (s *Servicio) InvitarEmpleado(ctx context.Context, cmd InvitarEmpleadoCmd) (InvitacionCreada, error) {
	a, err := actor(ctx)
	if err != nil {
		return InvitacionCreada{}, err
	}
	if s.d.Invitaciones == nil {
		return InvitacionCreada{}, shared.NoImplementado("Invitaciones no disponibles")
	}
	tmp := domain.Empleado{
		EmpresaID: a.EmpresaID, RolID: cmd.RolID, TodasSucursales: cmd.TodasSucursales,
		Sucursales: unicos(cmd.Sucursales), SucursalPredeterminadaID: cmd.SucursalPredeterminadaID,
	}
	if err := s.validarAsignacion(ctx, &tmp); err != nil {
		return InvitacionCreada{}, err
	}
	email := strings.ToLower(strings.TrimSpace(cmd.Email))
	b := make([]byte, 32)
	if _, err := rand.Read(b); err != nil {
		return InvitacionCreada{}, err
	}
	token := hex.EncodeToString(b)
	sum := sha256.Sum256([]byte(token))
	ahora := s.d.Reloj.Ahora()
	inv := domain.Invitacion{
		ID: shared.NuevoID(), EmpresaID: a.EmpresaID, Email: email,
		Nombres: strings.TrimSpace(cmd.Nombres), Apellidos: strings.TrimSpace(cmd.Apellidos),
		RolID: cmd.RolID, Cargo: strings.TrimSpace(cmd.Cargo),
		TodasSucursales: cmd.TodasSucursales, SucursalesIDs: tmp.Sucursales,
		SucursalPredeterminadaID: cmd.SucursalPredeterminadaID,
		TokenHash: hex.EncodeToString(sum[:]), Estado: "PENDIENTE",
		InvitadoPor: a.UsuarioID, ExpiraEn: ahora.Add(72 * time.Hour), CreatedAt: ahora,
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if u, err := s.d.Usuarios.PorEmail(ctx, email); err == nil {
			if _, err := s.d.Empleados.PorUsuarioYEmpresa(ctx, u.ID, a.EmpresaID); err == nil {
				return shared.Conflicto(shared.CodigoDuplicado, "Ese usuario ya es empleado de la empresa")
			}
		}
		return s.d.Invitaciones.Crear(ctx, inv)
	})
	if err != nil {
		return InvitacionCreada{}, err
	}
	rol, _ := s.d.Roles.PorID(ctx, a.EmpresaID, cmd.RolID)
	inv.RolCodigo, inv.RolNombre = rol.Codigo, rol.Nombre

	baseURL := strings.TrimRight(s.d.AppPublicURL, "/")
	if baseURL == "" {
		baseURL = "http://localhost:3000"
	}
	enlace := baseURL + "/invitacion?token=" + token
	if s.d.Correo != nil {
		_ = s.d.Correo.Enviar(ctx, inv.Email, "Invitación a Cultura Fit",
			fmt.Sprintf("Hola %s,\n\nFuiste invitado a unirte al equipo en Cultura Fit (%s). Acepta tu invitación en:\n%s\n\nCódigo: %s\n",
				inv.Nombres, rol.Nombre, enlace, token))
	}
	out := InvitacionCreada{Invitacion: inv}
	if !s.d.Produccion {
		out.EnlaceDev = enlace
	}
	return out, nil
}

func (s *Servicio) RevocarInvitacion(ctx context.Context, id shared.ID) error {
	a, err := actor(ctx)
	if err != nil {
		return err
	}
	if s.d.Invitaciones == nil {
		return nil
	}
	return s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		return s.d.Invitaciones.Revocar(ctx, a.EmpresaID, id)
	})
}

// validarAsignacion: el rol y las sucursales deben ser de la empresa y la
// sucursal predeterminada debe estar entre las permitidas.
func (s *Servicio) validarAsignacion(ctx context.Context, e *domain.Empleado) error {
	rol, err := s.d.Roles.PorID(ctx, e.EmpresaID, e.RolID)
	if esNoEncontrado(err) {
		return shared.Validacion("El rol no existe", shared.ErrorCampo{Campo: "rol_id", Mensaje: "no pertenece a la empresa"})
	}
	if err != nil {
		return err
	}
	if !rol.Activo {
		return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El rol está desactivado")
	}

	permitidas := e.Sucursales
	if e.TodasSucursales {
		permitidas = nil
	} else {
		if len(e.Sucursales) == 0 {
			return shared.Validacion("Asigne al menos una sucursal o todas",
				shared.ErrorCampo{Campo: "sucursales", Mensaje: "vacío"})
		}
		existentes, err := s.d.Contexto.Sucursales(ctx, e.EmpresaID, e.Sucursales)
		if err != nil {
			return err
		}
		if len(existentes) != len(e.Sucursales) {
			return shared.Validacion("Hay sucursales que no pertenecen a la empresa",
				shared.ErrorCampo{Campo: "sucursales", Mensaje: "sucursal inexistente"})
		}
	}
	if p := e.SucursalPredeterminadaID; p != nil && permitidas != nil && !slices.Contains(permitidas, *p) {
		return shared.Validacion("La sucursal predeterminada debe estar entre las permitidas",
			shared.ErrorCampo{Campo: "sucursal_predeterminada_id", Mensaje: "no permitida"})
	}
	return nil
}

func actor(ctx context.Context) (shared.Actor, error) {
	a, ok := application.ActorDesde(ctx)
	if !ok || !a.Autenticado() {
		return a, shared.NoAutenticado(shared.CodigoNoAutenticado, "Se requiere autenticación")
	}
	return a, nil
}

func unicos(ids []shared.ID) []shared.ID {
	r := make([]shared.ID, 0, len(ids))
	for _, id := range ids {
		if !slices.Contains(r, id) {
			r = append(r, id)
		}
	}
	return r
}

func esNoEncontrado(err error) bool {
	return err != nil && shared.Como(err).Tipo == shared.TipoNoEncontrado
}
