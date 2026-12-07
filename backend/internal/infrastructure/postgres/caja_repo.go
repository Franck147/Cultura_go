package postgres

import (
	"context"
	"encoding/json"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"culturafit/backend/internal/domain/caja"
	"culturafit/backend/internal/domain/shared"
)

type CajaRepo struct{ base }

func NuevoCajaRepo(p *pgxpool.Pool) *CajaRepo { return &CajaRepo{base{p}} }

var _ caja.Repositorio = (*CajaRepo)(nil)

// ---------------------------------------------------------------- Cajas

func (r *CajaRepo) Cajas(ctx context.Context, empresaID, sucursalID shared.ID) ([]caja.Caja, error) {
	return r.cajas(ctx, `c.empresa_id = $1 AND c.sucursal_id = $2`, empresaID, sucursalID)
}

func (r *CajaRepo) Caja(ctx context.Context, empresaID, id shared.ID) (caja.Caja, error) {
	cs, err := r.cajas(ctx, `c.empresa_id = $1 AND c.id = $2`, empresaID, id)
	if err != nil {
		return caja.Caja{}, err
	}
	if len(cs) == 0 {
		return caja.Caja{}, shared.NoEncontrado("Caja no encontrada")
	}
	return cs[0], nil
}

func (r *CajaRepo) cajas(ctx context.Context, filtro string, args ...any) ([]caja.Caja, error) {
	db := Conexion(ctx, r.pool)
	filas, err := db.Query(ctx,
		`SELECT c.id, c.empresa_id, c.sucursal_id, c.codigo, c.nombre, c.activo, t.id
		   FROM cajas c LEFT JOIN turnos_caja t ON t.caja_id = c.id AND t.estado = 'ABIERTO'
		  WHERE `+filtro+` AND c.deleted_at IS NULL
		  ORDER BY c.codigo`, args...)
	if err != nil {
		return nil, Traducir(err)
	}
	var turnos []shared.ID
	cs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (caja.Caja, error) {
		var c caja.Caja
		var turno *shared.ID
		err := f.Scan(&c.ID, &c.EmpresaID, &c.SucursalID, &c.Codigo, &c.Nombre, &c.Activo, &turno)
		if turno != nil {
			turnos = append(turnos, *turno)
			c.TurnoAbierto = &caja.Turno{ID: *turno}
		}
		return c, err
	})
	if err != nil || len(turnos) == 0 {
		return cs, Traducir(err)
	}
	ts, err := r.turnos(ctx, `t.id = ANY($1)`, turnos)
	if err != nil {
		return nil, err
	}
	porID := map[shared.ID]caja.Turno{}
	for _, t := range ts {
		porID[t.ID] = t
	}
	for i := range cs {
		if cs[i].TurnoAbierto != nil {
			t := porID[cs[i].TurnoAbierto.ID]
			cs[i].TurnoAbierto = &t
		}
	}
	return cs, nil
}

func (r *CajaRepo) CrearCaja(ctx context.Context, c caja.Caja) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`INSERT INTO cajas (id, empresa_id, sucursal_id, codigo, nombre, activo) VALUES ($1, $2, $3, $4, $5, $6)`,
		c.ID, c.EmpresaID, c.SucursalID, c.Codigo, c.Nombre, c.Activo)
	return Traducir(err)
}

