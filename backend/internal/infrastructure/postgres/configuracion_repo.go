package postgres

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"

	"github.com/jackc/pgx/v5"

	"culturafit/backend/internal/application/contexto"
	"culturafit/backend/internal/domain/shared"
)

var _ contexto.ConfiguracionRepo = (*ContextoRepo)(nil)

func (r *ContextoRepo) ActualizarEmpresa(ctx context.Context, empresaID shared.ID, cmd contexto.ActualizarEmpresaCmd) error {
	tag, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE empresas SET
		        ruc              = coalesce(nullif($2::text, ''), ruc),
		        razon_social     = coalesce($3, razon_social),
		        nombre_comercial = coalesce($4, nombre_comercial),
		        rubro            = coalesce($5, rubro),
		        descripcion      = coalesce($6, descripcion),
		        logo_url         = coalesce(nullif($7::text, ''), logo_url),
		        whatsapp         = coalesce($8, whatsapp),
		        email            = coalesce(nullif($9::text, ''), email),
		        sitio_web        = coalesce($10, sitio_web),
		        direccion_fiscal = coalesce($11, direccion_fiscal),
		        ubigeo           = coalesce(nullif($12::text, ''), ubigeo)
		  WHERE id = $1 AND deleted_at IS NULL`,
		empresaID, cmd.RUC, cmd.RazonSocial, cmd.NombreComercial, cmd.Rubro, cmd.Descripcion,
		cmd.LogoURL, cmd.Whatsapp, cmd.Email, cmd.SitioWeb, cmd.DireccionFiscal, cmd.Ubigeo)
	if err == nil && tag.RowsAffected() == 0 {
		return shared.NoEncontrado("Empresa no encontrada")
	}
	return Traducir(err)
}

func (r *ContextoRepo) ActualizarLogoEmpresa(ctx context.Context, empresaID shared.ID, logoURL string) error {
	tag, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE empresas SET logo_url = $2 WHERE id = $1 AND deleted_at IS NULL`, empresaID, logoURL)
	if err == nil && tag.RowsAffected() == 0 {
		return shared.NoEncontrado("Empresa no encontrada")
	}
	return Traducir(err)
}

func (r *ContextoRepo) ActualizarConfiguracion(ctx context.Context, empresaID shared.ID, cmd contexto.ActualizarConfiguracionCmd) (contexto.Configuracion, error) {
	var c contexto.Configuracion
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`UPDATE empresa_configuracion SET
		        modo_operacion          = coalesce($2, modo_operacion),
		        requiere_caja_abierta   = coalesce($3, requiere_caja_abierta),
		        permitir_stock_negativo = coalesce($4, permitir_stock_negativo),
		        usar_nombre_corto       = coalesce($5, usar_nombre_corto),
		        usar_variantes          = coalesce($6, usar_variantes),
		        dias_alerta_vencimiento = coalesce($7, dias_alerta_vencimiento),
		        ticket_nota_pie         = coalesce($8, ticket_nota_pie),
		        ticket_mostrar_terminos = coalesce($9, ticket_mostrar_terminos),
		        ticket_terminos         = coalesce($10, ticket_terminos)
		  WHERE empresa_id = $1
		  RETURNING modo_operacion, requiere_caja_abierta, permitir_stock_negativo,
		            usar_nombre_corto, usar_variantes, dias_alerta_vencimiento,
		            coalesce(ticket_nota_pie, ''), ticket_mostrar_terminos, coalesce(ticket_terminos, '')`,
		empresaID, cmd.ModoOperacion, cmd.RequiereCajaAbierta, cmd.PermitirStockNegativo,
		cmd.UsarNombreCorto, cmd.UsarVariantes, cmd.DiasAlertaVencimiento,
		cmd.TicketNotaPie, cmd.TicketMostrarTerminos, cmd.TicketTerminos).
		Scan(&c.ModoOperacion, &c.RequiereCajaAbierta, &c.PermitirStockNegativo,
			&c.UsarNombreCorto, &c.UsarVariantes, &c.DiasAlertaVencimiento,
			&c.TicketNotaPie, &c.TicketMostrarTerminos, &c.TicketTerminos)
	return c, Traducir(err)
}

func (r *ContextoRepo) ListarIntegraciones(ctx context.Context, empresaID shared.ID) ([]contexto.Integracion, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT proveedor, activo, credenciales_cifradas IS NOT NULL, configuracion, updated_at
		   FROM empresa_integraciones WHERE empresa_id = $1 ORDER BY proveedor`, empresaID)
	if err != nil {
		return nil, Traducir(err)
	}
	return pgx.CollectRows(filas, func(row pgx.CollectableRow) (contexto.Integracion, error) {
		var it contexto.Integracion
		var raw []byte
		var upd = row.Scan(&it.Proveedor, &it.Activo, &it.Configurado, &raw, &it.UpdatedAt)
		it.Configuracion = map[string]any{}
		if len(raw) > 0 {
			_ = json.Unmarshal(raw, &it.Configuracion)
		}
		return it, upd
	})
}

func (r *ContextoRepo) GuardarIntegracion(ctx context.Context, empresaID shared.ID, proveedor string, activo bool, cfgJSON, credCifradas []byte) (contexto.Integracion, error) {
	var cred any = nil
	if len(credCifradas) > 0 {
		cred = credCifradas
	}
	var it contexto.Integracion
	var raw []byte
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`INSERT INTO empresa_integraciones (empresa_id, proveedor, credenciales_cifradas, configuracion, activo)
		 VALUES ($1, $2, $3, $4::jsonb, $5)
		 ON CONFLICT (empresa_id, proveedor) DO UPDATE
		    SET configuracion = EXCLUDED.configuracion,
		        activo        = EXCLUDED.activo,
		        credenciales_cifradas = coalesce(EXCLUDED.credenciales_cifradas, empresa_integraciones.credenciales_cifradas)
		 RETURNING proveedor, activo, credenciales_cifradas IS NOT NULL, configuracion, updated_at`,
		empresaID, proveedor, cred, string(cfgJSON), activo).
		Scan(&it.Proveedor, &it.Activo, &it.Configurado, &raw, &it.UpdatedAt)
	it.Configuracion = map[string]any{}
	if len(raw) > 0 {
		_ = json.Unmarshal(raw, &it.Configuracion)
	}
	return it, Traducir(err)
}

func (r *ContextoRepo) CredencialesIntegracion(ctx context.Context, empresaID shared.ID, proveedor string) (bool, []byte, []byte, error) {
	var activo bool
	var cfg, cred []byte
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT activo, configuracion, credenciales_cifradas
		   FROM empresa_integraciones WHERE empresa_id = $1 AND proveedor = $2`,
		empresaID, proveedor).Scan(&activo, &cfg, &cred)
	return activo, cfg, cred, Traducir(err)
}

