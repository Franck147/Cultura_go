package postgres

import (
	"context"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"culturafit/backend/internal/domain/auth"
	"culturafit/backend/internal/domain/shared"
)

// ---------------------------------------------------------------- Usuarios

type UsuarioRepo struct{ base }

func NuevoUsuarioRepo(p *pgxpool.Pool) *UsuarioRepo { return &UsuarioRepo{base{p}} }

var _ auth.UsuarioRepositorio = (*UsuarioRepo)(nil)

const columnasUsuario = `u.id, u.email::text, u.password_hash, u.nombres, coalesce(u.apellidos, ''),
	coalesce(u.telefono, ''), coalesce(u.avatar_url, ''), u.activo AND u.deleted_at IS NULL, u.preferencias`

func escanearUsuario(f escaner) (auth.Usuario, error) {
	var u auth.Usuario
	err := f.Scan(&u.ID, &u.Email, &u.PasswordHash, &u.Nombres, &u.Apellidos, &u.Telefono, &u.AvatarURL, &u.Activo, &u.Preferencias)
	return u, Traducir(err)
}

func (r *UsuarioRepo) PorEmail(ctx context.Context, email string) (auth.Usuario, error) {
	return escanearUsuario(Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT `+columnasUsuario+` FROM usuarios u WHERE u.email = $1::text::citext AND u.deleted_at IS NULL`, email))
}

func (r *UsuarioRepo) PorID(ctx context.Context, id shared.ID) (auth.Usuario, error) {
	return escanearUsuario(Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT `+columnasUsuario+` FROM usuarios u WHERE u.id = $1 AND u.deleted_at IS NULL`, id))
}

func (r *UsuarioRepo) Crear(ctx context.Context, u auth.Usuario) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`INSERT INTO usuarios (id, email, password_hash, nombres, apellidos, telefono)
		 VALUES ($1, $2::text::citext, $3, $4, $5, $6)`,
		u.ID, u.Email, u.PasswordHash, u.Nombres, nuloSiVacio(u.Apellidos), nuloSiVacio(u.Telefono))
	return Traducir(err)
}

func (r *UsuarioRepo) ActualizarPassword(ctx context.Context, id shared.ID, hash string) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `UPDATE usuarios SET password_hash = $2 WHERE id = $1`, id, hash)
	return Traducir(err)
}

func (r *UsuarioRepo) ActualizarDatos(ctx context.Context, u auth.Usuario) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE usuarios
		    SET nombres = $2, apellidos = $3, telefono = $4,
		        email_verificado_en = CASE WHEN email = $5::text::citext THEN email_verificado_en END,
		        email = $5::text::citext, updated_at = now()
		  WHERE id = $1 AND deleted_at IS NULL`,
		u.ID, u.Nombres, nuloSiVacio(u.Apellidos), nuloSiVacio(u.Telefono), u.Email)
	return Traducir(err)
}

func (r *UsuarioRepo) ActualizarPreferencias(ctx context.Context, id shared.ID, p auth.Preferencias) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE usuarios SET preferencias = preferencias || $2::jsonb WHERE id = $1`, id, p)
	return Traducir(err)
}

func (r *UsuarioRepo) RegistrarAcceso(ctx context.Context, id shared.ID, en time.Time) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `UPDATE usuarios SET ultimo_acceso_en = $2 WHERE id = $1`, id, en)
	return Traducir(err)
}

// ---------------------------------------------------------------- Empleados

type EmpleadoRepo struct{ base }

func NuevoEmpleadoRepo(p *pgxpool.Pool) *EmpleadoRepo { return &EmpleadoRepo{base{p}} }

var _ auth.EmpleadoRepositorio = (*EmpleadoRepo)(nil)

// La lista de sucursales es la efectiva: con todas_sucursales, todas las activas de la empresa.
const columnasEmpleado = `e.id, e.empresa_id, e.usuario_id, e.rol_id, r.codigo, r.nombre, r.activo, coalesce(e.cargo, ''),
	e.es_propietario, e.todas_sucursales, e.sucursal_predeterminada_id, coalesce(e.pin_hash, ''), e.activo,
	CASE WHEN e.todas_sucursales
	     THEN (SELECT coalesce(array_agg(s.id ORDER BY s.codigo), '{}') FROM sucursales s
	            WHERE s.empresa_id = e.empresa_id AND s.activo AND s.deleted_at IS NULL)
	     ELSE (SELECT coalesce(array_agg(s.id ORDER BY s.codigo), '{}') FROM empleado_sucursales es
	             JOIN sucursales s ON s.id = es.sucursal_id AND s.activo AND s.deleted_at IS NULL
	            WHERE es.empleado_id = e.id)
	END`