func (r *CajaRepo) ActualizarCaja(ctx context.Context, c caja.Caja) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE cajas SET codigo = $2, nombre = $3, activo = $4 WHERE id = $1`, c.ID, c.Codigo, c.Nombre, c.Activo)
	return Traducir(err)
}

// Kpis: efectivo = cobros en efectivo de ventas (excluyendo borradores) + ingresos − egresos
// en efectivo (movimientos registrados), del día y del mes de negocio.
func (r *CajaRepo) Kpis(ctx context.Context, empresaID, sucursalID shared.ID, hoy time.Time) (caja.Kpis, error) {
	var k caja.Kpis
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`WITH efectivo AS (
		     SELECT p.fecha_negocio AS dia, p.monto
		       FROM venta_pagos p
		       JOIN ventas v ON v.id = p.venta_id AND v.estado <> 'BORRADOR'
		       JOIN metodos_pago mp ON mp.id = p.metodo_pago_id AND mp.tipo = 'EFECTIVO'
		      WHERE p.empresa_id = $1 AND p.sucursal_id = $2
		        AND p.fecha_negocio BETWEEN date_trunc('month', $3::date)::date AND $3::date
		     UNION ALL
		     SELECT m.fecha_negocio, CASE m.tipo WHEN 'INGRESO' THEN m.monto ELSE -m.monto END
		       FROM movimientos_caja m
		       JOIN metodos_pago mp ON mp.id = m.metodo_pago_id AND mp.tipo = 'EFECTIVO'
		      WHERE m.empresa_id = $1 AND m.sucursal_id = $2 AND m.estado = 'REGISTRADO'
		        AND m.fecha_negocio BETWEEN date_trunc('month', $3::date)::date AND $3::date)
		 SELECT (SELECT count(*) FROM cajas
		          WHERE empresa_id = $1 AND sucursal_id = $2 AND activo AND deleted_at IS NULL)::int,
		        (SELECT count(*) FROM turnos_caja
		          WHERE empresa_id = $1 AND sucursal_id = $2 AND (abierto_en AT TIME ZONE 'America/Lima')::date = $3::date)::int,
		        coalesce((SELECT sum(monto) FROM efectivo WHERE dia = $3::date), 0),
		        coalesce((SELECT sum(monto) FROM efectivo), 0)`,
		empresaID, sucursalID, hoy).Scan(&k.CajasTotales, &k.AperturasHoy, &k.EfectivoHoy, &k.EfectivoMes)
	return k, Traducir(err)
}

func (r *CajaRepo) CajaDeDispositivo(ctx context.Context, dispositivoID shared.ID) (*shared.ID, error) {
	var id *shared.ID
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT d.caja_id FROM dispositivos d
		   LEFT JOIN cajas c ON c.id = d.caja_id
		  WHERE d.id = $1 AND d.activo AND (c.id IS NULL OR (c.activo AND c.deleted_at IS NULL))`, dispositivoID).Scan(&id)
	return id, Traducir(err)
}

// ---------------------------------------------------------------- Jornadas

const consultaJornada = `SELECT j.id, j.empresa_id, j.sucursal_id, s.nombre, j.fecha_operacion, j.estado, j.monto_inicial,
	j.abierta_por, trim(ua.nombres || ' ' || coalesce(ua.apellidos, '')), j.abierta_en,
	j.cerrada_por, coalesce(trim(uc.nombres || ' ' || coalesce(uc.apellidos, '')), ''), j.cerrada_en,
	extract(epoch FROM coalesce(j.duracion, now() - j.abierta_en))::bigint,
	coalesce(j.cantidad_ventas, (SELECT count(*) FROM ventas v WHERE v.jornada_id = j.id AND v.estado = 'COMPLETADA'))::int,
	coalesce(j.total_ventas, (SELECT coalesce(sum(v.total), 0) FROM ventas v WHERE v.jornada_id = j.id AND v.estado = 'COMPLETADA')),
	coalesce(j.total_ingresos, (SELECT coalesce(sum(m.monto), 0) FROM movimientos_caja m
	                             WHERE m.jornada_id = j.id AND m.estado = 'REGISTRADO' AND m.tipo = 'INGRESO')),
	coalesce(j.total_egresos, (SELECT coalesce(sum(m.monto), 0) FROM movimientos_caja m
	                            WHERE m.jornada_id = j.id AND m.estado = 'REGISTRADO' AND m.tipo = 'EGRESO')),
	coalesce(j.observaciones, '')
	FROM jornadas j
	JOIN sucursales s ON s.id = j.sucursal_id
	JOIN usuarios ua ON ua.id = j.abierta_por
	LEFT JOIN usuarios uc ON uc.id = j.cerrada_por`

