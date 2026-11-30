package postgres

import (
	"context"
	"fmt"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/domain/sincronizacion"
)

type SyncRepo struct {
	base
	consultaPull string
}

// La consulta de pull une las 27 tablas replicadas y las eliminaciones. Cada
// rama usa el índice (empresa_id, version_sync) y el planificador las combina
// con Merge Append ordenado por versión, así que el LIMIT corta temprano.
// version_sync viaja como texto (el contrato lo declara string: es un bigint).
func NuevoSyncRepo(p *pgxpool.Pool) *SyncRepo {
	ramas := make([]string, 0, len(sincronizacion.TablasPull)+1)
	for _, t := range sincronizacion.TablasPull {
		filtro := ""
		switch t {
		case "stock", "cajas", "series", "sucursal_metodos_pago", "impresoras", "variante_precios_sucursal", "empleado_sucursales":
			filtro = " AND t.sucursal_id = $2"
		case "sucursales":
			filtro = " AND ($5::boolean OR t.id = $2)"
		case "empleados":
			filtro = " AND ($5::boolean OR t.todas_sucursales OR EXISTS (SELECT 1 FROM empleado_sucursales es WHERE es.empleado_id = t.id AND es.sucursal_id = $2))"
		}
		expr := "to_jsonb(t)"
		if t == "empleados" {
			expr = "(to_jsonb(t) - 'pin_hash')"
		}
		ramas = append(ramas, fmt.Sprintf(
			`SELECT '%[1]s'::text AS tabla, t.id, t.version_sync, t.updated_at,
			        %[3]s || jsonb_build_object('version_sync', t.version_sync::text) AS datos
			   FROM %[1]s t WHERE t.empresa_id = $1 AND t.version_sync > $3%[2]s`, t, filtro, expr))
	}
	ramas = append(ramas, `SELECT e.tabla, e.registro_id, e.version_sync, e.eliminado_en, NULL::jsonb
	   FROM sync_eliminaciones e WHERE e.empresa_id = $1 AND e.version_sync > $3`)
	return &SyncRepo{base: base{p}, consultaPull: strings.Join(ramas, "\nUNION ALL\n") + "\nORDER BY 3 LIMIT $4"}
}

var _ sincronizacion.Repositorio = (*SyncRepo)(nil)

func (r *SyncRepo) Pull(ctx context.Context, empresaID, sucursalID shared.ID, todasSucursales bool, cursor int64, limite int) ([]sincronizacion.Fila, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx, r.consultaPull, empresaID, sucursalID, cursor, limite, todasSucursales)
	if err != nil {
		return nil, Traducir(err)
	}
	fs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (sincronizacion.Fila, error) {
		var x sincronizacion.Fila
		var datos []byte
		err := f.Scan(&x.Tabla, &x.ID, &x.Version, &x.Actualizada, &datos)
		if datos != nil {
			x.Datos = datos
		}
		return x, err
	})
	return fs, Traducir(err)
}

func (r *SyncRepo) VersionActual(ctx context.Context) (int64, error) {
	var v int64
	err := Conexion(ctx, r.pool).QueryRow(ctx, `SELECT last_value FROM seq_version_sync`).Scan(&v)
	return v, Traducir(err)
}

func (r *SyncRepo) MarcarPull(ctx context.Context, dispositivoID shared.ID, cursor int64, en time.Time) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE dispositivos SET ultimo_cursor_sync = greatest(ultimo_cursor_sync, $2), ultimo_sync_en = $3 WHERE id = $1`,
		dispositivoID, cursor, en)
	return Traducir(err)
}

func (r *SyncRepo) DispositivoDeEmpresa(ctx context.Context, empresaID, sucursalID, dispositivoID shared.ID) (bool, error) {
	var ok bool
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT EXISTS (SELECT 1 FROM dispositivos WHERE id = $3 AND empresa_id = $1 AND sucursal_id = $2 AND activo)`,
		empresaID, sucursalID, dispositivoID).Scan(&ok)
	return ok, Traducir(err)
}

func (r *SyncRepo) RegistrarLote(ctx context.Context, l sincronizacion.Lote) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`INSERT INTO sync_lotes (id, empresa_id, dispositivo_id, usuario_id, total_operaciones)
		 VALUES ($1, $2, $3, $4, $5) ON CONFLICT (id) DO NOTHING`, l.ID, l.EmpresaID, l.DispositivoID, l.UsuarioID, l.Total)
	return Traducir(err)
}

