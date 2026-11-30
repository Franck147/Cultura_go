package postgres

import (
	"context"
	"strconv"
	"strings"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	domain "culturafit/backend/internal/domain/cxp"
	"culturafit/backend/internal/domain/shared"
)

type CXPRepo struct{ base }

func NuevoCXPRepo(p *pgxpool.Pool) *CXPRepo { return &CXPRepo{base{p}} }

var _ domain.Repositorio = (*CXPRepo)(nil)

func (r *CXPRepo) Crear(ctx context.Context, c domain.CuentaPorPagar) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `
		INSERT INTO cuentas_por_pagar (id, empresa_id, sucursal_id, proveedor_id, compra_id,
		                               documento_referencia, concepto, fecha_emision, fecha_vencimiento,
		                               moneda, monto_total, estado, observaciones, usuario_id)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14)`,
		c.ID, c.EmpresaID, c.SucursalID, c.ProveedorID, c.CompraID,
		nuloSiVacio(c.DocumentoReferencia), c.Concepto, c.FechaEmision, c.FechaVencimiento,
		c.Moneda, c.MontoTotal, string(c.Estado), nuloSiVacio(c.Observaciones), c.UsuarioID)
	return Traducir(err)
}

func (r *CXPRepo) PorID(ctx context.Context, empresaID, id shared.ID) (domain.CuentaPorPagar, error) {
	db := Conexion(ctx, r.pool)
	var c domain.CuentaPorPagar
	var est string
	err := db.QueryRow(ctx, `
		SELECT c.id, c.empresa_id, c.sucursal_id, s.nombre, c.proveedor_id, pr.razon_social,
		       c.compra_id, coalesce(c.documento_referencia, ''), c.concepto, c.fecha_emision,
		       c.fecha_vencimiento, c.moneda, c.monto_total, c.monto_pagado, c.saldo_pendiente,
		       c.estado, coalesce(c.observaciones, ''), c.usuario_id, c.anulada_en, coalesce(c.motivo_anulacion, '')
		  FROM cuentas_por_pagar c
		  JOIN sucursales s ON s.id = c.sucursal_id
		  JOIN proveedores pr ON pr.id = c.proveedor_id
		 WHERE c.id = $1 AND c.empresa_id = $2`, id, empresaID).
		Scan(&c.ID, &c.EmpresaID, &c.SucursalID, &c.SucursalNombre, &c.ProveedorID, &c.ProveedorNombre,
			&c.CompraID, &c.DocumentoReferencia, &c.Concepto, &c.FechaEmision,
			&c.FechaVencimiento, &c.Moneda, &c.MontoTotal, &c.MontoPagado, &c.SaldoPendiente,
			&est, &c.Observaciones, &c.UsuarioID, &c.AnuladaEn, &c.MotivoAnulacion)
	if err != nil {
		return c, Traducir(err)
	}
	c.Estado = domain.Estado(est)
	err = recorrer(ctx, db, `
		SELECT p.id, p.cuenta_por_pagar_id, p.sucursal_id, p.metodo_pago_id, mp.nombre,
		       p.turno_caja_id, p.movimiento_caja_id, p.monto, coalesce(p.referencia, ''),
		       coalesce(p.observacion, ''), p.usuario_id, trim(u.nombres || ' ' || coalesce(u.apellidos, '')), p.fecha
		  FROM cuenta_por_pagar_pagos p
		  JOIN metodos_pago mp ON mp.id = p.metodo_pago_id
		  JOIN usuarios u ON u.id = p.usuario_id
		 WHERE p.cuenta_por_pagar_id = $1
		 ORDER BY p.fecha DESC, p.id DESC`, []any{id}, func(f pgx.Rows) error {
		var p domain.Pago
		if err := f.Scan(&p.ID, &p.CuentaPorPagarID, &p.SucursalID, &p.MetodoPagoID, &p.MetodoNombre,
			&p.TurnoCajaID, &p.MovimientoCajaID, &p.Monto, &p.Referencia, &p.Observacion,
			&p.UsuarioID, &p.UsuarioNombre, &p.Fecha); err != nil {
			return err
		}
		c.Pagos = append(c.Pagos, p)
		return nil
	})
	return c, Traducir(err)
}