func escanearJornada(f escaner) (caja.Jornada, error) {
	var j caja.Jornada
	var segundos int64
	err := f.Scan(&j.ID, &j.EmpresaID, &j.SucursalID, &j.Sucursal, &j.FechaOperacion, &j.Estado, &j.MontoInicial,
		&j.AbiertaPorID, &j.AbiertaPor, &j.AbiertaEn, &j.CerradaPorID, &j.CerradaPor, &j.CerradaEn, &segundos,
		&j.CantidadVentas, &j.TotalVentas, &j.TotalIngresos, &j.TotalEgresos, &j.Observaciones)
	j.Duracion = time.Duration(segundos) * time.Second
	return j, err
}

func (r *CajaRepo) Jornada(ctx context.Context, empresaID, id shared.ID) (caja.Jornada, error) {
	j, err := escanearJornada(Conexion(ctx, r.pool).QueryRow(ctx, consultaJornada+` WHERE j.id = $1 AND j.empresa_id = $2`, id, empresaID))
	return j, Traducir(err)
}

func (r *CajaRepo) JornadaAbierta(ctx context.Context, sucursalID shared.ID) (caja.Jornada, error) {
	j, err := escanearJornada(Conexion(ctx, r.pool).QueryRow(ctx,
		consultaJornada+` WHERE j.sucursal_id = $1 AND j.estado = 'ABIERTA'`, sucursalID))
	return j, Traducir(err)
}

func (r *CajaRepo) Jornadas(ctx context.Context, f caja.FiltroJornadas) ([]caja.Jornada, string, error) {
	desde, err := cursorAID(f.Cursor)
	if err != nil {
		return nil, "", err
	}
	limite := limiteValido(f.Limite)
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaJornada+`
		WHERE j.empresa_id = $1 AND j.sucursal_id = $2
		  AND ($3::date IS NULL OR j.fecha_operacion >= $3::date)
		  AND ($4::date IS NULL OR j.fecha_operacion <= $4::date)
		  AND ($5::uuid IS NULL OR j.id < $5::uuid)
		ORDER BY j.id DESC LIMIT $6`, f.EmpresaID, f.SucursalID, f.Desde, f.Hasta, desde, limite+1)
	if err != nil {
		return nil, "", Traducir(err)
	}
	js, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (caja.Jornada, error) { return escanearJornada(f) })
	if err != nil {
		return nil, "", Traducir(err)
	}
	js, sig := paginar(js, limite, func(j caja.Jornada) string { return idACursor(j.ID) })
	return js, sig, nil
}

func (r *CajaRepo) AbrirJornada(ctx context.Context, j caja.Jornada) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`INSERT INTO jornadas (id, empresa_id, sucursal_id, fecha_operacion, monto_inicial, abierta_por)
		 VALUES ($1, $2, $3, $4, $5, $6)`, j.ID, j.EmpresaID, j.SucursalID, j.FechaOperacion, j.MontoInicial, j.AbiertaPorID)
	return Traducir(err)
}

func (r *CajaRepo) CerrarJornada(ctx context.Context, id, usuarioID shared.ID, observaciones string) error {
	db := Conexion(ctx, r.pool)
	if _, err := db.Exec(ctx, `SELECT fn_cerrar_jornada($1, $2)`, id, usuarioID); err != nil {
		return Traducir(err)
	}
	if observaciones == "" {
		return nil
	}
	_, err := db.Exec(ctx, `UPDATE jornadas SET observaciones = $2 WHERE id = $1`, id, observaciones)
	return Traducir(err)
}

// ---------------------------------------------------------------- Turnos

