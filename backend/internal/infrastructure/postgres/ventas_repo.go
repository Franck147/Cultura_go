package postgres

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/domain/ventas"
)

type VentasRepo struct{ base }

func NuevoVentasRepo(p *pgxpool.Pool) *VentasRepo { return &VentasRepo{base{p}} }

var _ ventas.Repositorio = (*VentasRepo)(nil)

// ---------------------------------------------------------------- Escritura

// Insertar deja la venta en BORRADOR con sus líneas y pagos; Confirmar la cierra.
func (r *VentasRepo) Insertar(ctx context.Context, v ventas.Venta) error {
	db := Conexion(ctx, r.pool)
	var clienteID *shared.ID
	var cliTipo, cliNumero, cliNombre *string
	if c := v.Cliente; c != nil {
		clienteID = c.ID
		cliTipo, cliNumero, cliNombre = nuloSiVacio(c.TipoDocumento), nuloSiVacio(c.NumeroDocumento), nuloSiVacio(c.Nombre)
	}
	if _, err := db.Exec(ctx,
		`INSERT INTO ventas (id, empresa_id, sucursal_id, caja_id, turno_caja_id, jornada_id, dispositivo_id, usuario_id, vendedor_id,
		                    cliente_id, cliente_tipo_documento, cliente_numero_documento, cliente_nombre, tipo_comprobante,
		                    serie_id, serie, numero, origen, afecta_inventario, afecta_caja, es_offline, fecha_emision, fecha_negocio,
		                    moneda, igv_porcentaje, op_gravadas, op_exoneradas, op_inafectas, descuento_items, descuento_global,
		                    igv, icbper, redondeo, total, estado, observaciones)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18, $19, $20, $21, $22, $23,
		         $24, $25, $26, $27, $28, $29, $30, $31, $32, $33, $34, 'BORRADOR', $35)`,
		v.ID, v.EmpresaID, v.SucursalID, v.CajaID, v.TurnoCajaID, v.JornadaID, v.DispositivoID, v.UsuarioID, v.VendedorID,
		clienteID, cliTipo, cliNumero, cliNombre, string(v.TipoComprobante),
		v.SerieID, v.Serie, v.Numero, v.Origen, v.AfectaInventario, v.AfectaCaja, v.EsOffline, v.FechaEmision, v.FechaNegocio,
		v.Moneda, v.IGVPorcentaje, v.OpGravadas, v.OpExoneradas, v.OpInafectas, v.DescuentoItems, v.DescuentoGlobal,
		v.IGV, v.ICBPER, v.Redondeo, v.Total, nuloSiVacio(v.Observaciones)); err != nil {
		return Traducir(err)
	}
	for _, l := range v.Lineas {
		if _, err := db.Exec(ctx,
			`INSERT INTO venta_detalles (id, empresa_id, venta_id, item, variante_id, producto_id, codigo, descripcion, unidad_medida,
			                            cantidad, precio_unitario, valor_unitario, descuento, afectacion_igv, valor_venta, igv,
			                            icbper, total)
			 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18)`,
			l.ID, v.EmpresaID, v.ID, l.Item, l.VarianteID, l.ProductoID, nuloSiVacio(l.Codigo), l.Descripcion, l.UnidadMedida,
			l.Cantidad, l.PrecioUnitario, l.ValorUnitario, l.Descuento, string(l.Afectacion), l.ValorVenta, l.IGV,
			l.ICBPER, l.Total); err != nil {
			return Traducir(err)
		}
	}
	for _, p := range v.Pagos {
		if err := r.InsertarPago(ctx, v.EmpresaID, v.SucursalID, v.ID, p); err != nil {
			return err
		}
	}
	return nil
}

func (r *VentasRepo) Confirmar(ctx context.Context, id shared.ID, permitirNegativo bool) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `SELECT fn_confirmar_venta($1, $2)`, id, permitirNegativo)
	return Traducir(err)
}

func (r *VentasRepo) InsertarPago(ctx context.Context, empresaID, sucursalID, ventaID shared.ID, p ventas.Pago) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`INSERT INTO venta_pagos (id, empresa_id, venta_id, sucursal_id, metodo_pago_id, turno_caja_id, monto, monto_recibido,
		                         referencia, usuario_id, fecha, fecha_negocio)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)`,
		p.ID, empresaID, ventaID, sucursalID, p.MetodoPagoID, p.TurnoCajaID, p.Monto, p.MontoRecibido,
		nuloSiVacio(p.Referencia), p.UsuarioID, p.Fecha, p.FechaNegocio)
	return Traducir(err)
}

