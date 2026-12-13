package postgres

import (
	"context"
	"encoding/json"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/shopspring/decimal"

	"culturafit/backend/internal/domain/inventario"
	"culturafit/backend/internal/domain/shared"
)

type InventarioRepo struct{ base }

func NuevoInventarioRepo(p *pgxpool.Pool) *InventarioRepo { return &InventarioRepo{base{p}} }

var _ inventario.Repositorio = (*InventarioRepo)(nil)

// ---------------------------------------------------------------- Stock y consultas

func (r *InventarioRepo) Stock(ctx context.Context, f inventario.FiltroStock) ([]inventario.StockVariante, string, error) {
	clave, id, err := cursorAClave(f.Cursor)
	if err != nil {
		return nil, "", err
	}
	limite := limiteValido(f.Limite)
	var estado *string
	if f.Estado != nil {
		e := string(*f.Estado)
		estado = &e
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT sv.variante_id, sv.producto_id, p.nombre, coalesce(v.nombre, ''), sv.sku_id, coalesce(k.codigo, ''),
		        greatest(sv.disponible, 0), coalesce(sv.cantidad_base, sv.disponible),
		        CASE WHEN v.factor_sku = 1 THEN sv.stock_minimo ELSE round(sv.stock_minimo / v.factor_sku, 3) END,
		        sv.costo_promedio, sv.estado_stock, f_normalizar(p.nombre || ' ' || coalesce(v.nombre, ''))
		   FROM v_stock_variantes sv
		   JOIN producto_variantes v ON v.id = sv.variante_id
		   JOIN productos p ON p.id = sv.producto_id AND p.activo AND p.deleted_at IS NULL
		   LEFT JOIN skus k ON k.id = sv.sku_id
		  WHERE sv.empresa_id = $1 AND sv.sucursal_id = $2 AND v.activo
		    AND ($3 = '' OR f_normalizar(p.nombre || ' ' || coalesce(v.nombre, '') || ' ' || coalesce(k.codigo, ''))
		                    LIKE '%' || f_normalizar($3) || '%')
		    AND ($4::uuid IS NULL OR p.categoria_id = $4)
		    AND ($5::text IS NULL OR sv.estado_stock = $5)
		    AND ($6::text IS NULL OR (f_normalizar(p.nombre || ' ' || coalesce(v.nombre, '')), sv.variante_id) > ($6, $7::uuid))
		  ORDER BY f_normalizar(p.nombre || ' ' || coalesce(v.nombre, '')), sv.variante_id
		  LIMIT $8`, f.EmpresaID, f.SucursalID, f.Texto, f.CategoriaID, estado, clave, id, limite+1)
	if err != nil {
		return nil, "", Traducir(err)
	}
	type fila struct {
		s     inventario.StockVariante
		clave string
	}
	fs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (fila, error) {
		var x fila
		s := &x.s
		var sku string
		err := f.Scan(&s.VarianteID, &s.ProductoID, &s.Producto, &s.Variante, &s.SkuID, &sku, &s.Disponible,
			&s.CantidadBase, &s.StockMinimo, &s.CostoPromedio, &s.Estado, &x.clave)
		s.Sku = sku
		return x, err
	})
	if err != nil {
		return nil, "", Traducir(err)
	}
	fs, sig := paginar(fs, limite, func(x fila) string { return claveACursor(x.clave, x.s.VarianteID) })
	res := make([]inventario.StockVariante, len(fs))
	for i, x := range fs {
		res[i] = x.s
	}
	return res, sig, nil
}

type stockSucursalJSON struct {
	SucursalID    string  `json:"sucursal_id"`
	Sucursal      string  `json:"sucursal"`
	Disponible    string  `json:"disponible"`
	StockMinimo   string  `json:"stock_minimo"`
	EstadoStock   string  `json:"estado_stock"`
	Ubicacion     string  `json:"ubicacion"`
	CostoPromedio *string `json:"costo_promedio"`
	PrecioVenta   *string `json:"precio_venta"`
}

func decimalJSON(s *string) *shared.Decimal {
	if s == nil {
		return nil
	}
	d, err := decimal.NewFromString(*s)
	if err != nil {
		return nil
	}
	return &d
}

func decodificarStockSucursales(raw []byte) ([]inventario.StockSucursal, error) {
	if len(raw) == 0 {
		return []inventario.StockSucursal{}, nil
	}
	var arr []stockSucursalJSON
	if err := json.Unmarshal(raw, &arr); err != nil {
		return nil, err
	}
	out := make([]inventario.StockSucursal, 0, len(arr))
	for _, it := range arr {
		sid, err := uuid.Parse(it.SucursalID)
		if err != nil {
			continue
		}
		disp, _ := decimal.NewFromString(it.Disponible)
		minSt, _ := decimal.NewFromString(it.StockMinimo)
		var costo *shared.Decimal
		if it.CostoPromedio != nil {
			if c, err := decimal.NewFromString(*it.CostoPromedio); err == nil {
				costo = &c
			}
		}
		out = append(out, inventario.StockSucursal{
			SucursalID:    sid,
			Sucursal:      it.Sucursal,
			Disponible:    disp,
			StockMinimo:   minSt,
			Estado:        inventario.EstadoStock(it.EstadoStock),
			Ubicacion:     it.Ubicacion,
			CostoPromedio: costo,
			PrecioVenta:   decimalJSON(it.PrecioVenta),
		})
	}
	return out, nil
}

func (r *InventarioRepo) StockGlobal(ctx context.Context, f inventario.FiltroStockGlobal) ([]inventario.StockGlobalItem, string, error) {
	if len(f.Sucursales) == 0 {
		return []inventario.StockGlobalItem{}, "", nil
	}
	clave, id, err := cursorAClave(f.Cursor)
	if err != nil {
		return nil, "", err
	}
	limite := limiteValido(f.Limite)
	var estado *string
	if f.Estado != nil {
		e := string(*f.Estado)
		estado = &e
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`WITH base AS (
		    SELECT v.id AS variante_id,
		           p.id AS producto_id,
		           sv.sku_id,
		           coalesce(k.codigo, '') AS sku,
		           p.nombre AS producto,
		           coalesce(v.nombre, '') AS variante,
		           coalesce(cat.nombre, '') AS categoria,
		           coalesce(m.nombre, '') AS marca,
		           coalesce(v.codigo, '') AS codigo,
		           coalesce((SELECT array_agg(cb.codigo ORDER BY cb.es_principal DESC, cb.codigo)
		                       FROM codigos_barra cb WHERE cb.variante_id = v.id), '{}') AS codigos_barra,
		           p.linea, p.tipo, v.precio_venta,
		           coalesce(img.url, '') AS imagen_url,
		           p.unidad_medida,
		           f_normalizar(p.nombre || ' ' || coalesce(v.nombre, '')) AS norm_clave,
		           coalesce(sum(greatest(sv.disponible, 0)), 0) AS total_disponible,
		           coalesce(sum(CASE WHEN v.factor_sku = 1 THEN sv.stock_minimo ELSE round(sv.stock_minimo / v.factor_sku, 3) END), 0) AS stock_minimo_total,
		           round(coalesce(sum(greatest(sv.disponible, 0) * coalesce(sv.costo_promedio, 0)), 0), 2) AS valor_total,
		           jsonb_agg(jsonb_build_object(
		               'sucursal_id', s.id::text,
		               'sucursal', s.nombre,
		               'disponible', greatest(sv.disponible, 0)::text,
		               'stock_minimo', (CASE WHEN v.factor_sku = 1 THEN sv.stock_minimo ELSE round(sv.stock_minimo / v.factor_sku, 3) END)::text,
		               'estado_stock', sv.estado_stock,
		               'ubicacion', coalesce(st.ubicacion, ''),
		               'costo_promedio', CASE WHEN sv.costo_promedio IS NOT NULL THEN sv.costo_promedio::text ELSE NULL END,
		               'precio_venta', coalesce(vps.precio_venta, v.precio_venta)::text
		           ) ORDER BY s.es_principal DESC, s.codigo ASC) AS por_sucursal
		      FROM producto_variantes v
		      JOIN productos p ON p.id = v.producto_id AND p.empresa_id = $1 AND p.activo AND p.deleted_at IS NULL
		      LEFT JOIN categorias cat ON cat.id = p.categoria_id
		      LEFT JOIN marcas m ON m.id = p.marca_id
		      LEFT JOIN skus k ON k.id = v.sku_id
		      LEFT JOIN LATERAL (
		          SELECT pi.url FROM producto_imagenes pi
		           WHERE pi.producto_id = p.id
		           ORDER BY pi.orden ASC LIMIT 1
		      ) img ON true
		      JOIN sucursales s ON s.empresa_id = $1 AND s.id = ANY($2) AND s.activo AND s.deleted_at IS NULL
		      JOIN v_stock_variantes sv ON sv.variante_id = v.id AND sv.sucursal_id = s.id
		      LEFT JOIN stock st ON st.sku_id = v.sku_id AND st.sucursal_id = s.id
		      LEFT JOIN variante_precios_sucursal vps ON vps.variante_id = v.id AND vps.sucursal_id = s.id
		     WHERE v.activo AND v.deleted_at IS NULL
		       AND ($3 = '' OR f_normalizar(p.nombre || ' ' || coalesce(v.nombre, '') || ' ' || coalesce(k.codigo, '') || ' ' || coalesce(v.codigo, ''))
		                       LIKE '%' || f_normalizar($3) || '%'
		            OR EXISTS (SELECT 1 FROM codigos_barra cb WHERE cb.variante_id = v.id AND cb.codigo LIKE '%' || trim($3) || '%'))
		       AND ($4::uuid IS NULL OR p.categoria_id = $4)
		       AND ($10::uuid IS NULL OR p.marca_id = $10)
		     GROUP BY v.id, p.id, sv.sku_id, k.codigo, p.nombre, v.nombre, cat.nombre, m.nombre, img.url, p.unidad_medida
		)
		SELECT variante_id, producto_id, sku_id, sku, producto, variante, categoria, marca, codigo, codigos_barra,
		       linea, tipo, precio_venta, imagen_url, unidad_medida,
		       total_disponible, stock_minimo_total,
		       CASE WHEN total_disponible <= 0 THEN 'SIN_STOCK'
		            WHEN stock_minimo_total > 0 AND total_disponible <= stock_minimo_total THEN 'BAJO'
		            ELSE 'OK' END AS estado_global,
		       valor_total,
		       por_sucursal,
		       norm_clave
		  FROM base
		 WHERE ($5::bool = false OR total_disponible > 0)
		   AND ($6::text IS NULL OR
		        CASE WHEN total_disponible <= 0 THEN 'SIN_STOCK'
		             WHEN stock_minimo_total > 0 AND total_disponible <= stock_minimo_total THEN 'BAJO'
		             ELSE 'OK' END = $6)
		   AND ($7::text IS NULL OR (norm_clave, variante_id) > ($7, $8::uuid))
		 ORDER BY norm_clave, variante_id
		 LIMIT $9`,
		f.EmpresaID, f.Sucursales, f.Texto, f.CategoriaID, f.SoloConStock, estado, clave, id, limite+1, f.MarcaID)
	if err != nil {
		return nil, "", Traducir(err)
	}
	type fila struct {
		it    inventario.StockGlobalItem
		clave string
	}
	fs, err := pgx.CollectRows(filas, func(row pgx.CollectableRow) (fila, error) {
		var x fila
		var est string
		var rawSuc []byte
		var val shared.Decimal
		err := row.Scan(&x.it.VarianteID, &x.it.ProductoID, &x.it.SkuID, &x.it.Sku, &x.it.Producto,
			&x.it.Variante, &x.it.Categoria, &x.it.Marca, &x.it.Codigo, &x.it.CodigosBarra,
			&x.it.Linea, &x.it.Tipo, &x.it.PrecioVenta, &x.it.ImagenURL, &x.it.UnidadMedida,
			&x.it.TotalDisponible, &x.it.StockMinimoTotal, &est, &val, &rawSuc, &x.clave)
		if err != nil {
			return x, err
		}
		if x.it.CodigosBarra == nil {
			x.it.CodigosBarra = []string{}
		}
		x.it.EstadoGlobal = inventario.EstadoStock(est)
		x.it.ValorTotal = &val
		x.it.PorSucursal, err = decodificarStockSucursales(rawSuc)
		return x, err
	})
	if err != nil {
		return nil, "", Traducir(err)
	}
	fs, sig := paginar(fs, limite, func(x fila) string { return claveACursor(x.clave, x.it.VarianteID) })
	res := make([]inventario.StockGlobalItem, len(fs))
	for i, x := range fs {
		res[i] = x.it
	}
	return res, sig, nil
}

func (r *InventarioRepo) StockProductoSucursales(ctx context.Context, empresaID, productoID shared.ID, sucursales []shared.ID) (inventario.StockProductoSucursales, error) {
	var out inventario.StockProductoSucursales
	db := Conexion(ctx, r.pool)
	err := db.QueryRow(ctx,
		`SELECT p.id, p.nombre,
		        coalesce((SELECT pi.url FROM producto_imagenes pi WHERE pi.producto_id = p.id ORDER BY pi.orden ASC LIMIT 1), '')
		   FROM productos p
		  WHERE p.id = $1 AND p.empresa_id = $2 AND p.deleted_at IS NULL`,
		productoID, empresaID).Scan(&out.ProductoID, &out.Producto, &out.ImagenURL)
	if err != nil {
		return out, Traducir(err)
	}
	out.Variantes = []inventario.StockVarianteSucursales{}
	if len(sucursales) == 0 {
		return out, nil
	}
	filas, err := db.Query(ctx,
		`SELECT v.id, coalesce(v.nombre, ''), v.sku_id, coalesce(k.codigo, ''),
		        coalesce(sum(greatest(sv.disponible, 0)), 0) AS total_disponible,
		        coalesce(sum(CASE WHEN v.factor_sku = 1 THEN sv.stock_minimo ELSE round(sv.stock_minimo / v.factor_sku, 3) END), 0) AS min_total,
		        jsonb_agg(jsonb_build_object(
		            'sucursal_id', s.id::text,
		            'sucursal', s.nombre,
		            'disponible', greatest(sv.disponible, 0)::text,
		            'stock_minimo', (CASE WHEN v.factor_sku = 1 THEN sv.stock_minimo ELSE round(sv.stock_minimo / v.factor_sku, 3) END)::text,
		            'estado_stock', sv.estado_stock,
		            'ubicacion', coalesce(st.ubicacion, ''),
		            'costo_promedio', CASE WHEN sv.costo_promedio IS NOT NULL THEN sv.costo_promedio::text ELSE NULL END
		        ) ORDER BY s.es_principal DESC, s.codigo ASC)
		   FROM producto_variantes v
		   LEFT JOIN skus k ON k.id = v.sku_id
		   JOIN sucursales s ON s.empresa_id = $1 AND s.id = ANY($3) AND s.activo AND s.deleted_at IS NULL
		   JOIN v_stock_variantes sv ON sv.variante_id = v.id AND sv.sucursal_id = s.id
		   LEFT JOIN stock st ON st.sku_id = v.sku_id AND st.sucursal_id = s.id
		  WHERE v.producto_id = $2 AND v.empresa_id = $1 AND v.deleted_at IS NULL
		  GROUP BY v.id, v.nombre, v.sku_id, k.codigo, v.orden
		  ORDER BY v.orden ASC, v.nombre ASC`,
		empresaID, productoID, sucursales)
	if err != nil {
		return out, Traducir(err)
	}
	out.Variantes, err = pgx.CollectRows(filas, func(row pgx.CollectableRow) (inventario.StockVarianteSucursales, error) {
		var x inventario.StockVarianteSucursales
		var minTotal shared.Decimal
		var rawSuc []byte
		if err := row.Scan(&x.VarianteID, &x.Variante, &x.SkuID, &x.Sku, &x.TotalDisponible, &minTotal, &rawSuc); err != nil {
			return x, err
		}
		if !x.TotalDisponible.IsPositive() {
			x.EstadoGlobal = inventario.SinStock
		} else if minTotal.IsPositive() && x.TotalDisponible.LessThanOrEqual(minTotal) {
			x.EstadoGlobal = inventario.StockBajo
		} else {
			x.EstadoGlobal = inventario.StockOK
		}
		x.PorSucursal, err = decodificarStockSucursales(rawSuc)
		return x, err
	})
	return out, Traducir(err)
}

// ConfigurarStock crea la fila de stock si no existe (con saldo 0) y fija
// mínimo, máximo y ubicación (nil = sin cambio). El trigger de protección
// permite estos campos: el saldo solo lo mueve el Kardex.
func (r *InventarioRepo) ConfigurarStock(ctx context.Context, empresaID, sucursalID, skuID shared.ID, minimo, maximo *shared.Decimal, ubicacion *string) (inventario.StockConfig, error) {
	var res inventario.StockConfig
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`INSERT INTO stock (empresa_id, sucursal_id, sku_id, stock_minimo, stock_maximo, ubicacion)
		 VALUES ($1, $2, $3, coalesce($4, 0), $5, nullif($6, ''))
		 ON CONFLICT (sucursal_id, sku_id) DO UPDATE
		    SET stock_minimo = coalesce($4, stock.stock_minimo),
		        stock_maximo = CASE WHEN $5::numeric IS NULL THEN stock.stock_maximo ELSE $5 END,
		        ubicacion    = CASE WHEN $6::text IS NULL THEN stock.ubicacion ELSE nullif($6, '') END
		 RETURNING stock_minimo, stock_maximo, coalesce(ubicacion, '')`,
		empresaID, sucursalID, skuID, minimo, maximo, ubicacion).
		Scan(&res.StockMinimo, &res.StockMaximo, &res.Ubicacion)
	return res, Traducir(err)
}

func (r *InventarioRepo) Kardex(ctx context.Context, f inventario.FiltroKardex) ([]inventario.MovimientoKardex, string, error) {
	var antesDe *int64
	if f.Cursor != "" {
		n, err := strconv.ParseInt(f.Cursor, 10, 64)
		if err != nil {
			return nil, "", shared.Validacion("Cursor inválido", shared.ErrorCampo{Campo: "query.cursor", Mensaje: "no reconocido"})
		}
		antesDe = &n
	}
	limite := limiteValido(f.Limite)
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT k.id, k.secuencia, k.fecha, k.tipo, coalesce(k.lote, ''), k.fecha_vencimiento, k.entrada, k.salida,
		        k.costo_unitario, k.costo_total, k.saldo_cantidad, k.saldo_costo_promedio, k.saldo_valorizado,
		        coalesce(k.documento_tipo, ''),
		        coalesce(CASE k.documento_tipo
		          WHEN 'VENTA' THEN (SELECT ve.serie || '-' || ve.numero FROM venta_detalles vd
		                               JOIN ventas ve ON ve.id = vd.venta_id WHERE vd.id = k.documento_detalle_id)
		          WHEN 'DEVOLUCION' THEN (SELECT 'DEV ' || ve.serie || '-' || ve.numero FROM devolucion_detalles dd
		                               JOIN devoluciones d ON d.id = dd.devolucion_id JOIN ventas ve ON ve.id = d.venta_id
		                              WHERE dd.id = k.documento_detalle_id)
		          WHEN 'COMPRA' THEN (SELECT nullif(coalesce(c.serie || '-', '') || coalesce(c.numero, ''), '')
		                               FROM compra_detalles cd JOIN compras c ON c.id = cd.compra_id WHERE cd.id = k.documento_detalle_id)
		          WHEN 'TRANSFERENCIA' THEN (SELECT 'TR-' || t.numero FROM transferencia_detalles td
		                               JOIN transferencias t ON t.id = td.transferencia_id WHERE td.id = k.documento_detalle_id)
		          WHEN 'AJUSTE' THEN (SELECT 'AJ-' || a.numero FROM ajuste_detalles ad
		                               JOIN ajustes_inventario a ON a.id = ad.ajuste_id WHERE ad.id = k.documento_detalle_id)
		          WHEN 'PRODUCCION' THEN 'PROD ' || to_char(k.fecha AT TIME ZONE 'America/Lima', 'DD/MM HH24:MI')
		        END, ''),
		        coalesce(k.usuario, ''), coalesce(k.observacion, '')
		   FROM v_kardex k
		  WHERE k.empresa_id = $1 AND k.sucursal_id = $2 AND k.sku_id = $3
		    AND ($4::date IS NULL OR (k.fecha AT TIME ZONE 'America/Lima')::date >= $4)
		    AND ($5::date IS NULL OR (k.fecha AT TIME ZONE 'America/Lima')::date <= $5)
		    AND ($6::bigint IS NULL OR k.secuencia < $6)
		  ORDER BY k.secuencia DESC
		  LIMIT $7`, f.EmpresaID, f.SucursalID, f.SkuID, f.Desde, f.Hasta, antesDe, limite+1)
	if err != nil {
		return nil, "", Traducir(err)
	}
	ms, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (inventario.MovimientoKardex, error) {
		var m inventario.MovimientoKardex
		return m, f.Scan(&m.ID, &m.Secuencia, &m.Fecha, &m.Tipo, &m.Lote, &m.FechaVencimiento, &m.Entrada, &m.Salida,
			&m.CostoUnitario, &m.CostoTotal, &m.SaldoCantidad, &m.SaldoCostoPromedio, &m.SaldoValorizado,
			&m.DocumentoTipo, &m.Documento, &m.Usuario, &m.Observacion)
	})
	if err != nil {
		return nil, "", Traducir(err)
	}
	ms, sig := paginar(ms, limite, func(m inventario.MovimientoKardex) string { return strconv.FormatInt(m.Secuencia, 10) })
	return ms, sig, nil
}