func (r *ContextoRepo) ListarCuentasCobro(ctx context.Context, empresaID shared.ID) ([]contexto.CuentaCobro, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT id, tipo, entidad, titular, coalesce(numero_cuenta, ''), coalesce(cci, ''),
		        coalesce(telefono, ''), coalesce(qr_url, ''), moneda, mostrar_en_tickets, orden, activo
		   FROM cuentas_cobro WHERE empresa_id = $1 ORDER BY orden, entidad`, empresaID)
	if err != nil {
		return nil, Traducir(err)
	}
	out, err := pgx.CollectRows(filas, escanearCuentaCobro)
	return out, Traducir(err)
}

func escanearCuentaCobro(row pgx.CollectableRow) (contexto.CuentaCobro, error) {
	var k contexto.CuentaCobro
	err := row.Scan(&k.ID, &k.Tipo, &k.Entidad, &k.Titular, &k.NumeroCuenta, &k.CCI,
		&k.Telefono, &k.QRURL, &k.Moneda, &k.MostrarEnTickets, &k.Orden, &k.Activo)
	return k, err
}

func (r *ContextoRepo) CrearCuentaCobro(ctx context.Context, empresaID shared.ID, cmd contexto.CuentaCobroCmd) (contexto.CuentaCobro, error) {
	row := Conexion(ctx, r.pool).QueryRow(ctx,
		`INSERT INTO cuentas_cobro (id, empresa_id, tipo, entidad, titular, numero_cuenta, cci, telefono, qr_url, mostrar_en_tickets, orden, activo)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
		 RETURNING id, tipo, entidad, titular, coalesce(numero_cuenta, ''), coalesce(cci, ''),
		           coalesce(telefono, ''), coalesce(qr_url, ''), moneda, mostrar_en_tickets, orden, activo`,
		shared.NuevoID(), empresaID, cmd.Tipo, cmd.Entidad, cmd.Titular,
		nuloSiVacio(cmd.NumeroCuenta), nuloSiVacio(cmd.CCI), nuloSiVacio(cmd.Telefono), nuloSiVacio(cmd.QRURL),
		cmd.MostrarEnTickets, cmd.Orden, cmd.Activo)
	var k contexto.CuentaCobro
	err := row.Scan(&k.ID, &k.Tipo, &k.Entidad, &k.Titular, &k.NumeroCuenta, &k.CCI,
		&k.Telefono, &k.QRURL, &k.Moneda, &k.MostrarEnTickets, &k.Orden, &k.Activo)
	return k, Traducir(err)
}

func (r *ContextoRepo) ActualizarCuentaCobro(ctx context.Context, empresaID, id shared.ID, cmd contexto.CuentaCobroActualizarCmd) (contexto.CuentaCobro, error) {
	row := Conexion(ctx, r.pool).QueryRow(ctx,
		`UPDATE cuentas_cobro SET
		        tipo               = coalesce($3, tipo),
		        entidad            = coalesce($4, entidad),
		        titular            = coalesce($5, titular),
		        numero_cuenta      = CASE WHEN $6::text IS NULL THEN numero_cuenta ELSE nullif($6, '') END,
		        cci                = CASE WHEN $7::text IS NULL THEN cci ELSE nullif($7, '') END,
		        telefono           = CASE WHEN $8::text IS NULL THEN telefono ELSE nullif($8, '') END,
		        qr_url             = CASE WHEN $9::text IS NULL THEN qr_url ELSE nullif($9, '') END,
		        mostrar_en_tickets = coalesce($10, mostrar_en_tickets),
		        orden              = coalesce($11, orden),
		        activo             = coalesce($12, activo)
		  WHERE empresa_id = $1 AND id = $2
		  RETURNING id, tipo, entidad, titular, coalesce(numero_cuenta, ''), coalesce(cci, ''),
		            coalesce(telefono, ''), coalesce(qr_url, ''), moneda, mostrar_en_tickets, orden, activo`,
		empresaID, id, cmd.Tipo, cmd.Entidad, cmd.Titular, cmd.NumeroCuenta, cmd.CCI, cmd.Telefono, cmd.QRURL,
		cmd.MostrarEnTickets, cmd.Orden, cmd.Activo)
	var k contexto.CuentaCobro
	err := row.Scan(&k.ID, &k.Tipo, &k.Entidad, &k.Titular, &k.NumeroCuenta, &k.CCI,
		&k.Telefono, &k.QRURL, &k.Moneda, &k.MostrarEnTickets, &k.Orden, &k.Activo)
	return k, Traducir(err)
}

func (r *ContextoRepo) EliminarCuentaCobro(ctx context.Context, empresaID, id shared.ID) error {
	tag, err := Conexion(ctx, r.pool).Exec(ctx,
		`DELETE FROM cuentas_cobro WHERE empresa_id = $1 AND id = $2`, empresaID, id)
	if err == nil && tag.RowsAffected() == 0 {
		return shared.NoEncontrado("Cuenta de cobro no encontrada")
	}
	return Traducir(err)
}

// columnasSucursal: columnas de una sucursal en el orden de destinosSucursal; la
// localidad sale del ubigeo. Sirve en SELECT ... FROM sucursales y en RETURNING.
const columnasSucursal = `sucursales.id, sucursales.codigo, sucursales.nombre, coalesce(sucursales.direccion, ''),
	coalesce(sucursales.ubigeo, ''), coalesce(sucursales.telefono, ''), coalesce(sucursales.email::text, ''),
	sucursales.es_principal, sucursales.activo,
	coalesce((SELECT u.distrito || ' - ' || u.provincia || ' - ' || u.departamento FROM ubigeos u WHERE u.codigo = sucursales.ubigeo), '')`

func destinosSucursal(s *contexto.Sucursal) []any {
	return []any{&s.ID, &s.Codigo, &s.Nombre, &s.Direccion, &s.Ubigeo, &s.Telefono, &s.Email, &s.EsPrincipal, &s.Activo, &s.Localidad}
}

func (r *ContextoRepo) TodasSucursales(ctx context.Context, empresaID shared.ID) ([]contexto.Sucursal, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT `+columnasSucursal+`
		   FROM sucursales WHERE empresa_id = $1 AND deleted_at IS NULL ORDER BY es_principal DESC, codigo`, empresaID)
	if err != nil {
		return nil, Traducir(err)
	}
	out, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (contexto.Sucursal, error) {
		var s contexto.Sucursal
		return s, row.Scan(destinosSucursal(&s)...)
	})
	return out, Traducir(err)
}