func (r *VentasRepo) Anular(ctx context.Context, ventaID, usuarioID shared.ID, motivo, motivoCodigo string, turnoID *shared.ID) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `SELECT fn_anular_venta($1, $2, $3, $4, $5)`,
		ventaID, usuarioID, motivo, turnoID, motivoCodigo)
	return Traducir(err)
}

// InsertarDevolucion registra la devolución, sus líneas y, si hay reembolso,
// el egreso de caja (concepto DEVOLUCION_CLIENTE) en el turno indicado.
func (r *VentasRepo) InsertarDevolucion(ctx context.Context, d ventas.Devolucion) error {
	db := Conexion(ctx, r.pool)
	fechaNegocio := shared.FechaNegocio(d.Fecha)
	if _, err := db.Exec(ctx,
		`INSERT INTO devoluciones (id, empresa_id, sucursal_id, venta_id, turno_caja_id, usuario_id, tipo, motivo_codigo, motivo,
		                          reintegra_stock, total, metodo_reembolso_id, monto_reembolsado, fecha, fecha_negocio)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15)`,
		d.ID, d.EmpresaID, d.SucursalID, d.VentaID, d.TurnoCajaID, d.UsuarioID, d.Tipo, nuloSiVacio(d.MotivoCodigo), d.Motivo,
		d.ReintegraStock, d.Total, d.MetodoReembolsoID, d.MontoReembolsado, d.Fecha, fechaNegocio); err != nil {
		return Traducir(err)
	}
	for _, l := range d.Lineas {
		monto := shared.Cero
		if l.Monto != nil {
			monto = *l.Monto
		}
		if _, err := db.Exec(ctx,
			`INSERT INTO devolucion_detalles (empresa_id, devolucion_id, venta_detalle_id, cantidad, monto, reintegra_stock)
			 VALUES ($1, $2, $3, $4, $5, $6)`, d.EmpresaID, d.ID, l.VentaDetalleID, l.Cantidad, monto, d.ReintegraStock); err != nil {
			return Traducir(err)
		}
	}
	if !d.MontoReembolsado.IsPositive() {
		return nil
	}
	tag, err := db.Exec(ctx,
		`INSERT INTO movimientos_caja (empresa_id, sucursal_id, turno_caja_id, jornada_id, tipo, concepto_id, metodo_pago_id, monto,
		                              descripcion, devolucion_id, usuario_id, fecha, fecha_negocio)
		 SELECT $1, $2, $3, $4, 'EGRESO', c.id, $5, $6, $7, $8, $9, $10, $11
		   FROM conceptos_caja c WHERE c.empresa_id = $1 AND c.codigo = 'DEVOLUCION_CLIENTE'`,
		d.EmpresaID, d.SucursalID, d.TurnoCajaID, d.JornadaID, d.MetodoReembolsoID, d.MontoReembolsado,
		"Devolución "+d.Documento, d.ID, d.UsuarioID, d.Fecha, fechaNegocio)
	if err != nil {
		return Traducir(err)
	}
	if tag.RowsAffected() != 1 {
		return shared.ReglaNegocio(shared.CodigoReglaNegocio, "Falta el concepto de caja DEVOLUCION_CLIENTE")
	}
	return nil
}

func (r *VentasRepo) AplicarInventarioDevolucion(ctx context.Context, id shared.ID) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `SELECT fn_aplicar_inventario_devolucion($1)`, id)
	return Traducir(err)
}

// ---------------------------------------------------------------- Lectura