func (r *InventarioRepo) LotesPorVencer(ctx context.Context, empresaID, sucursalID shared.ID, dias *int) ([]inventario.LotePorVencer, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT lote_id, lote, fecha_vencimiento, dias_restantes, sku_id, sku, nombre, cantidad, estado
		   FROM v_lotes_por_vencer
		  WHERE empresa_id = $1 AND sucursal_id = $2
		    AND dias_restantes <= coalesce($3::int, (SELECT dias_alerta_vencimiento FROM empresa_configuracion WHERE empresa_id = $1))
		  ORDER BY fecha_vencimiento, sku`, empresaID, sucursalID, dias)
	if err != nil {
		return nil, Traducir(err)
	}
	ls, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (inventario.LotePorVencer, error) {
		var l inventario.LotePorVencer
		return l, f.Scan(&l.LoteID, &l.Lote, &l.FechaVencimiento, &l.DiasRestantes, &l.SkuID, &l.Sku, &l.Nombre, &l.Cantidad, &l.Estado)
	})
	return ls, Traducir(err)
}

func (r *InventarioRepo) Reposicion(ctx context.Context, empresaID, sucursalID shared.ID) ([]inventario.Reposicion, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT sku_id, sku, nombre, unidad_base, cantidad, stock_minimo, stock_maximo, cantidad_sugerida
		   FROM v_reponer_pronto WHERE empresa_id = $1 AND sucursal_id = $2
		  ORDER BY cantidad - stock_minimo, sku`, empresaID, sucursalID)
	if err != nil {
		return nil, Traducir(err)
	}
	rs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (inventario.Reposicion, error) {
		var x inventario.Reposicion
		return x, f.Scan(&x.SkuID, &x.Sku, &x.Nombre, &x.UnidadBase, &x.Cantidad, &x.StockMinimo, &x.StockMaximo, &x.CantidadSugerida)
	})
	return rs, Traducir(err)
}