func (r *ContextoRepo) SucursalPorID(ctx context.Context, empresaID, id shared.ID) (contexto.Sucursal, error) {
	var s contexto.Sucursal
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT `+columnasSucursal+`
		   FROM sucursales WHERE empresa_id = $1 AND id = $2 AND deleted_at IS NULL`, empresaID, id).
		Scan(destinosSucursal(&s)...)
	return s, Traducir(err)
}

func (r *ContextoRepo) CrearSucursal(ctx context.Context, empresaID, empleadoID shared.ID, todasSucursales bool, cmd contexto.SucursalCrearCmd) (contexto.Sucursal, error) {
	db := Conexion(ctx, r.pool)
	var maxSuc *int
	var actuales int
	if err := db.QueryRow(ctx,
		`SELECT p.max_sucursales, (SELECT count(*)::int FROM sucursales WHERE empresa_id = $1 AND deleted_at IS NULL)
		   FROM suscripciones su JOIN planes p ON p.id = su.plan_id
		  WHERE su.empresa_id = $1 AND su.estado IN ('PRUEBA', 'ACTIVA')
		  LIMIT 1`, empresaID).Scan(&maxSuc, &actuales); err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return contexto.Sucursal{}, Traducir(err)
	}
	if maxSuc != nil && actuales >= *maxSuc {
		return contexto.Sucursal{}, shared.ReglaNegocio(shared.CodigoReglaNegocio,
			fmt.Sprintf("Tu plan permite hasta %d sucursales", *maxSuc))
	}
	if cmd.EsPrincipal {
		if _, err := db.Exec(ctx, `UPDATE sucursales SET es_principal = false WHERE empresa_id = $1 AND es_principal`, empresaID); err != nil {
			return contexto.Sucursal{}, Traducir(err)
		}
	}

	var s contexto.Sucursal
	if err := db.QueryRow(ctx,
		`INSERT INTO sucursales (id, empresa_id, codigo, nombre, direccion, ubigeo, telefono, email, es_principal)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
		 RETURNING `+columnasSucursal,
		shared.NuevoID(), empresaID, cmd.Codigo, cmd.Nombre, nuloSiVacio(cmd.Direccion),
		nuloSiVacio(cmd.Ubigeo), nuloSiVacio(cmd.Telefono), nuloSiVacio(cmd.Email), cmd.EsPrincipal).
		Scan(destinosSucursal(&s)...); err != nil {
		return s, Traducir(err)
	}

	cajaID := shared.NuevoID()
	if _, err := db.Exec(ctx,
		`INSERT INTO cajas (id, empresa_id, sucursal_id, codigo, nombre) VALUES ($1, $2, $3, 'C1', 'Caja 1')`,
		cajaID, empresaID, s.ID); err != nil {
		return s, Traducir(err)
	}

	serieCod := ""
	for i := 1; i <= 999; i++ {
		cand := fmt.Sprintf("T%03d", i)
		var existe bool
		if err := db.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM series WHERE empresa_id = $1 AND serie = $2)`, empresaID, cand).Scan(&existe); err != nil {
			return s, Traducir(err)
		}
		if !existe {
			serieCod = cand
			break
		}
	}
	if serieCod != "" {
		if _, err := db.Exec(ctx,
			`INSERT INTO series (id, empresa_id, sucursal_id, caja_id, serie) VALUES ($1, $2, $3, $4, $5)`,
			shared.NuevoID(), empresaID, s.ID, cajaID, serieCod); err != nil {
			return s, Traducir(err)
		}
	}

	if !todasSucursales {
		if _, err := db.Exec(ctx,
			`INSERT INTO empleado_sucursales (empresa_id, empleado_id, sucursal_id) VALUES ($1, $2, $3) ON CONFLICT DO NOTHING`,
			empresaID, empleadoID, s.ID); err != nil {
			return s, Traducir(err)
		}
	}
	return s, nil
}