func destinosEmpleado(e *auth.Empleado) []any {
	return []any{&e.ID, &e.EmpresaID, &e.UsuarioID, &e.RolID, &e.RolCodigo, &e.RolNombre, &e.RolActivo, &e.Cargo,
		&e.EsPropietario, &e.TodasSucursales, &e.SucursalPredeterminadaID, &e.PinHash, &e.Activo, &e.Sucursales}
}

func (r *EmpleadoRepo) PorUsuarioYEmpresa(ctx context.Context, usuarioID, empresaID shared.ID) (auth.Empleado, error) {
	var e auth.Empleado
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT `+columnasEmpleado+` FROM empleados e JOIN roles r ON r.id = e.rol_id
		 WHERE e.usuario_id = $1 AND e.empresa_id = $2 AND e.deleted_at IS NULL`, usuarioID, empresaID).
		Scan(destinosEmpleado(&e)...)
	return e, Traducir(err)
}

const consultaEmpleadoConUsuario = `SELECT ` + columnasEmpleado + `, ` + columnasUsuario + `
	FROM empleados e JOIN roles r ON r.id = e.rol_id JOIN usuarios u ON u.id = e.usuario_id`

func escanearEmpleadoConUsuario(f escaner) (auth.EmpleadoConUsuario, error) {
	var x auth.EmpleadoConUsuario
	u := &x.Usuario
	dest := append(destinosEmpleado(&x.Empleado),
		&u.ID, &u.Email, &u.PasswordHash, &u.Nombres, &u.Apellidos, &u.Telefono, &u.AvatarURL, &u.Activo, &u.Preferencias)
	err := f.Scan(dest...)
	u.PasswordHash = ""
	return x, Traducir(err)
}

func (r *EmpleadoRepo) PorID(ctx context.Context, empresaID, id shared.ID) (auth.EmpleadoConUsuario, error) {
	return escanearEmpleadoConUsuario(Conexion(ctx, r.pool).QueryRow(ctx,
		consultaEmpleadoConUsuario+` WHERE e.id = $1 AND e.empresa_id = $2 AND e.deleted_at IS NULL`, id, empresaID))
}

func (r *EmpleadoRepo) Membresias(ctx context.Context, usuarioID shared.ID) ([]auth.Membresia, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT e.id, e.empresa_id, em.nombre_comercial, coalesce(em.logo_url, ''), r.nombre
		   FROM empleados e
		   JOIN empresas em ON em.id = e.empresa_id AND em.activo AND em.deleted_at IS NULL
		   JOIN roles r ON r.id = e.rol_id AND r.activo
		  WHERE e.usuario_id = $1 AND e.activo AND e.deleted_at IS NULL
		  ORDER BY e.es_propietario DESC, e.created_at`, usuarioID)
	if err != nil {
		return nil, Traducir(err)
	}
	ms, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (auth.Membresia, error) {
		var m auth.Membresia
		return m, f.Scan(&m.EmpleadoID, &m.EmpresaID, &m.NombreComercial, &m.LogoURL, &m.Rol)
	})
	return ms, Traducir(err)
}

func (r *EmpleadoRepo) Listar(ctx context.Context, empresaID shared.ID, texto string, limite int, cursor string) ([]auth.EmpleadoConUsuario, string, error) {
	desde, err := cursorAID(cursor)
	if err != nil {
		return nil, "", err
	}
	limite = limiteValido(limite)
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaEmpleadoConUsuario+`
		WHERE e.empresa_id = $1 AND e.deleted_at IS NULL
		  AND ($2 = '' OR f_normalizar(u.nombres || ' ' || coalesce(u.apellidos, '') || ' ' || u.email::text)
		                  LIKE '%' || f_normalizar($2) || '%')
		  AND ($3::uuid IS NULL OR e.id > $3)
		ORDER BY e.id
		LIMIT $4`, empresaID, texto, desde, limite+1)
	if err != nil {
		return nil, "", Traducir(err)
	}
	items, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (auth.EmpleadoConUsuario, error) {
		return escanearEmpleadoConUsuario(f)
	})
	if err != nil {
		return nil, "", Traducir(err)
	}
	siguiente := ""
	if len(items) > limite {
		items = items[:limite]
		siguiente = idACursor(items[limite-1].ID)
	}
	return items, siguiente, nil
}

