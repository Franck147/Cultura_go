package postgres

import (
	"context"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"culturafit/backend/internal/domain/catalogo"
	"culturafit/backend/internal/domain/shared"
)

type CatalogoRepo struct{ base }

func NuevoCatalogoRepo(p *pgxpool.Pool) *CatalogoRepo { return &CatalogoRepo{base{p}} }

var _ catalogo.Repositorio = (*CatalogoRepo)(nil)

// ---------------------------------------------------------------- Categorías

const consultaCategoria = `SELECT c.id, c.empresa_id, c.nombre, coalesce(c.descripcion, ''), coalesce(c.color, ''),
	coalesce(c.icono, ''), c.favorito, c.orden, c.activo,
	(SELECT count(*) FROM productos p WHERE p.categoria_id = c.id AND p.deleted_at IS NULL)
	FROM categorias c`

func escanearCategoria(f escaner) (catalogo.Categoria, error) {
	var c catalogo.Categoria
	err := f.Scan(&c.ID, &c.EmpresaID, &c.Nombre, &c.Descripcion, &c.Color, &c.Icono, &c.Favorito, &c.Orden, &c.Activo, &c.TotalProductos)
	return c, Traducir(err)
}

func (r *CatalogoRepo) Categorias(ctx context.Context, empresaID shared.ID, activo *bool) ([]catalogo.Categoria, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaCategoria+`
		WHERE c.empresa_id = $1 AND c.deleted_at IS NULL AND ($2::boolean IS NULL OR c.activo = $2)
		ORDER BY c.favorito DESC, c.orden, c.nombre`, empresaID, activo)
	if err != nil {
		return nil, Traducir(err)
	}
	cs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (catalogo.Categoria, error) { return escanearCategoria(f) })
	return cs, Traducir(err)
}

func (r *CatalogoRepo) CategoriaPorID(ctx context.Context, empresaID, id shared.ID) (catalogo.Categoria, error) {
	return escanearCategoria(Conexion(ctx, r.pool).QueryRow(ctx,
		consultaCategoria+` WHERE c.id = $1 AND c.empresa_id = $2 AND c.deleted_at IS NULL`, id, empresaID))
}

func (r *CatalogoRepo) GuardarCategoria(ctx context.Context, c catalogo.Categoria, nueva bool) error {
	sql := `UPDATE categorias SET nombre = $3, descripcion = $4, color = $5, icono = $6, favorito = $7, orden = $8, activo = $9
	         WHERE id = $1 AND empresa_id = $2`
	if nueva {
		sql = `INSERT INTO categorias (id, empresa_id, nombre, descripcion, color, icono, favorito, orden, activo)
		       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)`
	}
	_, err := Conexion(ctx, r.pool).Exec(ctx, sql, c.ID, c.EmpresaID, c.Nombre, nuloSiVacio(c.Descripcion),
		nuloSiVacio(c.Color), nuloSiVacio(c.Icono), c.Favorito, c.Orden, c.Activo)
	return Traducir(err)
}

func (r *CatalogoRepo) EliminarCategoria(ctx context.Context, empresaID, id shared.ID) error {
	return bajaLogica(ctx, r.pool, `UPDATE categorias SET deleted_at = now(), activo = false
		WHERE id = $1 AND empresa_id = $2 AND deleted_at IS NULL`, id, empresaID)
}

func bajaLogica(ctx context.Context, p *pgxpool.Pool, sql string, args ...any) error {
	tag, err := Conexion(ctx, p).Exec(ctx, sql, args...)
	if err != nil {
		return Traducir(err)
	}
	if tag.RowsAffected() == 0 {
		return shared.NoEncontrado("recurso no encontrado")
	}
	return nil
}

// ---------------------------------------------------------------- Marcas

func (r *CatalogoRepo) Marcas(ctx context.Context, empresaID shared.ID, activo *bool) ([]catalogo.Marca, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT id, empresa_id, nombre, coalesce(descripcion, ''), coalesce(logo_url, ''), activo FROM marcas
		  WHERE empresa_id = $1 AND deleted_at IS NULL AND ($2::boolean IS NULL OR activo = $2) ORDER BY nombre`, empresaID, activo)
	if err != nil {
		return nil, Traducir(err)
	}
	ms, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (catalogo.Marca, error) {
		var m catalogo.Marca
		return m, f.Scan(&m.ID, &m.EmpresaID, &m.Nombre, &m.Descripcion, &m.LogoURL, &m.Activo)
	})
	return ms, Traducir(err)
}

func (r *CatalogoRepo) MarcaPorID(ctx context.Context, empresaID, id shared.ID) (catalogo.Marca, error) {
	var m catalogo.Marca
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT id, empresa_id, nombre, coalesce(descripcion, ''), coalesce(logo_url, ''), activo FROM marcas
		  WHERE id = $1 AND empresa_id = $2 AND deleted_at IS NULL`, id, empresaID).
		Scan(&m.ID, &m.EmpresaID, &m.Nombre, &m.Descripcion, &m.LogoURL, &m.Activo)
	return m, Traducir(err)
}

