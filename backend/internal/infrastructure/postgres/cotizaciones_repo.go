package postgres

import (
	"context"
	"strconv"
	"strings"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	domain "culturafit/backend/internal/domain/cotizaciones"
	"culturafit/backend/internal/domain/shared"
)

type CotizacionesRepo struct{ base }

func NuevoCotizacionesRepo(p *pgxpool.Pool) *CotizacionesRepo { return &CotizacionesRepo{base{p}} }

var _ domain.Repositorio = (*CotizacionesRepo)(nil)

func (r *CotizacionesRepo) SiguienteNumero(ctx context.Context, empresaID shared.ID) (string, error) {
	var num string
	err := Conexion(ctx, r.pool).QueryRow(ctx, `SELECT fn_siguiente_numero_cotizacion($1)`, empresaID).Scan(&num)
	return num, Traducir(err)
}

func (r *CotizacionesRepo) Insertar(ctx context.Context, c domain.Cotizacion) error {
	db := Conexion(ctx, r.pool)
	var cliID *shared.ID
	var cliTipo, cliNum, cliNombre, cliTel string
	if c.Cliente != nil {
		cliID = c.Cliente.ID
		cliTipo = c.Cliente.TipoDocumento
		cliNum = c.Cliente.NumeroDocumento
		cliNombre = c.Cliente.Nombre
		cliTel = c.Cliente.Telefono
	}
	_, err := db.Exec(ctx, `
		INSERT INTO cotizaciones (id, empresa_id, sucursal_id, usuario_id, vendedor_id, cliente_id,
		                          cliente_tipo_documento, cliente_numero_documento, cliente_nombre, cliente_telefono,
		                          numero, fecha_emision, fecha_vencimiento, moneda, subtotal, descuento_items,
		                          descuento_global, total, estado, observaciones, terminos)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18, $19, $20, $21)`,
		c.ID, c.EmpresaID, c.SucursalID, c.UsuarioID, c.VendedorID, cliID,
		nuloSiVacio(cliTipo), nuloSiVacio(cliNum), nuloSiVacio(cliNombre), nuloSiVacio(cliTel),
		c.Numero, c.FechaEmision, c.FechaVencimiento, c.Moneda, c.Subtotal, c.DescuentoItems,
		c.DescuentoGlobal, c.Total, string(c.Estado), nuloSiVacio(c.Observaciones), nuloSiVacio(c.Terminos))
	if err != nil {
		return Traducir(err)
	}
	for _, l := range c.Lineas {
		_, err = db.Exec(ctx, `
			INSERT INTO cotizacion_detalles (id, empresa_id, cotizacion_id, item, variante_id, producto_id, codigo,
			                                 descripcion, unidad_medida, cantidad, precio_unitario, descuento, total)
			VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13)`,
			l.ID, c.EmpresaID, c.ID, l.Item, l.VarianteID, l.ProductoID, nuloSiVacio(l.Codigo),
			l.Descripcion, l.UnidadMedida, l.Cantidad, l.PrecioUnitario, l.Descuento, l.Total)
		if err != nil {
			return Traducir(err)
		}
	}
	return nil
}

