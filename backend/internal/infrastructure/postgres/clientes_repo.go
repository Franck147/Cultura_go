package postgres

import (
	"context"
	"encoding/json"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"culturafit/backend/internal/domain/clientes"
	"culturafit/backend/internal/domain/shared"
)

type ClientesRepo struct{ base }

func NuevoClientesRepo(p *pgxpool.Pool) *ClientesRepo { return &ClientesRepo{base{p}} }

var _ clientes.Repositorio = (*ClientesRepo)(nil)

// Las métricas salen de un LATERAL sobre las ventas completadas del cliente
// (índice ix_ventas_cliente), en lugar de agregar toda la vista v_clientes_metricas.
const consultaCliente = `SELECT c.id, c.empresa_id, c.tipo_documento, coalesce(c.numero_documento, ''), c.nombre_razon_social,
	coalesce(c.nombre_comercial, ''), coalesce(c.direccion, ''), coalesce(c.ubigeo, ''), coalesce(c.telefono, ''),
	coalesce(c.email::text, ''), c.fecha_nacimiento, coalesce(c.estado_contribuyente, ''), coalesce(c.condicion_domicilio, ''),
	c.fuente_datos, c.limite_credito, c.sucursal_registro_id, coalesce(c.notas, ''), c.activo, c.created_at,
	m.compras, m.total, m.ultima, m.deuda, f_normalizar(c.nombre_razon_social)
	FROM clientes c
	CROSS JOIN LATERAL (
	    SELECT count(*)::int AS compras, coalesce(sum(v.total), 0) AS total, max(v.fecha_emision) AS ultima,
	           coalesce(sum(v.saldo_pendiente), 0) AS deuda
	      FROM ventas v WHERE v.cliente_id = c.id AND v.estado = 'COMPLETADA') m`

func escanearCliente(f escaner) (clientes.Cliente, string, error) {
	var c clientes.Cliente
	var clave string
	m := &c.Metricas
	err := f.Scan(&c.ID, &c.EmpresaID, &c.TipoDocumento, &c.NumeroDocumento, &c.NombreRazonSocial, &c.NombreComercial,
		&c.Direccion, &c.Ubigeo, &c.Telefono, &c.Email, &c.FechaNacimiento, &c.EstadoContribuyente, &c.CondicionDomicilio,
		&c.FuenteDatos, &c.LimiteCredito, &c.SucursalRegistroID, &c.Notas, &c.Activo, &c.CreatedAt,
		&m.Compras, &m.TotalComprado, &m.UltimaCompra, &m.Deuda, &clave)
	m.EsRecurrente = m.Compras >= 2
	return c, clave, err
}

func (r *ClientesRepo) uno(ctx context.Context, filtro string, args ...any) (clientes.Cliente, error) {
	c, _, err := escanearCliente(Conexion(ctx, r.pool).QueryRow(ctx, consultaCliente+` WHERE c.deleted_at IS NULL AND `+filtro, args...))
	return c, Traducir(err)
}

func (r *ClientesRepo) PorID(ctx context.Context, empresaID, id shared.ID) (clientes.Cliente, error) {
	return r.uno(ctx, `c.id = $1 AND c.empresa_id = $2`, id, empresaID)
}

func (r *ClientesRepo) PorDocumento(ctx context.Context, empresaID shared.ID, tipo, numero string) (clientes.Cliente, error) {
	return r.uno(ctx, `c.empresa_id = $1 AND c.tipo_documento = $2::text AND c.numero_documento = $3::text`, empresaID, tipo, numero)
}

