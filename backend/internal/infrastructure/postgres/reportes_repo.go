package postgres

import (
	"context"
	"fmt"
	"math"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"culturafit/backend/internal/domain/reportes"
	"culturafit/backend/internal/domain/shared"
)

type ReportesRepo struct{ base }

// filtroCatalogo arma la condición SQL de los filtros de producto y categoría.
// enlace relaciona la variante pvf con la fila del reporte (p. ej.
// "pvf.sku_id = m.sku_id"); pProd y pCat son los números de parámetro. Sin
// ninguno de los dos filtros la condición es verdadera.
func filtroCatalogo(enlace string, pProd, pCat int) string {
	return fmt.Sprintf(`
		    AND (($%[2]d::uuid IS NULL AND $%[3]d::uuid IS NULL) OR EXISTS (
		        SELECT 1 FROM producto_variantes pvf JOIN productos pf ON pf.id = pvf.producto_id
		         WHERE %[1]s
		           AND ($%[2]d::uuid IS NULL OR pf.id = $%[2]d::uuid)
		           AND ($%[3]d::uuid IS NULL OR pf.categoria_id = $%[3]d::uuid)))`, enlace, pProd, pCat)
}

func NuevoReportesRepo(p *pgxpool.Pool) *ReportesRepo { return &ReportesRepo{base{p}} }

var _ reportes.Repositorio = (*ReportesRepo)(nil)

func (r *ReportesRepo) VentasDiarias(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteVentasDiarias, error) {
	res := reportes.ReporteVentasDiarias{Desde: f.Desde, Hasta: f.Hasta, Items: []reportes.VentaDiariaItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT v.fecha_negocio, v.sucursal_id, s.nombre,
		        v.cantidad_ventas::int, v.total_ventas, v.devoluciones, v.ventas_netas,
		        v.ticket_promedio, v.ventas_anuladas::int, v.total_credito
		   FROM v_ventas_diarias v
		   JOIN sucursales s ON s.id = v.sucursal_id
		  WHERE v.empresa_id = $1 AND v.sucursal_id = ANY($2)
		    AND v.fecha_negocio BETWEEN $3::date AND $4::date
		  ORDER BY v.fecha_negocio DESC, s.nombre`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta)
	if err != nil {
		return res, Traducir(err)
	}
	items, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.VentaDiariaItem, error) {
		var x reportes.VentaDiariaItem
		var sid shared.ID
		err := row.Scan(&x.Fecha, &sid, &x.Sucursal, &x.CantidadVentas, &x.TotalVentas, &x.Devoluciones,
			&x.VentasNetas, &x.TicketPromedio, &x.VentasAnuladas, &x.TotalCredito)
		x.SucursalID = &sid
		return x, err
	})
	if err != nil {
		return res, Traducir(err)
	}
	res.Items = items
	for _, it := range items {
		res.TotalVentas = res.TotalVentas.Add(it.TotalVentas)
		res.CantidadVentas += it.CantidadVentas
		res.Devoluciones = res.Devoluciones.Add(it.Devoluciones)
		res.VentasNetas = res.VentasNetas.Add(it.VentasNetas)
		res.Anuladas += it.VentasAnuladas
	}
	return res, nil
}

func (r *ReportesRepo) VentasPorProducto(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteVentasPorProducto, error) {
	res := reportes.ReporteVentasPorProducto{Desde: f.Desde, Hasta: f.Hasta, Items: []reportes.VentaProductoItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT producto_id, variante_id, max(descripcion),
		        sum(cantidad), sum(total_vendido), sum(costo), sum(utilidad_bruta)
		   FROM v_ventas_por_producto
		  WHERE empresa_id = $1 AND sucursal_id = ANY($2)
		    AND fecha_negocio BETWEEN $3::date AND $4::date
		    AND ($6::uuid IS NULL OR producto_id = $6::uuid)
		    AND ($7::uuid IS NULL OR producto_id IN (SELECT id FROM productos WHERE empresa_id = $1 AND categoria_id = $7::uuid))
		  GROUP BY producto_id, variante_id
		  ORDER BY sum(total_vendido) DESC, max(descripcion)
		  LIMIT $5`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.Limite, f.ProductoID, f.CategoriaID)
	if err != nil {
		return res, Traducir(err)
	}
	items, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.VentaProductoItem, error) {
		var x reportes.VentaProductoItem
		var costo, util shared.Decimal
		err := row.Scan(&x.ProductoID, &x.VarianteID, &x.Descripcion, &x.Cantidad, &x.TotalVendido, &costo, &util)
		x.Costo, x.UtilidadBruta = &costo, &util
		return x, err
	})
	if err != nil {
		return res, Traducir(err)
	}
	res.Items = items
	for _, it := range items {
		res.TotalVendido = res.TotalVendido.Add(it.TotalVendido)
	}
	return res, nil
}

func (r *ReportesRepo) VentasPorMetodo(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteVentasPorMetodo, error) {
	res := reportes.ReporteVentasPorMetodo{Desde: f.Desde, Hasta: f.Hasta, Items: []reportes.VentaMetodoItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT metodo_pago_id, metodo, tipo, sum(operaciones)::int, sum(total)
		   FROM v_cobros_por_metodo
		  WHERE empresa_id = $1 AND sucursal_id = ANY($2)
		    AND fecha_negocio BETWEEN $3::date AND $4::date
		  GROUP BY metodo_pago_id, metodo, tipo
		  ORDER BY sum(total) DESC, metodo`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta)
	if err != nil {
		return res, Traducir(err)
	}
	items, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.VentaMetodoItem, error) {
		var x reportes.VentaMetodoItem
		return x, row.Scan(&x.MetodoPagoID, &x.Metodo, &x.Tipo, &x.Operaciones, &x.Total)
	})
	if err != nil {
		return res, Traducir(err)
	}
	res.Items = items
	for _, it := range items {
		res.TotalCobrado = res.TotalCobrado.Add(it.Total)
	}
	return res, nil
}

func (r *ReportesRepo) VentasPorEmpleado(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteVentasPorEmpleado, error) {
	res := reportes.ReporteVentasPorEmpleado{Desde: f.Desde, Hasta: f.Hasta, Items: []reportes.VentaEmpleadoItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT usuario_id, empleado, sum(cantidad_ventas)::int, sum(total_ventas),
		        CASE WHEN sum(cantidad_ventas) > 0 THEN round(sum(total_ventas) / sum(cantidad_ventas), 2) ELSE 0 END
		   FROM v_ventas_por_empleado
		  WHERE empresa_id = $1 AND sucursal_id = ANY($2)
		    AND fecha_negocio BETWEEN $3::date AND $4::date
		  GROUP BY usuario_id, empleado
		  ORDER BY sum(total_ventas) DESC, empleado`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta)
	if err != nil {
		return res, Traducir(err)
	}
	items, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.VentaEmpleadoItem, error) {
		var x reportes.VentaEmpleadoItem
		return x, row.Scan(&x.UsuarioID, &x.Empleado, &x.CantidadVentas, &x.TotalVentas, &x.TicketPromedio)
	})
	if err != nil {
		return res, Traducir(err)
	}
	res.Items = items
	for _, it := range items {
		res.TotalVentas = res.TotalVentas.Add(it.TotalVentas)
	}
	return res, nil
}

func (r *ReportesRepo) VentasPorCliente(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteVentasPorCliente, error) {
	res := reportes.ReporteVentasPorCliente{Desde: f.Desde, Hasta: f.Hasta, Items: []reportes.VentaClienteItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT v.cliente_id,
		        coalesce(nullif(trim(max(c.nombre_razon_social)), ''), nullif(trim(max(v.cliente_nombre)), ''), 'Público general'),
		        coalesce(nullif(trim(max(c.tipo_documento)), ''), max(v.cliente_tipo_documento), ''),
		        coalesce(nullif(trim(max(c.numero_documento)), ''), max(v.cliente_numero_documento), ''),
		        count(*)::int, sum(greatest(v.total - v.monto_devuelto, 0)), sum(v.saldo_pendiente), max(v.fecha_emision)
		   FROM ventas v
		   LEFT JOIN clientes c ON c.id = v.cliente_id
		  WHERE v.empresa_id = $1 AND v.sucursal_id = ANY($2)
		    AND v.estado = 'COMPLETADA'
		    AND v.fecha_negocio BETWEEN $3::date AND $4::date
		  GROUP BY v.cliente_id,
		           CASE WHEN v.cliente_id IS NULL THEN coalesce(nullif(trim(v.cliente_nombre), ''), 'Público general') ELSE '' END,
		           CASE WHEN v.cliente_id IS NULL THEN coalesce(nullif(trim(v.cliente_numero_documento), ''), '') ELSE '' END
		  ORDER BY sum(greatest(v.total - v.monto_devuelto, 0)) DESC, max(v.fecha_emision) DESC
		  LIMIT $5`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.Limite)
	if err != nil {
		return res, Traducir(err)
	}
	items, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.VentaClienteItem, error) {
		var x reportes.VentaClienteItem
		return x, row.Scan(&x.ClienteID, &x.Cliente, &x.TipoDocumento, &x.NumeroDocumento,
			&x.Compras, &x.TotalComprado, &x.SaldoPendiente, &x.UltimaCompra)
	})
	if err != nil {
		return res, Traducir(err)
	}
	res.Items = items
	for _, it := range items {
		res.TotalVentas = res.TotalVentas.Add(it.TotalComprado)
	}
	return res, nil
}

func (r *ReportesRepo) Jornadas(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteJornadas, error) {
	res := reportes.ReporteJornadas{Desde: f.Desde, Hasta: f.Hasta, Items: []reportes.JornadaItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT jornada_id, sucursal_id, sucursal, fecha_operacion, estado, abierta_por,
		        coalesce(cerrada_por, ''), abierta_en, cerrada_en, monto_inicial,
		        coalesce(cantidad_ventas, 0)::int, coalesce(total_ventas, 0)
		   FROM v_jornadas_resumen
		  WHERE empresa_id = $1 AND sucursal_id = ANY($2)
		    AND fecha_operacion BETWEEN $3::date AND $4::date
		  ORDER BY fecha_operacion DESC, abierta_en DESC`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta)
	if err != nil {
		return res, Traducir(err)
	}
	items, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.JornadaItem, error) {
		var x reportes.JornadaItem
		return x, row.Scan(&x.JornadaID, &x.SucursalID, &x.Sucursal, &x.FechaOperacion, &x.Estado,
			&x.AbiertaPor, &x.CerradaPor, &x.AbiertaEn, &x.CerradaEn, &x.MontoInicial,
			&x.CantidadVentas, &x.TotalVentas)
	})
	if err != nil {
		return res, Traducir(err)
	}
	res.Items = items
	for _, it := range items {
		res.TotalVentas = res.TotalVentas.Add(it.TotalVentas)
	}
	return res, nil
}