func (r *ContextoRepo) ActualizarSucursal(ctx context.Context, empresaID, id shared.ID, cmd contexto.SucursalActualizarCmd) (contexto.Sucursal, error) {
	db := Conexion(ctx, r.pool)
	if cmd.EsPrincipal != nil && *cmd.EsPrincipal {
		if _, err := db.Exec(ctx, `UPDATE sucursales SET es_principal = false WHERE empresa_id = $1 AND id <> $2 AND es_principal`, empresaID, id); err != nil {
			return contexto.Sucursal{}, Traducir(err)
		}
	}
	var s contexto.Sucursal
	err := db.QueryRow(ctx,
		`UPDATE sucursales SET
		        codigo       = coalesce($3, codigo),
		        nombre       = coalesce($4, nombre),
		        direccion    = CASE WHEN $5::text IS NULL THEN direccion ELSE nullif($5, '') END,
		        ubigeo       = CASE WHEN $6::text IS NULL THEN ubigeo ELSE nullif($6, '') END,
		        telefono     = CASE WHEN $7::text IS NULL THEN telefono ELSE nullif($7, '') END,
		        email        = CASE WHEN $8::text IS NULL THEN email ELSE nullif($8, '') END,
		        es_principal = coalesce($9, es_principal),
		        activo       = coalesce($10, activo)
		  WHERE empresa_id = $1 AND id = $2 AND deleted_at IS NULL
		  RETURNING `+columnasSucursal,
		empresaID, id, cmd.Codigo, cmd.Nombre, cmd.Direccion, cmd.Ubigeo, cmd.Telefono, cmd.Email, cmd.EsPrincipal, cmd.Activo).
		Scan(destinosSucursal(&s)...)
	return s, Traducir(err)
}

func (r *ContextoRepo) MetodosPagoSucursal(ctx context.Context, empresaID, sucursalID shared.ID) ([]contexto.MetodoPago, error) {
	var existe bool
	if err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT EXISTS (SELECT 1 FROM sucursales WHERE id = $1 AND empresa_id = $2 AND deleted_at IS NULL)`, sucursalID, empresaID).Scan(&existe); err != nil {
		return nil, Traducir(err)
	}
	if !existe {
		return nil, shared.NoEncontrado("Sucursal no encontrada")
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT m.id, m.codigo, m.nombre, m.tipo, m.requiere_referencia, m.permite_vuelto,
		        m.cuenta_cobro_id, m.comision_porcentaje, m.es_sistema, m.activo,
		        m.activo AND coalesce(sm.habilitado, false), m.orden
		   FROM metodos_pago m
		   LEFT JOIN sucursal_metodos_pago sm ON sm.metodo_pago_id = m.id AND sm.sucursal_id = $2
		  WHERE m.empresa_id = $1 AND m.deleted_at IS NULL
		  ORDER BY m.orden, m.nombre`, empresaID, sucursalID)
	if err != nil {
		return nil, Traducir(err)
	}
	ms, err := pgx.CollectRows(filas, escanearMetodoPago)
	return ms, Traducir(err)
}

func escanearMetodoPago(f pgx.CollectableRow) (contexto.MetodoPago, error) {
	var m contexto.MetodoPago
	return m, f.Scan(&m.ID, &m.Codigo, &m.Nombre, &m.Tipo, &m.RequiereReferencia, &m.PermiteVuelto,
		&m.CuentaCobroID, &m.ComisionPorcentaje, &m.EsSistema, &m.Activo, &m.Habilitado, &m.Orden)
}

func (r *ContextoRepo) ActualizarMetodosPagoSucursal(ctx context.Context, empresaID, sucursalID shared.ID, items []contexto.SucursalMetodoItem) ([]contexto.MetodoPago, error) {
	db := Conexion(ctx, r.pool)
	for _, it := range items {
		tag, err := db.Exec(ctx,
			`INSERT INTO sucursal_metodos_pago (empresa_id, sucursal_id, metodo_pago_id, habilitado)
			 SELECT $1, $2, mp.id, $4
			   FROM metodos_pago mp
			  WHERE mp.id = $3 AND mp.empresa_id = $1 AND mp.deleted_at IS NULL
			 ON CONFLICT (sucursal_id, metodo_pago_id) DO UPDATE SET habilitado = EXCLUDED.habilitado`,
			empresaID, sucursalID, it.MetodoPagoID, it.Habilitado)
		if err != nil {
			return nil, Traducir(err)
		}
		if tag.RowsAffected() == 0 {
			return nil, shared.NoEncontrado("El método de pago no pertenece a la empresa")
		}
	}
	return r.MetodosPagoSucursal(ctx, empresaID, sucursalID)
}

func (r *ContextoRepo) CrearMetodoPago(ctx context.Context, empresaID shared.ID, cmd contexto.MetodoPagoCrearCmd) (contexto.MetodoPago, error) {
	var m contexto.MetodoPago
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`INSERT INTO metodos_pago (id, empresa_id, codigo, nombre, tipo, requiere_referencia, permite_vuelto, cuenta_cobro_id, comision_porcentaje, orden, activo)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
		 RETURNING id, codigo, nombre, tipo, requiere_referencia, permite_vuelto, cuenta_cobro_id, comision_porcentaje, es_sistema, activo, activo, orden`,
		shared.NuevoID(), empresaID, cmd.Codigo, cmd.Nombre, cmd.Tipo, cmd.RequiereReferencia, cmd.PermiteVuelto,
		cmd.CuentaCobroID, cmd.ComisionPorcentaje, cmd.Orden, cmd.Activo).
		Scan(&m.ID, &m.Codigo, &m.Nombre, &m.Tipo, &m.RequiereReferencia, &m.PermiteVuelto,
			&m.CuentaCobroID, &m.ComisionPorcentaje, &m.EsSistema, &m.Activo, &m.Habilitado, &m.Orden)
	return m, Traducir(err)
}