func (r *InventarioRepo) Saldo(ctx context.Context, sucursalID, skuID shared.ID, loteID *shared.ID) (shared.Decimal, error) {
	var s shared.Decimal
	sql := `SELECT coalesce((SELECT cantidad FROM stock WHERE sucursal_id = $1 AND sku_id = $2 FOR UPDATE), 0)`
	args := []any{sucursalID, skuID}
	if loteID != nil {
		sql = `SELECT coalesce((SELECT cantidad FROM stock_lotes WHERE sucursal_id = $1 AND sku_id = $2 AND lote_id = $3 FOR UPDATE), 0)`
		args = append(args, *loteID)
	}
	err := Conexion(ctx, r.pool).QueryRow(ctx, sql, args...).Scan(&s)
	return s, Traducir(err)
}

func (r *InventarioRepo) AsegurarLote(ctx context.Context, empresaID, skuID shared.ID, codigo string, venc, fab *time.Time) (shared.ID, error) {
	var id shared.ID
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`INSERT INTO lotes (empresa_id, sku_id, codigo, fecha_vencimiento, fecha_fabricacion)
		 VALUES ($1, $2, upper(btrim($3)), $4, $5)
		 ON CONFLICT (sku_id, codigo) DO UPDATE
		    SET fecha_vencimiento = coalesce(lotes.fecha_vencimiento, EXCLUDED.fecha_vencimiento),
		        fecha_fabricacion = coalesce(lotes.fecha_fabricacion, EXCLUDED.fecha_fabricacion)
		 RETURNING id`, empresaID, skuID, codigo, venc, fab).Scan(&id)
	return id, Traducir(err)
}

