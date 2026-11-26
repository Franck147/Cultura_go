package postgres

import (
	"context"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"culturafit/backend/internal/application/contexto"
	"culturafit/backend/internal/domain/shared"
)

type ContextoRepo struct{ base }

func NuevoContextoRepo(p *pgxpool.Pool) *ContextoRepo { return &ContextoRepo{base{p}} }

var _ contexto.Consultas = (*ContextoRepo)(nil)

func (r *ContextoRepo) Empresa(ctx context.Context, empresaID shared.ID) (contexto.Empresa, error) {
	var e contexto.Empresa
	c := &e.Configuracion
	db := Conexion(ctx, r.pool)
	err := db.QueryRow(ctx,
		`SELECT e.id, coalesce(e.ruc, ''), e.razon_social, e.nombre_comercial, coalesce(e.rubro, ''),
		        coalesce(e.descripcion, ''), coalesce(e.logo_url, ''), e.moneda, e.simbolo_moneda,
		        coalesce(e.whatsapp, ''), coalesce(e.email::text, ''), coalesce(e.sitio_web, ''),
		        coalesce(e.direccion_fiscal, ''),
		        (SELECT count(*) FROM sucursales s WHERE s.empresa_id = e.id AND s.activo AND s.deleted_at IS NULL),
		        c.modo_operacion, c.requiere_caja_abierta, c.permitir_stock_negativo, c.tipo_comprobante_defecto,
		        c.usar_nombre_corto, c.usar_variantes, c.facturador_habilitado, c.igv_porcentaje, c.icbper_monto,
		        c.monto_boleta_identificar, c.dias_alerta_vencimiento, coalesce(c.ticket_nota_pie, ''),
		        c.ticket_mostrar_terminos, coalesce(c.ticket_terminos, '')
		   FROM empresas e JOIN empresa_configuracion c ON c.empresa_id = e.id
		  WHERE e.id = $1 AND e.deleted_at IS NULL`, empresaID).
		Scan(&e.ID, &e.RUC, &e.RazonSocial, &e.NombreComercial, &e.Rubro, &e.Descripcion, &e.LogoURL, &e.Moneda,
			&e.SimboloMoneda, &e.Whatsapp, &e.Email, &e.SitioWeb, &e.DireccionFiscal, &e.TotalSucursales,
			&c.ModoOperacion, &c.RequiereCajaAbierta, &c.PermitirStockNegativo, &c.TipoComprobanteDefecto,
			&c.UsarNombreCorto, &c.UsarVariantes, &c.FacturadorHabilitado, &c.IGVPorcentaje, &c.ICBPERMonto,
			&c.MontoBoletaIdentificar, &c.DiasAlertaVencimiento, &c.TicketNotaPie, &c.TicketMostrarTerminos, &c.TicketTerminos)
	if err != nil {
		return e, Traducir(err)
	}

	filas, err := db.Query(ctx,
		`SELECT id, tipo, entidad, titular, coalesce(numero_cuenta, ''), coalesce(cci, ''), coalesce(telefono, ''), coalesce(qr_url, '')
		   FROM cuentas_cobro WHERE empresa_id = $1 AND activo AND mostrar_en_comprobantes ORDER BY orden, entidad`, empresaID)
	if err != nil {
		return e, Traducir(err)
	}
	e.CuentasCobro, err = pgx.CollectRows(filas, func(f pgx.CollectableRow) (contexto.CuentaCobro, error) {
		var k contexto.CuentaCobro
		return k, f.Scan(&k.ID, &k.Tipo, &k.Entidad, &k.Titular, &k.NumeroCuenta, &k.CCI, &k.Telefono, &k.QRURL)
	})
	return e, Traducir(err)
}