// El esperado de un turno abierto se calcula en vivo (fn_resumen_turno); el
// servicio lo oculta a quien no supervisa (cierre ciego).
const consultaTurno = `SELECT t.id, t.empresa_id, t.sucursal_id, t.caja_id, c.nombre, t.jornada_id, t.dispositivo_id,
	t.monto_inicial, t.abierto_por, trim(ua.nombres || ' ' || coalesce(ua.apellidos, '')), t.abierto_en,
	t.cerrado_por, coalesce(trim(uc.nombres || ' ' || coalesce(uc.apellidos, '')), ''), t.cerrado_en,
	coalesce(t.tipo_cierre, ''), t.monto_final,
	CASE WHEN t.estado = 'ABIERTO'
	     THEN (SELECT sum(r.esperado) FROM fn_resumen_turno(t.id) r WHERE r.tipo = 'EFECTIVO')
	     ELSE t.monto_esperado END,
	t.diferencia, coalesce(t.observaciones, '')
	FROM turnos_caja t
	JOIN cajas c ON c.id = t.caja_id
	JOIN usuarios ua ON ua.id = t.abierto_por
	LEFT JOIN usuarios uc ON uc.id = t.cerrado_por`

func escanearTurno(f escaner) (caja.Turno, error) {
	var t caja.Turno
	var tipo string
	err := f.Scan(&t.ID, &t.EmpresaID, &t.SucursalID, &t.CajaID, &t.Caja, &t.JornadaID, &t.DispositivoID,
		&t.MontoInicial, &t.AbiertoPorID, &t.AbiertoPor, &t.AbiertoEn, &t.CerradoPorID, &t.CerradoPor, &t.CerradoEn,
		&tipo, &t.MontoFinal, &t.MontoEsperado, &t.Diferencia, &t.Observaciones)
	t.TipoCierre = caja.TipoCierre(tipo)
	return t, err
}

func (r *CajaRepo) turnos(ctx context.Context, filtro string, args ...any) ([]caja.Turno, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaTurno+` WHERE `+filtro, args...)
	if err != nil {
		return nil, Traducir(err)
	}
	ts, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (caja.Turno, error) { return escanearTurno(f) })
	if err != nil {
		return nil, Traducir(err)
	}
	return ts, r.arqueos(ctx, ts)
}

func (r *CajaRepo) arqueos(ctx context.Context, ts []caja.Turno) error {
	var ids []shared.ID
	pos := map[shared.ID]int{}
	for i, t := range ts {
		if !t.Abierto() {
			ids, pos[t.ID] = append(ids, t.ID), i
		}
	}
	if len(ids) == 0 {
		return nil
	}
	return recorrer(ctx, Conexion(ctx, r.pool),
		`SELECT a.turno_id, a.metodo_pago_id, mp.nombre, a.monto_esperado, a.monto_declarado, a.diferencia
		   FROM turno_arqueos a JOIN metodos_pago mp ON mp.id = a.metodo_pago_id
		  WHERE a.turno_id = ANY($1) ORDER BY mp.orden, mp.nombre`, []any{ids}, func(f pgx.Rows) error {
			var tid shared.ID
			var a caja.Arqueo
			if err := f.Scan(&tid, &a.MetodoPagoID, &a.Metodo, &a.Esperado, &a.Declarado, &a.Diferencia); err != nil {
				return err
			}
			ts[pos[tid]].Arqueos = append(ts[pos[tid]].Arqueos, a)
			return nil
		})
}

func (r *CajaRepo) uno(ctx context.Context, filtro string, args ...any) (caja.Turno, error) {
	ts, err := r.turnos(ctx, filtro, args...)
	if err != nil {
		return caja.Turno{}, err
	}
	if len(ts) == 0 {
		return caja.Turno{}, shared.NoEncontrado("Turno no encontrado")
	}
	return ts[0], nil
}

func (r *CajaRepo) Turno(ctx context.Context, empresaID, id shared.ID) (caja.Turno, error) {
	return r.uno(ctx, `t.id = $1 AND t.empresa_id = $2`, id, empresaID)
}

func (r *CajaRepo) TurnoAbiertoDeCaja(ctx context.Context, cajaID shared.ID) (caja.Turno, error) {
	return r.uno(ctx, `t.caja_id = $1 AND t.estado = 'ABIERTO'`, cajaID)
}