// ---------------------------------------------------------------- Ajustes

func (r *InventarioRepo) CrearAjuste(ctx context.Context, a inventario.Ajuste) error {
	db := Conexion(ctx, r.pool)
	if _, err := db.Exec(ctx,
		`INSERT INTO ajustes_inventario (id, empresa_id, sucursal_id, tipo, motivo, usuario_id) VALUES ($1, $2, $3, $4, $5, $6)`,
		a.ID, a.EmpresaID, a.SucursalID, string(a.Tipo), nuloSiVacio(a.Motivo), a.UsuarioID); err != nil {
		return Traducir(err)
	}
	for _, d := range a.Detalles {
		if _, err := db.Exec(ctx,
			`INSERT INTO ajuste_detalles (id, empresa_id, ajuste_id, sku_id, lote_id, cantidad_sistema, cantidad_fisica,
			                             diferencia, costo_unitario, observacion)
			 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)`,
			d.ID, a.EmpresaID, a.ID, d.SkuID, d.LoteID, d.CantidadSistema, d.CantidadFisica, d.Diferencia,
			d.CostoUnitario, nuloSiVacio(d.Observacion)); err != nil {
			return Traducir(err)
		}
	}
	return nil
}

func (r *InventarioRepo) AplicarAjuste(ctx context.Context, id, usuarioID shared.ID) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `SELECT fn_aplicar_ajuste($1, $2)`, id, usuarioID)
	return Traducir(err)
}