func (r *EmpleadoRepo) Crear(ctx context.Context, e auth.Empleado) error {
	db := Conexion(ctx, r.pool)
	_, err := db.Exec(ctx,
		`INSERT INTO empleados (id, empresa_id, usuario_id, rol_id, cargo, sucursal_predeterminada_id, pin_hash,
		                        es_propietario, todas_sucursales, activo)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)`,
		e.ID, e.EmpresaID, e.UsuarioID, e.RolID, nuloSiVacio(e.Cargo), e.SucursalPredeterminadaID,
		nuloSiVacio(e.PinHash), e.EsPropietario, e.TodasSucursales, e.Activo)
	if err != nil {
		return Traducir(err)
	}
	return r.sincronizarSucursales(ctx, e)
}

func (r *EmpleadoRepo) Actualizar(ctx context.Context, e auth.Empleado) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE empleados
		    SET rol_id = $3, cargo = $4, sucursal_predeterminada_id = $5, pin_hash = $6,
		        todas_sucursales = $7, activo = $8
		  WHERE id = $1 AND empresa_id = $2`,
		e.ID, e.EmpresaID, e.RolID, nuloSiVacio(e.Cargo), e.SucursalPredeterminadaID,
		nuloSiVacio(e.PinHash), e.TodasSucursales, e.Activo)
	if err != nil {
		return Traducir(err)
	}
	return r.sincronizarSucursales(ctx, e)
}

// Con todas_sucursales no se guardan filas explícitas.
func (r *EmpleadoRepo) sincronizarSucursales(ctx context.Context, e auth.Empleado) error {
	explicitas := e.Sucursales
	if e.TodasSucursales {
		explicitas = []shared.ID{}
	}
	db := Conexion(ctx, r.pool)
	if _, err := db.Exec(ctx,
		`DELETE FROM empleado_sucursales WHERE empleado_id = $1 AND NOT (sucursal_id = ANY($2))`,
		e.ID, explicitas); err != nil {
		return Traducir(err)
	}
	_, err := db.Exec(ctx,
		`INSERT INTO empleado_sucursales (empresa_id, empleado_id, sucursal_id)
		 SELECT $1, $2, unnest($3::uuid[])
		 ON CONFLICT (empleado_id, sucursal_id) DO NOTHING`,
		e.EmpresaID, e.ID, explicitas)
	return Traducir(err)
}

// ---------------------------------------------------------------- Sesiones

type SesionRepo struct{ base }

func NuevoSesionRepo(p *pgxpool.Pool) *SesionRepo { return &SesionRepo{base{p}} }

var _ auth.SesionRepositorio = (*SesionRepo)(nil)

func (r *SesionRepo) Crear(ctx context.Context, s auth.Sesion) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`INSERT INTO sesiones (id, usuario_id, empresa_id, dispositivo_id, refresh_token_hash, ip, user_agent, expira_en)
		 VALUES ($1, $2, $3, $4, $5, $6::text::inet, $7, $8)`,
		s.ID, s.UsuarioID, s.EmpresaID, s.DispositivoID, s.RefreshTokenHash, nuloSiVacio(s.IP), nuloSiVacio(s.UserAgent), s.ExpiraEn)
	return Traducir(err)
}

func (r *SesionRepo) PorRefreshHash(ctx context.Context, hash string, gracia time.Duration) (auth.Sesion, error) {
	var s auth.Sesion
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT id, usuario_id, empresa_id, dispositivo_id, refresh_token_hash, expira_en, revocada_en
		   FROM sesiones
		  WHERE refresh_token_hash = $1
		     OR (refresh_hash_anterior = $1 AND rotada_en > now() - make_interval(secs => $2))
		  LIMIT 1
		    FOR UPDATE`, hash, gracia.Seconds()).
		Scan(&s.ID, &s.UsuarioID, &s.EmpresaID, &s.DispositivoID, &s.RefreshTokenHash, &s.ExpiraEn, &s.RevocadaEn)
	return s, Traducir(err)
}

