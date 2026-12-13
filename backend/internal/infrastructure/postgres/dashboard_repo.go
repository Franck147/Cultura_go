package postgres

import (
	"context"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"culturafit/backend/internal/domain/dashboard"
	"culturafit/backend/internal/domain/shared"
)

// DashboardRepo lee las vistas de 013_vistas.sql filtrando por empresa,
// sucursal y fecha de negocio (los predicados llegan a los índices base).
type DashboardRepo struct{ base }

func NuevoDashboardRepo(p *pgxpool.Pool) *DashboardRepo { return &DashboardRepo{base{p}} }

var _ dashboard.Repositorio = (*DashboardRepo)(nil)

func (r *DashboardRepo) Ventas(ctx context.Context, empresaID shared.ID, sucursales []shared.ID, fecha time.Time) (dashboard.Ventas, error) {
	var v dashboard.Ventas
	if len(sucursales) == 0 {
		return v, nil
	}
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT coalesce(sum(cantidad_ventas), 0)::int,
		        coalesce(sum(total_ventas), 0),
		        CASE WHEN coalesce(sum(cantidad_ventas), 0) > 0
		             THEN round(sum(total_ventas) / sum(cantidad_ventas), 2)
		             ELSE 0 END
		   FROM v_ventas_diarias WHERE empresa_id = $1 AND sucursal_id = ANY($2) AND fecha_negocio = $3::date`,
		empresaID, sucursales, fecha).Scan(&v.CantidadVentas, &v.TotalVendido, &v.TicketPromedio)
	return v, Traducir(err)
}

func (r *DashboardRepo) VentasTurno(ctx context.Context, empresaID, turnoID, usuarioID shared.ID) (dashboard.Ventas, error) {
	var v dashboard.Ventas
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT count(*)::int, coalesce(sum(total), 0),
		        CASE WHEN count(*) > 0 THEN round(sum(total) / count(*), 2) ELSE 0 END
		   FROM ventas
		  WHERE empresa_id = $1 AND turno_caja_id = $2 AND usuario_id = $3 AND estado = 'COMPLETADA'`,
		empresaID, turnoID, usuarioID).Scan(&v.CantidadVentas, &v.TotalVendido, &v.TicketPromedio)
	return v, Traducir(err)
}

func (r *DashboardRepo) Cobros(ctx context.Context, empresaID shared.ID, sucursales []shared.ID, fecha time.Time) ([]dashboard.CobroMetodo, error) {
	if len(sucursales) == 0 {
		return []dashboard.CobroMetodo{}, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT metodo, tipo, sum(total), sum(operaciones)::int FROM v_cobros_por_metodo
		  WHERE empresa_id = $1 AND sucursal_id = ANY($2) AND fecha_negocio = $3::date
		  GROUP BY metodo, tipo
		  ORDER BY sum(total) DESC, metodo`, empresaID, sucursales, fecha)
	if err != nil {
		return nil, Traducir(err)
	}
	cs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (dashboard.CobroMetodo, error) {
		var c dashboard.CobroMetodo
		return c, f.Scan(&c.Metodo, &c.Tipo, &c.Total, &c.Operaciones)
	})
	return cs, Traducir(err)
}

func (r *DashboardRepo) Tendencia(ctx context.Context, empresaID shared.ID, sucursales []shared.ID, desde, hasta time.Time) ([]dashboard.PuntoTendencia, error) {
	if len(sucursales) == 0 {
		return []dashboard.PuntoTendencia{}, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT fecha_negocio, sum(total_ventas) FROM v_ventas_diarias
		  WHERE empresa_id = $1 AND sucursal_id = ANY($2) AND fecha_negocio BETWEEN $3::date AND $4::date
		  GROUP BY fecha_negocio
		  ORDER BY fecha_negocio`, empresaID, sucursales, desde, hasta)
	if err != nil {
		return nil, Traducir(err)
	}
	ps, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (dashboard.PuntoTendencia, error) {
		var p dashboard.PuntoTendencia
		return p, f.Scan(&p.Fecha, &p.Total)
	})
	return ps, Traducir(err)
}