func (r *ReportesRepo) TurnosArqueos(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteTurnosArqueos, error) {
	res := reportes.ReporteTurnosArqueos{Desde: f.Desde, Hasta: f.Hasta, Items: []reportes.TurnoArqueoItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT tr.turno_id, tr.sucursal_id, s.nombre, tr.caja, tr.abierto_por, tr.estado,
		        tr.abierto_en, tr.cerrado_en, tr.monto_inicial, tr.monto_esperado, tr.monto_final, tr.diferencia,
		        coalesce((SELECT sum(m.monto) FROM movimientos_caja m WHERE m.turno_caja_id = tr.turno_id AND m.estado = 'REGISTRADO' AND m.tipo = 'INGRESO'), 0),
		        coalesce((SELECT sum(m.monto) FROM movimientos_caja m WHERE m.turno_caja_id = tr.turno_id AND m.estado = 'REGISTRADO' AND m.tipo = 'EGRESO'), 0)
		   FROM v_turnos_resumen tr
		   JOIN sucursales s ON s.id = tr.sucursal_id
		  WHERE tr.empresa_id = $1 AND tr.sucursal_id = ANY($2)
		    AND (tr.abierto_en AT TIME ZONE 'America/Lima')::date BETWEEN $3::date AND $4::date
		  ORDER BY tr.abierto_en DESC`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta)
	if err != nil {
		return res, Traducir(err)
	}
	items, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.TurnoArqueoItem, error) {
		var x reportes.TurnoArqueoItem
		return x, row.Scan(&x.TurnoID, &x.SucursalID, &x.Sucursal, &x.Caja, &x.AbiertoPor, &x.Estado,
			&x.AbiertoEn, &x.CerradoEn, &x.MontoInicial, &x.MontoEsperado, &x.MontoFinal, &x.Diferencia,
			&x.Ingresos, &x.Egresos)
	})
	if err != nil {
		return res, Traducir(err)
	}
	res.Items = items
	return res, nil
}

func (r *ReportesRepo) InventarioValorizado(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteInventarioValorizado, error) {
	res := reportes.ReporteInventarioValorizado{Items: []reportes.InventarioValorizadoItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT iv.sucursal_id, s.nombre, iv.sku_id, iv.sku, iv.nombre, iv.unidad_base,
		        iv.cantidad, iv.costo_promedio, iv.valor_total
		   FROM v_inventario_valorizado iv
		   JOIN sucursales s ON s.id = iv.sucursal_id
		  WHERE iv.empresa_id = $1 AND iv.sucursal_id = ANY($2)`+filtroCatalogo("pvf.sku_id = iv.sku_id", 3, 4)+`
		  ORDER BY iv.valor_total DESC, iv.nombre`,
		f.EmpresaID, f.Sucursales, f.ProductoID, f.CategoriaID)
	if err != nil {
		return res, Traducir(err)
	}
	var totalVal shared.Decimal
	items, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.InventarioValorizadoItem, error) {
		var x reportes.InventarioValorizadoItem
		var cp, vt shared.Decimal
		err := row.Scan(&x.SucursalID, &x.Sucursal, &x.SkuID, &x.Sku, &x.Nombre, &x.UnidadBase,
			&x.Cantidad, &cp, &vt)
		x.CostoPromedio, x.ValorTotal = &cp, &vt
		totalVal = totalVal.Add(vt)
		res.TotalUnidades = res.TotalUnidades.Add(x.Cantidad)
		return x, err
	})
	if err != nil {
		return res, Traducir(err)
	}
	res.Items = items
	res.TotalValorizado = &totalVal
	return res, nil
}

func (r *ReportesRepo) BajoStock(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteBajoStock, error) {
	res := reportes.ReporteBajoStock{Items: []reportes.BajoStockItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT sucursal_id, sucursal, sku_id, sku, nombre, unidad_base,
		        cantidad, stock_minimo, stock_maximo, cantidad_sugerida
		   FROM v_reponer_pronto rp
		  WHERE rp.empresa_id = $1 AND rp.sucursal_id = ANY($2)`+filtroCatalogo("pvf.sku_id = rp.sku_id", 3, 4)+`
		  ORDER BY cantidad_sugerida DESC, sucursal, nombre`,
		f.EmpresaID, f.Sucursales, f.ProductoID, f.CategoriaID)
	if err != nil {
		return res, Traducir(err)
	}
	items, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.BajoStockItem, error) {
		var x reportes.BajoStockItem
		return x, row.Scan(&x.SucursalID, &x.Sucursal, &x.SkuID, &x.Sku, &x.Nombre, &x.UnidadBase,
			&x.Cantidad, &x.StockMinimo, &x.StockMaximo, &x.CantidadSugerida)
	})
	if err != nil {
		return res, Traducir(err)
	}
	res.Items = items
	return res, nil
}

func (r *ReportesRepo) LotesPorVencer(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteLotesPorVencer, error) {
	res := reportes.ReporteLotesPorVencer{Items: []reportes.LotePorVencerItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT l.sucursal_id, s.nombre, l.lote_id, l.lote, l.fecha_vencimiento, l.dias_restantes,
		        l.sku_id, l.sku, l.nombre, l.cantidad, l.estado
		   FROM v_lotes_por_vencer l
		   JOIN sucursales s ON s.id = l.sucursal_id
		  WHERE l.empresa_id = $1 AND l.sucursal_id = ANY($2)
		    AND l.dias_restantes <= coalesce($3::int, (SELECT dias_alerta_vencimiento FROM empresa_configuracion WHERE empresa_id = $1))`+filtroCatalogo("pvf.sku_id = l.sku_id", 4, 5)+`
		  ORDER BY l.fecha_vencimiento, s.nombre, l.sku`,
		f.EmpresaID, f.Sucursales, f.Dias, f.ProductoID, f.CategoriaID)
	if err != nil {
		return res, Traducir(err)
	}
	items, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.LotePorVencerItem, error) {
		var x reportes.LotePorVencerItem
		return x, row.Scan(&x.SucursalID, &x.Sucursal, &x.LoteID, &x.Lote, &x.FechaVencimiento, &x.DiasRestantes,
			&x.SkuID, &x.Sku, &x.Nombre, &x.Cantidad, &x.Estado)
	})
	if err != nil {
		return res, Traducir(err)
	}
	res.Items = items
	return res, nil
}