func (r *CotizacionesRepo) Actualizar(ctx context.Context, c domain.Cotizacion) error {
	db := Conexion(ctx, r.pool)
	var cliID *shared.ID
	var cliTipo, cliNum, cliNombre, cliTel string
	if c.Cliente != nil {
		cliID = c.Cliente.ID
		cliTipo = c.Cliente.TipoDocumento
		cliNum = c.Cliente.NumeroDocumento
		cliNombre = c.Cliente.Nombre
		cliTel = c.Cliente.Telefono
	}
	_, err := db.Exec(ctx, `
		UPDATE cotizaciones
		   SET vendedor_id = $3, cliente_id = $4, cliente_tipo_documento = $5,
		       cliente_numero_documento = $6, cliente_nombre = $7, cliente_telefono = $8,
		       fecha_vencimiento = $9, subtotal = $10, descuento_items = $11,
		       descuento_global = $12, total = $13, estado = $14,
		       observaciones = $15, terminos = $16
		 WHERE id = $1 AND empresa_id = $2`,
		c.ID, c.EmpresaID, c.VendedorID, cliID, nuloSiVacio(cliTipo),
		nuloSiVacio(cliNum), nuloSiVacio(cliNombre), nuloSiVacio(cliTel),
		c.FechaVencimiento, c.Subtotal, c.DescuentoItems, c.DescuentoGlobal, c.Total,
		string(c.Estado), nuloSiVacio(c.Observaciones), nuloSiVacio(c.Terminos))
	if err != nil {
		return Traducir(err)
	}
	if _, err := db.Exec(ctx, `DELETE FROM cotizacion_detalles WHERE cotizacion_id = $1`, c.ID); err != nil {
		return Traducir(err)
	}
	for _, l := range c.Lineas {
		_, err = db.Exec(ctx, `
			INSERT INTO cotizacion_detalles (id, empresa_id, cotizacion_id, item, variante_id, producto_id, codigo,
			                                 descripcion, unidad_medida, cantidad, precio_unitario, descuento, total)
			VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13)`,
			l.ID, c.EmpresaID, c.ID, l.Item, l.VarianteID, l.ProductoID, nuloSiVacio(l.Codigo),
			l.Descripcion, l.UnidadMedida, l.Cantidad, l.PrecioUnitario, l.Descuento, l.Total)
		if err != nil {
			return Traducir(err)
		}
	}
	return nil
}