func (r *CajaRepo) Turnos(ctx context.Context, f caja.FiltroTurnos) ([]caja.Turno, string, error) {
	desde, err := cursorAID(f.Cursor)
	if err != nil {
		return nil, "", err
	}
	limite := limiteValido(f.Limite)
	ts, err := r.turnos(ctx, `t.empresa_id = $1 AND t.sucursal_id = $2
		  AND ($3::uuid IS NULL OR t.caja_id = $3::uuid)
		  AND ($4::text = '' OR t.estado = $4::text)
		  AND ($5::date IS NULL OR (t.abierto_en AT TIME ZONE 'America/Lima')::date >= $5::date)
		  AND ($6::date IS NULL OR (t.abierto_en AT TIME ZONE 'America/Lima')::date <= $6::date)
		  AND ($7::uuid IS NULL OR t.id < $7::uuid)
		ORDER BY t.id DESC LIMIT $8`, f.EmpresaID, f.SucursalID, f.CajaID, f.Estado, f.Desde, f.Hasta, desde, limite+1)
	if err != nil {
		return nil, "", err
	}
	ts, sig := paginar(ts, limite, func(t caja.Turno) string { return idACursor(t.ID) })
	return ts, sig, nil
}

func (r *CajaRepo) AbrirTurno(ctx context.Context, t caja.Turno) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`INSERT INTO turnos_caja (id, empresa_id, sucursal_id, caja_id, jornada_id, dispositivo_id, monto_inicial, abierto_por)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
		t.ID, t.EmpresaID, t.SucursalID, t.CajaID, t.JornadaID, t.DispositivoID, t.MontoInicial, t.AbiertoPorID)
	return Traducir(err)
}

func (r *CajaRepo) ResumenTurno(ctx context.Context, turnoID shared.ID) ([]caja.ResumenMetodo, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT metodo_pago_id, metodo, tipo, monto_inicial, cobros, ingresos, egresos, esperado FROM fn_resumen_turno($1)`, turnoID)
	if err != nil {
		return nil, Traducir(err)
	}
	rs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (caja.ResumenMetodo, error) {
		var m caja.ResumenMetodo
		return m, f.Scan(&m.MetodoPagoID, &m.Metodo, &m.Tipo, &m.MontoInicial, &m.Cobros, &m.Ingresos, &m.Egresos, &m.Esperado)
	})
	return rs, Traducir(err)
}

func (r *CajaRepo) BloquearTurno(ctx context.Context, turnoID shared.ID) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx, `SELECT 1 FROM turnos_caja WHERE id = $1 FOR UPDATE`, turnoID)
	return Traducir(err)
}

func (r *CajaRepo) CerrarTurno(ctx context.Context, turnoID, usuarioID shared.ID, tipo caja.TipoCierre,
	declarado map[shared.ID]shared.Decimal, conteo map[string]int, observaciones string) error {
	dec := make(map[string]string, len(declarado))
	for k, v := range declarado {
		dec[k.String()] = v.String()
	}
	datos, _ := json.Marshal(dec)
	var cont []byte
	if conteo != nil {
		cont, _ = json.Marshal(conteo)
	}
	_, err := Conexion(ctx, r.pool).Exec(ctx, `SELECT fn_cerrar_turno($1, $2, $3, $4::jsonb, $5::jsonb, $6)`,
		turnoID, usuarioID, string(tipo), string(datos), nuloSiVacioB(cont), nuloSiVacio(observaciones))
	return Traducir(err)
}

func nuloSiVacioB(b []byte) *string {
	if len(b) == 0 {
		return nil
	}
	s := string(b)
	return &s
}

// ---------------------------------------------------------------- Movimientos