func (r *SesionRepo) Rotar(ctx context.Context, id shared.ID, nuevoHash string, expira time.Time) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE sesiones
		    SET refresh_hash_anterior = refresh_token_hash, refresh_token_hash = $2,
		        rotada_en = now(), expira_en = $3, ultimo_uso_en = now()
		  WHERE id = $1`, id, nuevoHash, expira)
	return Traducir(err)
}

func (r *SesionRepo) Revocar(ctx context.Context, id shared.ID, en time.Time) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE sesiones SET revocada_en = $2 WHERE id = $1 AND revocada_en IS NULL`, id, en)
	return Traducir(err)
}

func (r *SesionRepo) RevocarDeUsuario(ctx context.Context, usuarioID shared.ID, empresaID, excepto *shared.ID, en time.Time) (int, error) {
	tag, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE sesiones SET revocada_en = $4
		  WHERE usuario_id = $1 AND revocada_en IS NULL
		    AND ($2::uuid IS NULL OR empresa_id = $2)
		    AND ($3::uuid IS NULL OR id <> $3)`, usuarioID, empresaID, excepto, en)
	return int(tag.RowsAffected()), Traducir(err)
}

// Contexto resuelve sesión, usuario, empleado, rol y permisos en una sola consulta.
func (r *SesionRepo) Contexto(ctx context.Context, sesionID shared.ID) (auth.ContextoSesion, error) {
	var c auth.ContextoSesion
	s := &c.Sesion
	dest := append([]any{&s.ID, &s.UsuarioID, &s.EmpresaID, &s.DispositivoID, &s.ExpiraEn, &s.RevocadaEn, &c.UsuarioActivo},
		destinosEmpleado(&c.Empleado)...)
	dest = append(dest, &c.Permisos)
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT s.id, s.usuario_id, s.empresa_id, s.dispositivo_id, s.expira_en, s.revocada_en,
		        u.activo AND u.deleted_at IS NULL,
		        `+columnasEmpleado+`,
		        (SELECT coalesce(array_agg(p.codigo ORDER BY p.codigo), '{}')
		           FROM rol_permisos rp JOIN permisos p ON p.id = rp.permiso_id WHERE rp.rol_id = e.rol_id)
		   FROM sesiones s
		   JOIN usuarios u ON u.id = s.usuario_id
		   JOIN empleados e ON e.usuario_id = s.usuario_id AND e.empresa_id = s.empresa_id AND e.deleted_at IS NULL
		   JOIN roles r ON r.id = e.rol_id
		  WHERE s.id = $1`, sesionID).Scan(dest...)
	return c, Traducir(err)
}

// ---------------------------------------------------------------- Roles y permisos

type RolRepo struct{ base }

func NuevoRolRepo(p *pgxpool.Pool) *RolRepo { return &RolRepo{base{p}} }

var _ auth.RolRepositorio = (*RolRepo)(nil)

func (r *RolRepo) Catalogo(ctx context.Context) ([]auth.Permiso, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT codigo, modulo, accion, descripcion FROM permisos ORDER BY orden, codigo`)
	if err != nil {
		return nil, Traducir(err)
	}
	ps, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (auth.Permiso, error) {
		var p auth.Permiso
		return p, f.Scan(&p.Codigo, &p.Modulo, &p.Accion, &p.Descripcion)
	})
	return ps, Traducir(err)
}

const consultaRol = `SELECT r.id, r.empresa_id, r.codigo, r.nombre, coalesce(r.descripcion, ''), r.es_sistema, r.activo,
	(SELECT coalesce(array_agg(p.codigo ORDER BY p.codigo), '{}') FROM rol_permisos rp
	   JOIN permisos p ON p.id = rp.permiso_id WHERE rp.rol_id = r.id),
	(SELECT count(*) FROM empleados e WHERE e.rol_id = r.id AND e.deleted_at IS NULL)
	FROM roles r`

func escanearRol(f escaner) (auth.Rol, error) {
	var x auth.Rol
	err := f.Scan(&x.ID, &x.EmpresaID, &x.Codigo, &x.Nombre, &x.Descripcion, &x.EsSistema, &x.Activo, &x.Permisos, &x.Empleados)
	return x, Traducir(err)
}

func (r *RolRepo) Listar(ctx context.Context, empresaID shared.ID) ([]auth.Rol, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaRol+` WHERE r.empresa_id = $1 ORDER BY r.es_sistema DESC, r.nombre`, empresaID)
	if err != nil {
		return nil, Traducir(err)
	}
	roles, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (auth.Rol, error) { return escanearRol(f) })
	return roles, Traducir(err)
}

func (r *RolRepo) PorID(ctx context.Context, empresaID, id shared.ID) (auth.Rol, error) {
	return escanearRol(Conexion(ctx, r.pool).QueryRow(ctx, consultaRol+` WHERE r.id = $1 AND r.empresa_id = $2`, id, empresaID))
}

func (r *RolRepo) Crear(ctx context.Context, x auth.Rol) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`INSERT INTO roles (id, empresa_id, codigo, nombre, descripcion, es_sistema, activo)
		 VALUES ($1, $2, $3, $4, $5, false, $6)`,
		x.ID, x.EmpresaID, x.Codigo, x.Nombre, nuloSiVacio(x.Descripcion), x.Activo)
	if err != nil {
		return Traducir(err)
	}
	return r.sincronizarPermisos(ctx, x)
}

func (r *RolRepo) Actualizar(ctx context.Context, x auth.Rol) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE roles SET codigo = $3, nombre = $4, descripcion = $5, activo = $6 WHERE id = $1 AND empresa_id = $2`,
		x.ID, x.EmpresaID, x.Codigo, x.Nombre, nuloSiVacio(x.Descripcion), x.Activo)
	if err != nil {
		return Traducir(err)
	}
	return r.sincronizarPermisos(ctx, x)
}

