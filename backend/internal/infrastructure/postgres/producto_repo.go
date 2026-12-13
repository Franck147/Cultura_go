package postgres

import (
	"context"
	"strings"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"culturafit/backend/internal/domain/catalogo"
	"culturafit/backend/internal/domain/shared"
)

type ProductoRepo struct{ base }

func NuevoProductoRepo(p *pgxpool.Pool) *ProductoRepo { return &ProductoRepo{base{p}} }

var _ catalogo.ProductoRepositorio = (*ProductoRepo)(nil)

const consultaProducto = `SELECT p.id, p.empresa_id, p.tipo, p.nombre, coalesce(p.nombre_corto, ''), coalesce(p.descripcion, ''),
	p.categoria_id, coalesce(c.nombre, ''), p.marca_id, coalesce(m.nombre, ''), p.unidad_medida,
	p.tiene_variantes, p.activo, p.created_at, p.updated_at, f_normalizar(p.nombre),
	p.linea, coalesce(p.preparacion, ''), p.rendimiento, coalesce(p.procedencia, '')
	FROM productos p
	LEFT JOIN categorias c ON c.id = p.categoria_id
	LEFT JOIN marcas m ON m.id = p.marca_id`

type filaProducto struct {
	p     catalogo.Producto
	clave string
}

func escanearProducto(f escaner) (filaProducto, error) {
	var x filaProducto
	p := &x.p
	err := f.Scan(&p.ID, &p.EmpresaID, &p.Tipo, &p.Nombre, &p.NombreCorto, &p.Descripcion, &p.CategoriaID, &p.CategoriaNombre,
		&p.MarcaID, &p.MarcaNombre, &p.UnidadMedida, &p.TieneVariantes, &p.Activo,
		&p.CreatedAt, &p.UpdatedAt, &x.clave, &p.Linea, &p.Preparacion, &p.Rendimiento, &p.Procedencia)
	return x, err
}

func (r *ProductoRepo) Buscar(ctx context.Context, f catalogo.FiltroProductos) ([]catalogo.Producto, string, error) {
	clave, id, err := cursorAClave(f.Cursor)
	if err != nil {
		return nil, "", err
	}
	limite := limiteValido(f.Limite)
	var tipo, linea *string
	if f.Tipo != nil {
		t := string(*f.Tipo)
		tipo = &t
	}
	if f.Linea != nil {
		l := string(*f.Linea)
		linea = &l
	}
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaProducto+`
		WHERE p.empresa_id = $1 AND p.deleted_at IS NULL
		  AND ($2 = '' OR f_normalizar(p.nombre || ' ' || coalesce(p.nombre_corto, '')) LIKE '%' || f_normalizar($2) || '%'
		       -- También por parte del código interno, del código de barras o del código SKU
		       OR EXISTS (SELECT 1 FROM producto_variantes v
		                    LEFT JOIN codigos_barra cb ON cb.variante_id = v.id
		                    LEFT JOIN skus k ON k.id = v.sku_id
		                   WHERE v.producto_id = p.id AND v.deleted_at IS NULL
		                     AND (upper(v.codigo) LIKE '%' || upper(trim($2)) || '%'
		                          OR cb.codigo LIKE '%' || trim($2) || '%'
		                          OR upper(k.codigo) LIKE '%' || upper(trim($2)) || '%')))
		  AND ($3::uuid IS NULL OR p.categoria_id = $3)
		  AND ($4::uuid IS NULL OR p.marca_id = $4)
		  AND ($5::text IS NULL OR p.tipo = $5)
		  AND ($6::boolean IS NULL OR p.activo = $6)
		  AND ($7::text IS NULL OR EXISTS (SELECT 1 FROM v_stock_variantes sv
		                                    WHERE sv.producto_id = p.id AND sv.sucursal_id = $8 AND sv.estado_stock = $7))
		  AND ($9::text IS NULL OR (f_normalizar(p.nombre), p.id) > ($9, $10::uuid))
		  AND ($12::text IS NULL OR p.linea = $12)
		  AND (NOT $13 OR p.linea <> 'INSUMO')
		  AND ($14::text IS NULL OR p.procedencia = $14)
		ORDER BY f_normalizar(p.nombre), p.id
		LIMIT $11`,
		f.EmpresaID, f.Texto, f.CategoriaID, f.MarcaID, tipo, f.Activo, f.EstadoStock, f.SucursalID, clave, id, limite+1,
		linea, f.Vendibles, f.Procedencia)
	if err != nil {
		return nil, "", Traducir(err)
	}
	fs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (filaProducto, error) { return escanearProducto(f) })
	if err != nil {
		return nil, "", Traducir(err)
	}
	fs, sig := paginar(fs, limite, func(x filaProducto) string { return claveACursor(x.clave, x.p.ID) })
	ps := make([]catalogo.Producto, len(fs))
	for i, x := range fs {
		ps[i] = x.p
	}
	return ps, sig, r.hidratar(ctx, ps, f.SucursalID)
}