func (r *CajaRepo) Conceptos(ctx context.Context, empresaID shared.ID) ([]caja.Concepto, error) {
	filas, err := Conexion(ctx, r.pool).Query(ctx,
		`SELECT id, tipo, coalesce(codigo, ''), nombre, es_sistema, activo FROM conceptos_caja
		  WHERE empresa_id = $1 AND activo AND deleted_at IS NULL ORDER BY tipo DESC, es_sistema DESC, nombre`, empresaID)
	if err != nil {
		return nil, Traducir(err)
	}
	cs, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (caja.Concepto, error) {
		var c caja.Concepto
		return c, f.Scan(&c.ID, &c.Tipo, &c.Codigo, &c.Nombre, &c.EsSistema, &c.Activo)
	})
	return cs, Traducir(err)
}

func (r *CajaRepo) Concepto(ctx context.Context, empresaID, id shared.ID) (caja.Concepto, error) {
	var c caja.Concepto
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT id, tipo, coalesce(codigo, ''), nombre, es_sistema, activo FROM conceptos_caja
		  WHERE id = $1 AND empresa_id = $2 AND deleted_at IS NULL`, id, empresaID).
		Scan(&c.ID, &c.Tipo, &c.Codigo, &c.Nombre, &c.EsSistema, &c.Activo)
	return c, Traducir(err)
}

func (r *CajaRepo) MetodoEfectivo(ctx context.Context, empresaID shared.ID) (shared.ID, error) {
	var id shared.ID
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT id FROM metodos_pago WHERE empresa_id = $1 AND tipo = 'EFECTIVO' AND activo AND deleted_at IS NULL
		  ORDER BY codigo = 'EFECTIVO' DESC, orden LIMIT 1`, empresaID).Scan(&id)
	if err != nil && shared.Como(Traducir(err)).Tipo == shared.TipoNoEncontrado {
		return id, shared.ReglaNegocio(shared.CodigoReglaNegocio, "La empresa no tiene un método de pago en efectivo activo")
	}
	return id, Traducir(err)
}

const consultaMovimiento = `SELECT m.id, m.empresa_id, m.sucursal_id, m.turno_caja_id, m.jornada_id, m.tipo, m.concepto_id, co.nombre,
	m.metodo_pago_id, mp.nombre, m.monto, coalesce(m.descripcion, ''), coalesce(m.documento_ref, ''), m.compra_id, m.devolucion_id,
	m.usuario_id, trim(u.nombres || ' ' || coalesce(u.apellidos, '')), m.dispositivo_id, m.estado, m.fecha, m.fecha_negocio,
	coalesce(m.motivo_anulacion, ''), m.venta_id,
	coalesce(ve.serie || '-' || lpad(ve.numero::text, 6, '0'), '')
	FROM movimientos_caja m
	JOIN conceptos_caja co ON co.id = m.concepto_id
	JOIN metodos_pago mp ON mp.id = m.metodo_pago_id
	JOIN usuarios u ON u.id = m.usuario_id
	LEFT JOIN ventas ve ON ve.id = m.venta_id`

func escanearMovimiento(f escaner) (caja.Movimiento, error) {
	var m caja.Movimiento
	err := f.Scan(&m.ID, &m.EmpresaID, &m.SucursalID, &m.TurnoCajaID, &m.JornadaID, &m.Tipo, &m.ConceptoID, &m.Concepto,
		&m.MetodoPagoID, &m.MetodoPago, &m.Monto, &m.Descripcion, &m.DocumentoRef, &m.CompraID, &m.DevolucionID,
		&m.UsuarioID, &m.Usuario, &m.DispositivoID, &m.Estado, &m.Fecha, &m.FechaNegocio, &m.MotivoAnulacion,
		&m.VentaID, &m.VentaNumero)
	return m, err
}