const consultaVenta = `SELECT v.id, v.empresa_id, v.sucursal_id, s.nombre, v.caja_id, v.turno_caja_id, v.jornada_id, v.dispositivo_id,
	v.usuario_id, trim(u.nombres || ' ' || coalesce(u.apellidos, '')),
	v.vendedor_id, coalesce(trim(ve.nombres || ' ' || coalesce(ve.apellidos, '')), ''),
	v.cliente_id, coalesce(v.cliente_tipo_documento, ''), coalesce(v.cliente_numero_documento, ''), coalesce(v.cliente_nombre, ''),
	v.tipo_comprobante, v.serie_id, coalesce(v.serie, ''), coalesce(v.numero, 0), v.origen, v.afecta_inventario, v.afecta_caja,
	v.es_offline, v.fecha_emision, v.fecha_negocio, v.moneda, v.igv_porcentaje, v.op_gravadas, v.op_exoneradas, v.op_inafectas,
	v.descuento_items, v.descuento_global, v.igv, v.icbper, v.redondeo, v.total, v.total_pagado, v.vuelto, v.saldo_pendiente,
	v.estado_pago, v.estado, v.anulada_en, coalesce(v.motivo_anulacion, ''), coalesce(v.observaciones, ''),
	(SELECT count(*) FROM venta_detalles d WHERE d.venta_id = v.id)::int,
	coalesce((SELECT ce.estado FROM comprobantes_electronicos ce
	           WHERE ce.venta_id = v.id AND ce.tipo_documento IN ('01', '03')), '')
	FROM ventas v
	JOIN sucursales s ON s.id = v.sucursal_id
	JOIN usuarios u ON u.id = v.usuario_id
	LEFT JOIN usuarios ve ON ve.id = v.vendedor_id`

func escanearVenta(f escaner) (ventas.Venta, error) {
	var v ventas.Venta
	var clienteID, serieID *shared.ID
	var cliTipo, cliNumero, cliNombre, tipo, estado string
	err := f.Scan(&v.ID, &v.EmpresaID, &v.SucursalID, &v.Sucursal, &v.CajaID, &v.TurnoCajaID, &v.JornadaID, &v.DispositivoID,
		&v.UsuarioID, &v.Usuario, &v.VendedorID, &v.Vendedor, &clienteID, &cliTipo, &cliNumero, &cliNombre,
		&tipo, &serieID, &v.Serie, &v.Numero, &v.Origen, &v.AfectaInventario, &v.AfectaCaja,
		&v.EsOffline, &v.FechaEmision, &v.FechaNegocio, &v.Moneda, &v.IGVPorcentaje, &v.OpGravadas, &v.OpExoneradas, &v.OpInafectas,
		&v.DescuentoItems, &v.DescuentoGlobal, &v.IGV, &v.ICBPER, &v.Redondeo, &v.Total, &v.TotalPagado, &v.Vuelto, &v.SaldoPendiente,
		&v.EstadoPago, &estado, &v.AnuladaEn, &v.MotivoAnulacion, &v.Observaciones, &v.CantidadItems, &v.ComprobanteEstado)
	v.TipoComprobante, v.Estado = ventas.TipoComprobante(tipo), ventas.Estado(estado)
	if serieID != nil {
		v.SerieID = *serieID
	}
	if clienteID != nil || cliNombre != "" || cliNumero != "" {
		v.Cliente = &ventas.Cliente{ID: clienteID, TipoDocumento: cliTipo, NumeroDocumento: cliNumero, Nombre: cliNombre}
	}
	return v, err
}

func (r *VentasRepo) PorID(ctx context.Context, empresaID, id shared.ID) (ventas.Venta, error) {
	v, err := escanearVenta(Conexion(ctx, r.pool).QueryRow(ctx,
		consultaVenta+` WHERE v.id = $1 AND v.empresa_id = $2`, id, empresaID))
	if err != nil {
		return v, Traducir(err)
	}
	if err := r.detalle(ctx, &v); err != nil {
		return v, err
	}
	return v, nil
}