func (r *SyncRepo) CerrarLote(ctx context.Context, loteID shared.ID, aplicadas, rechazadas int, en time.Time) error {
	db := Conexion(ctx, r.pool)
	_, err := db.Exec(ctx,
		`UPDATE sync_lotes SET aplicadas = $2, rechazadas = $3, procesado_en = $4,
		        estado = CASE WHEN $3 > 0 THEN 'PROCESADO_CON_ERRORES' ELSE 'PROCESADO' END
		  WHERE id = $1`, loteID, aplicadas, rechazadas, en)
	if err != nil {
		return Traducir(err)
	}
	_, err = db.Exec(ctx,
		`UPDATE dispositivos SET ultimo_sync_en = $2 WHERE id = (SELECT dispositivo_id FROM sync_lotes WHERE id = $1)`, loteID, en)
	return Traducir(err)
}

// Previas: solo estados finales (APLICADA, RECHAZADA, CONFLICTO). El error se
// reconstruye con su código para repetir la misma respuesta.
func (r *SyncRepo) Previas(ctx context.Context, empresaID shared.ID, ids []shared.ID) (map[shared.ID]sincronizacion.Resultado, error) {
	res := map[shared.ID]sincronizacion.Resultado{}
	if len(ids) == 0 {
		return res, nil
	}
	err := recorrer(ctx, Conexion(ctx, r.pool),
		`SELECT id, entidad_id, estado, coalesce(error_codigo, ''), coalesce(error_mensaje, '')
		   FROM sync_operaciones WHERE empresa_id = $1 AND id = ANY($2) AND estado <> 'PENDIENTE'`,
		[]any{empresaID, ids}, func(f pgx.Rows) error {
			var x sincronizacion.Resultado
			var entidad shared.ID
			var estado, codigo, mensaje string
			if err := f.Scan(&x.OperacionID, &entidad, &estado, &codigo, &mensaje); err != nil {
				return err
			}
			x.Estado, x.EntidadID = sincronizacion.EstadoOperacion(estado), &entidad
			if codigo != "" {
				t := shared.TipoReglaNegocio
				switch {
				case codigo == shared.CodigoValidacion:
					t = shared.TipoValidacion
				case x.Estado == sincronizacion.Conflicto:
					t = shared.TipoConflicto
				case codigo == shared.CodigoSinPermiso || codigo == shared.CodigoSucursalNoPermitida:
					t = shared.TipoSinPermiso
				}
				x.Error = &shared.Error{Tipo: t, Codigo: codigo, Mensaje: mensaje}
			}
			res[x.OperacionID] = x
			return nil
		})
	return res, Traducir(err)
}

func (r *SyncRepo) GuardarOperacion(ctx context.Context, g sincronizacion.Registro) error {
	entidadID := g.EntidadID
	if entidadID == (shared.ID{}) {
		entidadID = g.Operacion.ID
	}
	var codigo, mensaje *string
	if g.Error != nil {
		codigo, mensaje = nuloSiVacio(g.Error.Codigo), nuloSiVacio(g.Error.Mensaje)
	}
	payload := string(g.Operacion.Datos)
	if payload == "" {
		payload = "{}"
	}
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`INSERT INTO sync_operaciones (id, lote_id, empresa_id, dispositivo_id, secuencia_local, entidad, entidad_id, operacion,
		                              payload, estado, error_codigo, error_mensaje, creado_en_dispositivo, aplicado_en)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9::jsonb, $10::text, $11, $12, $13,
		         CASE WHEN $10::text = 'APLICADA' THEN now() END)
		 ON CONFLICT (id) DO UPDATE
		    SET estado = EXCLUDED.estado, error_codigo = EXCLUDED.error_codigo, error_mensaje = EXCLUDED.error_mensaje,
		        entidad_id = EXCLUDED.entidad_id, aplicado_en = EXCLUDED.aplicado_en`,
		g.Operacion.ID, g.LoteID, g.EmpresaID, g.Dispositivo, g.Operacion.SecuenciaLocal, g.Entidad, entidadID, g.Accion,
		payload, string(g.Estado), codigo, mensaje, g.Operacion.CreadoEn)
	return Traducir(err)
}