const consultaAjuste = `SELECT a.id, a.empresa_id, a.sucursal_id, a.numero, a.tipo, a.estado, coalesce(a.motivo, ''), a.usuario_id,
	trim(u.nombres || ' ' || coalesce(u.apellidos, '')), a.aplicado_en, a.created_at
	FROM ajustes_inventario a JOIN usuarios u ON u.id = a.usuario_id`

func escanearAjuste(f escaner) (inventario.Ajuste, error) {
	var a inventario.Ajuste
	err := f.Scan(&a.ID, &a.EmpresaID, &a.SucursalID, &a.Numero, &a.Tipo, &a.Estado, &a.Motivo, &a.UsuarioID, &a.Usuario, &a.AplicadoEn, &a.CreatedAt)
	return a, err
}

func (r *InventarioRepo) Ajuste(ctx context.Context, empresaID, id shared.ID) (inventario.Ajuste, error) {
	a, err := escanearAjuste(Conexion(ctx, r.pool).QueryRow(ctx, consultaAjuste+` WHERE a.id = $1 AND a.empresa_id = $2`, id, empresaID))
	if err != nil {
		return a, Traducir(err)
	}
	as := []inventario.Ajuste{a}
	return as[0], r.detallesAjuste(ctx, as)
}

func (r *InventarioRepo) Ajustes(ctx context.Context, f inventario.FiltroDocumentos) ([]inventario.Ajuste, string, error) {
	desde, err := cursorAID(f.Cursor)
	if err != nil {
		return nil, "", err
	}
	limite := limiteValido(f.Limite)
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaAjuste+`
		WHERE a.empresa_id = $1 AND a.sucursal_id = $2
		  AND ($3::date IS NULL OR (a.created_at AT TIME ZONE 'America/Lima')::date >= $3)
		  AND ($4::date IS NULL OR (a.created_at AT TIME ZONE 'America/Lima')::date <= $4)
		  AND ($5::uuid IS NULL OR a.id < $5)
		ORDER BY a.id DESC LIMIT $6`, f.EmpresaID, f.SucursalID, f.Desde, f.Hasta, desde, limite+1)
	if err != nil {
		return nil, "", Traducir(err)
	}
	as, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (inventario.Ajuste, error) { return escanearAjuste(f) })
	if err != nil {
		return nil, "", Traducir(err)
	}
	as, sig := paginar(as, limite, func(a inventario.Ajuste) string { return idACursor(a.ID) })
	return as, sig, r.detallesAjuste(ctx, as)
}