func (r *VentasRepo) detalle(ctx context.Context, v *ventas.Venta) error {
	db := Conexion(ctx, r.pool)
	err := recorrer(ctx, db,
		`SELECT d.id, d.item, d.variante_id, d.producto_id, coalesce(d.codigo, ''), d.descripcion, d.unidad_medida, d.cantidad,
		        d.precio_unitario, d.valor_unitario, d.descuento, d.afectacion_igv, d.valor_venta, d.igv, d.icbper, d.total,
		        coalesce((SELECT sum(dd.cantidad) FROM devolucion_detalles dd
		                    JOIN devoluciones dv ON dv.id = dd.devolucion_id
		                   WHERE dd.venta_detalle_id = d.id AND dv.estado = 'REGISTRADA'), 0)
		   FROM venta_detalles d WHERE d.venta_id = $1 ORDER BY d.item`, []any{v.ID}, func(f pgx.Rows) error {
			var l ventas.Linea
			var af string
			if err := f.Scan(&l.ID, &l.Item, &l.VarianteID, &l.ProductoID, &l.Codigo, &l.Descripcion, &l.UnidadMedida, &l.Cantidad,
				&l.PrecioUnitario, &l.ValorUnitario, &l.Descuento, &af, &l.ValorVenta, &l.IGV, &l.ICBPER, &l.Total,
				&l.CantidadDevuelta); err != nil {
				return err
			}
			l.Afectacion = ventas.Afectacion(af)
			v.Lineas = append(v.Lineas, l)
			return nil
		})
	if err != nil {
		return Traducir(err)
	}
	err = recorrer(ctx, db,
		`SELECT p.id, p.metodo_pago_id, mp.nombre, mp.tipo, p.monto, p.monto_recibido, p.vuelto, coalesce(p.referencia, ''),
		        p.turno_caja_id, p.usuario_id, p.fecha, p.fecha_negocio
		   FROM venta_pagos p JOIN metodos_pago mp ON mp.id = p.metodo_pago_id
		  WHERE p.venta_id = $1 ORDER BY p.fecha, p.id`, []any{v.ID}, func(f pgx.Rows) error {
			var p ventas.Pago
			if err := f.Scan(&p.ID, &p.MetodoPagoID, &p.Metodo, &p.TipoMetodo, &p.Monto, &p.MontoRecibido, &p.Vuelto, &p.Referencia,
				&p.TurnoCajaID, &p.UsuarioID, &p.Fecha, &p.FechaNegocio); err != nil {
				return err
			}
			v.Pagos = append(v.Pagos, p)
			return nil
		})
	if err != nil {
		return Traducir(err)
	}
	if v.Devoluciones, err = r.devoluciones(ctx, `d.venta_id = $1`, v.ID); err != nil {
		return err
	}
	cs, err := r.comprobantes(ctx, `ce.venta_id = $1 AND ce.tipo_documento IN ('01', '03')`, v.ID)
	if err != nil {
		return err
	}
	if c, ok := cs[v.ID]; ok {
		v.Comprobante = &c
	}
	return nil
}

func (r *VentasRepo) devoluciones(ctx context.Context, filtro string, args ...any) ([]ventas.Devolucion, error) {
	db := Conexion(ctx, r.pool)
	filas, err := db.Query(ctx,
		`SELECT d.id, d.empresa_id, d.venta_id, d.sucursal_id, d.turno_caja_id, d.usuario_id, d.tipo, coalesce(d.motivo_codigo, ''),
		        d.motivo, d.reintegra_stock, d.total, d.metodo_reembolso_id, d.monto_reembolsado, d.estado, d.fecha
		   FROM devoluciones d WHERE `+filtro+` ORDER BY d.fecha, d.id`, args...)
	if err != nil {
		return nil, Traducir(err)
	}
	ds, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (ventas.Devolucion, error) {
		var d ventas.Devolucion
		return d, f.Scan(&d.ID, &d.EmpresaID, &d.VentaID, &d.SucursalID, &d.TurnoCajaID, &d.UsuarioID, &d.Tipo, &d.MotivoCodigo,
			&d.Motivo, &d.ReintegraStock, &d.Total, &d.MetodoReembolsoID, &d.MontoReembolsado, &d.Estado, &d.Fecha)
	})
	if err != nil || len(ds) == 0 {
		return ds, Traducir(err)
	}
	ids, pos := make([]shared.ID, len(ds)), map[shared.ID]int{}
	for i, d := range ds {
		ids[i], pos[d.ID] = d.ID, i
	}
	err = recorrer(ctx, db,
		`SELECT dd.devolucion_id, dd.venta_detalle_id, dd.cantidad, dd.monto
		   FROM devolucion_detalles dd JOIN venta_detalles vd ON vd.id = dd.venta_detalle_id
		  WHERE dd.devolucion_id = ANY($1) ORDER BY vd.item`, []any{ids}, func(f pgx.Rows) error {
			var did shared.ID
			var l ventas.LineaDevolucion
			var monto shared.Decimal
			if err := f.Scan(&did, &l.VentaDetalleID, &l.Cantidad, &monto); err != nil {
				return err
			}
			l.Monto = &monto
			ds[pos[did]].Lineas = append(ds[pos[did]].Lineas, l)
			return nil
		})
	if err != nil {
		return nil, Traducir(err)
	}
	cs, err := r.comprobantes(ctx, `ce.devolucion_id = ANY($1)`, ids)
	if err != nil {
		return nil, err
	}
	for i := range ds {
		if c, ok := cs[ds[i].ID]; ok {
			ds[i].Comprobante = &c
		}
	}
	return ds, nil
}