func (r *RolRepo) sincronizarPermisos(ctx context.Context, x auth.Rol) error {
	db := Conexion(ctx, r.pool)
	if _, err := db.Exec(ctx,
		`DELETE FROM rol_permisos rp USING permisos p
		  WHERE rp.rol_id = $1 AND p.id = rp.permiso_id AND NOT (p.codigo = ANY($2))`, x.ID, x.Permisos); err != nil {
		return Traducir(err)
	}
	_, err := db.Exec(ctx,
		`INSERT INTO rol_permisos (empresa_id, rol_id, permiso_id)
		 SELECT $1, $2, p.id FROM permisos p WHERE p.codigo = ANY($3)
		 ON CONFLICT (rol_id, permiso_id) DO NOTHING`, x.EmpresaID, x.ID, x.Permisos)
	return Traducir(err)
}

// ---------------------------------------------------------------- Recuperación e invitaciones

type RecuperacionRepo struct{ base }

func NuevoRecuperacionRepo(p *pgxpool.Pool) *RecuperacionRepo { return &RecuperacionRepo{base{p}} }

var _ auth.RecuperacionRepositorio = (*RecuperacionRepo)(nil)

func (r *RecuperacionRepo) Crear(ctx context.Context, t auth.RecuperacionToken) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `
		INSERT INTO tokens_recuperacion (id, usuario_id, token_hash, expira_en, ip)
		VALUES ($1, $2, $3, $4, $5::text::inet)`,
		t.ID, t.UsuarioID, t.TokenHash, t.ExpiraEn, nuloSiVacio(t.IP))
	return Traducir(err)
}

func (r *RecuperacionRepo) PorTokenHash(ctx context.Context, hash string) (auth.RecuperacionToken, error) {
	var t auth.RecuperacionToken
	err := Conexion(ctx, r.pool).QueryRow(ctx, `
		SELECT id, usuario_id, token_hash, expira_en, usado_en
		  FROM tokens_recuperacion WHERE token_hash = $1 FOR UPDATE`, hash).
		Scan(&t.ID, &t.UsuarioID, &t.TokenHash, &t.ExpiraEn, &t.UsadoEn)
	return t, Traducir(err)
}

func (r *RecuperacionRepo) MarcarUsado(ctx context.Context, id shared.ID, en time.Time) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `UPDATE tokens_recuperacion SET usado_en = $2 WHERE id = $1`, id, en)
	return Traducir(err)
}

type InvitacionRepo struct{ base }

func NuevoInvitacionRepo(p *pgxpool.Pool) *InvitacionRepo { return &InvitacionRepo{base{p}} }

var _ auth.InvitacionRepositorio = (*InvitacionRepo)(nil)