func (r *InventarioRepo) detallesAjuste(ctx context.Context, as []inventario.Ajuste) error {
	if len(as) == 0 {
		return nil
	}
	ids, pos := make([]shared.ID, len(as)), map[shared.ID]int{}
	for i, a := range as {
		ids[i], pos[a.ID] = a.ID, i
	}
	return recorrer(ctx, Conexion(ctx, r.pool),
		`SELECT d.ajuste_id, d.id, d.sku_id, k.codigo, d.lote_id, coalesce(l.codigo, ''), d.cantidad_sistema, d.cantidad_fisica,
		        d.diferencia, d.costo_unitario, coalesce(d.observacion, '')
		   FROM ajuste_detalles d JOIN skus k ON k.id = d.sku_id LEFT JOIN lotes l ON l.id = d.lote_id
		  WHERE d.ajuste_id = ANY($1) ORDER BY d.created_at, d.id`, []any{ids}, func(f pgx.Rows) error {
			var aid shared.ID
			var d inventario.DetalleAjuste
			if err := f.Scan(&aid, &d.ID, &d.SkuID, &d.Sku, &d.LoteID, &d.Lote, &d.CantidadSistema, &d.CantidadFisica,
				&d.Diferencia, &d.CostoUnitario, &d.Observacion); err != nil {
				return err
			}
			as[pos[aid]].Detalles = append(as[pos[aid]].Detalles, d)
			return nil
		})
}

// ---------------------------------------------------------------- Transferencias

func (r *InventarioRepo) CrearTransferencia(ctx context.Context, t inventario.Transferencia) error {
	db := Conexion(ctx, r.pool)
	if _, err := db.Exec(ctx,
		`INSERT INTO transferencias (id, empresa_id, sucursal_origen_id, sucursal_destino_id, creado_por, observaciones)
		 VALUES ($1, $2, $3, $4, $5, $6)`,
		t.ID, t.EmpresaID, t.SucursalOrigenID, t.SucursalDestinoID, t.CreadoPorID, nuloSiVacio(t.Observaciones)); err != nil {
		return Traducir(err)
	}
	for _, d := range t.Detalles {
		if _, err := db.Exec(ctx,
			`INSERT INTO transferencia_detalles (id, empresa_id, transferencia_id, sku_id, lote_id, cantidad_enviada)
			 VALUES ($1, $2, $3, $4, $5, $6)`, d.ID, t.EmpresaID, t.ID, d.SkuID, d.LoteID, d.CantidadEnviada); err != nil {
			return Traducir(err)
		}
	}
	return nil
}

func (r *InventarioRepo) DespacharTransferencia(ctx context.Context, id, usuarioID shared.ID) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `SELECT fn_despachar_transferencia($1, $2)`, id, usuarioID)
	return Traducir(err)
}

func (r *InventarioRepo) RecibirTransferencia(ctx context.Context, id, usuarioID shared.ID, recibidos map[shared.ID]shared.Decimal) error {
	var datos []byte
	if recibidos != nil {
		m := map[string]string{}
		for k, v := range recibidos {
			m[k.String()] = v.String()
		}
		datos, _ = json.Marshal(m)
	}
	_, err := Conexion(ctx, r.pool).Exec(ctx, `SELECT fn_recibir_transferencia($1, $2, $3::jsonb)`, id, usuarioID, datos)
	return Traducir(err)
}

const consultaTransferencia = `SELECT t.id, t.empresa_id, t.numero, t.sucursal_origen_id, so.nombre, t.sucursal_destino_id, sd.nombre,
	t.estado, t.creado_por, trim(u.nombres || ' ' || coalesce(u.apellidos, '')), t.enviado_en, t.recibido_en,
	coalesce(t.observaciones, ''), t.created_at
	FROM transferencias t
	JOIN sucursales so ON so.id = t.sucursal_origen_id
	JOIN sucursales sd ON sd.id = t.sucursal_destino_id
	JOIN usuarios u ON u.id = t.creado_por`

func escanearTransferencia(f escaner) (inventario.Transferencia, error) {
	var t inventario.Transferencia
	err := f.Scan(&t.ID, &t.EmpresaID, &t.Numero, &t.SucursalOrigenID, &t.SucursalOrigen, &t.SucursalDestinoID, &t.SucursalDestino,
		&t.Estado, &t.CreadoPorID, &t.CreadoPor, &t.EnviadoEn, &t.RecibidoEn, &t.Observaciones, &t.CreatedAt)
	return t, err
}

func (r *InventarioRepo) Transferencia(ctx context.Context, empresaID, id shared.ID) (inventario.Transferencia, error) {
	t, err := escanearTransferencia(Conexion(ctx, r.pool).QueryRow(ctx,
		consultaTransferencia+` WHERE t.id = $1 AND t.empresa_id = $2`, id, empresaID))
	if err != nil {
		return t, Traducir(err)
	}
	ts := []inventario.Transferencia{t}
	err = r.detallesTransferencia(ctx, ts)
	return ts[0], err
}

func (r *InventarioRepo) Transferencias(ctx context.Context, f inventario.FiltroDocumentos) ([]inventario.Transferencia, string, error) {
	desde, err := cursorAID(f.Cursor)
	if err != nil {
		return nil, "", err
	}
	limite := limiteValido(f.Limite)
	filtroDir := `(t.sucursal_origen_id = $2 OR t.sucursal_destino_id = $2)`
	switch strings.ToUpper(f.Direccion) {
	case "ENVIADAS":
		filtroDir = `t.sucursal_origen_id = $2`
	case "RECIBIDAS":
		filtroDir = `t.sucursal_destino_id = $2`
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaTransferencia+`
		WHERE t.empresa_id = $1 AND `+filtroDir+`
		  AND ($3 = '' OR t.estado = $3)
		  AND ($4::uuid IS NULL OR t.id < $4)
		ORDER BY t.id DESC LIMIT $5`, f.EmpresaID, f.SucursalID, f.Estado, desde, limite+1)
	if err != nil {
		return nil, "", Traducir(err)
	}
	ts, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (inventario.Transferencia, error) { return escanearTransferencia(f) })
	if err != nil {
		return nil, "", Traducir(err)
	}
	ts, sig := paginar(ts, limite, func(t inventario.Transferencia) string { return idACursor(t.ID) })
	return ts, sig, r.detallesTransferencia(ctx, ts)
}