// comprobantes devuelve los comprobantes electrónicos por venta (boleta/factura)
// o por devolución (nota de crédito). Hoy solo existen si se registraron fuera
// de la API: la emisión SUNAT llega con la integración de APIsPERU.
func (r *VentasRepo) comprobantes(ctx context.Context, filtro string, args ...any) (map[shared.ID]ventas.Comprobante, error) {
	res := map[shared.ID]ventas.Comprobante{}
	err := recorrer(ctx, Conexion(ctx, r.pool),
		`SELECT coalesce(ce.devolucion_id, ce.venta_id), ce.id, ce.tipo_documento, ce.serie, ce.numero, ce.estado,
		        coalesce(ce.sunat_codigo, ''), coalesce(ce.sunat_mensaje, ''), coalesce(ce.hash, ''), coalesce(ce.pdf_url, ''),
		        coalesce(ce.xml_url, ''), coalesce(ce.cdr_url, '')
		   FROM comprobantes_electronicos ce WHERE `+filtro, args, func(f pgx.Rows) error {
			var clave shared.ID
			var c ventas.Comprobante
			if err := f.Scan(&clave, &c.ID, &c.TipoDocumento, &c.Serie, &c.Numero, &c.Estado, &c.SunatCodigo, &c.SunatMensaje,
				&c.Hash, &c.PDFURL, &c.XMLURL, &c.CDRURL); err != nil {
				return err
			}
			res[clave] = c
			return nil
		})
	return res, Traducir(err)
}

func (r *VentasRepo) Devolucion(ctx context.Context, empresaID, id shared.ID) (ventas.Devolucion, error) {
	ds, err := r.devoluciones(ctx, `d.id = $1 AND d.empresa_id = $2`, id, empresaID)
	if err != nil {
		return ventas.Devolucion{}, err
	}
	if len(ds) == 0 {
		return ventas.Devolucion{}, shared.NoEncontrado("Devolución no encontrada")
	}
	return ds[0], nil
}

// Listar: ventas emitidas (nunca borradores) de la sucursal, de la más
// reciente a la más antigua por id (UUIDv7 del POS = momento de la venta).
func (r *VentasRepo) Listar(ctx context.Context, f ventas.FiltroVentas) ([]ventas.Venta, string, error) {
	desde, err := cursorAID(f.Cursor)
	if err != nil {
		return nil, "", err
	}
	limite := limiteValido(f.Limite)
	var estado, tipo *string
	if f.Estado != nil {
		e := string(*f.Estado)
		estado = &e
	}
	if f.TipoComprobante != nil {
		t := string(*f.TipoComprobante)
		tipo = &t
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaVenta+`
		WHERE v.empresa_id = $1 AND v.sucursal_id = $2 AND v.estado <> 'BORRADOR'
		  AND ($3::date IS NULL OR v.fecha_negocio >= $3::date)
		  AND ($4::date IS NULL OR v.fecha_negocio <= $4::date)
		  AND ($5::text IS NULL OR v.estado = $5::text)
		  AND ($6::text IS NULL OR v.tipo_comprobante = $6::text)
		  AND ($7::uuid IS NULL OR v.cliente_id = $7::uuid)
		  AND ($8::uuid IS NULL OR v.usuario_id = $8::uuid)
		  AND (NOT $9::boolean OR (v.saldo_pendiente > 0 AND v.estado = 'COMPLETADA'))
		  AND ($10::text = '' OR f_normalizar(coalesce(v.serie, '') || '-' || lpad(coalesce(v.numero, 0)::text, 6, '0') || ' ' ||
		                                      coalesce(v.serie, '') || '-' || coalesce(v.numero, 0)::text || ' ' ||
		                                      coalesce(v.cliente_nombre, '') || ' ' || coalesce(v.cliente_numero_documento, ''))
		                         LIKE '%' || f_normalizar($10::text) || '%')
		  AND ($11::uuid IS NULL OR v.id < $11::uuid)
		ORDER BY v.id DESC LIMIT $12`,
		f.EmpresaID, f.SucursalID, f.Desde, f.Hasta, estado, tipo, f.ClienteID, f.UsuarioID, f.ConSaldo, f.Texto, desde, limite+1)
	if err != nil {
		return nil, "", Traducir(err)
	}
	vs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (ventas.Venta, error) { return escanearVenta(f) })
	if err != nil {
		return nil, "", Traducir(err)
	}
	vs, sig := paginar(vs, limite, func(v ventas.Venta) string { return idACursor(v.ID) })
	return vs, sig, nil
}