func (r *CXPRepo) Listar(ctx context.Context, f domain.Filtro) ([]domain.CuentaPorPagar, string, error) {
	limite := limiteValido(f.Limite)
	conds := []string{"c.empresa_id = $1", "c.sucursal_id = $2"}
	args := []any{f.EmpresaID, f.SucursalID}
	arg := func(v any) string {
		args = append(args, v)
		return "$" + strconv.Itoa(len(args))
	}
	if f.ProveedorID != nil {
		conds = append(conds, "c.proveedor_id = "+arg(*f.ProveedorID))
	}
	if f.Estado != nil {
		conds = append(conds, "c.estado = "+arg(string(*f.Estado)))
	}
	if f.SoloVencidas {
		conds = append(conds, "c.estado IN ('PENDIENTE', 'PARCIAL') AND c.fecha_vencimiento < (now() AT TIME ZONE 'America/Lima')::date")
	}
	if q := strings.TrimSpace(f.Texto); q != "" {
		p := arg("%" + q + "%")
		conds = append(conds, "f_normalizar(c.concepto || ' ' || coalesce(c.documento_referencia, '') || ' ' || pr.razon_social) LIKE f_normalizar("+p+")")
	}
	cur, err := cursorAID(f.Cursor)
	if err != nil {
		return nil, "", err
	}
	if cur != nil {
		conds = append(conds, "c.id < "+arg(*cur))
	}
	q := `SELECT c.id, c.empresa_id, c.sucursal_id, s.nombre, c.proveedor_id, pr.razon_social,
	             c.compra_id, coalesce(c.documento_referencia, ''), c.concepto, c.fecha_emision,
	             c.fecha_vencimiento, c.moneda, c.monto_total, c.monto_pagado, c.saldo_pendiente,
	             c.estado, coalesce(c.observaciones, ''), c.usuario_id, c.anulada_en, coalesce(c.motivo_anulacion, '')
	        FROM cuentas_por_pagar c
	        JOIN sucursales s ON s.id = c.sucursal_id
	        JOIN proveedores pr ON pr.id = c.proveedor_id
	       WHERE ` + strings.Join(conds, " AND ") + `
	       ORDER BY c.id DESC
	       LIMIT ` + arg(limite+1)
	filas, err := Conexion(ctx, r.pool).Query(ctx, q, args...)
	if err != nil {
		return nil, "", Traducir(err)
	}
	var items []domain.CuentaPorPagar
	defer filas.Close()
	for filas.Next() {
		var c domain.CuentaPorPagar
		var est string
		if err := filas.Scan(&c.ID, &c.EmpresaID, &c.SucursalID, &c.SucursalNombre, &c.ProveedorID, &c.ProveedorNombre,
			&c.CompraID, &c.DocumentoReferencia, &c.Concepto, &c.FechaEmision,
			&c.FechaVencimiento, &c.Moneda, &c.MontoTotal, &c.MontoPagado, &c.SaldoPendiente,
			&est, &c.Observaciones, &c.UsuarioID, &c.AnuladaEn, &c.MotivoAnulacion); err != nil {
			return nil, "", Traducir(err)
		}
		c.Estado = domain.Estado(est)
		items = append(items, c)
	}
	if err := filas.Err(); err != nil {
		return nil, "", Traducir(err)
	}
	var sig string
	if len(items) > limite {
		items = items[:limite]
		sig = idACursor(items[len(items)-1].ID)
	}
	return items, sig, nil
}

func (r *CXPRepo) Resumen(ctx context.Context, empresaID, sucursalID shared.ID) (domain.ResumenKPI, error) {
	var k domain.ResumenKPI
	err := Conexion(ctx, r.pool).QueryRow(ctx, `
		SELECT coalesce(sum(saldo_pendiente) FILTER (WHERE estado IN ('PENDIENTE', 'PARCIAL')), 0),
		       coalesce(sum(saldo_pendiente) FILTER (WHERE estado IN ('PENDIENTE', 'PARCIAL') AND fecha_vencimiento < (now() AT TIME ZONE 'America/Lima')::date), 0),
		       coalesce(sum(monto_pagado) FILTER (WHERE estado <> 'ANULADA'), 0),
		       count(*) FILTER (WHERE estado IN ('PENDIENTE', 'PARCIAL'))::int
		  FROM cuentas_por_pagar
		 WHERE empresa_id = $1 AND sucursal_id = $2`, empresaID, sucursalID).
		Scan(&k.TotalPendiente, &k.TotalVencido, &k.TotalPagado, &k.CantidadAbiertas)
	return k, Traducir(err)
}

func (r *CXPRepo) RegistrarPago(ctx context.Context, empresaID shared.ID, p domain.Pago) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `
		INSERT INTO cuenta_por_pagar_pagos (id, empresa_id, cuenta_por_pagar_id, sucursal_id, metodo_pago_id,
		                                    turno_caja_id, movimiento_caja_id, monto, referencia, observacion, usuario_id, fecha)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)`,
		p.ID, empresaID, p.CuentaPorPagarID, p.SucursalID, p.MetodoPagoID,
		p.TurnoCajaID, p.MovimientoCajaID, p.Monto, nuloSiVacio(p.Referencia),
		nuloSiVacio(p.Observacion), p.UsuarioID, p.Fecha)
	return Traducir(err)
}

func (r *CXPRepo) Anular(ctx context.Context, empresaID, id, usuarioID shared.ID, motivo string) error {
	tag, err := Conexion(ctx, r.pool).Exec(ctx, `
		UPDATE cuentas_por_pagar
		   SET estado = 'ANULADA', anulada_en = now(), anulada_por = $3, motivo_anulacion = $4
		 WHERE id = $1 AND empresa_id = $2 AND estado <> 'ANULADA'`,
		id, empresaID, usuarioID, strings.TrimSpace(motivo))
	if err == nil && tag.RowsAffected() == 0 {
		return shared.NoEncontrado("Cuenta por pagar no encontrada")
	}
	return Traducir(err)
}

func (r *CXPRepo) CompraEnSucursal(ctx context.Context, empresaID, sucursalID, compraID shared.ID) (bool, error) {
	var ok bool
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT EXISTS (SELECT 1 FROM compras WHERE id = $3 AND empresa_id = $1 AND sucursal_id = $2)`,
		empresaID, sucursalID, compraID).Scan(&ok)
	return ok, Traducir(err)
}

func (r *CXPRepo) MetodoPagoEnSucursal(ctx context.Context, empresaID, sucursalID, metodoID shared.ID) (bool, error) {
	var ok bool
	err := Conexion(ctx, r.pool).QueryRow(ctx, `
		SELECT EXISTS (
			SELECT 1
			  FROM metodos_pago m
			  JOIN sucursal_metodos_pago sm ON sm.metodo_pago_id = m.id AND sm.sucursal_id = $2
			 WHERE m.id = $3 AND m.empresa_id = $1 AND m.activo AND m.deleted_at IS NULL AND sm.habilitado
		)`, empresaID, sucursalID, metodoID).Scan(&ok)
	return ok, Traducir(err)
}