func (r *ProductoRepo) PorID(ctx context.Context, empresaID, id shared.ID, sucursalID *shared.ID) (catalogo.Producto, error) {
	x, err := escanearProducto(Conexion(ctx, r.pool).QueryRow(ctx,
		consultaProducto+` WHERE p.id = $1 AND p.empresa_id = $2 AND p.deleted_at IS NULL`, id, empresaID))
	if err != nil {
		return catalogo.Producto{}, Traducir(err)
	}
	ps := []catalogo.Producto{x.p}
	if err := r.hidratar(ctx, ps, sucursalID); err != nil {
		return catalogo.Producto{}, err
	}
	return ps[0], nil
}

// hidratar carga variantes y sus hijos para una página de productos en 8 consultas.
func (r *ProductoRepo) hidratar(ctx context.Context, ps []catalogo.Producto, sucursalID *shared.ID) error {
	if len(ps) == 0 {
		return nil
	}
	db := Conexion(ctx, r.pool)
	idsProd := make([]shared.ID, len(ps))
	pos := map[shared.ID]int{}
	for i, p := range ps {
		idsProd[i], pos[p.ID] = p.ID, i
	}

	filas, err := db.Query(ctx,
		`SELECT v.id, v.producto_id, v.sku_id, v.factor_sku, coalesce(v.codigo, ''), coalesce(v.nombre, ''), v.precio_venta,
		        v.precio_minimo, v.costo_referencial, v.es_principal, v.activo, ps.precio_venta
		   FROM producto_variantes v
		   LEFT JOIN variante_precios_sucursal ps ON ps.variante_id = v.id AND ps.sucursal_id = $2
		  WHERE v.producto_id = ANY($1) AND v.deleted_at IS NULL
		  ORDER BY v.producto_id, v.es_principal DESC, v.orden, v.created_at`, idsProd, sucursalID)
	if err != nil {
		return Traducir(err)
	}
	vs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (catalogo.Variante, error) {
		var v catalogo.Variante
		return v, f.Scan(&v.ID, &v.ProductoID, &v.SkuID, &v.FactorSku, &v.Codigo, &v.Nombre, &v.PrecioVenta,
			&v.PrecioMinimo, &v.CostoReferencial, &v.EsPrincipal, &v.Activo, &v.PrecioEnSucursal)
	})
	if err != nil {
		return Traducir(err)
	}
	idsVar := make([]shared.ID, len(vs))
	vpos := map[shared.ID]*catalogo.Variante{}
	for i := range vs {
		idsVar[i] = vs[i].ID
		vpos[vs[i].ID] = &vs[i]
	}

	if err := recorrer(ctx, db, `SELECT variante_id, codigo FROM codigos_barra WHERE variante_id = ANY($1)
		ORDER BY es_principal DESC, created_at`, []any{idsVar}, func(f pgx.Rows) error {
		var vid shared.ID
		var codigo string
		if err := f.Scan(&vid, &codigo); err != nil {
			return err
		}
		vpos[vid].CodigosBarra = append(vpos[vid].CodigosBarra, codigo)
		return nil
	}); err != nil {
		return err
	}

	if err := recorrer(ctx, db, `SELECT vv.variante_id, a.id, a.nombre, av.id, av.valor
		FROM variante_valores vv JOIN atributos a ON a.id = vv.atributo_id JOIN atributo_valores av ON av.id = vv.atributo_valor_id
		WHERE vv.variante_id = ANY($1) ORDER BY a.orden, a.nombre`, []any{idsVar}, func(f pgx.Rows) error {
		var vid shared.ID
		var x catalogo.ValorAsignado
		if err := f.Scan(&vid, &x.AtributoID, &x.Atributo, &x.ValorID, &x.Valor); err != nil {
			return err
		}
		vpos[vid].Atributos = append(vpos[vid].Atributos, x)
		return nil
	}); err != nil {
		return err
	}

	if err := recorrer(ctx, db, `SELECT cc.combo_variante_id, cc.componente_variante_id,
		       p.nombre || coalesce(' ' || nullif(c.nombre, ''), ''), cc.cantidad
		FROM combo_componentes cc JOIN producto_variantes c ON c.id = cc.componente_variante_id
		JOIN productos p ON p.id = c.producto_id
		WHERE cc.combo_variante_id = ANY($1) ORDER BY cc.created_at`, []any{idsVar}, func(f pgx.Rows) error {
		var vid shared.ID
		var x catalogo.ComponenteCombo
		if err := f.Scan(&vid, &x.VarianteID, &x.Descripcion, &x.Cantidad); err != nil {
			return err
		}
		vpos[vid].Componentes = append(vpos[vid].Componentes, x)
		return nil
	}); err != nil {
		return err
	}

	if err := recorrer(ctx, db, `SELECT rc.variante_id, rc.insumo_variante_id,
		       p.nombre || coalesce(' ' || nullif(c.nombre, ''), ''), rc.cantidad
		FROM receta_componentes rc JOIN producto_variantes c ON c.id = rc.insumo_variante_id
		JOIN productos p ON p.id = c.producto_id
		WHERE rc.variante_id = ANY($1) ORDER BY rc.created_at`, []any{idsVar}, func(f pgx.Rows) error {
		var vid shared.ID
		var x catalogo.ComponenteCombo
		if err := f.Scan(&vid, &x.VarianteID, &x.Descripcion, &x.Cantidad); err != nil {
			return err
		}
		vpos[vid].Receta = append(vpos[vid].Receta, x)
		return nil
	}); err != nil {
		return err
	}

	if err := recorrer(ctx, db, `SELECT variante_id, sucursal_id, precio_venta FROM variante_precios_sucursal
		WHERE variante_id = ANY($1)`, []any{idsVar}, func(f pgx.Rows) error {
		var vid shared.ID
		var x catalogo.PrecioSucursal
		if err := f.Scan(&vid, &x.SucursalID, &x.Precio); err != nil {
			return err
		}
		vpos[vid].PreciosSucursal = append(vpos[vid].PreciosSucursal, x)
		return nil
	}); err != nil {
		return err
	}

	if sucursalID != nil {
		if err := recorrer(ctx, db, `SELECT variante_id, greatest(disponible, 0), estado_stock FROM v_stock_variantes
			WHERE sucursal_id = $2 AND variante_id = ANY($1)`, []any{idsVar, *sucursalID}, func(f pgx.Rows) error {
			var vid shared.ID
			var s catalogo.StockResumen
			if err := f.Scan(&vid, &s.Disponible, &s.Estado); err != nil {
				return err
			}
			vpos[vid].Stock = &s
			return nil
		}); err != nil {
			return err
		}
	}

	for _, v := range vs {
		i := pos[v.ProductoID]
		ps[i].Variantes = append(ps[i].Variantes, v)
	}

	return recorrer(ctx, db, `SELECT id, producto_id, variante_id, origen, url, coalesce(r2_key, ''), orden
		FROM producto_imagenes WHERE producto_id = ANY($1) ORDER BY orden`, []any{idsProd}, func(f pgx.Rows) error {
		var img catalogo.Imagen
		if err := f.Scan(&img.ID, &img.ProductoID, &img.VarianteID, &img.Origen, &img.URL, &img.R2Key, &img.Orden); err != nil {
			return err
		}
		i := pos[img.ProductoID]
		ps[i].Imagenes = append(ps[i].Imagenes, img)
		return nil
	})
}