func (r *DashboardRepo) TendenciaMensual(ctx context.Context, empresaID shared.ID, sucursales []shared.ID, desde, hasta time.Time) ([]dashboard.PuntoMensual, error) {
	if len(sucursales) == 0 {
		return []dashboard.PuntoMensual{}, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT to_char(fecha_negocio, 'YYYY-MM') AS mes, coalesce(sum(total_ventas), 0)
		   FROM v_ventas_diarias
		  WHERE empresa_id = $1 AND sucursal_id = ANY($2) AND fecha_negocio BETWEEN $3::date AND $4::date
		  GROUP BY mes
		  ORDER BY mes`, empresaID, sucursales, desde, hasta)
	if err != nil {
		return nil, Traducir(err)
	}
	ps, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (dashboard.PuntoMensual, error) {
		var p dashboard.PuntoMensual
		return p, f.Scan(&p.Mes, &p.Total)
	})
	return ps, Traducir(err)
}

func (r *DashboardRepo) ResumenMes(ctx context.Context, empresaID shared.ID, sucursales []shared.ID, fecha time.Time) (dashboard.ResumenMes, error) {
	var rm dashboard.ResumenMes
	db := Conexion(ctx, r.pool)
	if err := db.QueryRow(ctx,
		`SELECT count(*)::int FROM clientes WHERE empresa_id = $1 AND activo = true AND deleted_at IS NULL`,
		empresaID).Scan(&rm.ClientesActivos); err != nil {
		return rm, Traducir(err)
	}
	if len(sucursales) == 0 {
		return rm, nil
	}
	inicio := time.Date(fecha.Year(), fecha.Month(), 1, 0, 0, 0, 0, time.UTC)
	fin := inicio.AddDate(0, 1, -1)

	var totalVentas, totalDevoluciones, descVentas, descGastos shared.Decimal
	if err := db.QueryRow(ctx,
		`SELECT coalesce(sum(total), 0), coalesce(sum(descuento_items + descuento_global), 0)
		   FROM ventas
		  WHERE empresa_id = $1 AND sucursal_id = ANY($2) AND estado = 'COMPLETADA'
		    AND fecha_negocio BETWEEN $3::date AND $4::date`,
		empresaID, sucursales, inicio, fin).Scan(&totalVentas, &descVentas); err != nil {
		return rm, Traducir(err)
	}
	if err := db.QueryRow(ctx,
		`SELECT coalesce(sum(total), 0)
		   FROM devoluciones
		  WHERE empresa_id = $1 AND sucursal_id = ANY($2)
		    AND estado = 'REGISTRADA' AND tipo <> 'ANULACION'
		    AND fecha_negocio BETWEEN $3::date AND $4::date`,
		empresaID, sucursales, inicio, fin).Scan(&totalDevoluciones); err != nil {
		return rm, Traducir(err)
	}
	if err := db.QueryRow(ctx,
		`SELECT coalesce(sum(mc.monto) FILTER (WHERE mc.venta_id IS NULL AND coalesce(cc.codigo, '') NOT IN ('DESCUENTO_CLIENTE', 'DEVOLUCION_CLIENTE', 'RETIRO', 'PAGO_PROVEEDOR')), 0),
		        coalesce(sum(mc.monto) FILTER (WHERE (mc.venta_id IS NOT NULL OR cc.codigo = 'DESCUENTO_CLIENTE') AND (mc.venta_id IS NULL OR v.estado = 'COMPLETADA')), 0)
		   FROM movimientos_caja mc
		   JOIN conceptos_caja cc ON cc.id = mc.concepto_id
		   LEFT JOIN ventas v ON v.id = mc.venta_id
		  WHERE mc.empresa_id = $1 AND mc.sucursal_id = ANY($2)
		    AND mc.tipo = 'EGRESO' AND mc.estado = 'REGISTRADO'
		    AND mc.fecha_negocio BETWEEN $3::date AND $4::date`,
		empresaID, sucursales, inicio, fin).Scan(&rm.GastosOperativos, &descGastos); err != nil {
		return rm, Traducir(err)
	}
	rm.Ingresos = totalVentas.Sub(totalDevoluciones).Sub(descGastos)
	rm.Descuentos = descVentas.Add(descGastos)
	costo, err := costoDeVentas(ctx, db, empresaID, sucursales, inicio, fin, nil)
	if err != nil {
		return rm, err
	}
	rm.Utilidad = shared.RedondearMoneda(rm.Ingresos.Sub(costo).Sub(rm.GastosOperativos))
	return rm, nil
}

func (r *DashboardRepo) TopProductos(ctx context.Context, empresaID shared.ID, sucursales []shared.ID, fecha time.Time, limite int) ([]dashboard.TopProducto, error) {
	if len(sucursales) == 0 {
		return []dashboard.TopProducto{}, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT variante_id, max(descripcion), sum(cantidad), sum(total_vendido) FROM v_ventas_por_producto
		  WHERE empresa_id = $1 AND sucursal_id = ANY($2) AND fecha_negocio = $3::date AND variante_id IS NOT NULL
		  GROUP BY variante_id
		  ORDER BY sum(total_vendido) DESC, max(descripcion) LIMIT $4`, empresaID, sucursales, fecha, limite)
	if err != nil {
		return nil, Traducir(err)
	}
	ts, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (dashboard.TopProducto, error) {
		var t dashboard.TopProducto
		return t, f.Scan(&t.VarianteID, &t.Descripcion, &t.Cantidad, &t.Total)
	})
	return ts, Traducir(err)
}

// SinStock: variantes vendibles (productos con stock, activos) sin unidades en las sucursales.
func (r *DashboardRepo) SinStock(ctx context.Context, empresaID shared.ID, sucursales []shared.ID) (int, error) {
	if len(sucursales) == 0 {
		return 0, nil
	}
	var n int
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT count(*)::int FROM v_stock_variantes sv
		   JOIN producto_variantes v ON v.id = sv.variante_id AND v.activo
		   JOIN productos p ON p.id = sv.producto_id AND p.activo AND p.deleted_at IS NULL AND p.tipo <> 'SERVICIO'
		  WHERE sv.empresa_id = $1 AND sv.sucursal_id = ANY($2) AND sv.estado_stock = 'SIN_STOCK'`, empresaID, sucursales).Scan(&n)
	return n, Traducir(err)
}

func (r *DashboardRepo) ClientesNuevos(ctx context.Context, empresaID shared.ID, sucursales []shared.ID, fecha time.Time) (int, error) {
	if len(sucursales) == 0 {
		return 0, nil
	}
	var n int
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT count(*)::int FROM clientes
		  WHERE empresa_id = $1 AND sucursal_registro_id = ANY($2) AND deleted_at IS NULL
		    AND (created_at AT TIME ZONE 'America/Lima')::date = $3::date`, empresaID, sucursales, fecha).Scan(&n)
	return n, Traducir(err)
}