func (r *ContextoRepo) ActualizarMetodoPago(ctx context.Context, empresaID, id shared.ID, cmd contexto.MetodoPagoActualizarCmd) (contexto.MetodoPago, error) {
	db := Conexion(ctx, r.pool)
	var codigo, tipo string
	var esSistema bool
	if err := db.QueryRow(ctx,
		`SELECT codigo, tipo, es_sistema FROM metodos_pago WHERE empresa_id = $1 AND id = $2 AND deleted_at IS NULL`,
		empresaID, id).Scan(&codigo, &tipo, &esSistema); err != nil {
		return contexto.MetodoPago{}, Traducir(err)
	}
	if esSistema && codigo == "EFECTIVO" && cmd.Activo != nil && !*cmd.Activo {
		return contexto.MetodoPago{}, shared.ReglaNegocio(shared.CodigoReglaNegocio, "El método EFECTIVO no puede desactivarse")
	}
	nuevoTipo := tipo
	if cmd.Tipo != nil {
		nuevoTipo = *cmd.Tipo
	}
	if cmd.PermiteVuelto != nil && *cmd.PermiteVuelto && nuevoTipo != "EFECTIVO" {
		return contexto.MetodoPago{}, shared.Validacion("Solo el efectivo permite vuelto")
	}

	var m contexto.MetodoPago
	err := db.QueryRow(ctx,
		`UPDATE metodos_pago SET
		        nombre              = coalesce($3, nombre),
		        tipo                = coalesce($4, tipo),
		        requiere_referencia = coalesce($5, requiere_referencia),
		        permite_vuelto      = coalesce($6, permite_vuelto),
		        cuenta_cobro_id     = coalesce($7, cuenta_cobro_id),
		        comision_porcentaje = coalesce($8, comision_porcentaje),
		        orden               = coalesce($9, orden),
		        activo              = coalesce($10, activo)
		  WHERE empresa_id = $1 AND id = $2 AND deleted_at IS NULL
		  RETURNING id, codigo, nombre, tipo, requiere_referencia, permite_vuelto, cuenta_cobro_id, comision_porcentaje, es_sistema, activo, activo, orden`,
		empresaID, id, cmd.Nombre, cmd.Tipo, cmd.RequiereReferencia, cmd.PermiteVuelto,
		cmd.CuentaCobroID, cmd.ComisionPorcentaje, cmd.Orden, cmd.Activo).
		Scan(&m.ID, &m.Codigo, &m.Nombre, &m.Tipo, &m.RequiereReferencia, &m.PermiteVuelto,
			&m.CuentaCobroID, &m.ComisionPorcentaje, &m.EsSistema, &m.Activo, &m.Habilitado, &m.Orden)
	return m, Traducir(err)
}

func (r *ContextoRepo) CrearSerie(ctx context.Context, empresaID, sucursalID shared.ID, cmd contexto.SerieCrearCmd) (contexto.Serie, error) {
	db := Conexion(ctx, r.pool)
	if cmd.CajaID != nil {
		var ok bool
		if err := db.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM cajas WHERE id = $1 AND sucursal_id = $2 AND deleted_at IS NULL)`,
			*cmd.CajaID, sucursalID).Scan(&ok); err != nil {
			return contexto.Serie{}, Traducir(err)
		}
		if !ok {
			return contexto.Serie{}, shared.ReglaNegocio(shared.CodigoReglaNegocio, "La caja no pertenece a la sucursal activa")
		}
	}
	var s contexto.Serie
	err := db.QueryRow(ctx,
		`INSERT INTO series (id, empresa_id, sucursal_id, caja_id, serie, correlativo_actual, activo)
		 VALUES ($1, $2, $3, $4, $5, $6, $7)
		 RETURNING id, serie, correlativo_actual, caja_id, activo`,
		shared.NuevoID(), empresaID, sucursalID, cmd.CajaID, cmd.Serie, cmd.CorrelativoActual, cmd.Activo).
		Scan(&s.ID, &s.Serie, &s.CorrelativoActual, &s.CajaID, &s.Activo)
	return s, Traducir(err)
}

func (r *ContextoRepo) ActualizarSerie(ctx context.Context, empresaID, sucursalID, id shared.ID, cmd contexto.SerieActualizarCmd) (contexto.Serie, error) {
	db := Conexion(ctx, r.pool)
	if cmd.CajaID != nil {
		var ok bool
		if err := db.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM cajas WHERE id = $1 AND sucursal_id = $2 AND deleted_at IS NULL)`,
			*cmd.CajaID, sucursalID).Scan(&ok); err != nil {
			return contexto.Serie{}, Traducir(err)
		}
		if !ok {
			return contexto.Serie{}, shared.ReglaNegocio(shared.CodigoReglaNegocio, "La caja no pertenece a la sucursal activa")
		}
	}
	if cmd.CorrelativoActual != nil {
		var maxEmitido int
		if err := db.QueryRow(ctx, `SELECT coalesce(max(numero), 0) FROM ventas WHERE serie_id = $1`, id).Scan(&maxEmitido); err != nil {
			return contexto.Serie{}, Traducir(err)
		}
		if *cmd.CorrelativoActual < maxEmitido {
			return contexto.Serie{}, shared.ReglaNegocio(shared.CodigoReglaNegocio,
				fmt.Sprintf("El correlativo no puede ser menor a %d (ya emitido)", maxEmitido))
		}
	}
	var s contexto.Serie
	err := db.QueryRow(ctx,
		`UPDATE series SET
		        caja_id            = coalesce($4, caja_id),
		        correlativo_actual = coalesce($5, correlativo_actual),
		        activo             = coalesce($6, activo)
		  WHERE empresa_id = $1 AND sucursal_id = $2 AND id = $3
		  RETURNING id, serie, correlativo_actual, caja_id, activo`,
		empresaID, sucursalID, id, cmd.CajaID, cmd.CorrelativoActual, cmd.Activo).
		Scan(&s.ID, &s.Serie, &s.CorrelativoActual, &s.CajaID, &s.Activo)
	return s, Traducir(err)
}