// Listar: orden alfabético estable (nombre normalizado + id) con cursor compuesto.
func (r *ClientesRepo) Listar(ctx context.Context, f clientes.Filtro) ([]clientes.Cliente, string, error) {
	clave, id, err := cursorAClave(f.Cursor)
	if err != nil {
		return nil, "", err
	}
	limite := limiteValido(f.Limite)
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaCliente+`
		WHERE c.empresa_id = $1 AND c.deleted_at IS NULL
		  AND ($2::text = '' OR f_normalizar(c.nombre_razon_social || ' ' || coalesce(c.nombre_comercial, '') || ' ' ||
		                                     coalesce(c.numero_documento, '') || ' ' || coalesce(c.telefono, ''))
		                        LIKE '%' || f_normalizar($2::text) || '%')
		  AND (NOT $3::boolean OR m.deuda > 0)
		  AND ($4::boolean IS NULL OR c.activo = $4::boolean)
		  AND ($5::text IS NULL OR (f_normalizar(c.nombre_razon_social), c.id) > ($5::text, $6::uuid))
		ORDER BY f_normalizar(c.nombre_razon_social), c.id
		LIMIT $7`, f.EmpresaID, f.Texto, f.ConDeuda, f.Activo, clave, id, limite+1)
	if err != nil {
		return nil, "", Traducir(err)
	}
	type fila struct {
		c     clientes.Cliente
		clave string
	}
	fs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (fila, error) {
		c, k, err := escanearCliente(f)
		return fila{c, k}, err
	})
	if err != nil {
		return nil, "", Traducir(err)
	}
	fs, sig := paginar(fs, limite, func(x fila) string { return claveACursor(x.clave, x.c.ID) })
	res := make([]clientes.Cliente, len(fs))
	for i, x := range fs {
		res[i] = x.c
	}
	return res, sig, nil
}

func argsCliente(c clientes.Cliente) []any {
	return []any{c.ID, c.EmpresaID, c.TipoDocumento, nuloSiVacio(c.NumeroDocumento), c.NombreRazonSocial,
		nuloSiVacio(c.NombreComercial), nuloSiVacio(c.Direccion), nuloSiVacio(c.Ubigeo), nuloSiVacio(c.Telefono),
		nuloSiVacio(c.Email), c.FechaNacimiento, nuloSiVacio(c.EstadoContribuyente), nuloSiVacio(c.CondicionDomicilio),
		c.FuenteDatos, c.LimiteCredito, c.SucursalRegistroID, nuloSiVacio(c.Notas), c.Activo}
}

func (r *ClientesRepo) Crear(ctx context.Context, c clientes.Cliente) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`INSERT INTO clientes (id, empresa_id, tipo_documento, numero_documento, nombre_razon_social, nombre_comercial,
		                      direccion, ubigeo, telefono, email, fecha_nacimiento, estado_contribuyente, condicion_domicilio,
		                      fuente_datos, limite_credito, sucursal_registro_id, notas, activo)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18)`, argsCliente(c)...)
	return Traducir(err)
}