// Resumen: KPIs del historial. Devoluciones = devoluciones parciales/totales
// registradas en el rango (las anulaciones ya excluyen la venta de los ingresos).
func (r *VentasRepo) Resumen(ctx context.Context, empresaID, sucursalID shared.ID, desde, hasta time.Time) (ventas.Resumen, error) {
	var res ventas.Resumen
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`WITH v AS (
		     SELECT id, total, estado FROM ventas
		      WHERE empresa_id = $1 AND sucursal_id = $2 AND estado <> 'BORRADOR'
		        AND fecha_negocio BETWEEN $3::date AND $4::date)
		 SELECT count(*) FILTER (WHERE estado = 'COMPLETADA')::int,
		        coalesce(sum(total) FILTER (WHERE estado = 'COMPLETADA'), 0),
		        coalesce((SELECT sum(d.cantidad) FROM venta_detalles d JOIN v ON v.id = d.venta_id WHERE v.estado = 'COMPLETADA'), 0),
		        coalesce((SELECT sum(dv.total) FROM devoluciones dv
		                   WHERE dv.empresa_id = $1 AND dv.sucursal_id = $2 AND dv.estado = 'REGISTRADA' AND dv.tipo <> 'ANULACION'
		                     AND dv.fecha_negocio BETWEEN $3::date AND $4::date), 0),
		        count(*) FILTER (WHERE estado = 'ANULADA')::int
		   FROM v`, empresaID, sucursalID, desde, hasta).
		Scan(&res.CantidadVentas, &res.Ingresos, &res.ProductosVendidos, &res.Devoluciones, &res.Anuladas)
	if err != nil {
		return res, Traducir(err)
	}
	if res.CantidadVentas > 0 {
		res.TicketPromedio = shared.RedondearMoneda(res.Ingresos.Div(shared.DecimalEntero(res.CantidadVentas)))
	}
	res.VentasNetas = res.Ingresos.Sub(res.Devoluciones)
	return res, nil
}

// ---------------------------------------------------------------- Series, catálogo y clientes

func (r *VentasRepo) SiguienteNumero(ctx context.Context, serieID shared.ID) (int, error) {
	var n int
	err := Conexion(ctx, r.pool).QueryRow(ctx, `SELECT fn_siguiente_correlativo($1)`, serieID).Scan(&n)
	return n, Traducir(err)
}

const consultaSerie = `SELECT id, sucursal_id, caja_id, tipo_comprobante, serie, activo FROM series`

func escanearSerie(f escaner) (ventas.Serie, error) {
	var s ventas.Serie
	err := f.Scan(&s.ID, &s.SucursalID, &s.CajaID, &s.TipoComprobante, &s.Serie, &s.Activa)
	return s, err
}

func (r *VentasRepo) Serie(ctx context.Context, empresaID, id shared.ID) (ventas.Serie, error) {
	s, err := escanearSerie(Conexion(ctx, r.pool).QueryRow(ctx, consultaSerie+` WHERE id = $1 AND empresa_id = $2`, id, empresaID))
	return s, Traducir(err)
}

// SerieDeCaja prefiere la serie ligada a la caja; si no hay, una de la
// sucursal sin caja. Sin caja (empresa que no exige turno), cualquiera activa.
func (r *VentasRepo) SerieDeCaja(ctx context.Context, sucursalID shared.ID, cajaID *shared.ID, tipo ventas.TipoComprobante) (ventas.Serie, error) {
	s, err := escanearSerie(Conexion(ctx, r.pool).QueryRow(ctx, consultaSerie+`
		WHERE sucursal_id = $1 AND tipo_comprobante = $3::text AND activo
		  AND ($2::uuid IS NULL OR caja_id = $2::uuid OR caja_id IS NULL)
		ORDER BY (caja_id IS NOT DISTINCT FROM $2::uuid) DESC, (caja_id IS NULL) DESC, serie
		LIMIT 1`, sucursalID, cajaID, string(tipo)))
	return s, Traducir(err)
}