func (r *ContextoRepo) ListarDispositivos(ctx context.Context, empresaID shared.ID, sucursales []shared.ID) ([]contexto.DispositivoDetalle, error) {
	if len(sucursales) == 0 {
		return []contexto.DispositivoDetalle{}, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT d.id, d.sucursal_id, s.nombre, d.caja_id, coalesce(c.nombre, ''),
		        d.nombre, d.plataforma, d.identificador, coalesce(d.version_app, ''), d.ultimo_sync_en, d.activo
		   FROM dispositivos d
		   JOIN sucursales s ON s.id = d.sucursal_id
		   LEFT JOIN cajas c ON c.id = d.caja_id
		  WHERE d.empresa_id = $1 AND d.sucursal_id = ANY($2)
		  ORDER BY s.codigo, d.nombre`, empresaID, sucursales)
	if err != nil {
		return nil, Traducir(err)
	}
	out, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (contexto.DispositivoDetalle, error) {
		var d contexto.DispositivoDetalle
		return d, row.Scan(&d.ID, &d.SucursalID, &d.Sucursal, &d.CajaID, &d.Caja,
			&d.Nombre, &d.Plataforma, &d.Identificador, &d.VersionApp, &d.UltimoSyncEn, &d.Activo)
	})
	return out, Traducir(err)
}

func (r *ContextoRepo) ActualizarDispositivo(ctx context.Context, empresaID, id shared.ID, cmd contexto.DispositivoActualizarCmd) (contexto.DispositivoDetalle, error) {
	db := Conexion(ctx, r.pool)
	var sucursalID shared.ID
	if err := db.QueryRow(ctx, `SELECT sucursal_id FROM dispositivos WHERE id = $1 AND empresa_id = $2`, id, empresaID).Scan(&sucursalID); err != nil {
		return contexto.DispositivoDetalle{}, Traducir(err)
	}
	if cmd.CajaID != nil {
		var ok bool
		if err := db.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM cajas WHERE id = $1 AND sucursal_id = $2 AND deleted_at IS NULL)`,
			*cmd.CajaID, sucursalID).Scan(&ok); err != nil {
			return contexto.DispositivoDetalle{}, Traducir(err)
		}
		if !ok {
			return contexto.DispositivoDetalle{}, shared.ReglaNegocio(shared.CodigoReglaNegocio, "La caja no pertenece a la sucursal del dispositivo")
		}
	}
	var d contexto.DispositivoDetalle
	err := db.QueryRow(ctx,
		`UPDATE dispositivos d SET
		        nombre  = coalesce($3, d.nombre),
		        caja_id = coalesce($4, d.caja_id),
		        activo  = coalesce($5, d.activo)
		   FROM sucursales s
		  WHERE d.id = $1 AND d.empresa_id = $2 AND s.id = d.sucursal_id
		  RETURNING d.id, d.sucursal_id, s.nombre, d.caja_id,
		            coalesce((SELECT c.nombre FROM cajas c WHERE c.id = d.caja_id), ''),
		            d.nombre, d.plataforma, d.identificador, coalesce(d.version_app, ''), d.ultimo_sync_en, d.activo`,
		id, empresaID, cmd.Nombre, cmd.CajaID, cmd.Activo).
		Scan(&d.ID, &d.SucursalID, &d.Sucursal, &d.CajaID, &d.Caja,
			&d.Nombre, &d.Plataforma, &d.Identificador, &d.VersionApp, &d.UltimoSyncEn, &d.Activo)
	return d, Traducir(err)
}