func (r *InventarioRepo) detallesTransferencia(ctx context.Context, ts []inventario.Transferencia) error {
	if len(ts) == 0 {
		return nil
	}
	ids, pos := make([]shared.ID, len(ts)), map[shared.ID]int{}
	for i, t := range ts {
		ids[i], pos[t.ID] = t.ID, i
	}
	return recorrer(ctx, Conexion(ctx, r.pool),
		`SELECT d.transferencia_id, d.id, d.sku_id, k.codigo, k.nombre, d.lote_id, coalesce(l.codigo, ''),
		        d.cantidad_enviada, d.cantidad_recibida, d.costo_unitario
		   FROM transferencia_detalles d JOIN skus k ON k.id = d.sku_id LEFT JOIN lotes l ON l.id = d.lote_id
		  WHERE d.transferencia_id = ANY($1) ORDER BY d.created_at, d.id`, []any{ids}, func(f pgx.Rows) error {
			var tid shared.ID
			var d inventario.DetalleTransferencia
			if err := f.Scan(&tid, &d.ID, &d.SkuID, &d.Sku, &d.Nombre, &d.LoteID, &d.Lote, &d.CantidadEnviada,
				&d.CantidadRecibida, &d.CostoUnitario); err != nil {
				return err
			}
			ts[pos[tid]].Detalles = append(ts[pos[tid]].Detalles, d)
			return nil
		})
}

// ---------------------------------------------------------------- Compras

func (r *InventarioRepo) CrearCompra(ctx context.Context, c inventario.Compra) error {
	db := Conexion(ctx, r.pool)
	var ocr []byte
	if c.DatosOCR != nil {
		ocr, _ = json.Marshal(c.DatosOCR)
	}
	if _, err := db.Exec(ctx,
		`INSERT INTO compras (id, empresa_id, sucursal_id, proveedor_id, tipo_documento, serie, numero, fecha_emision,
		                     fecha_vencimiento, moneda, tipo_cambio, condicion_pago, subtotal, otros_cargos, total,
		                     origen, archivo_url, datos_ocr, usuario_id, observaciones)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18::jsonb, $19, $20)`,
		c.ID, c.EmpresaID, c.SucursalID, c.ProveedorID, c.TipoDocumento, nuloSiVacio(c.Serie), nuloSiVacio(c.Numero),
		c.FechaEmision, c.FechaVencimiento, c.Moneda, c.TipoCambio, c.CondicionPago, c.Subtotal, c.OtrosCargos,
		c.Total, c.Origen, nuloSiVacio(c.ArchivoURL), ocr, c.UsuarioID, nuloSiVacio(c.Observaciones)); err != nil {
		return Traducir(err)
	}
	for _, d := range c.Detalles {
		if _, err := db.Exec(ctx,
			`INSERT INTO compra_detalles (id, empresa_id, compra_id, item, variante_id, descripcion, cantidad, costo_unitario,
			                             descuento, subtotal, total, codigo_lote, fecha_vencimiento, actualizar_costo,
			                             precio_venta_sugerido)
			 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15)`,
			d.ID, c.EmpresaID, c.ID, d.Item, d.VarianteID, d.Descripcion, d.Cantidad, d.CostoUnitario, d.Descuento,
			d.Subtotal, d.Total, nuloSiVacio(d.CodigoLote), d.FechaVencimiento, d.ActualizarCosto,
			d.PrecioVentaSugerido); err != nil {
			return Traducir(err)
		}
	}
	return nil
}

func (r *InventarioRepo) RegistrarCompra(ctx context.Context, id, usuarioID shared.ID) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `SELECT fn_registrar_compra($1, $2)`, id, usuarioID)
	return Traducir(err)
}

func (r *InventarioRepo) AnularCompra(ctx context.Context, id, usuarioID shared.ID, motivo string) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `SELECT fn_anular_compra($1, $2, $3)`, id, usuarioID, motivo)
	return Traducir(err)
}

const consultaCompra = `SELECT c.id, c.empresa_id, c.sucursal_id, c.proveedor_id, coalesce(p.razon_social, ''), c.tipo_documento,
	coalesce(c.serie, ''), coalesce(c.numero, ''), c.fecha_emision, c.fecha_vencimiento, c.moneda, c.tipo_cambio,
	c.condicion_pago, c.subtotal, c.otros_cargos, c.total, c.monto_pagado, c.estado, c.origen,
	coalesce(c.archivo_url, ''), coalesce(c.observaciones, ''), c.usuario_id, c.registrada_en
	FROM compras c LEFT JOIN proveedores p ON p.id = c.proveedor_id`

func escanearCompra(f escaner) (inventario.Compra, error) {
	var c inventario.Compra
	err := f.Scan(&c.ID, &c.EmpresaID, &c.SucursalID, &c.ProveedorID, &c.Proveedor, &c.TipoDocumento, &c.Serie, &c.Numero,
		&c.FechaEmision, &c.FechaVencimiento, &c.Moneda, &c.TipoCambio, &c.CondicionPago, &c.Subtotal,
		&c.OtrosCargos, &c.Total, &c.MontoPagado, &c.Estado, &c.Origen, &c.ArchivoURL, &c.Observaciones, &c.UsuarioID,
		&c.RegistradaEn)
	return c, err
}

func (r *InventarioRepo) Compra(ctx context.Context, empresaID, id shared.ID) (inventario.Compra, error) {
	c, err := escanearCompra(Conexion(ctx, r.pool).QueryRow(ctx, consultaCompra+` WHERE c.id = $1 AND c.empresa_id = $2`, id, empresaID))
	if err != nil {
		return c, Traducir(err)
	}
	cs := []inventario.Compra{c}
	err = r.detallesCompra(ctx, cs)
	return cs[0], err
}