func (r *CatalogoRepo) GuardarMarca(ctx context.Context, m catalogo.Marca, nueva bool) error {
	sql := `UPDATE marcas SET nombre = $3, descripcion = $4, logo_url = $5, activo = $6 WHERE id = $1 AND empresa_id = $2`
	if nueva {
		sql = `INSERT INTO marcas (id, empresa_id, nombre, descripcion, logo_url, activo) VALUES ($1, $2, $3, $4, $5, $6)`
	}
	_, err := Conexion(ctx, r.pool).Exec(ctx, sql, m.ID, m.EmpresaID, m.Nombre, nuloSiVacio(m.Descripcion), nuloSiVacio(m.LogoURL), m.Activo)
	return Traducir(err)
}

func (r *CatalogoRepo) EliminarMarca(ctx context.Context, empresaID, id shared.ID) error {
	return bajaLogica(ctx, r.pool, `UPDATE marcas SET deleted_at = now(), activo = false
		WHERE id = $1 AND empresa_id = $2 AND deleted_at IS NULL`, id, empresaID)
}

// ---------------------------------------------------------------- Atributos

func (r *CatalogoRepo) Atributos(ctx context.Context, empresaID shared.ID) ([]catalogo.Atributo, error) {
	return r.atributos(ctx, `a.empresa_id = $1`, empresaID)
}

func (r *CatalogoRepo) AtributoPorID(ctx context.Context, empresaID, id shared.ID) (catalogo.Atributo, error) {
	as, err := r.atributos(ctx, `a.empresa_id = $1 AND a.id = $2`, empresaID, id)
	if err != nil {
		return catalogo.Atributo{}, err
	}
	if len(as) == 0 {
		return catalogo.Atributo{}, shared.NoEncontrado("atributo no encontrado")
	}
	return as[0], nil
}

func (r *CatalogoRepo) atributos(ctx context.Context, filtro string, args ...any) ([]catalogo.Atributo, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT a.id, a.empresa_id, a.nombre, a.orden, a.activo,
		        coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'valor', v.valor, 'color', coalesce(v.color, ''), 'orden', v.orden)
		                 ORDER BY v.orden, v.valor) FILTER (WHERE v.id IS NOT NULL), '[]')
		   FROM atributos a LEFT JOIN atributo_valores v ON v.atributo_id = a.id
		  WHERE a.deleted_at IS NULL AND `+filtro+`
		  GROUP BY a.id ORDER BY a.orden, a.nombre`, args...)
	if err != nil {
		return nil, Traducir(err)
	}
	as, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (catalogo.Atributo, error) {
		var a catalogo.Atributo
		var valores []struct {
			ID    shared.ID `json:"id"`
			Valor string    `json:"valor"`
			Color string    `json:"color"`
			Orden int       `json:"orden"`
		}
		if err := f.Scan(&a.ID, &a.EmpresaID, &a.Nombre, &a.Orden, &a.Activo, &valores); err != nil {
			return a, err
		}
		for _, v := range valores {
			a.Valores = append(a.Valores, catalogo.AtributoValor{ID: v.ID, Valor: v.Valor, Color: v.Color, Orden: v.Orden})
		}
		return a, nil
	})
	return as, Traducir(err)
}

// GuardarAtributo hace upsert de los valores enviados y borra los indicados
// solo si ninguna variante los usa (si alguno está en uso: 409).
func (r *CatalogoRepo) GuardarAtributo(ctx context.Context, a catalogo.Atributo, nuevo bool, eliminar []shared.ID) error {
	db := Conexion(ctx, r.pool)
	sql := `UPDATE atributos SET nombre = $3, orden = $4, activo = $5 WHERE id = $1 AND empresa_id = $2`
	if nuevo {
		sql = `INSERT INTO atributos (id, empresa_id, nombre, orden, activo) VALUES ($1, $2, $3, $4, $5)`
	}
	if _, err := db.Exec(ctx, sql, a.ID, a.EmpresaID, a.Nombre, a.Orden, a.Activo); err != nil {
		return Traducir(err)
	}
	if len(eliminar) > 0 {
		var enUso bool
		if err := db.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM variante_valores WHERE atributo_valor_id = ANY($1))`, eliminar).
			Scan(&enUso); err != nil {
			return Traducir(err)
		}
		if enUso {
			return shared.Conflicto(shared.CodigoDuplicado, "Hay valores en uso por variantes; desactívelos en lugar de eliminarlos")
		}
		if _, err := db.Exec(ctx, `DELETE FROM atributo_valores WHERE atributo_id = $1 AND id = ANY($2)`, a.ID, eliminar); err != nil {
			return Traducir(err)
		}
	}
	for _, v := range a.Valores {
		if _, err := db.Exec(ctx,
			`INSERT INTO atributo_valores (id, empresa_id, atributo_id, valor, color, orden) VALUES ($1, $2, $3, $4, $5, $6)
			 ON CONFLICT (id) DO UPDATE SET valor = EXCLUDED.valor, color = EXCLUDED.color, orden = EXCLUDED.orden
			  WHERE atributo_valores.atributo_id = EXCLUDED.atributo_id`,
			v.ID, a.EmpresaID, a.ID, v.Valor, nuloSiVacio(v.Color), v.Orden); err != nil {
			return Traducir(err)
		}
	}
	return nil
}