func (r *ContextoRepo) ListarImpresoras(ctx context.Context, empresaID, sucursalID shared.ID, dispositivoID *shared.ID) ([]contexto.Impresora, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT id, sucursal_id, dispositivo_id, nombre, tipo_conexion, coalesce(direccion, ''),
		        ancho_papel_mm, caracteres_por_linea, es_predeterminada, opciones, activo
		   FROM impresoras
		  WHERE empresa_id = $1 AND sucursal_id = $2 AND ($3::uuid IS NULL OR dispositivo_id = $3::uuid)
		  ORDER BY es_predeterminada DESC, nombre`, empresaID, sucursalID, dispositivoID)
	if err != nil {
		return nil, Traducir(err)
	}
	out, err := pgx.CollectRows(filas, escanearImpresora)
	return out, Traducir(err)
}

func escanearImpresora(row pgx.CollectableRow) (contexto.Impresora, error) {
	var p contexto.Impresora
	var opc []byte
	err := row.Scan(&p.ID, &p.SucursalID, &p.DispositivoID, &p.Nombre, &p.TipoConexion, &p.Direccion,
		&p.AnchoPapelMM, &p.CaracteresPorLinea, &p.EsPredeterminada, &opc, &p.Activo)
	p.Opciones = map[string]any{}
	if len(opc) > 0 {
		_ = json.Unmarshal(opc, &p.Opciones)
	}
	return p, err
}

func (r *ContextoRepo) CrearImpresora(ctx context.Context, empresaID, sucursalID shared.ID, cmd contexto.ImpresoraCrearCmd) (contexto.Impresora, error) {
	db := Conexion(ctx, r.pool)
	if cmd.DispositivoID != nil {
		var ok bool
		if err := db.QueryRow(ctx,
			`SELECT EXISTS (SELECT 1 FROM dispositivos WHERE id = $1 AND empresa_id = $2 AND sucursal_id = $3)`,
			*cmd.DispositivoID, empresaID, sucursalID).Scan(&ok); err != nil {
			return contexto.Impresora{}, Traducir(err)
		}
		if !ok {
			return contexto.Impresora{}, shared.Validacion("Dispositivo inválido",
				shared.ErrorCampo{Campo: "dispositivo_id", Mensaje: "no pertenece a la sucursal"})
		}
	}
	if cmd.EsPredeterminada && cmd.DispositivoID != nil && cmd.Activo {
		if _, err := db.Exec(ctx,
			`UPDATE impresoras SET es_predeterminada = false
			  WHERE empresa_id = $1 AND sucursal_id = $2 AND dispositivo_id = $3 AND es_predeterminada`,
			empresaID, sucursalID, *cmd.DispositivoID); err != nil {
			return contexto.Impresora{}, Traducir(err)
		}
	}
	opcJSON, _ := json.Marshal(cmd.Opciones)
	row := db.QueryRow(ctx,
		`INSERT INTO impresoras (id, empresa_id, sucursal_id, dispositivo_id, nombre, tipo_conexion, direccion, ancho_papel_mm, caracteres_por_linea, es_predeterminada, opciones, activo)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11::jsonb, $12)
		 RETURNING id, sucursal_id, dispositivo_id, nombre, tipo_conexion, coalesce(direccion, ''),
		           ancho_papel_mm, caracteres_por_linea, es_predeterminada, opciones, activo`,
		shared.NuevoID(), empresaID, sucursalID, cmd.DispositivoID, cmd.Nombre, cmd.TipoConexion,
		nuloSiVacio(cmd.Direccion), cmd.AnchoPapelMM, cmd.CaracteresPorLinea, cmd.EsPredeterminada, string(opcJSON), cmd.Activo)
	var p contexto.Impresora
	var opc []byte
	err := row.Scan(&p.ID, &p.SucursalID, &p.DispositivoID, &p.Nombre, &p.TipoConexion, &p.Direccion,
		&p.AnchoPapelMM, &p.CaracteresPorLinea, &p.EsPredeterminada, &opc, &p.Activo)
	p.Opciones = map[string]any{}
	if len(opc) > 0 {
		_ = json.Unmarshal(opc, &p.Opciones)
	}
	return p, Traducir(err)
}

func (r *ContextoRepo) ActualizarImpresora(ctx context.Context, empresaID, sucursalID, id shared.ID, cmd contexto.ImpresoraActualizarCmd) (contexto.Impresora, error) {
	db := Conexion(ctx, r.pool)
	var dispActual *shared.ID
	var predActual, actActual bool
	if err := db.QueryRow(ctx,
		`SELECT dispositivo_id, es_predeterminada, activo FROM impresoras WHERE empresa_id = $1 AND sucursal_id = $2 AND id = $3`,
		empresaID, sucursalID, id).Scan(&dispActual, &predActual, &actActual); err != nil {
		return contexto.Impresora{}, Traducir(err)
	}
	if cmd.DispositivoID != nil {
		var ok bool
		if err := db.QueryRow(ctx,
			`SELECT EXISTS (SELECT 1 FROM dispositivos WHERE id = $1 AND empresa_id = $2 AND sucursal_id = $3)`,
			*cmd.DispositivoID, empresaID, sucursalID).Scan(&ok); err != nil {
			return contexto.Impresora{}, Traducir(err)
		}
		if !ok {
			return contexto.Impresora{}, shared.Validacion("Dispositivo inválido",
				shared.ErrorCampo{Campo: "dispositivo_id", Mensaje: "no pertenece a la sucursal"})
		}
	}
	disp := dispActual
	if cmd.DispositivoID != nil {
		disp = cmd.DispositivoID
	}
	pred := predActual
	if cmd.EsPredeterminada != nil {
		pred = *cmd.EsPredeterminada
	}
	act := actActual
	if cmd.Activo != nil {
		act = *cmd.Activo
	}
	if pred && act && disp != nil {
		if _, err := db.Exec(ctx,
			`UPDATE impresoras SET es_predeterminada = false
			  WHERE empresa_id = $1 AND sucursal_id = $2 AND dispositivo_id = $3 AND id <> $4 AND es_predeterminada`,
			empresaID, sucursalID, *disp, id); err != nil {
			return contexto.Impresora{}, Traducir(err)
		}
	}
	var opcParam *string
	if cmd.Opciones != nil {
		b, _ := json.Marshal(cmd.Opciones)
		s := string(b)
		opcParam = &s
	}
	row := db.QueryRow(ctx,
		`UPDATE impresoras SET
		        dispositivo_id       = coalesce($4, dispositivo_id),
		        nombre               = coalesce($5, nombre),
		        tipo_conexion        = coalesce($6, tipo_conexion),
		        direccion            = CASE WHEN $7::text IS NULL THEN direccion ELSE nullif($7, '') END,
		        ancho_papel_mm       = coalesce($8, ancho_papel_mm),
		        caracteres_por_linea = coalesce($9, caracteres_por_linea),
		        es_predeterminada    = coalesce($10, es_predeterminada),
		        opciones             = coalesce($11::jsonb, opciones),
		        activo               = coalesce($12, activo)
		  WHERE empresa_id = $1 AND sucursal_id = $2 AND id = $3
		  RETURNING id, sucursal_id, dispositivo_id, nombre, tipo_conexion, coalesce(direccion, ''),
		            ancho_papel_mm, caracteres_por_linea, es_predeterminada, opciones, activo`,
		empresaID, sucursalID, id, cmd.DispositivoID, cmd.Nombre, cmd.TipoConexion, cmd.Direccion,
		cmd.AnchoPapelMM, cmd.CaracteresPorLinea, cmd.EsPredeterminada, opcParam, cmd.Activo)
	var p contexto.Impresora
	var opc []byte
	err := row.Scan(&p.ID, &p.SucursalID, &p.DispositivoID, &p.Nombre, &p.TipoConexion, &p.Direccion,
		&p.AnchoPapelMM, &p.CaracteresPorLinea, &p.EsPredeterminada, &opc, &p.Activo)
	p.Opciones = map[string]any{}
	if len(opc) > 0 {
		_ = json.Unmarshal(opc, &p.Opciones)
	}
	return p, Traducir(err)
}

func (r *ContextoRepo) EliminarImpresora(ctx context.Context, empresaID, sucursalID, id shared.ID) error {
	tag, err := Conexion(ctx, r.pool).Exec(ctx,
		`DELETE FROM impresoras WHERE empresa_id = $1 AND sucursal_id = $2 AND id = $3`, empresaID, sucursalID, id)
	if err == nil && tag.RowsAffected() == 0 {
		return shared.NoEncontrado("Impresora no encontrada")
	}
	return Traducir(err)
}

func (r *ContextoRepo) Suscripcion(ctx context.Context, empresaID shared.ID) (contexto.Suscripcion, error) {
	var s contexto.Suscripcion
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT su.estado, su.inicio, su.fin, su.renovacion_automatica, su.precio, coalesce(su.observaciones, ''),
		        p.id, p.codigo, p.nombre, p.precio_mensual, p.max_sucursales, p.max_usuarios, p.max_productos,
		        (SELECT count(*)::int FROM sucursales WHERE empresa_id = $1 AND deleted_at IS NULL),
		        (SELECT count(*)::int FROM empleados WHERE empresa_id = $1 AND activo AND deleted_at IS NULL),
		        (SELECT count(*)::int FROM productos WHERE empresa_id = $1 AND activo AND deleted_at IS NULL)
		   FROM suscripciones su
		   JOIN planes p ON p.id = su.plan_id
		  WHERE su.empresa_id = $1
		  ORDER BY su.created_at DESC
		  LIMIT 1`, empresaID).
		Scan(&s.Estado, &s.Inicio, &s.Fin, &s.RenovacionAutomatica, &s.Precio, &s.Observaciones,
			&s.PlanID, &s.PlanCodigo, &s.PlanNombre, &s.PlanPrecioMensual,
			&s.MaxSucursales, &s.MaxUsuarios, &s.MaxProductos,
			&s.UsoSucursales, &s.UsoUsuarios, &s.UsoProductos)
	return s, Traducir(err)
}

