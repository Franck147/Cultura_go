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

func (r *DashboardRepo) Ventas(ctx context.Context, empresaID, sucursalID shared.ID, fecha time.Time) (dashboard.Ventas, error) {
	var v dashboard.Ventas
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT coalesce(sum(cantidad_ventas), 0)::int, coalesce(sum(total_ventas), 0), coalesce(max(ticket_promedio), 0)
		   FROM v_ventas_diarias WHERE empresa_id = $1 AND sucursal_id = $2 AND fecha_negocio = $3::date`,
		empresaID, sucursalID, fecha).Scan(&v.CantidadVentas, &v.TotalVendido, &v.TicketPromedio)
	return v, Traducir(err)
}

func (r *DashboardRepo) Cobros(ctx context.Context, empresaID, sucursalID shared.ID, fecha time.Time) ([]dashboard.CobroMetodo, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT metodo, tipo, total, operaciones::int FROM v_cobros_por_metodo
		  WHERE empresa_id = $1 AND sucursal_id = $2 AND fecha_negocio = $3::date
		  ORDER BY total DESC, metodo`, empresaID, sucursalID, fecha)
	if err != nil {
		return nil, Traducir(err)
	}
	cs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (dashboard.CobroMetodo, error) {
		var c dashboard.CobroMetodo
		return c, f.Scan(&c.Metodo, &c.Tipo, &c.Total, &c.Operaciones)
	})
	return cs, Traducir(err)
}

func (r *DashboardRepo) Tendencia(ctx context.Context, empresaID, sucursalID shared.ID, desde, hasta time.Time) ([]dashboard.PuntoTendencia, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT fecha_negocio, total_ventas FROM v_ventas_diarias
		  WHERE empresa_id = $1 AND sucursal_id = $2 AND fecha_negocio BETWEEN $3::date AND $4::date
		  ORDER BY fecha_negocio`, empresaID, sucursalID, desde, hasta)
	if err != nil {
		return nil, Traducir(err)
	}
	ps, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (dashboard.PuntoTendencia, error) {
		var p dashboard.PuntoTendencia
		return p, f.Scan(&p.Fecha, &p.Total)
	})
	return ps, Traducir(err)
}

func (r *DashboardRepo) TopProductos(ctx context.Context, empresaID, sucursalID shared.ID, fecha time.Time, limite int) ([]dashboard.TopProducto, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT variante_id, descripcion, cantidad, total_vendido FROM v_ventas_por_producto
		  WHERE empresa_id = $1 AND sucursal_id = $2 AND fecha_negocio = $3::date AND variante_id IS NOT NULL
		  ORDER BY total_vendido DESC, descripcion LIMIT $4`, empresaID, sucursalID, fecha, limite)
	if err != nil {
		return nil, Traducir(err)
	}
	ts, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (dashboard.TopProducto, error) {
		var t dashboard.TopProducto
		return t, f.Scan(&t.VarianteID, &t.Descripcion, &t.Cantidad, &t.Total)
	})
	return ts, Traducir(err)
}

// SinStock: variantes vendibles (productos con stock, activos) sin unidades en la sucursal.
func (r *DashboardRepo) SinStock(ctx context.Context, empresaID, sucursalID shared.ID) (int, error) {
	var n int
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT count(*)::int FROM v_stock_variantes sv
		   JOIN producto_variantes v ON v.id = sv.variante_id AND v.activo
		   JOIN productos p ON p.id = sv.producto_id AND p.activo AND p.deleted_at IS NULL AND p.tipo <> 'SERVICIO'
		  WHERE sv.empresa_id = $1 AND sv.sucursal_id = $2 AND sv.estado_stock = 'SIN_STOCK'`, empresaID, sucursalID).Scan(&n)
	return n, Traducir(err)
}

func (r *DashboardRepo) ClientesNuevos(ctx context.Context, empresaID, sucursalID shared.ID, fecha time.Time) (int, error) {
	var n int
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT count(*)::int FROM clientes
		  WHERE empresa_id = $1 AND sucursal_registro_id = $2 AND deleted_at IS NULL
		    AND (created_at AT TIME ZONE 'America/Lima')::date = $3::date`, empresaID, sucursalID, fecha).Scan(&n)
	return n, Traducir(err)
}