func (r *CajaRepo) VentaDescontable(ctx context.Context, empresaID, ventaID shared.ID) (caja.VentaDescontable, error) {
	var v caja.VentaDescontable
	err := Conexion(ctx, r.pool).QueryRow(ctx,
		`SELECT v.sucursal_id, coalesce(v.serie || '-' || lpad(v.numero::text, 6, '0'), 'sin número'), v.estado, v.total,
		        coalesce((SELECT sum(m.monto) FROM movimientos_caja m WHERE m.venta_id = v.id AND m.estado = 'REGISTRADO'), 0)
		   FROM ventas v WHERE v.id = $1 AND v.empresa_id = $2
		    FOR UPDATE OF v`, ventaID, empresaID).Scan(&v.SucursalID, &v.Numero, &v.Estado, &v.Total, &v.Descontado)
	return v, Traducir(err)
}

func (r *CajaRepo) Movimiento(ctx context.Context, empresaID, id shared.ID) (caja.Movimiento, error) {
	m, err := escanearMovimiento(Conexion(ctx, r.pool).QueryRow(ctx,
		consultaMovimiento+` WHERE m.id = $1 AND m.empresa_id = $2`, id, empresaID))
	return m, Traducir(err)
}

func (r *CajaRepo) Movimientos(ctx context.Context, f caja.FiltroMovimientos) ([]caja.Movimiento, string, error) {
	desde, err := cursorAID(f.Cursor)
	if err != nil {
		return nil, "", err
	}
	limite := limiteValido(f.Limite)
	filas, err := Conexion(ctx, r.pool).Query(ctx, consultaMovimiento+`
		WHERE m.empresa_id = $1 AND m.sucursal_id = $2
		  AND ($3::uuid IS NULL OR m.turno_caja_id = $3::uuid)
		  AND ($4::text = '' OR m.tipo = $4::text)
		  AND ($5::date IS NULL OR m.fecha_negocio >= $5::date)
		  AND ($6::date IS NULL OR m.fecha_negocio <= $6::date)
		  AND ($7::uuid IS NULL OR m.id < $7::uuid)
		  AND ($9::uuid IS NULL OR m.venta_id = $9::uuid)
		ORDER BY m.id DESC LIMIT $8`, f.EmpresaID, f.SucursalID, f.TurnoID, f.Tipo, f.Desde, f.Hasta, desde, limite+1, f.VentaID)
	if err != nil {
		return nil, "", Traducir(err)
	}
	ms, err := pgx.CollectRows(filas, func(f pgx.CollectableRow) (caja.Movimiento, error) { return escanearMovimiento(f) })
	if err != nil {
		return nil, "", Traducir(err)
	}
	ms, sig := paginar(ms, limite, func(m caja.Movimiento) string { return idACursor(m.ID) })
	return ms, sig, nil
}

func (r *CajaRepo) RegistrarMovimiento(ctx context.Context, m caja.Movimiento) error {
	_, err := Conexion(ctx, r.pool).Exec(ctx,
		`INSERT INTO movimientos_caja (id, empresa_id, sucursal_id, turno_caja_id, jornada_id, tipo, concepto_id, metodo_pago_id,
		                              monto, descripcion, documento_ref, usuario_id, dispositivo_id, fecha, fecha_negocio, venta_id)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16)`,
		m.ID, m.EmpresaID, m.SucursalID, m.TurnoCajaID, m.JornadaID, string(m.Tipo), m.ConceptoID, m.MetodoPagoID,
		m.Monto, nuloSiVacio(m.Descripcion), nuloSiVacio(m.DocumentoRef), m.UsuarioID, m.DispositivoID, m.Fecha, m.FechaNegocio,
		m.VentaID)
	return Traducir(err)
}

func (r *CajaRepo) AnularMovimiento(ctx context.Context, id, usuarioID shared.ID, motivo string) error {
	tag, err := Conexion(ctx, r.pool).Exec(ctx,
		`UPDATE movimientos_caja SET estado = 'ANULADO', anulado_por = $2, anulado_en = now(), motivo_anulacion = $3
		  WHERE id = $1 AND estado = 'REGISTRADO'`, id, usuarioID, motivo)
	if err != nil {
		return Traducir(err)
	}
	if tag.RowsAffected() == 0 {
		return shared.Conflicto(shared.CodigoYaAplicado, "El movimiento ya está anulado")
	}
	return nil
}