func (r *ContextoRepo) ActualizarSuscripcion(ctx context.Context, empresaID shared.ID, cmd contexto.SuscripcionActualizarCmd) (contexto.Suscripcion, error) {
	db := Conexion(ctx, r.pool)
	var subID, planID shared.ID
	var precio shared.Decimal
	if err := db.QueryRow(ctx,
		`SELECT id, plan_id, precio FROM suscripciones WHERE empresa_id = $1 ORDER BY created_at DESC LIMIT 1 FOR UPDATE`,
		empresaID).Scan(&subID, &planID, &precio); err != nil {
		return contexto.Suscripcion{}, Traducir(err)
	}
	if cmd.PlanCodigo != nil {
		if err := db.QueryRow(ctx,
			`SELECT id, precio_mensual FROM planes WHERE codigo = $1 AND activo`, *cmd.PlanCodigo).
			Scan(&planID, &precio); err != nil {
			return contexto.Suscripcion{}, Traducir(err)
		}
	}
	if _, err := db.Exec(ctx, `
		UPDATE suscripciones
		   SET plan_id               = $2,
		       precio                = $3,
		       estado                = coalesce($4, estado),
		       fin                   = coalesce($5, fin),
		       renovacion_automatica = coalesce($6, renovacion_automatica),
		       observaciones         = CASE WHEN $7::text IS NULL THEN observaciones ELSE nullif($7, '') END
		 WHERE id = $1`,
		subID, planID, precio, cmd.Estado, cmd.Fin, cmd.RenovacionAutomatica, cmd.Observaciones); err != nil {
		return contexto.Suscripcion{}, Traducir(err)
	}
	return r.Suscripcion(ctx, empresaID)
}

func (r *ContextoRepo) Ubigeos(ctx context.Context, q string, limite int) ([]contexto.Ubigeo, error) {
	limite = limiteValido(limite)
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT codigo, departamento, provincia, distrito
		   FROM ubigeos
		  WHERE $1 = '' OR f_normalizar(codigo || ' ' || distrito || ' ' || provincia || ' ' || departamento) LIKE '%' || f_normalizar($1) || '%'
		  ORDER BY codigo
		  LIMIT $2`, q, limite)
	if err != nil {
		return nil, Traducir(err)
	}
	out, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (contexto.Ubigeo, error) {
		var u contexto.Ubigeo
		return u, row.Scan(&u.Codigo, &u.Departamento, &u.Provincia, &u.Distrito)
	})
	return out, Traducir(err)
}