func (r *CatalogoRepo) EliminarAtributo(ctx context.Context, empresaID, id shared.ID) error {
	var enUso bool
	if err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT EXISTS (SELECT 1 FROM variante_valores WHERE atributo_id = $1)`, id).Scan(&enUso); err != nil {
		return Traducir(err)
	}
	if enUso {
		return shared.Conflicto(shared.CodigoDuplicado, "El atributo está en uso por variantes; desactívelo en lugar de eliminarlo")
	}
	return bajaLogica(ctx, r.pool, `UPDATE atributos SET deleted_at = now(), activo = false
		WHERE id = $1 AND empresa_id = $2 AND deleted_at IS NULL`, id, empresaID)
}

func (r *CatalogoRepo) ValoresPorID(ctx context.Context, empresaID shared.ID, ids []shared.ID) ([]catalogo.ValorAsignado, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT a.id, a.nombre, v.id, v.valor FROM atributo_valores v JOIN atributos a ON a.id = v.atributo_id
		  WHERE v.empresa_id = $1 AND v.id = ANY($2) AND a.deleted_at IS NULL ORDER BY a.orden`, empresaID, ids)
	if err != nil {
		return nil, Traducir(err)
	}
	vs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (catalogo.ValorAsignado, error) {
		var v catalogo.ValorAsignado
		return v, f.Scan(&v.AtributoID, &v.Atributo, &v.ValorID, &v.Valor)
	})
	return vs, Traducir(err)
}

// ---------------------------------------------------------------- SKUs

const consultaSku = `SELECT s.id, s.empresa_id, s.codigo, s.nombre, s.unidad_base, s.es_compartido, s.controla_lotes, s.activo,
	(SELECT count(*) FROM producto_variantes v WHERE v.sku_id = s.id AND v.deleted_at IS NULL)
	FROM skus s`

func escanearSku(f escaner) (catalogo.Sku, error) {
	var s catalogo.Sku
	err := f.Scan(&s.ID, &s.EmpresaID, &s.Codigo, &s.Nombre, &s.UnidadBase, &s.EsCompartido, &s.ControlaLotes, &s.Activo, &s.VariantesVinculadas)
	return s, Traducir(err)
}

func (r *CatalogoRepo) Skus(ctx context.Context, empresaID shared.ID, texto string, compartidos *bool, limite int, cursor string) ([]catalogo.Sku, string, error) {
	clave, id, err := cursorAClave(cursor)
	if err != nil {
		return nil, "", err
	}
	limite = limiteValido(limite)
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaSku+`
		WHERE s.empresa_id = $1 AND s.deleted_at IS NULL
		  AND ($2::boolean IS NULL OR s.es_compartido = $2)
		  AND ($3 = '' OR s.codigo LIKE '%' || upper($3) || '%' OR f_normalizar(s.nombre) LIKE '%' || f_normalizar($3) || '%')
		  AND ($4::text IS NULL OR (s.codigo, s.id) > ($4, $5::uuid))
		ORDER BY s.codigo, s.id LIMIT $6`, empresaID, compartidos, texto, clave, id, limite+1)
	if err != nil {
		return nil, "", Traducir(err)
	}
	ss, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (catalogo.Sku, error) { return escanearSku(f) })
	if err != nil {
		return nil, "", Traducir(err)
	}
	ss, sig := paginar(ss, limite, func(s catalogo.Sku) string { return claveACursor(s.Codigo, s.ID) })
	return ss, sig, nil
}

func (r *CatalogoRepo) SkuPorID(ctx context.Context, empresaID, id shared.ID) (catalogo.Sku, error) {
	return escanearSku(Conexion(ctx, r.pool).QueryRow(ctx,
		consultaSku+` WHERE s.id = $1 AND s.empresa_id = $2 AND s.deleted_at IS NULL`, id, empresaID))
}

