package e2e

import (
	"context"
	"encoding/json"
	"net/http"
	"strconv"
	"strings"
	"testing"
	"time"

	"culturafit/backend/internal/domain/sincronizacion"
	"culturafit/backend/internal/presentation/http/openapi"
)

type paginaPull struct {
	Cursor        string                       `json:"cursor"`
	HasMore       bool                         `json:"has_more"`
	Cambios       map[string][]json.RawMessage `json:"cambios"`
	Eliminaciones []struct{ Tabla, ID string } `json:"eliminaciones"`
}

func pull(t *testing.T, k cliente, cursor string, limite int) paginaPull {
	t.Helper()
	r := k.llamar(t, http.MethodGet, "/sync/pull?cursor="+cursor+"&limit="+strconv.Itoa(limite), nil)
	esperar(t, r, http.StatusOK)
	var p paginaPull
	r.json(t, &p)
	if len(p.Cambios) != len(sincronizacion.TablasPull) {
		t.Errorf("cambios trae las %d tablas (vacías incluidas), trajo %d", len(sincronizacion.TablasPull), len(p.Cambios))
	}
	return p
}

// envejecer simula que los datos se escribieron hace una hora: sin esto todo
// lo sembrado cae dentro de la ventana segura y el cursor no avanza.
func envejecer(t *testing.T) {
	t.Helper()
	ctx := context.Background()
	tx, err := bd.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if _, err := tx.Exec(ctx, `SET LOCAL session_replication_role = replica`); err != nil {
		t.Fatal(err)
	}
	for _, tabla := range sincronizacion.TablasPull {
		if _, err := tx.Exec(ctx, `UPDATE `+tabla+` SET updated_at = updated_at - interval '1 hour'`); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := tx.Exec(ctx, `UPDATE sync_eliminaciones SET eliminado_en = eliminado_en - interval '1 hour'`); err != nil {
		t.Fatal(err)
	}
	if err := tx.Commit(ctx); err != nil {
		t.Fatal(err)
	}
}

type resultadoSync struct {
	ID        string  `json:"id"`
	Estado    string  `json:"estado"`
	EntidadID *string `json:"entidad_id"`
	Error     *struct {
		Code string `json:"code"`
	} `json:"error"`
}

func push(t *testing.T, k cliente, lote, dispositivo string, ops []map[string]any) map[string]resultadoSync {
	t.Helper()
	r := k.llamar(t, http.MethodPost, "/sync/push", map[string]any{"lote_id": lote, "dispositivo_id": dispositivo, "operaciones": ops})
	esperar(t, r, http.StatusOK)
	var res struct{ Resultados []resultadoSync }
	r.json(t, &res)
	if len(res.Resultados) != len(ops) {
		t.Fatalf("un resultado por operación: %s", r.cuerpo)
	}
	m := map[string]resultadoSync{}
	for _, x := range res.Resultados {
		m[x.ID] = x
	}
	return m
}

func op(seq int, tipo string, datos map[string]any, deps ...string) map[string]any {
	o := map[string]any{"id": nuevoID(), "secuencia_local": seq, "tipo": tipo,
		"creado_en": time.Now().UTC().Format(time.RFC3339), "datos": datos}
	if len(deps) > 0 {
		o["depende_de"] = deps
	}
	return o
}

func esperarEstado(t *testing.T, res map[string]resultadoSync, o map[string]any, estado, codigo string) resultadoSync {
	t.Helper()
	x := res[o["id"].(string)]
	cod := ""
	if x.Error != nil {
		cod = x.Error.Code
	}
	if x.Estado != estado || cod != codigo {
		t.Errorf("%s: estado %s (%s), se esperaba %s (%s)", o["tipo"], x.Estado, cod, estado, codigo)
	}
	return x
}

func TestSyncPull(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s2 := sucursalPorCodigo(t, admin.Perfil, "S02")
	k := como(admin, s2)

	var est openapi.SyncEstado
	r := como(admin, "").llamar(t, http.MethodGet, "/sync/estado", nil)
	esperar(t, r, http.StatusOK)
	r.json(t, &est)
	if v, _ := strconv.ParseInt(est.VersionActual, 10, 64); v == 0 || est.ZonaHoraria != "America/Lima" || est.DispositivoId != nil {
		t.Errorf("estado de sync: %+v", est)
	}
	esperarError(t, como(admin, "").llamar(t, http.MethodGet, "/sync/pull", nil), http.StatusBadRequest, "VALIDACION")

	// Recién sembrado todo está en la ventana segura: llega, pero el cursor no avanza
	p := pull(t, k, "", 5000)
	if p.Cursor != "0" || p.HasMore || len(p.Cambios["sucursales"]) < 3 {
		t.Errorf("primer pull en la ventana segura: cursor %s has_more %v sucursales %d", p.Cursor, p.HasMore, len(p.Cambios["sucursales"]))
	}

	// Carga inicial paginada
	envejecer(t)
	total, paginas, cursor := map[string]int{}, 0, "0"
	for {
		p := pull(t, k, cursor, 100)
		paginas++
		antes, _ := strconv.ParseInt(cursor, 10, 64)
		if c, _ := strconv.ParseInt(p.Cursor, 10, 64); c < antes {
			t.Fatalf("el cursor retrocedió: %s → %s", cursor, p.Cursor)
		}
		n := len(p.Eliminaciones)
		for tabla, filas := range p.Cambios {
			total[tabla] += len(filas)
			n += len(filas)
		}
		if p.HasMore && n != 100 {
			t.Errorf("una página intermedia trae el límite completo: %d", n)
		}
		cursor = p.Cursor
		if !p.HasMore || paginas > 50 {
			break
		}
	}
	if paginas < 2 || total["empresa_configuracion"] != 1 || total["sucursales"] < 3 || total["metodos_pago"] == 0 ||
		total["producto_variantes"] == 0 || total["stock"] == 0 {
		t.Errorf("carga inicial en %d páginas: %v", paginas, total)
	}
	var fila struct {
		SucursalID  string `json:"sucursal_id"`
		VersionSync string `json:"version_sync"`
	}
	p = pull(t, k, "0", 5000)
	for _, s := range p.Cambios["stock"] {
		if err := json.Unmarshal(s, &fila); err != nil || fila.SucursalID != s2 || fila.VersionSync == "" {
			t.Fatalf("el stock replicado es solo el de la sucursal activa y lleva version_sync como texto: %s", s)
		}
	}
	for _, e := range p.Cambios["empleados"] {
		if strings.Contains(string(e), "pin_hash") {
			t.Fatalf("pull no debe exponer pin_hash: %s", e)
		}
	}

	// Un cambio nuevo llega en el siguiente pull, sin mover el cursor hasta salir de la ventana
	r = k.llamar(t, http.MethodPost, "/marcas", map[string]any{"nombre": "Marca Sync E2E"})
	esperar(t, r, http.StatusCreated)
	p = pull(t, k, cursor, 1000)
	if len(p.Cambios["marcas"]) != 1 || p.Cursor != cursor || p.HasMore {
		t.Errorf("cambio reciente tras el cursor: marcas %d cursor %s→%s", len(p.Cambios["marcas"]), cursor, p.Cursor)
	}
}

func TestSyncPush(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s2 := sucursalPorCodigo(t, admin.Perfil, "S02")
	k := como(admin, s2)
	efectivo, gasto := idMetodo(t, k, "EFECTIVO"), idConcepto(t, k, "GASTO_OPERATIVO")

	r := k.llamar(t, http.MethodPost, "/dispositivos", map[string]any{"identificador": "pos-sync-s02", "nombre": "POS S02", "plataforma": "WINDOWS"})
	if r.status != http.StatusCreated && r.status != http.StatusOK {
		t.Fatalf("registro del dispositivo: %d %s", r.status, r.cuerpo)
	}
	var disp openapi.Dispositivo
	r.json(t, &disp)
	serieT := ""
	for _, s := range disp.Series {
		if s.Serie == "T002" {
			serieT = s.Id.String()
		}
	}
	if disp.CajaId == nil || serieT == "" {
		t.Fatalf("dispositivo de la Sucursal 2: %+v", disp)
	}
	dispositivo := disp.Id.String()
	creatina := productoParaVender(t, k, map[string]any{"nombre": "Creatina Sync E2E", "variantes": []map[string]any{{
		"codigo": "CREA-SYNC", "precio_venta": "80.00",
		"inventario_inicial": []map[string]any{{"sucursal_id": s2, "cantidad": "10", "costo_unitario": "40"}}}}})
	stock := func() string {
		var s string
		if err := bd.QueryRow(context.Background(), `SELECT s.cantidad::text FROM stock s JOIN producto_variantes v ON v.sku_id = s.sku_id WHERE s.sucursal_id = $1 AND v.id = $2`,
			s2, creatina).Scan(&s); err != nil {
			t.Fatal(err)
		}
		return s
	}

	esperarError(t, k.llamar(t, http.MethodPost, "/sync/push", map[string]any{"lote_id": nuevoID(), "dispositivo_id": nuevoID(),
		"operaciones": []map[string]any{}}), http.StatusBadRequest, "VALIDACION")

	// Lote 1: un día offline completo, llegado desordenado
	jornada, turno, cli, venta, malo := nuevoID(), nuevoID(), nuevoID(), nuevoID(), nuevoID()
	abrirJ := op(1, "jornada.abrir", map[string]any{"id": jornada})
	abrirT := op(2, "turno.abrir", map[string]any{"id": turno, "caja_id": disp.CajaId, "monto_inicial": "20.00"}, abrirJ["id"].(string))
	cliente := op(3, "cliente.guardar", map[string]any{"id": cli, "tipo_documento": "1", "numero_documento": "70999888",
		"nombre_razon_social": "Cliente Offline"})
	hace := time.Now().Add(-5 * time.Minute).UTC().Truncate(time.Second)
	vender := op(4, "venta.crear", map[string]any{"id": venta, "es_offline": true, "serie_id": serieT,
		"numero": 7, "fecha_emision": hace.Format(time.RFC3339), "turno_caja_id": turno,
		"lineas": []map[string]any{{"variante_id": creatina, "cantidad": "2", "precio_unitario": "80.00"}},
		"pagos":  []map[string]any{{"metodo_pago_id": efectivo, "monto": "160.00"}}, "total_esperado": "160.00"},
		abrirT["id"].(string), cliente["id"].(string))
	egreso := op(5, "movimiento_caja.crear", map[string]any{"id": nuevoID(), "tipo": "EGRESO", "concepto_id": gasto, "monto": "10.00",
		"turno_caja_id": turno}, abrirT["id"].(string))
	descuadre := op(6, "venta.crear", map[string]any{"id": malo, "turno_caja_id": turno,
		"lineas": []map[string]any{{"variante_id": creatina, "cantidad": "1", "precio_unitario": "80.00"}},
		"pagos":  []map[string]any{{"metodo_pago_id": efectivo, "monto": "75.00"}}, "total_esperado": "75.00"})
	anular := op(7, "venta.anular", map[string]any{"venta_id": malo, "motivo": "Error de cobro"}, descuadre["id"].(string))
	lote := nuevoID()
	ops := []map[string]any{anular, vender, abrirT, descuadre, cliente, abrirJ, egreso}
	res := push(t, k, lote, dispositivo, ops)
	esperarEstado(t, res, abrirJ, "APLICADA", "")
	esperarEstado(t, res, abrirT, "APLICADA", "")
	if x := esperarEstado(t, res, cliente, "APLICADA", ""); x.EntidadID == nil || *x.EntidadID != cli {
		t.Errorf("cliente.guardar devuelve su id: %+v", x)
	}
	esperarEstado(t, res, vender, "APLICADA", "")
	esperarEstado(t, res, egreso, "APLICADA", "")
	esperarEstado(t, res, descuadre, "RECHAZADA", "TOTAL_NO_CUADRA")
	esperarEstado(t, res, anular, "OMITIDA", "CF004")
	r = k.llamar(t, http.MethodGet, "/ventas/"+venta, nil)
	esperar(t, r, http.StatusOK)
	v := ventaDe(t, r)
	if v.NumeroCompleto != "T002-000007" || !v.EsOffline || v.TurnoCajaId == nil || v.TurnoCajaId.String() != turno || stock() != "8.000" {
		t.Errorf("venta offline aplicada: %+v (stock %s)", v, stock())
	}
	var estadoLote string
	var aplicadas, rechazadas, registradas int
	if err := bd.QueryRow(context.Background(), `SELECT estado, aplicadas, rechazadas,
	        (SELECT count(*) FROM sync_operaciones WHERE lote_id = l.id) FROM sync_lotes l WHERE id = $1`, lote).
		Scan(&estadoLote, &aplicadas, &rechazadas, &registradas); err != nil {
		t.Fatal(err)
	}
	if estadoLote != "PROCESADO_CON_ERRORES" || aplicadas != 5 || rechazadas != 1 || registradas != 6 {
		t.Errorf("lote: %s aplicadas %d rechazadas %d registradas %d (la omitida no se registra)", estadoLote, aplicadas, rechazadas, registradas)
	}

	// Reenviar el lote (p. ej. se cortó la respuesta) no aplica nada dos veces
	res = push(t, k, lote, dispositivo, ops)
	for _, o := range []map[string]any{abrirJ, abrirT, cliente, vender, egreso} {
		esperarEstado(t, res, o, "DUPLICADA", "")
	}
	esperarEstado(t, res, descuadre, "RECHAZADA", "TOTAL_NO_CUADRA")
	esperarEstado(t, res, anular, "OMITIDA", "CF004")
	if stock() != "8.000" {
		t.Errorf("el reenvío no descuenta stock otra vez: %s", stock())
	}

	// Lote 2: remapeo de cliente, fusión de jornada, devolución y cierre del día
	var detalle string
	if len(v.Lineas) == 1 {
		detalle = v.Lineas[0].Id.String()
	}
	otroCliente := op(1, "cliente.guardar", map[string]any{"id": nuevoID(), "tipo_documento": "1", "numero_documento": "70999888",
		"nombre_razon_social": "Cliente Offline (otro POS)"})
	otraJornada := op(2, "jornada.abrir", map[string]any{"id": nuevoID()})
	devolver := op(3, "devolucion.crear", map[string]any{"venta_id": venta, "id": nuevoID(), "tipo": "DEVOLUCION_PARCIAL",
		"motivo": "Producto dañado", "reintegra_stock": true, "lineas": []map[string]any{{"venta_detalle_id": detalle, "cantidad": "1"}},
		"reembolso": map[string]any{"metodo_pago_id": efectivo, "monto": "80.00"}})
	cerrarT := op(4, "turno.cerrar", map[string]any{"turno_id": turno, "tipo_cierre": "CIEGO",
		"declarado": []map[string]any{{"metodo_pago_id": efectivo, "monto": "90.00"}}}, devolver["id"].(string))
	cerrarJ := op(5, "jornada.cerrar", map[string]any{"jornada_id": jornada, "observaciones": "Cierre offline"}, cerrarT["id"].(string))
	res = push(t, k, nuevoID(), dispositivo, []map[string]any{otroCliente, otraJornada, devolver, cerrarT, cerrarJ})
	if x := esperarEstado(t, res, otroCliente, "APLICADA", ""); x.EntidadID == nil || *x.EntidadID != cli {
		t.Errorf("el mismo documento remapea al cliente existente: %+v", x)
	}
	if x := esperarEstado(t, res, otraJornada, "APLICADA", ""); x.EntidadID == nil || *x.EntidadID != jornada {
		t.Errorf("la jornada abierta en otro equipo se fusiona con la existente: %+v", x)
	}
	esperarEstado(t, res, devolver, "APLICADA", "")
	esperarEstado(t, res, cerrarT, "APLICADA", "")
	esperarEstado(t, res, cerrarJ, "APLICADA", "")
	if stock() != "9.000" {
		t.Errorf("la devolución reintegra stock: %s", stock())
	}
	tu := turnoDe(t, k.llamar(t, http.MethodGet, "/turnos/"+turno, nil))
	if tu.Estado != "CERRADO" || dineroDe(tu.MontoEsperado) != "90.00" || dineroDe(tu.Diferencia) != "0.00" {
		t.Errorf("turno cerrado offline (20 + 160 − 10 − 80): %+v", tu)
	}
	esperarError(t, k.llamar(t, http.MethodGet, "/jornadas/actual", nil), http.StatusNotFound, "NO_ENCONTRADO")

	// Cerrar de nuevo lo ya cerrado (otro equipo se adelantó) cumple la intención
	res = push(t, k, nuevoID(), dispositivo, []map[string]any{op(1, "turno.cerrar", map[string]any{"turno_id": turno, "tipo_cierre": "CIEGO",
		"declarado": []map[string]any{{"metodo_pago_id": efectivo, "monto": "1.00"}}})})
	for _, x := range res {
		if x.Estado != "DUPLICADA" {
			t.Errorf("cerrar un turno ya cerrado: %+v", x)
		}
	}

	// Seguridad RBAC en sync/push: un usuario sin permiso ventas.anular recibe SIN_PERMISO.
	// El cajero demo opera en la Sucursal 1 con su propio POS; el permiso se valida
	// por operación antes de buscar la venta.
	cajero := loginCajeroPOS(t)
	kc := como(cajero, sucursalPorCodigo(t, admin.Perfil, "S01"))
	anularSinPermiso := op(1, "venta.anular", map[string]any{"venta_id": nuevoID(), "motivo": "Intento sin permiso"})
	resPerm := push(t, kc, nuevoID(), cajero.Dispositivo.Id.String(), []map[string]any{anularSinPermiso})
	esperarEstado(t, resPerm, anularSinPermiso, "RECHAZADA", "SIN_PERMISO")
}