func (r *ClientesRepo) Actualizar(ctx context.Context, c clientes.Cliente) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE clientes SET tipo_documento = $3, numero_documento = $4, nombre_razon_social = $5, nombre_comercial = $6,
		        direccion = $7, ubigeo = $8, telefono = $9, email = $10, fecha_nacimiento = $11, estado_contribuyente = $12,
		        condicion_domicilio = $13, fuente_datos = $14, limite_credito = $15, notas = $16, activo = $17
		  WHERE id = $1 AND empresa_id = $2`,
		c.ID, c.EmpresaID, c.TipoDocumento, nuloSiVacio(c.NumeroDocumento), c.NombreRazonSocial, nuloSiVacio(c.NombreComercial),
		nuloSiVacio(c.Direccion), nuloSiVacio(c.Ubigeo), nuloSiVacio(c.Telefono), nuloSiVacio(c.Email), c.FechaNacimiento,
		nuloSiVacio(c.EstadoContribuyente), nuloSiVacio(c.CondicionDomicilio), c.FuenteDatos, c.LimiteCredito,
		nuloSiVacio(c.Notas), c.Activo)
	return Traducir(err)
}

func (r *ClientesRepo) Kpis(ctx context.Context, empresaID shared.ID, hoy time.Time) (clientes.Kpis, error) {
	var k clientes.Kpis
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`WITH compras AS (
		     SELECT cliente_id, count(*) AS n, sum(saldo_pendiente) AS deuda
		       FROM ventas WHERE empresa_id = $1 AND cliente_id IS NOT NULL AND estado = 'COMPLETADA'
		      GROUP BY cliente_id)
		 SELECT (SELECT count(*) FROM clientes WHERE empresa_id = $1 AND deleted_at IS NULL)::int,
		        (SELECT count(*) FROM clientes WHERE empresa_id = $1 AND deleted_at IS NULL
		            AND (created_at AT TIME ZONE 'America/Lima')::date >= date_trunc('month', $2::date)::date)::int,
		        (SELECT count(*) FROM compras WHERE deuda > 0)::int,
		        (SELECT count(*) FROM compras WHERE n >= 2)::int`, empresaID, hoy).
		Scan(&k.Total, &k.NuevosMes, &k.ConDeuda, &k.Recurrentes)
	return k, Traducir(err)
}

// ---------------------------------------------------------------- Caché de consultas DNI/RUC

// En `respuesta` se guarda la respuesta normalizada junto con la cruda del proveedor.
type cacheConsulta struct {
	Normalizada clientes.ConsultaDocumento `json:"normalizada"`
	Cruda       json.RawMessage            `json:"cruda,omitempty"`
}

func codigoTipo(tipo string) string {
	if tipo == "RUC" {
		return clientes.RUC
	}
	return clientes.DNI
}

func (r *ClientesRepo) ConsultaEnCache(ctx context.Context, tipo, numero string) (clientes.ConsultaDocumento, error) {
	var datos []byte
	var en time.Time
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT respuesta, consultado_en FROM consultas_documentos WHERE tipo_documento = $1::text AND numero = $2::text`,
		codigoTipo(tipo), numero).Scan(&datos, &en)
	if err != nil {
		return clientes.ConsultaDocumento{}, Traducir(err)
	}
	var c cacheConsulta
	if err := json.Unmarshal(datos, &c); err != nil {
		return clientes.ConsultaDocumento{}, shared.NoEncontrado("caché ilegible")
	}
	res := c.Normalizada
	res.Tipo, res.Numero, res.DesdeCache, res.ConsultadoEn = tipo, numero, true, en
	return res, nil
}

func (r *ClientesRepo) GuardarConsulta(ctx context.Context, c clientes.ConsultaDocumento, cruda []byte) error {
	datos, err := json.Marshal(cacheConsulta{Normalizada: c, Cruda: cruda})
	if err != nil {
		return err
	}
	_, err = Conexion(ctx, r.pool).Exec(ctx,
		`INSERT INTO consultas_documentos (tipo_documento, numero, nombre_razon_social, direccion, ubigeo, estado_contribuyente,
		                                  condicion_domicilio, proveedor, respuesta, consultado_en)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9::jsonb, $10)
		 ON CONFLICT (tipo_documento, numero) DO UPDATE
		    SET nombre_razon_social = EXCLUDED.nombre_razon_social, direccion = EXCLUDED.direccion, ubigeo = EXCLUDED.ubigeo,
		        estado_contribuyente = EXCLUDED.estado_contribuyente, condicion_domicilio = EXCLUDED.condicion_domicilio,
		        proveedor = EXCLUDED.proveedor, respuesta = EXCLUDED.respuesta, consultado_en = EXCLUDED.consultado_en`,
		codigoTipo(c.Tipo), c.Numero, nuloSiVacio(c.NombreRazonSocial), nuloSiVacio(c.Direccion), nuloSiVacio(c.Ubigeo),
		nuloSiVacio(c.EstadoContribuyente), nuloSiVacio(c.CondicionDomicilio), c.Proveedor, string(datos), c.ConsultadoEn)
	return Traducir(err)
}