func (r *ReportesRepo) Compras(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteCompras, error) {
	res := reportes.ReporteCompras{Desde: f.Desde, Hasta: f.Hasta, Items: []reportes.CompraReporteItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT c.id, c.sucursal_id, s.nombre, c.fecha_emision, c.tipo_documento,
		        coalesce(c.serie, ''), coalesce(c.numero, ''), coalesce(p.razon_social, ''),
		        c.estado, c.condicion_pago, c.total
		   FROM compras c
		   JOIN sucursales s ON s.id = c.sucursal_id
		   LEFT JOIN proveedores p ON p.id = c.proveedor_id
		  WHERE c.empresa_id = $1 AND c.sucursal_id = ANY($2)
		    AND c.fecha_emision BETWEEN $3::date AND $4::date
		    AND ($5::uuid IS NULL OR c.proveedor_id = $5::uuid)
		  ORDER BY c.fecha_emision DESC, c.id DESC`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.ProveedorID)
	if err != nil {
		return res, Traducir(err)
	}
	items, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.CompraReporteItem, error) {
		var x reportes.CompraReporteItem
		return x, row.Scan(&x.CompraID, &x.SucursalID, &x.Sucursal, &x.FechaEmision, &x.TipoDocumento,
			&x.Serie, &x.Numero, &x.Proveedor, &x.Estado, &x.CondicionPago, &x.Total)
	})
	if err != nil {
		return res, Traducir(err)
	}
	res.Items = items
	for _, it := range items {
		if it.Estado == "REGISTRADA" {
			res.TotalCompras = res.TotalCompras.Add(it.Total)
		}
	}
	return res, nil
}

func (r *ReportesRepo) ResumenFinanciero(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteResumenFinanciero, error) {
	res := reportes.ReporteResumenFinanciero{
		Desde:           f.Desde,
		Hasta:           f.Hasta,
		TendenciaDiaria: []reportes.TendenciaDiaItem{},
		PorMetodo:       []reportes.VentaMetodoItem{},
		PorCajero:       []reportes.CajeroRendimientoItem{},
		Tickets:         []reportes.TicketReporteItem{},
	}
	db := Conexion(ctx, r.pool)
	if err := db.QueryRow(ctx,
		`SELECT count(*)::int FROM clientes WHERE empresa_id = $1 AND activo = true AND deleted_at IS NULL`,
		f.EmpresaID).Scan(&res.ClientesActivos); err != nil {
		return res, Traducir(err)
	}
	if len(f.Sucursales) == 0 {
		return res, nil
	}

	var sumVentas, sumDevoluciones, descEnVenta, descEnGasto shared.Decimal
	if f.MetodoPagoID == nil {
		if err := db.QueryRow(ctx,
			`SELECT count(*)::int,
			        coalesce(sum(v.total), 0),
			        coalesce(sum(v.descuento_items + v.descuento_global), 0)
			   FROM ventas v
			  WHERE v.empresa_id = $1 AND v.sucursal_id = ANY($2) AND v.estado = 'COMPLETADA'
			    AND v.fecha_negocio BETWEEN $3::date AND $4::date
			    AND ($5::uuid IS NULL OR v.usuario_id = $5::uuid)`,
			f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.UsuarioID).
			Scan(&res.CantidadVentas, &sumVentas, &descEnVenta); err != nil {
			return res, Traducir(err)
		}
		if err := db.QueryRow(ctx,
			`SELECT coalesce(sum(d.total), 0)
			   FROM devoluciones d
			   JOIN ventas v ON v.id = d.venta_id
			  WHERE d.empresa_id = $1 AND d.sucursal_id = ANY($2)
			    AND d.estado = 'REGISTRADA' AND d.tipo <> 'ANULACION'
			    AND d.fecha_negocio BETWEEN $3::date AND $4::date
			    AND ($5::uuid IS NULL OR v.usuario_id = $5::uuid)`,
			f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.UsuarioID).
			Scan(&sumDevoluciones); err != nil {
			return res, Traducir(err)
		}
		sumVentas = sumVentas.Sub(sumDevoluciones)
	} else {
		if err := db.QueryRow(ctx,
			`SELECT count(DISTINCT v.id)::int,
			        coalesce(sum(vp.monto), 0),
			        0::numeric
			   FROM venta_pagos vp
			   JOIN ventas v ON v.id = vp.venta_id
			  WHERE v.empresa_id = $1 AND v.sucursal_id = ANY($2) AND v.estado = 'COMPLETADA'
			    AND vp.fecha_negocio BETWEEN $3::date AND $4::date
			    AND ($5::uuid IS NULL OR v.usuario_id = $5::uuid)
			    AND vp.metodo_pago_id = $6::uuid`,
			f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.UsuarioID, f.MetodoPagoID).
			Scan(&res.CantidadVentas, &sumVentas, &descEnVenta); err != nil {
			return res, Traducir(err)
		}
	}

	if err := db.QueryRow(ctx,
		`SELECT coalesce(sum(mc.monto) FILTER (WHERE mc.venta_id IS NULL AND coalesce(cc.codigo, '') NOT IN ('DESCUENTO_CLIENTE', 'DEVOLUCION_CLIENTE', 'RETIRO', 'PAGO_PROVEEDOR')), 0),
		        coalesce(sum(mc.monto) FILTER (WHERE (mc.venta_id IS NOT NULL OR cc.codigo = 'DESCUENTO_CLIENTE') AND (mc.venta_id IS NULL OR v.estado = 'COMPLETADA')), 0)
		   FROM movimientos_caja mc
		   JOIN conceptos_caja cc ON cc.id = mc.concepto_id
		   LEFT JOIN ventas v ON v.id = mc.venta_id
		  WHERE mc.empresa_id = $1 AND mc.sucursal_id = ANY($2)
		    AND mc.tipo = 'EGRESO' AND mc.estado = 'REGISTRADO'
		    AND mc.fecha_negocio BETWEEN $3::date AND $4::date
		    AND ($5::uuid IS NULL OR mc.usuario_id = $5::uuid)
		    AND ($6::uuid IS NULL OR mc.metodo_pago_id = $6::uuid)`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.UsuarioID, f.MetodoPagoID).
		Scan(&res.GastosOperativos, &descEnGasto); err != nil {
		return res, Traducir(err)
	}

	res.VentasBrutas = sumVentas.Add(descEnVenta)
	res.GastosDescuentos = descEnGasto
	res.TotalDescuentos = descEnVenta.Add(descEnGasto)
	res.VentasNetas = sumVentas.Sub(descEnGasto)
	if res.CantidadVentas > 0 {
		res.TicketPromedio = shared.RedondearMoneda(res.VentasNetas.Div(shared.DecimalEntero(res.CantidadVentas)))
	}
	res.TotalGastos = res.GastosOperativos.Add(descEnGasto)
	// La utilidad descuenta el costo de lo vendido (menos lo devuelto que volvió
	// al stock). Antes solo restaba los gastos y el margen salía cerca del 100 %.
	// Filtrando por método de pago es una vista de cobros: no se imputa costo.
	var costoVentas shared.Decimal
	if f.MetodoPagoID == nil {
		var err error
		if costoVentas, err = costoDeVentas(ctx, db, f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.UsuarioID); err != nil {
			return res, err
		}
	}
	res.UtilidadNeta = shared.RedondearMoneda(res.VentasNetas.Sub(costoVentas).Sub(res.GastosOperativos))
	if res.VentasNetas.IsPositive() {
		pct := res.UtilidadNeta.Div(res.VentasNetas).InexactFloat64() * 100
		res.MargenRentabilidad = math.Round(pct*100) / 100
	}

	// Tendencia diaria
	tendSQL := `SELECT v.fecha_negocio,
	                   coalesce(sum(v.total), 0) - coalesce((
	                       SELECT sum(d.total)
	                         FROM devoluciones d
	                         JOIN ventas dv ON dv.id = d.venta_id
	                        WHERE d.empresa_id = $1 AND d.sucursal_id = ANY($2)
	                          AND d.estado = 'REGISTRADA' AND d.tipo <> 'ANULACION'
	                          AND d.fecha_negocio = v.fecha_negocio
	                          AND ($5::uuid IS NULL OR dv.usuario_id = $5::uuid)
	                   ), 0)
	              FROM ventas v
	             WHERE v.empresa_id = $1 AND v.sucursal_id = ANY($2) AND v.estado = 'COMPLETADA'
	               AND v.fecha_negocio BETWEEN $3::date AND $4::date
	               AND ($5::uuid IS NULL OR v.usuario_id = $5::uuid)
	               AND $6::uuid IS NULL
	             GROUP BY v.fecha_negocio
	             ORDER BY v.fecha_negocio`
	if f.MetodoPagoID != nil {
		tendSQL = `SELECT vp.fecha_negocio, coalesce(sum(vp.monto), 0)
		             FROM venta_pagos vp
		             JOIN ventas v ON v.id = vp.venta_id
		            WHERE v.empresa_id = $1 AND v.sucursal_id = ANY($2) AND v.estado = 'COMPLETADA'
		              AND vp.fecha_negocio BETWEEN $3::date AND $4::date
		              AND ($5::uuid IS NULL OR v.usuario_id = $5::uuid)
		              AND vp.metodo_pago_id = $6::uuid
		            GROUP BY vp.fecha_negocio
		            ORDER BY vp.fecha_negocio`
	}
	filasTend, err := db.Query(ctx, tendSQL,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.UsuarioID, f.MetodoPagoID)
	if err != nil {
		return res, Traducir(err)
	}
	res.TendenciaDiaria, err = pgx.CollectRows(filasTend, func(row pgx.CollectableRow) (reportes.TendenciaDiaItem, error) {
		var x reportes.TendenciaDiaItem
		return x, row.Scan(&x.Fecha, &x.Total)
	})
	if err != nil {
		return res, Traducir(err)
	}

	// Por método de pago
	filasMet, err := db.Query(ctx,
		`SELECT mp.id, mp.nombre, mp.tipo, count(*)::int, coalesce(sum(vp.monto), 0)
		   FROM venta_pagos vp
		   JOIN ventas v ON v.id = vp.venta_id
		   JOIN metodos_pago mp ON mp.id = vp.metodo_pago_id
		  WHERE v.empresa_id = $1 AND v.sucursal_id = ANY($2) AND v.estado = 'COMPLETADA'
		    AND vp.fecha_negocio BETWEEN $3::date AND $4::date
		    AND ($5::uuid IS NULL OR v.usuario_id = $5::uuid)
		    AND ($6::uuid IS NULL OR vp.metodo_pago_id = $6::uuid)
		  GROUP BY mp.id, mp.nombre, mp.tipo
		  ORDER BY sum(vp.monto) DESC, mp.nombre`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.UsuarioID, f.MetodoPagoID)
	if err != nil {
		return res, Traducir(err)
	}
	res.PorMetodo, err = pgx.CollectRows(filasMet, func(row pgx.CollectableRow) (reportes.VentaMetodoItem, error) {
		var x reportes.VentaMetodoItem
		return x, row.Scan(&x.MetodoPagoID, &x.Metodo, &x.Tipo, &x.Operaciones, &x.Total)
	})
	if err != nil {
		return res, Traducir(err)
	}

	// Rendimiento por cajero
	filasCaj, err := db.Query(ctx,
		`WITH vf AS (
		     SELECT v.id, v.usuario_id,
		            CASE WHEN $6::uuid IS NULL THEN v.total
		                 ELSE coalesce((SELECT sum(vp.monto) FROM venta_pagos vp WHERE vp.venta_id = v.id AND vp.metodo_pago_id = $6::uuid), 0)
		            END AS monto_venta
		       FROM ventas v
		      WHERE v.empresa_id = $1 AND v.sucursal_id = ANY($2) AND v.estado = 'COMPLETADA'
		        AND v.fecha_negocio BETWEEN $3::date AND $4::date
		        AND ($5::uuid IS NULL OR v.usuario_id = $5::uuid)
		        AND ($6::uuid IS NULL OR EXISTS (
		              SELECT 1 FROM venta_pagos vp WHERE vp.venta_id = v.id AND vp.metodo_pago_id = $6::uuid))
		 ),
		 pagos_cajero AS (
		     SELECT vf.usuario_id,
		            coalesce(sum(vp.monto) FILTER (WHERE mp.tipo = 'EFECTIVO'), 0) AS efectivo,
		            coalesce(sum(vp.monto) FILTER (WHERE mp.tipo = 'TARJETA'), 0) AS tarjeta,
		            coalesce(sum(vp.monto) FILTER (WHERE mp.tipo = 'BILLETERA'), 0) AS yape_plin,
		            coalesce(sum(vp.monto) FILTER (WHERE mp.tipo = 'TRANSFERENCIA'), 0) AS transferencia,
		            coalesce(sum(vp.monto) FILTER (WHERE mp.tipo NOT IN ('EFECTIVO','TARJETA','BILLETERA','TRANSFERENCIA')), 0) AS otros
		       FROM vf
		       JOIN venta_pagos vp ON vp.venta_id = vf.id
		       JOIN metodos_pago mp ON mp.id = vp.metodo_pago_id
		      WHERE ($6::uuid IS NULL OR vp.metodo_pago_id = $6::uuid)
		      GROUP BY vf.usuario_id
		 )
		 SELECT vf.usuario_id,
		        trim(u.nombres || ' ' || coalesce(u.apellidos, '')),
		        coalesce(u.email::text, ''),
		        coalesce(max(r.nombre), 'Usuario'),
		        count(*)::int,
		        coalesce(sum(vf.monto_venta), 0),
		        CASE WHEN count(*) > 0 THEN round(sum(vf.monto_venta) / count(*), 2) ELSE 0 END,
		        coalesce(max(pc.efectivo), 0),
		        coalesce(max(pc.tarjeta), 0),
		        coalesce(max(pc.yape_plin), 0),
		        coalesce(max(pc.transferencia), 0),
		        coalesce(max(pc.otros), 0)
		   FROM vf
		   JOIN usuarios u ON u.id = vf.usuario_id
		   LEFT JOIN empleados emp ON emp.usuario_id = u.id AND emp.empresa_id = $1 AND emp.deleted_at IS NULL
		   LEFT JOIN roles r ON r.id = emp.rol_id
		   LEFT JOIN pagos_cajero pc ON pc.usuario_id = vf.usuario_id
		  GROUP BY vf.usuario_id, u.nombres, u.apellidos, u.email
		  ORDER BY sum(vf.monto_venta) DESC, u.nombres`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.UsuarioID, f.MetodoPagoID)
	if err != nil {
		return res, Traducir(err)
	}
	res.PorCajero, err = pgx.CollectRows(filasCaj, func(row pgx.CollectableRow) (reportes.CajeroRendimientoItem, error) {
		var x reportes.CajeroRendimientoItem
		err := row.Scan(&x.UsuarioID, &x.Nombre, &x.Email, &x.Rol, &x.CantidadVentas, &x.TotalRecaudado,
			&x.TicketPromedio, &x.Efectivo, &x.Tarjeta, &x.YapePlin, &x.Transferencia, &x.Otros)
		return x, err
	})
	if err != nil {
		return res, Traducir(err)
	}
	// La participación se mide sobre lo recaudado por todos (misma base que cada
	// fila); sobre las ventas netas superaba el 100 % cuando había devoluciones.
	var totalRecaudado shared.Decimal
	for _, x := range res.PorCajero {
		totalRecaudado = totalRecaudado.Add(x.TotalRecaudado)
	}
	if totalRecaudado.IsPositive() {
		for i := range res.PorCajero {
			pct := res.PorCajero[i].TotalRecaudado.Div(totalRecaudado).InexactFloat64() * 100
			res.PorCajero[i].ParticipacionPorc = math.Round(pct*100) / 100
		}
	}

	// Listado de tickets
	filasTkt, err := db.Query(ctx,
		`SELECT v.id,
		        CASE WHEN v.serie IS NOT NULL AND v.serie <> ''
		             THEN v.serie || '-' || lpad(v.numero::text, 6, '0')
		             ELSE v.id::text END,
		        v.fecha_emision,
		        s.nombre,
		        trim(u.nombres || ' ' || coalesce(u.apellidos, '')),
		        coalesce(r.nombre, 'Usuario'),
		        coalesce(nullif(v.cliente_nombre, ''), 'Público general'),
		        coalesce(v.cliente_numero_documento, ''),
		        coalesce((SELECT string_agg(DISTINCT mp.nombre, ', ' ORDER BY mp.nombre)
		                    FROM venta_pagos vp JOIN metodos_pago mp ON mp.id = vp.metodo_pago_id
		                   WHERE vp.venta_id = v.id), 'Crédito'),
		        v.total + v.descuento_items + v.descuento_global,
		        v.descuento_items + v.descuento_global + coalesce(dg.monto_desc, 0),
		        greatest(v.total - coalesce(dg.monto_desc, 0), 0),
		        coalesce((SELECT sum(vd.cantidad) FROM venta_detalles vd WHERE vd.venta_id = v.id), 0),
		        coalesce((SELECT string_agg(trim(to_char(vd.cantidad, 'FM999999990.###')) || 'x ' || vd.descripcion, ' | ' ORDER BY vd.item)
		                    FROM venta_detalles vd WHERE vd.venta_id = v.id), '')
		   FROM ventas v
		   JOIN sucursales s ON s.id = v.sucursal_id
		   JOIN usuarios u ON u.id = v.usuario_id
		   LEFT JOIN empleados emp ON emp.usuario_id = u.id AND emp.empresa_id = v.empresa_id AND emp.deleted_at IS NULL
		   LEFT JOIN roles r ON r.id = emp.rol_id
		   LEFT JOIN LATERAL (
		       SELECT coalesce(sum(mc.monto), 0) AS monto_desc
		         FROM movimientos_caja mc
		         JOIN conceptos_caja cc ON cc.id = mc.concepto_id
		        WHERE mc.venta_id = v.id AND mc.estado = 'REGISTRADO'
		          AND (cc.codigo = 'DESCUENTO_CLIENTE' OR mc.tipo = 'EGRESO')
		   ) dg ON true
		  WHERE v.empresa_id = $1 AND v.sucursal_id = ANY($2) AND v.estado = 'COMPLETADA'
		    AND v.fecha_negocio BETWEEN $3::date AND $4::date
		    AND ($5::uuid IS NULL OR v.usuario_id = $5::uuid)
		    AND ($6::uuid IS NULL OR EXISTS (
		          SELECT 1 FROM venta_pagos vp WHERE vp.venta_id = v.id AND vp.metodo_pago_id = $6::uuid))
		  ORDER BY v.fecha_emision DESC, v.id DESC
		  LIMIT $7`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.UsuarioID, f.MetodoPagoID, limiteTickets(f.Limite))
	if err != nil {
		return res, Traducir(err)
	}
	res.Tickets, err = pgx.CollectRows(filasTkt, func(row pgx.CollectableRow) (reportes.TicketReporteItem, error) {
		var x reportes.TicketReporteItem
		return x, row.Scan(&x.ID, &x.NumeroCompleto, &x.FechaEmision, &x.Sucursal, &x.Cajero, &x.RolCajero,
			&x.Cliente, &x.DocumentoCliente, &x.MetodoPago, &x.Subtotal, &x.Descuento, &x.Total,
			&x.CantidadArticulos, &x.DetalleProductos)
	})
	if err != nil {
		return res, Traducir(err)
	}
	if f.Limite > 0 && len(res.Tickets) > f.Limite {
		res.Tickets, res.TicketsTruncados = res.Tickets[:f.Limite], true
	}
	return res, nil
}

// limiteTickets pide uno más para saber si hay recorte; 0 o menos = sin límite (LIMIT NULL).
func limiteTickets(limite int) *int {
	if limite <= 0 {
		return nil
	}
	l := limite + 1
	return &l
}

func limiteExacto(limite int) *int {
	if limite <= 0 {
		return nil
	}
	l := limite
	return &l
}

func (r *ReportesRepo) BitacoraMovimientos(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteBitacoraMovimientos, error) {
	res := reportes.ReporteBitacoraMovimientos{
		Desde: f.Desde, Hasta: f.Hasta,
		ResumenCategorias: []reportes.BitacoraResumenItem{},
		Items:             []reportes.BitacoraItem{},
	}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	db := Conexion(ctx, r.pool)
	cat := strings.ToUpper(strings.TrimSpace(f.Categoria))
	if cat == "" || cat == "TODOS" {
		cat = ""
	}
	q := strings.TrimSpace(f.Texto)

	sqlUnion := `
	WITH bitacora AS (
	    -- 1. VENTAS
	    SELECT v.id, v.fecha_emision AS fecha, s.nombre AS sucursal,
	           'VENTAS'::text AS categoria,
	           CASE WHEN v.es_offline THEN 'VENTA_OFFLINE' ELSE 'VENTA' END AS subtipo,
	           coalesce(nullif(v.serie || '-' || lpad(v.numero::text, 6, '0'), ''), v.id::text) AS referencia,
	           coalesce(nullif(v.cliente_nombre, ''), 'Público general') AS descripcion,
	           trim(u.nombres || ' ' || coalesce(u.apellidos, '')) AS usuario,
	           v.usuario_id,
	           v.total::numeric(14,2) AS monto,
	           (SELECT coalesce(sum(vd.cantidad), 0) FROM venta_detalles vd WHERE vd.venta_id = v.id) AS cantidad,
	           v.estado
	      FROM ventas v
	      JOIN sucursales s ON s.id = v.sucursal_id
	      JOIN usuarios u ON u.id = v.usuario_id
	     WHERE v.empresa_id = $1 AND v.sucursal_id = ANY($2) AND v.estado <> 'BORRADOR'
	       AND v.fecha_negocio BETWEEN $3::date AND $4::date

	    UNION ALL
	    -- 2. DEVOLUCIONES / ANULACIONES
	    SELECT d.id, d.fecha, s.nombre,
	           'VENTAS'::text,
	           d.tipo,
	           coalesce(nullif(v.serie || '-' || lpad(v.numero::text, 6, '0'), ''), v.id::text),
	           d.motivo,
	           trim(u.nombres || ' ' || coalesce(u.apellidos, '')),
	           d.usuario_id,
	           (-d.total)::numeric(14,2),
	           (SELECT coalesce(sum(dd.cantidad), 0) FROM devolucion_detalles dd WHERE dd.devolucion_id = d.id),
	           d.estado
	      FROM devoluciones d
	      JOIN ventas v ON v.id = d.venta_id
	      JOIN sucursales s ON s.id = d.sucursal_id
	      JOIN usuarios u ON u.id = d.usuario_id
	     WHERE d.empresa_id = $1 AND d.sucursal_id = ANY($2)
	       AND d.fecha_negocio BETWEEN $3::date AND $4::date

	    UNION ALL
	    -- 3. MOVIMIENTOS DE CAJA (Ingresos, Egresos, Gastos, Descuentos)
	    SELECT mc.id, mc.fecha, s.nombre,
	           'CAJA'::text,
	           mc.tipo || ' · ' || cc.nombre,
	           coalesce(nullif(mc.documento_ref, ''), mp.nombre),
	           coalesce(nullif(mc.descripcion, ''), cc.nombre),
	           trim(u.nombres || ' ' || coalesce(u.apellidos, '')),
	           mc.usuario_id,
	           CASE WHEN mc.tipo = 'EGRESO' THEN (-mc.monto)::numeric(14,2) ELSE mc.monto::numeric(14,2) END,
	           NULL::numeric,
	           mc.estado
	      FROM movimientos_caja mc
	      JOIN sucursales s ON s.id = mc.sucursal_id
	      JOIN conceptos_caja cc ON cc.id = mc.concepto_id
	      JOIN metodos_pago mp ON mp.id = mc.metodo_pago_id
	      JOIN usuarios u ON u.id = mc.usuario_id
	     WHERE mc.empresa_id = $1 AND mc.sucursal_id = ANY($2)
	       AND mc.fecha_negocio BETWEEN $3::date AND $4::date

	    UNION ALL
	    -- 4. COMPRAS
	    SELECT c.id, coalesce(c.registrada_en, c.created_at), s.nombre,
	           'COMPRAS'::text,
	           c.tipo_documento,
	           coalesce(nullif(coalesce(c.serie, '') || '-' || coalesce(c.numero, ''), '-'), c.id::text),
	           coalesce(pr.razon_social, 'Sin proveedor'),
	           trim(u.nombres || ' ' || coalesce(u.apellidos, '')),
	           c.usuario_id,
	           c.total::numeric(14,2),
	           (SELECT coalesce(sum(cd.cantidad), 0) FROM compra_detalles cd WHERE cd.compra_id = c.id),
	           c.estado
	      FROM compras c
	      JOIN sucursales s ON s.id = c.sucursal_id
	      LEFT JOIN proveedores pr ON pr.id = c.proveedor_id
	      JOIN usuarios u ON u.id = c.usuario_id
	     WHERE c.empresa_id = $1 AND c.sucursal_id = ANY($2)
	       AND c.fecha_emision BETWEEN $3::date AND $4::date

	    UNION ALL
	    -- 5. AJUSTES E INVENTARIO
	    SELECT a.id, coalesce(a.aplicado_en, a.created_at), s.nombre,
	           'INVENTARIO'::text,
	           a.tipo,
	           'AJ-' || a.numero::text,
	           coalesce(nullif(a.motivo, ''), 'Ajuste de inventario'),
	           trim(u.nombres || ' ' || coalesce(u.apellidos, '')),
	           a.usuario_id,
	           NULL::numeric(14,2),
	           (SELECT coalesce(sum(ad.diferencia), 0) FROM ajuste_detalles ad WHERE ad.ajuste_id = a.id),
	           a.estado
	      FROM ajustes_inventario a
	      JOIN sucursales s ON s.id = a.sucursal_id
	      JOIN usuarios u ON u.id = a.usuario_id
	     WHERE a.empresa_id = $1 AND a.sucursal_id = ANY($2)
	       AND (coalesce(a.aplicado_en, a.created_at) AT TIME ZONE 'America/Lima')::date BETWEEN $3::date AND $4::date

	    UNION ALL
	    -- 6. TRANSFERENCIAS
	    SELECT t.id, t.created_at, so.nombre,
	           'INVENTARIO'::text,
	           'TRANSFERENCIA',
	           'TR-' || t.numero::text,
	           so.nombre || ' -> ' || sd.nombre || coalesce(' · ' || nullif(t.observaciones, ''), ''),
	           trim(u.nombres || ' ' || coalesce(u.apellidos, '')),
	           t.creado_por,
	           NULL::numeric(14,2),
	           (SELECT coalesce(sum(td.cantidad_enviada), 0) FROM transferencia_detalles td WHERE td.transferencia_id = t.id),
	           t.estado
	      FROM transferencias t
	      JOIN sucursales so ON so.id = t.sucursal_origen_id
	      JOIN sucursales sd ON sd.id = t.sucursal_destino_id
	      JOIN usuarios u ON u.id = t.creado_por
	     WHERE t.empresa_id = $1 AND (t.sucursal_origen_id = ANY($2) OR t.sucursal_destino_id = ANY($2))
	       AND (t.created_at AT TIME ZONE 'America/Lima')::date BETWEEN $3::date AND $4::date

	    UNION ALL
	    -- 7. PRODUCCIONES
	    SELECT p.id, p.fecha, s.nombre,
	           'PRODUCCION'::text,
	           'PRODUCCION',
	           pr.nombre,
	           coalesce(nullif(p.observacion, ''), 'Tanda de producción'),
	           trim(u.nombres || ' ' || coalesce(u.apellidos, '')),
	           p.usuario_id,
	           p.costo_total::numeric(14,2),
	           p.cantidad,
	           'APLICADO'::text
	      FROM producciones p
	      JOIN sucursales s ON s.id = p.sucursal_id
	      JOIN producto_variantes pv ON pv.id = p.variante_id
	      JOIN productos pr ON pr.id = pv.producto_id
	      JOIN usuarios u ON u.id = p.usuario_id
	     WHERE p.empresa_id = $1 AND p.sucursal_id = ANY($2)
	       AND p.fecha_negocio BETWEEN $3::date AND $4::date
	), filtrado AS (
	    SELECT * FROM bitacora
	     WHERE ($5 = '' OR categoria = $5)
	       AND ($6::uuid IS NULL OR usuario_id = $6::uuid)
	       AND ($7 = '' OR f_normalizar(referencia || ' ' || descripcion || ' ' || subtipo || ' ' || usuario) LIKE '%' || f_normalizar($7) || '%')
	)`

	filasRes, err := db.Query(ctx,
		sqlUnion+`
		SELECT categoria, count(*)::int, coalesce(sum(monto), 0)
		  FROM filtrado
		 GROUP BY categoria
		 ORDER BY count(*) DESC, categoria`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, cat, f.UsuarioID, q)
	if err != nil {
		return res, Traducir(err)
	}
	res.ResumenCategorias, err = pgx.CollectRows(filasRes, func(row pgx.CollectableRow) (reportes.BitacoraResumenItem, error) {
		var x reportes.BitacoraResumenItem
		return x, row.Scan(&x.Categoria, &x.Cantidad, &x.MontoTotal)
	})
	if err != nil {
		return res, Traducir(err)
	}
	for _, rc := range res.ResumenCategorias {
		res.TotalRegistros += rc.Cantidad
	}

	filas, err := db.Query(ctx,
		sqlUnion+`
		SELECT id, fecha, sucursal, categoria, subtipo, referencia, descripcion, usuario, monto, cantidad, estado
		  FROM filtrado
		 ORDER BY fecha DESC
		 LIMIT $8`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, cat, f.UsuarioID, q, limiteExacto(f.Limite))
	if err != nil {
		return res, Traducir(err)
	}
	res.Items, err = pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.BitacoraItem, error) {
		var x reportes.BitacoraItem
		return x, row.Scan(&x.ID, &x.Fecha, &x.Sucursal, &x.Categoria, &x.Subtipo, &x.Referencia,
			&x.Descripcion, &x.Usuario, &x.Monto, &x.Cantidad, &x.Estado)
	})
	return res, Traducir(err)
}

func (r *ReportesRepo) MovimientosInventario(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteMovimientosInventario, error) {
	res := reportes.ReporteMovimientosInventario{Desde: f.Desde, Hasta: f.Hasta, Items: []reportes.MovimientoInventarioItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	db := Conexion(ctx, r.pool)
	tipo := strings.ToUpper(strings.TrimSpace(f.Tipo))
	q := strings.TrimSpace(f.Texto)

	var totalVal shared.Decimal
	if err := db.QueryRow(ctx,
		`SELECT coalesce(sum(m.cantidad) FILTER (WHERE m.cantidad > 0), 0),
		        coalesce(sum(-m.cantidad) FILTER (WHERE m.cantidad < 0), 0),
		        coalesce(sum(abs(coalesce(m.costo_total, 0))), 0)
		   FROM movimientos_stock m
		   JOIN skus sk ON sk.id = m.sku_id
		  WHERE m.empresa_id = $1 AND m.sucursal_id = ANY($2)
		    AND (m.fecha AT TIME ZONE 'America/Lima')::date BETWEEN $3::date AND $4::date
		    AND ($5 = '' OR m.tipo = $5)
		    AND ($6::uuid IS NULL OR m.sku_id = $6::uuid)
		    AND ($7::uuid IS NULL OR m.usuario_id = $7::uuid)
		    AND ($8 = '' OR f_normalizar(sk.codigo || ' ' || sk.nombre || ' ' || coalesce(m.observacion, '')) LIKE '%' || f_normalizar($8) || '%')`+
			filtroCatalogo("pvf.sku_id = m.sku_id", 9, 10),
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, tipo, f.SkuID, f.UsuarioID, q, f.ProductoID, f.CategoriaID).
		Scan(&res.TotalEntradas, &res.TotalSalidas, &totalVal); err != nil {
		return res, Traducir(err)
	}
	res.TotalValorizado = &totalVal

	filas, err := db.Query(ctx,
		`SELECT m.id, m.fecha, s.nombre, sk.codigo, sk.nombre, coalesce(l.codigo, ''), m.tipo,
		        CASE WHEN m.cantidad > 0 THEN m.cantidad ELSE NULL END,
		        CASE WHEN m.cantidad < 0 THEN -m.cantidad ELSE NULL END,
		        coalesce(m.saldo_cantidad, 0),
		        m.costo_unitario, m.costo_total,
		        CASE WHEN m.venta_detalle_id IS NOT NULL THEN 'VENTA'
		             WHEN m.devolucion_detalle_id IS NOT NULL THEN 'DEVOLUCION'
		             WHEN m.compra_detalle_id IS NOT NULL THEN 'COMPRA'
		             WHEN m.transferencia_detalle_id IS NOT NULL THEN 'TRANSFERENCIA'
		             WHEN m.ajuste_detalle_id IS NOT NULL THEN 'AJUSTE'
		             WHEN m.produccion_id IS NOT NULL THEN 'PRODUCCION'
		             ELSE '' END,
		        coalesce(
		            (SELECT v.serie || '-' || lpad(v.numero::text, 6, '0') FROM venta_detalles vd JOIN ventas v ON v.id = vd.venta_id WHERE vd.id = m.venta_detalle_id),
		            (SELECT v.serie || '-' || lpad(v.numero::text, 6, '0') FROM devolucion_detalles dd JOIN devoluciones d ON d.id = dd.devolucion_id JOIN ventas v ON v.id = d.venta_id WHERE dd.id = m.devolucion_detalle_id),
		            (SELECT coalesce(c.serie || '-' || c.numero, 'COMP') FROM compra_detalles cd JOIN compras c ON c.id = cd.compra_id WHERE cd.id = m.compra_detalle_id),
		            (SELECT 'TR-' || tr.numero::text FROM transferencia_detalles td JOIN transferencias tr ON tr.id = td.transferencia_id WHERE td.id = m.transferencia_detalle_id),
		            (SELECT 'AJ-' || aj.numero::text FROM ajuste_detalles ad JOIN ajustes_inventario aj ON aj.id = ad.ajuste_id WHERE ad.id = m.ajuste_detalle_id),
		            CASE WHEN m.produccion_id IS NOT NULL THEN 'PROD' ELSE '' END
		        ),
		        coalesce(trim(u.nombres || ' ' || coalesce(u.apellidos, '')), ''),
		        coalesce(m.observacion, '')
		   FROM movimientos_stock m
		   JOIN sucursales s ON s.id = m.sucursal_id
		   JOIN skus sk ON sk.id = m.sku_id
		   LEFT JOIN lotes l ON l.id = m.lote_id
		   LEFT JOIN usuarios u ON u.id = m.usuario_id
		  WHERE m.empresa_id = $1 AND m.sucursal_id = ANY($2)
		    AND (m.fecha AT TIME ZONE 'America/Lima')::date BETWEEN $3::date AND $4::date
		    AND ($5 = '' OR m.tipo = $5)
		    AND ($6::uuid IS NULL OR m.sku_id = $6::uuid)
		    AND ($7::uuid IS NULL OR m.usuario_id = $7::uuid)
		    AND ($8 = '' OR f_normalizar(sk.codigo || ' ' || sk.nombre || ' ' || coalesce(m.observacion, '')) LIKE '%' || f_normalizar($8) || '%')`+
			filtroCatalogo("pvf.sku_id = m.sku_id", 10, 11)+`
		  ORDER BY m.fecha DESC, m.secuencia DESC
		  LIMIT $9`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, tipo, f.SkuID, f.UsuarioID, q, limiteExacto(f.Limite), f.ProductoID, f.CategoriaID)
	if err != nil {
		return res, Traducir(err)
	}
	res.Items, err = pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.MovimientoInventarioItem, error) {
		var x reportes.MovimientoInventarioItem
		return x, row.Scan(&x.ID, &x.Fecha, &x.Sucursal, &x.Sku, &x.Producto, &x.Lote, &x.Tipo,
			&x.Entrada, &x.Salida, &x.SaldoCantidad, &x.CostoUnitario, &x.CostoTotal,
			&x.DocumentoTipo, &x.Documento, &x.Usuario, &x.Observacion)
	})
	return res, Traducir(err)
}

func (r *ReportesRepo) MovimientosCaja(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteMovimientosCaja, error) {
	res := reportes.ReporteMovimientosCaja{
		Desde: f.Desde, Hasta: f.Hasta,
		PorConcepto: []reportes.ConceptoCajaResumenItem{},
		Items:       []reportes.MovimientoCajaReporteItem{},
	}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	db := Conexion(ctx, r.pool)
	tipo := strings.ToUpper(strings.TrimSpace(f.Tipo))
	estado := strings.ToUpper(strings.TrimSpace(f.Estado))

	if err := db.QueryRow(ctx,
		`SELECT coalesce(sum(mc.monto) FILTER (WHERE mc.tipo = 'INGRESO' AND mc.estado = 'REGISTRADO'), 0),
		        coalesce(sum(mc.monto) FILTER (WHERE mc.tipo = 'EGRESO' AND mc.estado = 'REGISTRADO'), 0)
		   FROM movimientos_caja mc
		  WHERE mc.empresa_id = $1 AND mc.sucursal_id = ANY($2)
		    AND mc.fecha_negocio BETWEEN $3::date AND $4::date
		    AND ($5 = '' OR mc.tipo = $5)
		    AND ($6::uuid IS NULL OR mc.concepto_id = $6::uuid)
		    AND ($7::uuid IS NULL OR mc.metodo_pago_id = $7::uuid)
		    AND ($8::uuid IS NULL OR mc.usuario_id = $8::uuid)
		    AND ($9 = '' OR mc.estado = $9)`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, tipo, f.ConceptoID, f.MetodoPagoID, f.UsuarioID, estado).
		Scan(&res.TotalIngresos, &res.TotalEgresos); err != nil {
		return res, Traducir(err)
	}
	res.Neto = res.TotalIngresos.Sub(res.TotalEgresos)

	filasCon, err := db.Query(ctx,
		`SELECT cc.nombre, mc.tipo, count(*)::int, coalesce(sum(mc.monto), 0)
		   FROM movimientos_caja mc
		   JOIN conceptos_caja cc ON cc.id = mc.concepto_id
		  WHERE mc.empresa_id = $1 AND mc.sucursal_id = ANY($2)
		    AND mc.fecha_negocio BETWEEN $3::date AND $4::date
		    AND mc.estado = 'REGISTRADO'
		    AND ($5 = '' OR mc.tipo = $5)
		    AND ($6::uuid IS NULL OR mc.concepto_id = $6::uuid)
		    AND ($7::uuid IS NULL OR mc.metodo_pago_id = $7::uuid)
		    AND ($8::uuid IS NULL OR mc.usuario_id = $8::uuid)
		  GROUP BY cc.nombre, mc.tipo
		  ORDER BY sum(mc.monto) DESC, cc.nombre`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, tipo, f.ConceptoID, f.MetodoPagoID, f.UsuarioID)
	if err != nil {
		return res, Traducir(err)
	}
	res.PorConcepto, err = pgx.CollectRows(filasCon, func(row pgx.CollectableRow) (reportes.ConceptoCajaResumenItem, error) {
		var x reportes.ConceptoCajaResumenItem
		return x, row.Scan(&x.Concepto, &x.Tipo, &x.Operaciones, &x.Total)
	})
	if err != nil {
		return res, Traducir(err)
	}

	filas, err := db.Query(ctx,
		`SELECT mc.id, mc.fecha, s.nombre, mc.tipo, cc.nombre, mp.nombre, mc.monto, mc.estado,
		        coalesce(mc.descripcion, ''), coalesce(mc.documento_ref, ''),
		        trim(u.nombres || ' ' || coalesce(u.apellidos, ''))
		   FROM movimientos_caja mc
		   JOIN sucursales s ON s.id = mc.sucursal_id
		   JOIN conceptos_caja cc ON cc.id = mc.concepto_id
		   JOIN metodos_pago mp ON mp.id = mc.metodo_pago_id
		   JOIN usuarios u ON u.id = mc.usuario_id
		  WHERE mc.empresa_id = $1 AND mc.sucursal_id = ANY($2)
		    AND mc.fecha_negocio BETWEEN $3::date AND $4::date
		    AND ($5 = '' OR mc.tipo = $5)
		    AND ($6::uuid IS NULL OR mc.concepto_id = $6::uuid)
		    AND ($7::uuid IS NULL OR mc.metodo_pago_id = $7::uuid)
		    AND ($8::uuid IS NULL OR mc.usuario_id = $8::uuid)
		    AND ($9 = '' OR mc.estado = $9)
		  ORDER BY mc.fecha DESC, mc.id DESC
		  LIMIT $10`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, tipo, f.ConceptoID, f.MetodoPagoID, f.UsuarioID, estado, limiteExacto(f.Limite))
	if err != nil {
		return res, Traducir(err)
	}
	res.Items, err = pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.MovimientoCajaReporteItem, error) {
		var x reportes.MovimientoCajaReporteItem
		return x, row.Scan(&x.ID, &x.Fecha, &x.Sucursal, &x.Tipo, &x.Concepto, &x.MetodoPago, &x.Monto,
			&x.Estado, &x.Descripcion, &x.DocumentoRef, &x.Usuario)
	})
	return res, Traducir(err)
}

func (r *ReportesRepo) Devoluciones(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteDevoluciones, error) {
	res := reportes.ReporteDevoluciones{Desde: f.Desde, Hasta: f.Hasta, Items: []reportes.DevolucionReporteItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	db := Conexion(ctx, r.pool)
	tipo := strings.ToUpper(strings.TrimSpace(f.Tipo))

	if err := db.QueryRow(ctx,
		`SELECT count(*)::int, coalesce(sum(d.total), 0), coalesce(sum(d.monto_reembolsado), 0)
		   FROM devoluciones d
		  WHERE d.empresa_id = $1 AND d.sucursal_id = ANY($2) AND d.estado = 'REGISTRADA'
		    AND d.fecha_negocio BETWEEN $3::date AND $4::date
		    AND ($5 = '' OR d.tipo = $5)
		    AND ($6::uuid IS NULL OR d.usuario_id = $6::uuid)`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, tipo, f.UsuarioID).
		Scan(&res.Cantidad, &res.TotalDevuelto, &res.TotalReembolsado); err != nil {
		return res, Traducir(err)
	}

	filas, err := db.Query(ctx,
		`SELECT d.id, d.fecha, s.nombre, d.tipo,
		        coalesce(nullif(v.serie || '-' || lpad(v.numero::text, 6, '0'), ''), v.id::text),
		        coalesce(nullif(v.cliente_nombre, ''), 'Público general'),
		        d.motivo, d.reintegra_stock, d.total, d.monto_reembolsado,
		        trim(u.nombres || ' ' || coalesce(u.apellidos, ''))
		   FROM devoluciones d
		   JOIN sucursales s ON s.id = d.sucursal_id
		   JOIN ventas v ON v.id = d.venta_id
		   JOIN usuarios u ON u.id = d.usuario_id
		  WHERE d.empresa_id = $1 AND d.sucursal_id = ANY($2) AND d.estado = 'REGISTRADA'
		    AND d.fecha_negocio BETWEEN $3::date AND $4::date
		    AND ($5 = '' OR d.tipo = $5)
		    AND ($6::uuid IS NULL OR d.usuario_id = $6::uuid)
		  ORDER BY d.fecha DESC, d.id DESC
		  LIMIT $7`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, tipo, f.UsuarioID, limiteExacto(f.Limite))
	if err != nil {
		return res, Traducir(err)
	}
	res.Items, err = pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.DevolucionReporteItem, error) {
		var x reportes.DevolucionReporteItem
		return x, row.Scan(&x.ID, &x.Fecha, &x.Sucursal, &x.Tipo, &x.NumeroVenta, &x.Cliente,
			&x.Motivo, &x.ReintegraStock, &x.Total, &x.MontoReembolsado, &x.Usuario)
	})
	return res, Traducir(err)
}

func (r *ReportesRepo) AjustesTransferencias(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteAjustesTransferencias, error) {
	res := reportes.ReporteAjustesTransferencias{Desde: f.Desde, Hasta: f.Hasta, Items: []reportes.AjusteTransferenciaItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	db := Conexion(ctx, r.pool)
	clase := strings.ToUpper(strings.TrimSpace(f.Categoria))
	if clase == "TODOS" {
		clase = ""
	}
	subtipo := strings.ToUpper(strings.TrimSpace(f.Tipo))
	estado := strings.ToUpper(strings.TrimSpace(f.Estado))

	filas, err := db.Query(ctx,
		`WITH movs AS (
		    SELECT a.id, 'AJUSTE'::text AS clase, coalesce(a.aplicado_en, a.created_at) AS fecha,
		           s.nombre AS sucursal_origen, ''::text AS sucursal_destino,
		           a.numero::int AS numero, a.tipo AS subtipo, a.estado,
		           trim(u.nombres || ' ' || coalesce(u.apellidos, '')) AS usuario,
		           coalesce(a.motivo, '') AS motivo,
		           (SELECT count(*)::int FROM ajuste_detalles ad WHERE ad.ajuste_id = a.id) AS cantidad_lineas
		      FROM ajustes_inventario a
		      JOIN sucursales s ON s.id = a.sucursal_id
		      JOIN usuarios u ON u.id = a.usuario_id
		     WHERE a.empresa_id = $1 AND a.sucursal_id = ANY($2)
		       AND (coalesce(a.aplicado_en, a.created_at) AT TIME ZONE 'America/Lima')::date BETWEEN $3::date AND $4::date

		    UNION ALL
		    SELECT t.id, 'TRANSFERENCIA'::text, t.created_at,
		           so.nombre, sd.nombre,
		           t.numero::int, 'TRANSFERENCIA'::text, t.estado,
		           trim(u.nombres || ' ' || coalesce(u.apellidos, '')),
		           coalesce(t.observaciones, ''),
		           (SELECT count(*)::int FROM transferencia_detalles td WHERE td.transferencia_id = t.id)
		      FROM transferencias t
		      JOIN sucursales so ON so.id = t.sucursal_origen_id
		      JOIN sucursales sd ON sd.id = t.sucursal_destino_id
		      JOIN usuarios u ON u.id = t.creado_por
		     WHERE t.empresa_id = $1 AND (t.sucursal_origen_id = ANY($2) OR t.sucursal_destino_id = ANY($2))
		       AND (t.created_at AT TIME ZONE 'America/Lima')::date BETWEEN $3::date AND $4::date
		)
		SELECT id, clase, fecha, sucursal_origen, sucursal_destino, numero, subtipo, estado, usuario, motivo, cantidad_lineas
		  FROM movs
		 WHERE ($5 = '' OR ($5 = 'AJUSTES' AND clase = 'AJUSTE') OR ($5 = 'TRANSFERENCIAS' AND clase = 'TRANSFERENCIA'))
		   AND ($6 = '' OR subtipo = $6)
		   AND ($7 = '' OR estado = $7)
		 ORDER BY fecha DESC
		 LIMIT $8`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, clase, subtipo, estado, limiteExacto(f.Limite))
	if err != nil {
		return res, Traducir(err)
	}
	res.Items, err = pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.AjusteTransferenciaItem, error) {
		var x reportes.AjusteTransferenciaItem
		return x, row.Scan(&x.ID, &x.Clase, &x.Fecha, &x.SucursalOrigen, &x.SucursalDestino,
			&x.Numero, &x.Subtipo, &x.Estado, &x.Usuario, &x.Motivo, &x.CantidadLineas)
	})
	if err != nil {
		return res, Traducir(err)
	}
	for _, it := range res.Items {
		if it.Clase == "AJUSTE" {
			res.TotalAjustes++
		} else {
			res.TotalTransferencias++
		}
	}
	return res, nil
}

func (r *ReportesRepo) Producciones(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteProducciones, error) {
	res := reportes.ReporteProducciones{Desde: f.Desde, Hasta: f.Hasta, Items: []reportes.ProduccionReporteItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	db := Conexion(ctx, r.pool)
	var costoTotal shared.Decimal
	if err := db.QueryRow(ctx,
		`SELECT count(*)::int, coalesce(sum(p.cantidad), 0), coalesce(sum(p.costo_total), 0)
		   FROM producciones p
		  WHERE p.empresa_id = $1 AND p.sucursal_id = ANY($2)
		    AND p.fecha_negocio BETWEEN $3::date AND $4::date
		    AND ($5::uuid IS NULL OR p.usuario_id = $5::uuid)`+filtroCatalogo("pvf.id = p.variante_id", 6, 7),
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.UsuarioID, f.ProductoID, f.CategoriaID).
		Scan(&res.TotalTandas, &res.TotalUnidades, &costoTotal); err != nil {
		return res, Traducir(err)
	}
	res.CostoTotal = &costoTotal

	filas, err := db.Query(ctx,
		`SELECT p.id, p.fecha, s.nombre, pr.nombre, p.cantidad, p.costo_unitario, p.costo_total,
		        trim(u.nombres || ' ' || coalesce(u.apellidos, '')), coalesce(p.observacion, '')
		   FROM producciones p
		   JOIN sucursales s ON s.id = p.sucursal_id
		   JOIN producto_variantes pv ON pv.id = p.variante_id
		   JOIN productos pr ON pr.id = pv.producto_id
		   JOIN usuarios u ON u.id = p.usuario_id
		  WHERE p.empresa_id = $1 AND p.sucursal_id = ANY($2)
		    AND p.fecha_negocio BETWEEN $3::date AND $4::date
		    AND ($5::uuid IS NULL OR p.usuario_id = $5::uuid)`+filtroCatalogo("pvf.id = p.variante_id", 7, 8)+`
		  ORDER BY p.fecha DESC, p.id DESC
		  LIMIT $6`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.UsuarioID, limiteExacto(f.Limite), f.ProductoID, f.CategoriaID)
	if err != nil {
		return res, Traducir(err)
	}
	res.Items, err = pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.ProduccionReporteItem, error) {
		var x reportes.ProduccionReporteItem
		return x, row.Scan(&x.ID, &x.Fecha, &x.Sucursal, &x.Producto, &x.Cantidad,
			&x.CostoUnitario, &x.CostoTotal, &x.Usuario, &x.Observacion)
	})
	return res, Traducir(err)
}

func (r *ReportesRepo) CuentasPorPagar(ctx context.Context, f reportes.FiltroRango) (reportes.ReporteCuentasPorPagar, error) {
	res := reportes.ReporteCuentasPorPagar{Desde: f.Desde, Hasta: f.Hasta, Items: []reportes.CuentaPorPagarReporteItem{}}
	if len(f.Sucursales) == 0 {
		return res, nil
	}
	db := Conexion(ctx, r.pool)
	estado := strings.ToUpper(strings.TrimSpace(f.Estado))

	if err := db.QueryRow(ctx,
		`SELECT coalesce(sum(cxp.monto_total), 0),
		        coalesce(sum(cxp.monto_pagado), 0),
		        coalesce(sum(cxp.saldo_pendiente), 0)
		   FROM cuentas_por_pagar cxp
		  WHERE cxp.empresa_id = $1 AND cxp.sucursal_id = ANY($2)
		    AND cxp.fecha_emision BETWEEN $3::date AND $4::date
		    AND ($5 = '' OR cxp.estado = $5)
		    AND ($6::uuid IS NULL OR cxp.proveedor_id = $6::uuid)`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, estado, f.ProveedorID).
		Scan(&res.TotalFacturado, &res.TotalPagado, &res.SaldoPendiente); err != nil {
		return res, Traducir(err)
	}

	filas, err := db.Query(ctx,
		`SELECT cxp.id, s.nombre, pr.razon_social, coalesce(cxp.documento_referencia, ''),
		        cxp.fecha_emision, coalesce(cxp.fecha_vencimiento, cxp.fecha_emision),
		        cxp.estado, cxp.monto_total, cxp.monto_pagado, cxp.saldo_pendiente
		   FROM cuentas_por_pagar cxp
		   JOIN sucursales s ON s.id = cxp.sucursal_id
		   JOIN proveedores pr ON pr.id = cxp.proveedor_id
		  WHERE cxp.empresa_id = $1 AND cxp.sucursal_id = ANY($2)
		    AND cxp.fecha_emision BETWEEN $3::date AND $4::date
		    AND ($5 = '' OR cxp.estado = $5)
		    AND ($6::uuid IS NULL OR cxp.proveedor_id = $6::uuid)
		  ORDER BY cxp.fecha_emision DESC, cxp.id DESC
		  LIMIT $7`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, estado, f.ProveedorID, limiteExacto(f.Limite))
	if err != nil {
		return res, Traducir(err)
	}
	res.Items, err = pgx.CollectRows(filas, func(row pgx.CollectableRow) (reportes.CuentaPorPagarReporteItem, error) {
		var x reportes.CuentaPorPagarReporteItem
		return x, row.Scan(&x.ID, &x.Sucursal, &x.Proveedor, &x.Documento,
			&x.FechaEmision, &x.FechaVencimiento, &x.Estado, &x.MontoTotal, &x.MontoPagado, &x.Saldo)
	})
	return res, Traducir(err)
}

// costoDeVentas: costo de lo vendido en el rango (ventas completadas, menos lo
// devuelto que volvió al stock). Lo usan el resumen financiero y el dashboard.
func costoDeVentas(ctx context.Context, db DBTX, empresaID shared.ID, sucursales []shared.ID, desde, hasta time.Time, usuarioID *shared.ID) (shared.Decimal, error) {
	var costo shared.Decimal
	err := db.QueryRow(ctx,
		`SELECT coalesce(sum((d.cantidad - coalesce(dv.devuelto, 0)) * coalesce(d.costo_unitario, 0)), 0)
		   FROM venta_detalles d
		   JOIN ventas v ON v.id = d.venta_id
		   LEFT JOIN LATERAL (
		        SELECT sum(dd.cantidad) AS devuelto
		          FROM devolucion_detalles dd
		          JOIN devoluciones de ON de.id = dd.devolucion_id
		         WHERE dd.venta_detalle_id = d.id AND dd.reintegra_stock
		           AND de.estado = 'REGISTRADA' AND de.tipo <> 'ANULACION'
		   ) dv ON true
		  WHERE v.empresa_id = $1 AND v.sucursal_id = ANY($2) AND v.estado = 'COMPLETADA'
		    AND v.fecha_negocio BETWEEN $3::date AND $4::date
		    AND ($5::uuid IS NULL OR v.usuario_id = $5::uuid)`,
		empresaID, sucursales, desde, hasta, usuarioID).Scan(&costo)
	return costo, Traducir(err)
}