func (r *ContextoRepo) Sucursales(ctx context.Context, empresaID shared.ID, ids []shared.ID) ([]contexto.Sucursal, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT id, codigo, nombre, coalesce(direccion, ''), coalesce(ubigeo, ''), coalesce(telefono, ''), es_principal, activo
		   FROM sucursales WHERE empresa_id = $1 AND id = ANY($2) AND deleted_at IS NULL ORDER BY codigo`, empresaID, ids)
	if err != nil {
		return nil, Traducir(err)
	}
	ss, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (contexto.Sucursal, error) {
		var s contexto.Sucursal
		return s, f.Scan(&s.ID, &s.Codigo, &s.Nombre, &s.Direccion, &s.Ubigeo, &s.Telefono, &s.EsPrincipal, &s.Activo)
	})
	return ss, Traducir(err)
}

func (r *ContextoRepo) MetodosPago(ctx context.Context, empresaID, sucursalID shared.ID) ([]contexto.MetodoPago, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT m.id, m.codigo, m.nombre, m.tipo, m.requiere_referencia, m.permite_vuelto,
		        m.activo AND coalesce(sm.habilitado, false), m.orden
		   FROM metodos_pago m
		   LEFT JOIN sucursal_metodos_pago sm ON sm.metodo_pago_id = m.id AND sm.sucursal_id = $2
		  WHERE m.empresa_id = $1 AND m.deleted_at IS NULL
		  ORDER BY m.orden, m.nombre`, empresaID, sucursalID)
	if err != nil {
		return nil, Traducir(err)
	}
	ms, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (contexto.MetodoPago, error) {
		var m contexto.MetodoPago
		return m, f.Scan(&m.ID, &m.Codigo, &m.Nombre, &m.Tipo, &m.RequiereReferencia, &m.PermiteVuelto, &m.Habilitado, &m.Orden)
	})
	return ms, Traducir(err)
}

func (r *ContextoRepo) Series(ctx context.Context, empresaID, sucursalID shared.ID, cajaID *shared.ID) ([]contexto.Serie, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT id, tipo_comprobante, serie, correlativo_actual, caja_id, activo
		   FROM series
		  WHERE empresa_id = $1 AND sucursal_id = $2 AND ($3::uuid IS NULL OR caja_id = $3)
		  ORDER BY tipo_comprobante, serie`, empresaID, sucursalID, cajaID)
	if err != nil {
		return nil, Traducir(err)
	}
	ss, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (contexto.Serie, error) {
		var s contexto.Serie
		return s, f.Scan(&s.ID, &s.TipoComprobante, &s.Serie, &s.CorrelativoActual, &s.CajaID, &s.Activo)
	})
	return ss, Traducir(err)
}

func (r *ContextoRepo) CajasActivas(ctx context.Context, sucursalID shared.ID) ([]shared.ID, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT id FROM cajas WHERE sucursal_id = $1 AND activo AND deleted_at IS NULL ORDER BY codigo`, sucursalID)
	if err != nil {
		return nil, Traducir(err)
	}
	ids, err := pgx.CollectRows(filas, pgx.RowTo[shared.ID])
	return ids, Traducir(err)
}

// GuardarDispositivo hace upsert por (empresa, identificador): el mismo equipo
// puede cambiar de sucursal o de caja sin duplicarse.
func (r *ContextoRepo) GuardarDispositivo(ctx context.Context, d contexto.Dispositivo) (contexto.Dispositivo, error) {
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`INSERT INTO dispositivos (id, empresa_id, sucursal_id, caja_id, nombre, plataforma, identificador, version_app, registrado_por)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
		 ON CONFLICT (empresa_id, identificador) DO UPDATE
		    SET sucursal_id = EXCLUDED.sucursal_id, caja_id = EXCLUDED.caja_id, nombre = EXCLUDED.nombre,
		        plataforma = EXCLUDED.plataforma, version_app = EXCLUDED.version_app, activo = true
		 RETURNING id, sucursal_id, caja_id`,
		shared.NuevoID(), d.EmpresaID, d.SucursalID, d.CajaID, d.Nombre, d.Plataforma, d.Identificador,
		nuloSiVacio(d.VersionApp), d.RegistradoPor).
		Scan(&d.ID, &d.SucursalID, &d.CajaID)
	return d, Traducir(err)
}