// Variantes: precio de lista con el precio por sucursal si existe.
func (r *VentasRepo) Variantes(ctx context.Context, empresaID, sucursalID shared.ID, ids []shared.ID) (map[shared.ID]ventas.VarianteVenta, error) {
	res := map[shared.ID]ventas.VarianteVenta{}
	if len(ids) == 0 {
		return res, nil
	}
	err := recorrer(ctx, Conexion(ctx, r.pool),
		`SELECT v.id, v.producto_id, coalesce(v.codigo, ''), p.nombre || coalesce(' ' || nullif(v.nombre, ''), ''),
		        p.unidad_medida, p.afectacion_igv, p.aplica_icbper, coalesce(ps.precio_venta, v.precio_venta), v.activo AND p.activo
		   FROM producto_variantes v
		   JOIN productos p ON p.id = v.producto_id
		   LEFT JOIN variante_precios_sucursal ps ON ps.variante_id = v.id AND ps.sucursal_id = $2
		  WHERE v.empresa_id = $1 AND v.id = ANY($3) AND v.deleted_at IS NULL AND p.deleted_at IS NULL`,
		[]any{empresaID, sucursalID, ids}, func(f pgx.Rows) error {
			var x ventas.VarianteVenta
			var af string
			if err := f.Scan(&x.ID, &x.ProductoID, &x.Codigo, &x.Descripcion, &x.UnidadMedida, &af, &x.AplicaICBPER,
				&x.PrecioLista, &x.Activa); err != nil {
				return err
			}
			x.Afectacion = ventas.Afectacion(af)
			res[x.ID] = x
			return nil
		})
	return res, Traducir(err)
}

func (r *VentasRepo) Cliente(ctx context.Context, empresaID, id shared.ID) (ventas.Cliente, error) {
	c := ventas.Cliente{ID: &shared.ID{}}
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT id, tipo_documento, coalesce(numero_documento, ''), nombre_razon_social, coalesce(direccion, '')
		   FROM clientes WHERE id = $1 AND empresa_id = $2 AND deleted_at IS NULL`, id, empresaID).
		Scan(c.ID, &c.TipoDocumento, &c.NumeroDocumento, &c.Nombre, &c.Direccion)
	return c, Traducir(err)
}

// GuardarCliente crea o actualiza (por tipo y número de documento) el cliente del CRM.
func (r *VentasRepo) GuardarCliente(ctx context.Context, empresaID, sucursalID shared.ID, c ventas.Cliente) (shared.ID, error) {
	var id shared.ID
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`INSERT INTO clientes (empresa_id, tipo_documento, numero_documento, nombre_razon_social, direccion, sucursal_registro_id)
		 VALUES ($1, $2, $3, $4, $5, $6)
		 ON CONFLICT (empresa_id, tipo_documento, numero_documento) WHERE numero_documento IS NOT NULL AND deleted_at IS NULL
		 DO UPDATE SET nombre_razon_social = EXCLUDED.nombre_razon_social,
		               direccion = coalesce(EXCLUDED.direccion, clientes.direccion)
		 RETURNING id`, empresaID, c.TipoDocumento, c.NumeroDocumento, c.Nombre, nuloSiVacio(c.Direccion), sucursalID).Scan(&id)
	return id, Traducir(err)
}

func (r *VentasRepo) EsEmpleado(ctx context.Context, empresaID, usuarioID shared.ID) (string, bool, error) {
	var nombre string
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT trim(u.nombres || ' ' || coalesce(u.apellidos, '')) FROM empleados e JOIN usuarios u ON u.id = e.usuario_id
		  WHERE e.empresa_id = $1 AND e.usuario_id = $2 AND e.activo AND e.deleted_at IS NULL`, empresaID, usuarioID).Scan(&nombre)
	if errors.Is(err, pgx.ErrNoRows) {
		return "", false, nil
	}
	return nombre, err == nil, Traducir(err)
}