func (r *CotizacionesRepo) ActualizarEstado(ctx context.Context, empresaID, id shared.ID, estado domain.Estado, ventaID *shared.ID) error {
	extra := ""
	if estado == domain.EstadoConvertida {
		extra = " AND estado NOT IN ('CONVERTIDA', 'ANULADA', 'RECHAZADA')"
	}
	tag, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE cotizaciones SET estado = $3, venta_id = coalesce($4, venta_id) WHERE id = $1 AND empresa_id = $2`+extra,
		id, empresaID, string(estado), ventaID)
	if err == nil && tag.RowsAffected() == 0 {
		if estado == domain.EstadoConvertida {
			return shared.Conflicto(shared.CodigoYaAplicado, "La cotización ya fue convertida o anulada")
		}
		return shared.NoEncontrado("Cotización no encontrada")
	}
	return Traducir(err)
}

func (r *CotizacionesRepo) PorID(ctx context.Context, empresaID, id shared.ID) (domain.Cotizacion, error) {
	db := Conexion(ctx, r.pool)
	var c domain.Cotizacion
	var est string
	var cliID *shared.ID
	var cliTipo, cliNum, cliNombre, cliTel string
	err := db.QueryRow(ctx, `
		SELECT c.id, c.empresa_id, c.sucursal_id, s.nombre, c.usuario_id,
		       trim(u.nombres || ' ' || coalesce(u.apellidos, '')), c.vendedor_id,
		       c.cliente_id, coalesce(c.cliente_tipo_documento, ''), coalesce(c.cliente_numero_documento, ''),
		       coalesce(c.cliente_nombre, ''), coalesce(c.cliente_telefono, ''),
		       c.numero, c.fecha_emision, c.fecha_vencimiento, c.moneda,
		       c.subtotal, c.descuento_items, c.descuento_global, c.total,
		       c.estado, c.venta_id, coalesce(c.observaciones, ''), coalesce(c.terminos, '')
		  FROM cotizaciones c
		  JOIN sucursales s ON s.id = c.sucursal_id
		  JOIN usuarios u ON u.id = c.usuario_id
		 WHERE c.id = $1 AND c.empresa_id = $2`, id, empresaID).
		Scan(&c.ID, &c.EmpresaID, &c.SucursalID, &c.SucursalNombre, &c.UsuarioID, &c.UsuarioNombre, &c.VendedorID,
			&cliID, &cliTipo, &cliNum, &cliNombre, &cliTel,
			&c.Numero, &c.FechaEmision, &c.FechaVencimiento, &c.Moneda,
			&c.Subtotal, &c.DescuentoItems, &c.DescuentoGlobal, &c.Total,
			&est, &c.VentaID, &c.Observaciones, &c.Terminos)
	if err != nil {
		return c, Traducir(err)
	}
	c.Estado = domain.Estado(est)
	if cliID != nil || cliNombre != "" || cliNum != "" || cliTel != "" {
		c.Cliente = &domain.Cliente{
			ID: cliID, TipoDocumento: cliTipo, NumeroDocumento: cliNum, Nombre: cliNombre, Telefono: cliTel,
		}
	}
	err = recorrer(ctx, db, `
		SELECT id, item, variante_id, producto_id, coalesce(codigo, ''), descripcion, unidad_medida,
		       cantidad, precio_unitario, descuento, total
		  FROM cotizacion_detalles WHERE cotizacion_id = $1 ORDER BY item`, []any{id}, func(f pgx.Rows) error {
		var l domain.Linea
		if err := f.Scan(&l.ID, &l.Item, &l.VarianteID, &l.ProductoID, &l.Codigo, &l.Descripcion, &l.UnidadMedida,
			&l.Cantidad, &l.PrecioUnitario, &l.Descuento, &l.Total); err != nil {
			return err
		}
		c.Lineas = append(c.Lineas, l)
		return nil
	})
	return c, Traducir(err)
}

func (r *CotizacionesRepo) Listar(ctx context.Context, f domain.Filtro) ([]domain.Resumen, string, error) {
	limite := limiteValido(f.Limite)
	conds := []string{"c.empresa_id = $1", "c.sucursal_id = $2"}
	args := []any{f.EmpresaID, f.SucursalID}
	arg := func(v any) string {
		args = append(args, v)
		return "$" + strconv.Itoa(len(args))
	}
	if f.Estado != nil {
		conds = append(conds, "c.estado = "+arg(string(*f.Estado)))
	}
	if f.Desde != nil {
		conds = append(conds, "(c.fecha_emision AT TIME ZONE 'America/Lima')::date >= "+arg(*f.Desde)+"::date")
	}
	if f.Hasta != nil {
		conds = append(conds, "(c.fecha_emision AT TIME ZONE 'America/Lima')::date <= "+arg(*f.Hasta)+"::date")
	}
	if q := strings.TrimSpace(f.Texto); q != "" {
		p := arg("%" + q + "%")
		conds = append(conds, "(f_normalizar(c.numero || ' ' || coalesce(c.cliente_nombre, '')) LIKE f_normalizar("+p+"))")
	}
	cf, ci, err := cursorAFecha(f.Cursor)
	if err != nil {
		return nil, "", err
	}
	if cf != nil && ci != nil {
		pf, pi := arg(*cf), arg(*ci)
		conds = append(conds, "(c.fecha_emision, c.id) < ("+pf+", "+pi+")")
	}
	q := `SELECT c.id, c.numero, c.estado, c.fecha_emision, c.fecha_vencimiento, c.sucursal_id, s.nombre,
	             trim(u.nombres || ' ' || coalesce(u.apellidos, '')),
	             coalesce(c.cliente_nombre, ''), coalesce(c.cliente_telefono, ''), c.total, c.venta_id
	        FROM cotizaciones c
	        JOIN sucursales s ON s.id = c.sucursal_id
	        JOIN usuarios u ON u.id = c.usuario_id
	       WHERE ` + strings.Join(conds, " AND ") + `
	       ORDER BY c.fecha_emision DESC, c.id DESC
	       LIMIT ` + arg(limite+1)
	filas, err := Conexion(ctx, r.pool).Query(ctx, q, args...)
	if err != nil {
		return nil, "", Traducir(err)
	}
	var items []domain.Resumen
	defer filas.Close()
	for filas.Next() {
		var x domain.Resumen
		var est string
		if err := filas.Scan(&x.ID, &x.Numero, &est, &x.FechaEmision, &x.FechaVencimiento, &x.SucursalID, &x.SucursalNombre,
			&x.UsuarioNombre, &x.ClienteNombre, &x.ClienteTelefono, &x.Total, &x.VentaID); err != nil {
			return nil, "", Traducir(err)
		}
		x.Estado = domain.Estado(est)
		items = append(items, x)
	}
	if err := filas.Err(); err != nil {
		return nil, "", Traducir(err)
	}
	var sig string
	if len(items) > limite {
		items = items[:limite]
		ult := items[len(items)-1]
		sig = fechaACursor(ult.FechaEmision, ult.ID)
	}
	return items, sig, nil
}
