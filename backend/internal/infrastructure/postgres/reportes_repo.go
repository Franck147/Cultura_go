package postgres

import (
	"context"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"culturafit/backend/internal/domain/reportes"
	"culturafit/backend/internal/domain/shared"
)

type ReportesRepo struct{ base }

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
		  GROUP BY producto_id, variante_id
		  ORDER BY sum(total_vendido) DESC, max(descripcion)
		  LIMIT $5`,
		f.EmpresaID, f.Sucursales, f.Desde, f.Hasta, f.Limite)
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
		        coalesce(max(c.nombre_razon_social), max(v.cliente_nombre), 'Público general'),
		        coalesce(max(c.tipo_documento), max(v.cliente_tipo_documento), ''),
		        coalesce(max(c.numero_documento), max(v.cliente_numero_documento), ''),
		        count(*)::int, sum(v.total), sum(v.saldo_pendiente), max(v.fecha_emision)
		   FROM ventas v
		   LEFT JOIN clientes c ON c.id = v.cliente_id
		  WHERE v.empresa_id = $1 AND v.sucursal_id = ANY($2)
		    AND v.estado = 'COMPLETADA'
		    AND v.fecha_negocio BETWEEN $3::date AND $4::date
		  GROUP BY v.cliente_id
		  ORDER BY sum(v.total) DESC, max(v.fecha_emision) DESC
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
		  WHERE iv.empresa_id = $1 AND iv.sucursal_id = ANY($2)
		  ORDER BY iv.valor_total DESC, iv.nombre`,
		f.EmpresaID, f.Sucursales)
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
		   FROM v_reponer_pronto
		  WHERE empresa_id = $1 AND sucursal_id = ANY($2)
		  ORDER BY cantidad_sugerida DESC, sucursal, nombre`,
		f.EmpresaID, f.Sucursales)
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
		    AND l.dias_restantes <= coalesce($3::int, (SELECT dias_alerta_vencimiento FROM empresa_configuracion WHERE empresa_id = $1))
		  ORDER BY l.fecha_vencimiento, s.nombre, l.sku`,
		f.EmpresaID, f.Sucursales, f.Dias)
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