func (r *InvitacionRepo) Listar(ctx context.Context, empresaID shared.ID) ([]auth.Invitacion, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx, `
		SELECT i.id, i.empresa_id, em.nombre_comercial, i.email::text, i.nombres, coalesce(i.apellidos, ''),
		       i.rol_id, rl.codigo, rl.nombre, coalesce(i.cargo, ''), i.todas_sucursales,
		       i.sucursal_predeterminada_id, i.sucursales_ids, i.estado, i.invitado_por,
		       i.expira_en, i.aceptada_en, i.created_at
		  FROM invitaciones_empleado i
		  JOIN empresas em ON em.id = i.empresa_id
		  JOIN roles rl ON rl.id = i.rol_id
		 WHERE i.empresa_id = $1
		 ORDER BY i.created_at DESC
		 LIMIT 100`, empresaID)
	if err != nil {
		return nil, Traducir(err)
	}
	out, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (auth.Invitacion, error) {
		var x auth.Invitacion
		return x, row.Scan(&x.ID, &x.EmpresaID, &x.EmpresaNombre, &x.Email, &x.Nombres, &x.Apellidos,
			&x.RolID, &x.RolCodigo, &x.RolNombre, &x.Cargo, &x.TodasSucursales,
			&x.SucursalPredeterminadaID, &x.SucursalesIDs, &x.Estado, &x.InvitadoPor,
			&x.ExpiraEn, &x.AceptadaEn, &x.CreatedAt)
	})
	return out, Traducir(err)
}

func (r *InvitacionRepo) Crear(ctx context.Context, i auth.Invitacion) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `
		INSERT INTO invitaciones_empleado (id, empresa_id, email, nombres, apellidos, rol_id, cargo,
		                                   todas_sucursales, sucursal_predeterminada_id, sucursales_ids,
		                                   token_hash, estado, invitado_por, expira_en)
		VALUES ($1, $2, $3::text::citext, $4, $5, $6, $7, $8, $9, $10, $11, 'PENDIENTE', $12, $13)`,
		i.ID, i.EmpresaID, i.Email, i.Nombres, nuloSiVacio(i.Apellidos), i.RolID, nuloSiVacio(i.Cargo),
		i.TodasSucursales, i.SucursalPredeterminadaID, i.SucursalesIDs, i.TokenHash, i.InvitadoPor, i.ExpiraEn)
	return Traducir(err)
}

func (r *InvitacionRepo) PorTokenHash(ctx context.Context, hash string) (auth.Invitacion, error) {
	var x auth.Invitacion
	err := Conexion(ctx, r.pool).QueryRow(ctx, `
		SELECT i.id, i.empresa_id, em.nombre_comercial, i.email::text, i.nombres, coalesce(i.apellidos, ''),
		       i.rol_id, rl.codigo, rl.nombre, coalesce(i.cargo, ''), i.todas_sucursales,
		       i.sucursal_predeterminada_id, i.sucursales_ids, i.token_hash, i.estado, i.invitado_por,
		       i.expira_en, i.aceptada_en, i.created_at
		  FROM invitaciones_empleado i
		  JOIN empresas em ON em.id = i.empresa_id
		  JOIN roles rl ON rl.id = i.rol_id
		 WHERE i.token_hash = $1
		 FOR UPDATE OF i`, hash).
		Scan(&x.ID, &x.EmpresaID, &x.EmpresaNombre, &x.Email, &x.Nombres, &x.Apellidos,
			&x.RolID, &x.RolCodigo, &x.RolNombre, &x.Cargo, &x.TodasSucursales,
			&x.SucursalPredeterminadaID, &x.SucursalesIDs, &x.TokenHash, &x.Estado, &x.InvitadoPor,
			&x.ExpiraEn, &x.AceptadaEn, &x.CreatedAt)
	return x, Traducir(err)
}

func (r *InvitacionRepo) MarcarAceptada(ctx context.Context, id shared.ID, en time.Time) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE invitaciones_empleado SET estado = 'ACEPTADA', aceptada_en = $2 WHERE id = $1`, id, en)
	return Traducir(err)
}

func (r *InvitacionRepo) Revocar(ctx context.Context, empresaID, id shared.ID) error {
	tag, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE invitaciones_empleado SET estado = 'REVOCADA' WHERE id = $1 AND empresa_id = $2 AND estado = 'PENDIENTE'`, id, empresaID)
	if err == nil && tag.RowsAffected() == 0 {
		return shared.NoEncontrado("Invitación pendiente no encontrada")
	}
	return Traducir(err)
}