func recorrer(ctx context.Context, db DBTX, sql string, args []any, fn func(pgx.Rows) error) error {
	filas, err := db.Query(ctx, sql, args...)
	if err != nil {
		return Traducir(err)
	}
	defer filas.Close()
	for filas.Next() {
		if err := fn(filas); err != nil {
			return Traducir(err)
		}
	}
	return Traducir(filas.Err())
}

func (r *ProductoRepo) IDPorCodigo(ctx context.Context, empresaID shared.ID, codigo string) (shared.ID, shared.ID, error) {
	var pid, vid shared.ID
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT v.producto_id, v.id
		   FROM producto_variantes v
		   JOIN productos p ON p.id = v.producto_id AND p.activo AND p.deleted_at IS NULL AND p.linea <> 'INSUMO'
		  WHERE v.empresa_id = $1 AND v.activo AND v.deleted_at IS NULL
		    AND (EXISTS (SELECT 1 FROM codigos_barra cb WHERE cb.variante_id = v.id AND cb.codigo = $2)
		         OR upper(v.codigo) = upper($2))
		  ORDER BY EXISTS (SELECT 1 FROM codigos_barra cb WHERE cb.variante_id = v.id AND cb.codigo = $2) DESC,
		           (upper(v.codigo) = upper($2)) DESC
		  LIMIT 1`, empresaID, strings.TrimSpace(codigo)).Scan(&pid, &vid)
	return pid, vid, Traducir(err)
}

// ---------------------------------------------------------------- Escritura

func (r *ProductoRepo) Guardar(ctx context.Context, p catalogo.Producto, nuevo bool, eliminar []shared.ID) error {
	db := Conexion(ctx, r.pool)
	cab := `UPDATE productos SET categoria_id = $3, marca_id = $4, tipo = $5, nombre = $6, nombre_corto = $7,
	               descripcion = $8, unidad_medida = $9, tiene_variantes = $10, activo = $11,
	               linea = $12, preparacion = $13, rendimiento = $14, procedencia = $15
	         WHERE id = $1 AND empresa_id = $2`
	if nuevo {
		cab = `INSERT INTO productos (id, empresa_id, categoria_id, marca_id, tipo, nombre, nombre_corto, descripcion,
		                             unidad_medida, tiene_variantes, activo, linea, preparacion, rendimiento, procedencia)
		       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15)`
	}
	if _, err := db.Exec(ctx, cab, p.ID, p.EmpresaID, p.CategoriaID, p.MarcaID, string(p.Tipo), p.Nombre,
		nuloSiVacio(p.NombreCorto), nuloSiVacio(p.Descripcion), p.UnidadMedida,
		p.TieneVariantes, p.Activo, string(p.Linea), nuloSiVacio(p.Preparacion), p.Rendimiento, nuloSiVacio(p.Procedencia)); err != nil {
		return Traducir(err)
	}

	if len(eliminar) > 0 {
		if _, err := db.Exec(ctx,
			`UPDATE producto_variantes SET deleted_at = now(), activo = false, es_principal = false
			  WHERE producto_id = $1 AND id = ANY($2) AND deleted_at IS NULL`, p.ID, eliminar); err != nil {
			return Traducir(err)
		}
		// Libera sus códigos de barras para que puedan usarse en otra variante
		if _, err := db.Exec(ctx, `DELETE FROM codigos_barra WHERE variante_id = ANY($1)`, eliminar); err != nil {
			return Traducir(err)
		}
	}
	// La variante principal es única por producto: se limpian y se vuelven a marcar.
	if !nuevo {
		if _, err := db.Exec(ctx, `UPDATE producto_variantes SET es_principal = false
			WHERE producto_id = $1 AND es_principal`, p.ID); err != nil {
			return Traducir(err)
		}
	}

	for i, v := range p.Variantes {
		if _, err := db.Exec(ctx,
			`INSERT INTO producto_variantes (id, empresa_id, producto_id, sku_id, factor_sku, codigo, nombre, precio_venta,
			                                precio_minimo, costo_referencial, es_principal, orden, activo)
			 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13)
			 ON CONFLICT (id) DO UPDATE
			    SET codigo = EXCLUDED.codigo, nombre = EXCLUDED.nombre, precio_venta = EXCLUDED.precio_venta,
			        precio_minimo = EXCLUDED.precio_minimo, costo_referencial = EXCLUDED.costo_referencial,
			        es_principal = EXCLUDED.es_principal, orden = EXCLUDED.orden, activo = EXCLUDED.activo
			  WHERE producto_variantes.producto_id = EXCLUDED.producto_id`,
			v.ID, p.EmpresaID, p.ID, v.SkuID, v.FactorSku, nuloSiVacio(v.Codigo), nuloSiVacio(v.Nombre), v.PrecioVenta,
			v.PrecioMinimo, v.CostoReferencial, v.EsPrincipal, i, v.Activo); err != nil {
			return Traducir(err)
		}
		if err := r.guardarHijos(ctx, db, p.EmpresaID, v); err != nil {
			return err
		}
	}
	return nil
}

// guardarHijos sincroniza códigos, atributos, componentes y precios por
// sucursal con el estado completo de la variante (borra lo que ya no está).
func (r *ProductoRepo) guardarHijos(ctx context.Context, db DBTX, empresaID shared.ID, v catalogo.Variante) error {
	codigos := lista(v.CodigosBarra)
	valores, atributos := []shared.ID{}, []shared.ID{}
	for _, a := range v.Atributos {
		valores, atributos = append(valores, a.ValorID), append(atributos, a.AtributoID)
	}
	componentes, cantidades := []shared.ID{}, []string{}
	for _, c := range v.Componentes {
		componentes, cantidades = append(componentes, c.VarianteID), append(cantidades, c.Cantidad.String())
	}
	insumos, porTanda := []shared.ID{}, []string{}
	for _, c := range v.Receta {
		insumos, porTanda = append(insumos, c.VarianteID), append(porTanda, c.Cantidad.String())
	}
	sucursales, precios := []shared.ID{}, []string{}
	for _, x := range v.PreciosSucursal {
		sucursales, precios = append(sucursales, x.SucursalID), append(precios, x.Precio.String())
	}

	pasos := []struct {
		sql  string
		args []any
	}{
		{`DELETE FROM codigos_barra WHERE variante_id = $1 AND NOT (codigo = ANY($2))`, []any{v.ID, codigos}},
		{`INSERT INTO codigos_barra (empresa_id, variante_id, codigo, es_principal)
		  SELECT $1, $2, c, ord = 1 FROM unnest($3::text[]) WITH ORDINALITY AS t(c, ord)
		   WHERE NOT EXISTS (SELECT 1 FROM codigos_barra WHERE variante_id = $2 AND codigo = c)`, []any{empresaID, v.ID, codigos}},
		{`DELETE FROM variante_valores WHERE variante_id = $1 AND NOT (atributo_valor_id = ANY($2))`, []any{v.ID, valores}},
		{`INSERT INTO variante_valores (empresa_id, variante_id, atributo_id, atributo_valor_id)
		  SELECT $1, $2, a, val FROM unnest($3::uuid[], $4::uuid[]) AS t(a, val)
		  ON CONFLICT (variante_id, atributo_id) DO UPDATE SET atributo_valor_id = EXCLUDED.atributo_valor_id`,
			[]any{empresaID, v.ID, atributos, valores}},
		{`DELETE FROM combo_componentes WHERE combo_variante_id = $1 AND NOT (componente_variante_id = ANY($2))`, []any{v.ID, componentes}},
		{`INSERT INTO combo_componentes (empresa_id, combo_variante_id, componente_variante_id, cantidad)
		  SELECT $1, $2, c, q::numeric FROM unnest($3::uuid[], $4::text[]) AS t(c, q)
		  ON CONFLICT (combo_variante_id, componente_variante_id) DO UPDATE SET cantidad = EXCLUDED.cantidad`,
			[]any{empresaID, v.ID, componentes, cantidades}},
		{`DELETE FROM receta_componentes WHERE variante_id = $1 AND NOT (insumo_variante_id = ANY($2))`, []any{v.ID, insumos}},
		{`INSERT INTO receta_componentes (empresa_id, variante_id, insumo_variante_id, cantidad)
		  SELECT $1, $2, c, q::numeric FROM unnest($3::uuid[], $4::text[]) AS t(c, q)
		  ON CONFLICT (variante_id, insumo_variante_id) DO UPDATE SET cantidad = EXCLUDED.cantidad`,
			[]any{empresaID, v.ID, insumos, porTanda}},
		{`DELETE FROM variante_precios_sucursal WHERE variante_id = $1 AND NOT (sucursal_id = ANY($2))`, []any{v.ID, sucursales}},
		{`INSERT INTO variante_precios_sucursal (empresa_id, variante_id, sucursal_id, precio_venta)
		  SELECT $1, $2, s, q::numeric FROM unnest($3::uuid[], $4::text[]) AS t(s, q)
		  ON CONFLICT (variante_id, sucursal_id) DO UPDATE SET precio_venta = EXCLUDED.precio_venta`,
			[]any{empresaID, v.ID, sucursales, precios}},
	}
	for _, paso := range pasos {
		if _, err := db.Exec(ctx, paso.sql, paso.args...); err != nil {
			return Traducir(err)
		}
	}
	return nil
}

func lista[T any](s []T) []T {
	if s == nil {
		return []T{}
	}
	return s
}

func (r *ProductoRepo) Eliminar(ctx context.Context, empresaID, id shared.ID) error {
	if err := bajaLogica(ctx, r.pool, `UPDATE productos SET deleted_at = now(), activo = false
		WHERE id = $1 AND empresa_id = $2 AND deleted_at IS NULL`, id, empresaID); err != nil {
		return err
	}
	db := Conexion(ctx, r.pool)
	// Las variantes quedan de baja (ux_variantes_codigo excluye las eliminadas) y
	// sus códigos de barras se liberan: ux_codigos_barra no distingue bajas y, si
	// quedaran, impedirían reutilizar el código en un producto nuevo.
	if _, err := db.Exec(ctx,
		`UPDATE producto_variantes SET deleted_at = now(), activo = false, es_principal = false
		  WHERE producto_id = $1 AND deleted_at IS NULL`, id); err != nil {
		return Traducir(err)
	}
	_, err := db.Exec(ctx,
		`DELETE FROM codigos_barra WHERE variante_id IN (SELECT id FROM producto_variantes WHERE producto_id = $1)`, id)
	return Traducir(err)
}

func (r *ProductoRepo) AgregarImagen(ctx context.Context, empresaID shared.ID, img catalogo.Imagen) error {
	var mime *string
	var ancho, alto, peso *int
	if img.Origen != "URL_EXTERNA" {
		mime = &img.MimeType
		ancho, alto, peso = &img.Ancho, &img.Alto, &img.PesoBytes
	}
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`INSERT INTO producto_imagenes (id, empresa_id, producto_id, variante_id, origen, url, r2_key, mime_type, ancho, alto, peso_bytes, orden)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)`,
		img.ID, empresaID, img.ProductoID, img.VarianteID, img.Origen, img.URL, nuloSiVacio(img.R2Key), mime, ancho, alto, peso, img.Orden)
	return Traducir(err)
}

func (r *ProductoRepo) EliminarImagen(ctx context.Context, empresaID, productoID, imagenID shared.ID) (catalogo.Imagen, error) {
	var img catalogo.Imagen
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`DELETE FROM producto_imagenes WHERE id = $1 AND producto_id = $2 AND empresa_id = $3
		 RETURNING origen, coalesce(r2_key, '')`, imagenID, productoID, empresaID).
		Scan(&img.Origen, &img.R2Key)
	return img, Traducir(err)
}

func (r *ProductoRepo) Kpis(ctx context.Context, empresaID, sucursalID shared.ID) (catalogo.Kpis, error) {
	var k catalogo.Kpis
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`WITH s AS (
		     SELECT sv.producto_id, max(sv.disponible) AS maximo, bool_or(sv.estado_stock = 'BAJO') AS bajo
		       FROM v_stock_variantes sv WHERE sv.empresa_id = $1 AND sv.sucursal_id = $2 GROUP BY sv.producto_id)
		 SELECT count(*),
		        count(*) FILTER (WHERE p.activo),
		        count(*) FILTER (WHERE NOT p.activo),
		        count(*) FILTER (WHERE p.activo AND p.tipo <> 'SERVICIO' AND coalesce(s.maximo, 0) <= 0),
		        count(*) FILTER (WHERE p.activo AND p.tipo <> 'SERVICIO' AND coalesce(s.maximo, 0) > 0 AND s.bajo)
		   FROM productos p LEFT JOIN s ON s.producto_id = p.id
		  WHERE p.empresa_id = $1 AND p.deleted_at IS NULL`, empresaID, sucursalID).
		Scan(&k.Total, &k.Activos, &k.Inactivos, &k.SinStock, &k.StockBajo)
	return k, Traducir(err)
}

func (r *ProductoRepo) Descripciones(ctx context.Context, empresaID shared.ID, ids []shared.ID) (map[shared.ID]catalogo.DescripcionVariante, error) {
	res := map[shared.ID]catalogo.DescripcionVariante{}
	err := recorrer(ctx, Conexion(ctx, r.pool),
		`SELECT v.id, p.nombre || coalesce(' ' || nullif(v.nombre, ''), ''), p.tipo, v.sku_id, v.factor_sku
		   FROM producto_variantes v JOIN productos p ON p.id = v.producto_id
		  WHERE v.empresa_id = $1 AND v.id = ANY($2) AND v.deleted_at IS NULL AND p.deleted_at IS NULL`,
		[]any{empresaID, ids}, func(f pgx.Rows) error {
			var id shared.ID
			var d catalogo.DescripcionVariante
			if err := f.Scan(&id, &d.Descripcion, &d.Tipo, &d.SkuID, &d.FactorSku); err != nil {
				return err
			}
			res[id] = d
			return nil
		})
	return res, err
}

// TieneMovimientos: el SKU de la variante ya tiene Kardex (el stock inicial y
// los ajustes se registran por SKU, sin variante) o la variante ya se vendió.
func (r *ProductoRepo) TieneMovimientos(ctx context.Context, varianteID shared.ID) (bool, error) {
	var hay bool
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT EXISTS (SELECT 1 FROM movimientos_stock m JOIN producto_variantes v ON v.sku_id = m.sku_id WHERE v.id = $1)
		     OR EXISTS (SELECT 1 FROM venta_detalles WHERE variante_id = $1)`, varianteID).Scan(&hay)
	return hay, Traducir(err)
}