func (r *InventarioRepo) Compras(ctx context.Context, f inventario.FiltroDocumentos) ([]inventario.Compra, string, error) {
	desde, err := cursorAID(f.Cursor)
	if err != nil {
		return nil, "", err
	}
	limite := limiteValido(f.Limite)
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaCompra+`
		WHERE c.empresa_id = $1 AND c.sucursal_id = $2
		  AND ($3::uuid IS NULL OR c.proveedor_id = $3)
		  AND ($4::date IS NULL OR c.fecha_emision >= $4)
		  AND ($5::date IS NULL OR c.fecha_emision <= $5)
		  AND ($6::uuid IS NULL OR c.id < $6)
		ORDER BY c.id DESC LIMIT $7`, f.EmpresaID, f.SucursalID, f.ProveedorID, f.Desde, f.Hasta, desde, limite+1)
	if err != nil {
		return nil, "", Traducir(err)
	}
	cs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (inventario.Compra, error) { return escanearCompra(f) })
	if err != nil {
		return nil, "", Traducir(err)
	}
	cs, sig := paginar(cs, limite, func(c inventario.Compra) string { return idACursor(c.ID) })
	return cs, sig, r.detallesCompra(ctx, cs)
}

func (r *InventarioRepo) detallesCompra(ctx context.Context, cs []inventario.Compra) error {
	if len(cs) == 0 {
		return nil
	}
	ids, pos := make([]shared.ID, len(cs)), map[shared.ID]int{}
	for i, c := range cs {
		ids[i], pos[c.ID] = c.ID, i
	}
	return recorrer(ctx, Conexion(ctx, r.pool),
		`SELECT d.compra_id, d.id, d.item, d.variante_id, coalesce(d.descripcion, ''), d.cantidad, d.costo_unitario, d.descuento,
		        d.subtotal, d.total, coalesce(l.codigo, d.codigo_lote, ''), coalesce(l.fecha_vencimiento, d.fecha_vencimiento),
		        d.actualizar_costo, d.precio_venta_sugerido
		   FROM compra_detalles d LEFT JOIN lotes l ON l.id = d.lote_id
		  WHERE d.compra_id = ANY($1) ORDER BY d.item`, []any{ids}, func(f pgx.Rows) error {
			var cid shared.ID
			var d inventario.DetalleCompra
			if err := f.Scan(&cid, &d.ID, &d.Item, &d.VarianteID, &d.Descripcion, &d.Cantidad, &d.CostoUnitario, &d.Descuento,
				&d.Subtotal, &d.Total, &d.CodigoLote, &d.FechaVencimiento, &d.ActualizarCosto, &d.PrecioVentaSugerido); err != nil {
				return err
			}
			cs[pos[cid]].Detalles = append(cs[pos[cid]].Detalles, d)
			return nil
		})
}

// ---------------------------------------------------------------- Producciones

const consultaProduccion = `SELECT pr.id, pr.empresa_id, pr.sucursal_id, pr.variante_id,
	CASE WHEN coalesce(v.nombre, '') IN ('', 'Principal') THEN p.nombre ELSE p.nombre || ' · ' || v.nombre END,
	pr.cantidad, pr.costo_total, pr.costo_unitario, coalesce(pr.observacion, ''),
	trim(u.nombres || ' ' || coalesce(u.apellidos, '')), pr.fecha
	FROM producciones pr
	JOIN producto_variantes v ON v.id = pr.variante_id
	JOIN productos p ON p.id = v.producto_id
	JOIN usuarios u ON u.id = pr.usuario_id`

func escanearProduccion(f escaner) (inventario.Produccion, error) {
	var x inventario.Produccion
	err := f.Scan(&x.ID, &x.EmpresaID, &x.SucursalID, &x.VarianteID, &x.Producto, &x.Cantidad, &x.CostoTotal,
		&x.CostoUnitario, &x.Observacion, &x.Usuario, &x.Fecha)
	return x, err
}

// RegistrarProduccion delega en fn_registrar_produccion (receta FEFO + entrada al costo real, todo o nada).
func (r *InventarioRepo) RegistrarProduccion(ctx context.Context, p inventario.Produccion, usuarioID shared.ID) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `SELECT fn_registrar_produccion($1, $2, $3, $4, $5, $6, $7)`,
		p.ID, p.EmpresaID, p.SucursalID, p.VarianteID, p.Cantidad, usuarioID, nuloSiVacio(p.Observacion))
	return Traducir(err)
}

func (r *InventarioRepo) Produccion(ctx context.Context, empresaID, id shared.ID) (inventario.Produccion, error) {
	x, err := escanearProduccion(Conexion(ctx, r.pool).QueryRow(ctx,
		consultaProduccion+` WHERE pr.id = $1 AND pr.empresa_id = $2`, id, empresaID))
	return x, Traducir(err)
}

func (r *InventarioRepo) Producciones(ctx context.Context, f inventario.FiltroDocumentos) ([]inventario.Produccion, string, error) {
	desde, err := cursorAID(f.Cursor)
	if err != nil {
		return nil, "", err
	}
	limite := limiteValido(f.Limite)
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaProduccion+`
		WHERE pr.empresa_id = $1 AND pr.sucursal_id = $2
		  AND ($3::date IS NULL OR pr.fecha_negocio >= $3)
		  AND ($4::date IS NULL OR pr.fecha_negocio <= $4)
		  AND ($5::uuid IS NULL OR pr.id < $5)
		ORDER BY pr.id DESC LIMIT $6`, f.EmpresaID, f.SucursalID, f.Desde, f.Hasta, desde, limite+1)
	if err != nil {
		return nil, "", Traducir(err)
	}
	xs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (inventario.Produccion, error) { return escanearProduccion(f) })
	if err != nil {
		return nil, "", Traducir(err)
	}
	xs, sig := paginar(xs, limite, func(x inventario.Produccion) string { return idACursor(x.ID) })
	return xs, sig, nil
}

// SucursalesActivas: todas las sedes activas de la empresa (para quien mueve stock entre ellas).
func (r *InventarioRepo) SucursalesActivas(ctx context.Context, empresaID shared.ID) ([]shared.ID, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT id FROM sucursales WHERE empresa_id = $1 AND activo AND deleted_at IS NULL ORDER BY codigo`, empresaID)
	if err != nil {
		return nil, Traducir(err)
	}
	ids, err := pgx.CollectRows(filas, pgx.RowTo[shared.ID])
	return ids, Traducir(err)
}