func (r *CatalogoRepo) GuardarSku(ctx context.Context, s catalogo.Sku, nuevo bool) error {
	sql := `UPDATE skus SET codigo = $3, nombre = $4, unidad_base = $5, es_compartido = $6, controla_lotes = $7, activo = $8
	         WHERE id = $1 AND empresa_id = $2`
	if nuevo {
		sql = `INSERT INTO skus (id, empresa_id, codigo, nombre, unidad_base, es_compartido, controla_lotes, activo)
		       VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`
	}
	_, err := Conexion(ctx, r.pool).Exec(ctx, sql, s.ID, s.EmpresaID, s.Codigo, s.Nombre, s.UnidadBase, s.EsCompartido, s.ControlaLotes, s.Activo)
	return Traducir(err)
}

// ---------------------------------------------------------------- Proveedores

const consultaProveedor = `SELECT id, empresa_id, tipo_documento, coalesce(numero_documento, ''), razon_social,
	coalesce(nombre_comercial, ''), coalesce(contacto, ''), coalesce(email::text, ''), coalesce(telefono, ''),
	coalesce(direccion, ''), coalesce(ubigeo, ''), activo, f_normalizar(razon_social)
	FROM proveedores`

func escanearProveedor(f escaner) (catalogo.Proveedor, string, error) {
	var p catalogo.Proveedor
	var clave string
	err := f.Scan(&p.ID, &p.EmpresaID, &p.TipoDocumento, &p.NumeroDocumento, &p.RazonSocial, &p.NombreComercial,
		&p.Contacto, &p.Email, &p.Telefono, &p.Direccion, &p.Ubigeo, &p.Activo, &clave)
	return p, clave, Traducir(err)
}

func (r *CatalogoRepo) Proveedores(ctx context.Context, empresaID shared.ID, texto string, activo *bool, limite int, cursor string) ([]catalogo.Proveedor, string, error) {
	clave, id, err := cursorAClave(cursor)
	if err != nil {
		return nil, "", err
	}
	limite = limiteValido(limite)
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaProveedor+`
		WHERE empresa_id = $1 AND deleted_at IS NULL AND ($2::boolean IS NULL OR activo = $2)
		  AND ($3 = '' OR f_normalizar(razon_social || ' ' || coalesce(nombre_comercial, '')) LIKE '%' || f_normalizar($3) || '%'
		       OR numero_documento = $3)
		  AND ($4::text IS NULL OR (f_normalizar(razon_social), id) > ($4, $5::uuid))
		ORDER BY f_normalizar(razon_social), id LIMIT $6`, empresaID, activo, texto, clave, id, limite+1)
	if err != nil {
		return nil, "", Traducir(err)
	}
	type fila struct {
		p     catalogo.Proveedor
		clave string
	}
	fs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (fila, error) {
		p, k, err := escanearProveedor(f)
		return fila{p, k}, err
	})
	if err != nil {
		return nil, "", Traducir(err)
	}
	fs, sig := paginar(fs, limite, func(x fila) string { return claveACursor(x.clave, x.p.ID) })
	ps := make([]catalogo.Proveedor, len(fs))
	for i, x := range fs {
		ps[i] = x.p
	}
	return ps, sig, nil
}

func (r *CatalogoRepo) ProveedorPorID(ctx context.Context, empresaID, id shared.ID) (catalogo.Proveedor, error) {
	p, _, err := escanearProveedor(Conexion(ctx, r.pool).QueryRow(ctx,
		consultaProveedor+` WHERE id = $1 AND empresa_id = $2 AND deleted_at IS NULL`, id, empresaID))
	return p, err
}

func (r *CatalogoRepo) GuardarProveedor(ctx context.Context, p catalogo.Proveedor, nuevo bool) error {
	sql := `UPDATE proveedores SET tipo_documento = $3, numero_documento = $4, razon_social = $5, nombre_comercial = $6,
	               contacto = $7, email = $8::text::citext, telefono = $9, direccion = $10, ubigeo = $11, activo = $12
	         WHERE id = $1 AND empresa_id = $2`
	if nuevo {
		sql = `INSERT INTO proveedores (id, empresa_id, tipo_documento, numero_documento, razon_social, nombre_comercial,
		                               contacto, email, telefono, direccion, ubigeo, activo)
		       VALUES ($1, $2, $3, $4, $5, $6, $7, $8::text::citext, $9, $10, $11, $12)`
	}
	_, err := Conexion(ctx, r.pool).Exec(ctx, sql, p.ID, p.EmpresaID, p.TipoDocumento, nuloSiVacio(p.NumeroDocumento),
		p.RazonSocial, nuloSiVacio(p.NombreComercial), nuloSiVacio(p.Contacto), nuloSiVacio(p.Email),
		nuloSiVacio(p.Telefono), nuloSiVacio(p.Direccion), nuloSiVacio(p.Ubigeo), p.Activo)
	return Traducir(err)
}
