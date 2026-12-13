package e2e

import (
	"context"
	"net/http"
	"testing"
	"time"

	"github.com/google/uuid"

	"culturafit/backend/internal/presentation/http/openapi"
)

func nuevoID() string { return uuid.Must(uuid.NewV7()).String() }

func hoy() string { return time.Now().In(time.FixedZone("Lima", -5*3600)).Format(time.DateOnly) }

func idMetodo(t *testing.T, k cliente, codigo string) string {
	t.Helper()
	r := k.llamar(t, http.MethodGet, "/metodos-pago", nil)
	esperar(t, r, http.StatusOK)
	var ms struct{ Data []openapi.MetodoPago }
	r.json(t, &ms)
	for _, m := range ms.Data {
		if m.Codigo == codigo {
			return m.Id.String()
		}
	}
	t.Fatalf("método %s no encontrado", codigo)
	return ""
}

func idConcepto(t *testing.T, k cliente, codigo string) string {
	t.Helper()
	r := k.llamar(t, http.MethodGet, "/conceptos-caja", nil)
	esperar(t, r, http.StatusOK)
	var cs struct{ Data []openapi.ConceptoCaja }
	r.json(t, &cs)
	if len(cs.Data) != 8 {
		t.Errorf("la empresa nace con 8 conceptos de caja (incluye DESCUENTO_CLIENTE), hay %d", len(cs.Data))
	}
	for _, c := range cs.Data {
		if c.Codigo != nil && *c.Codigo == codigo {
			return c.Id.String()
		}
	}
	t.Fatalf("concepto %s no encontrado", codigo)
	return ""
}

func loginCajeroPOS(t *testing.T) openapi.LoginResponse {
	t.Helper()
	l := login(t, cajeroEmail, passwordDemo, map[string]any{"dispositivo": map[string]any{
		"identificador": "pos-e2e-caja1", "nombre": "POS caja 1", "plataforma": "WINDOWS", "version_app": "1.0.0"}})
	if l.Dispositivo == nil || l.Dispositivo.CajaId == nil {
		t.Fatalf("el POS del cajero debe quedar ligado a la caja de la sucursal: %+v", l.Dispositivo)
	}
	return l
}

func turnoDe(t *testing.T, r resp) openapi.Turno {
	t.Helper()
	var x openapi.Turno
	r.json(t, &x)
	return x
}

func ventaDe(t *testing.T, r resp) openapi.Venta {
	t.Helper()
	var x openapi.Venta
	r.json(t, &x)
	return x
}

func dineroDe(p *string) string {
	if p == nil {
		return "<nil>"
	}
	return *p
}

// Ciclo de caja en la Sucursal 1: jornada, turno, movimientos, cierre ciego y
// consolidación; cajas en la Sucursal 3.
func TestCajaJornadaTurnoYCierreCiego(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s1, s2, s3 := sucursalPorCodigo(t, admin.Perfil, "S01"), sucursalPorCodigo(t, admin.Perfil, "S02"), sucursalPorCodigo(t, admin.Perfil, "S03")
	ka, ka2, ka3 := como(admin, s1), como(admin, s2), como(admin, s3)
	cajero := loginCajeroPOS(t)
	kc := como(cajero, s1)
	caja1 := cajero.Dispositivo.CajaId.String()

	// Cajas (Sucursal 3)
	esperarError(t, kc.llamar(t, http.MethodPost, "/cajas", map[string]any{"codigo": "C9", "nombre": "Caja 9"}), http.StatusForbidden, "SIN_PERMISO")
	esperarError(t, ka3.llamar(t, http.MethodPost, "/cajas", map[string]any{"nombre": "Sin código"}), http.StatusBadRequest, "VALIDACION")
	// Una sola caja activa por sucursal: la Sucursal 3 ya tiene la suya
	esperarError(t, ka3.llamar(t, http.MethodPost, "/cajas", map[string]any{"codigo": "C2", "nombre": "Caja 2"}),
		http.StatusUnprocessableEntity, "CF004")
	r := ka3.llamar(t, http.MethodPost, "/cajas", map[string]any{"codigo": "C2", "nombre": "Caja 2", "activo": false})
	esperar(t, r, http.StatusCreated)
	var c2 openapi.Caja
	r.json(t, &c2)
	esperarError(t, ka3.llamar(t, http.MethodPost, "/cajas", map[string]any{"codigo": "C2", "nombre": "Otra", "activo": false}), http.StatusConflict, "DUPLICADO")
	esperarError(t, ka3.llamar(t, http.MethodPatch, "/cajas/"+c2.Id.String(), map[string]any{"activo": true}),
		http.StatusUnprocessableEntity, "CF004")
	esperarError(t, ka.llamar(t, http.MethodPatch, "/cajas/"+c2.Id.String(), map[string]any{"nombre": "Ajena"}),
		http.StatusForbidden, "SUCURSAL_NO_PERMITIDA")
	r = ka3.llamar(t, http.MethodPatch, "/cajas/"+c2.Id.String(), map[string]any{"nombre": "Caja 2 · mostrador", "activo": false})
	esperar(t, r, http.StatusOK)
	r.json(t, &c2)
	if c2.Nombre != "Caja 2 · mostrador" || c2.Activo || c2.Codigo != "C2" {
		t.Errorf("edición parcial de caja: %+v", c2)
	}
	r = ka3.llamar(t, http.MethodGet, "/cajas", nil)
	var cajas struct{ Data []openapi.Caja }
	r.json(t, &cajas)
	if len(cajas.Data) != 2 {
		t.Errorf("la Sucursal 3 tiene 2 cajas: %+v", cajas.Data)
	}

	// Turno: abrir la caja abre sola la jornada del día
	esperarError(t, kc.llamar(t, http.MethodGet, "/jornadas/actual", nil), http.StatusNotFound, "NO_ENCONTRADO")
	t1 := nuevoID()
	esperarError(t, kc.llamar(t, http.MethodPost, "/turnos", map[string]any{"id": t1, "caja_id": c2.Id}),
		http.StatusForbidden, "SUCURSAL_NO_PERMITIDA")
	r = kc.llamar(t, http.MethodPost, "/turnos", map[string]any{"id": t1, "caja_id": caja1, "monto_inicial": "100.00"})
	esperar(t, r, http.StatusCreated)
	tuAbierto := turnoDe(t, r)
	if tuAbierto.Estado != "ABIERTO" || tuAbierto.MontoInicial != "100.00" || tuAbierto.JornadaId == nil || tuAbierto.MontoEsperado != nil {
		t.Fatalf("turno abierto (el cajero no ve el esperado): %+v", tuAbierto)
	}
	j1 := tuAbierto.JornadaId.String()
	r = kc.llamar(t, http.MethodGet, "/jornadas/actual", nil)
	esperar(t, r, http.StatusOK)
	var jornada openapi.Jornada
	r.json(t, &jornada)
	if jornada.Id.String() != j1 || jornada.Estado != "ABIERTA" || jornada.FechaOperacion.Format(time.DateOnly) != hoy() {
		t.Errorf("la caja abrió la jornada del día: %+v", jornada)
	}
	esperar(t, kc.llamar(t, http.MethodPost, "/turnos", map[string]any{"id": t1, "caja_id": caja1}), http.StatusOK)
	esperarError(t, ka.llamar(t, http.MethodPost, "/turnos", map[string]any{"id": nuevoID(), "caja_id": caja1}),
		http.StatusConflict, "DUPLICADO")

	var cajasS1 struct{ Data []openapi.Caja }
	kc.llamar(t, http.MethodGet, "/cajas", nil).json(t, &cajasS1)
	if len(cajasS1.Data) != 1 || cajasS1.Data[0].TurnoAbierto == nil || cajasS1.Data[0].TurnoAbierto.Id.String() != t1 ||
		cajasS1.Data[0].TurnoAbierto.MontoEsperado != nil {
		t.Errorf("cajas con turno abierto (sin esperado para el cajero): %+v", cajasS1.Data)
	}
	if tu := turnoDe(t, ka.llamar(t, http.MethodGet, "/turnos/"+t1, nil)); dineroDe(tu.MontoEsperado) != "100.00" {
		t.Errorf("el supervisor ve el esperado en vivo: %v", dineroDe(tu.MontoEsperado))
	}
	esperarError(t, kc.llamar(t, http.MethodGet, "/turnos/"+t1+"/resumen", nil), http.StatusForbidden, "SIN_PERMISO")
	// Un turno no se lee desde otra sucursal, aunque se conozca el id
	esperarError(t, ka2.llamar(t, http.MethodGet, "/turnos/"+t1, nil), http.StatusForbidden, "SUCURSAL_NO_PERMITIDA")
	esperarError(t, ka2.llamar(t, http.MethodGet, "/turnos/"+t1+"/resumen", nil), http.StatusForbidden, "SUCURSAL_NO_PERMITIDA")

	// Movimientos
	fondo, gasto := idConcepto(t, kc, "FONDO_CAJA"), idConcepto(t, kc, "GASTO_OPERATIVO")
	m1 := nuevoID()
	r = kc.llamar(t, http.MethodPost, "/movimientos-caja", map[string]any{"id": m1, "tipo": "INGRESO", "concepto_id": fondo,
		"monto": "50.00", "descripcion": "Sencillo"})
	esperar(t, r, http.StatusCreated)
	var mov openapi.MovimientoCaja
	r.json(t, &mov)
	if mov.TurnoCajaId == nil || mov.TurnoCajaId.String() != t1 || mov.MetodoPago.Nombre != "Efectivo" || mov.Estado != "REGISTRADO" {
		t.Errorf("el ingreso va al turno de la caja del POS y en efectivo por defecto: %+v", mov)
	}
	esperar(t, kc.llamar(t, http.MethodPost, "/movimientos-caja", map[string]any{"id": m1, "tipo": "INGRESO", "concepto_id": fondo,
		"monto": "50.00"}), http.StatusOK)
	esperarError(t, kc.llamar(t, http.MethodPost, "/movimientos-caja", map[string]any{"id": nuevoID(), "tipo": "INGRESO",
		"concepto_id": gasto, "monto": "5.00"}), http.StatusBadRequest, "VALIDACION")
	esperarError(t, kc.llamar(t, http.MethodPost, "/movimientos-caja", map[string]any{"id": nuevoID(), "tipo": "EGRESO",
		"concepto_id": gasto, "monto": "150.01"}), http.StatusUnprocessableEntity, "CF004")
	m2 := nuevoID()
	esperar(t, kc.llamar(t, http.MethodPost, "/movimientos-caja", map[string]any{"id": m2, "tipo": "EGRESO", "concepto_id": gasto,
		"monto": "30.00", "documento_ref": "B-77"}), http.StatusCreated)

	var movs openapi.PaginaMovimientosCaja
	kc.llamar(t, http.MethodGet, "/movimientos-caja?turno_id="+t1, nil).json(t, &movs)
	if len(movs.Data) != 2 {
		t.Errorf("movimientos del turno: %+v", movs.Data)
	}
	var egresos openapi.PaginaMovimientosCaja
	kc.llamar(t, http.MethodGet, "/movimientos-caja?tipo=EGRESO&desde="+hoy()+"&hasta="+hoy(), nil).json(t, &egresos)
	if len(egresos.Data) != 1 || egresos.Data[0].Id.String() != m2 {
		t.Errorf("filtro por tipo y fecha: %+v", egresos.Data)
	}
	var pag1 openapi.PaginaMovimientosCaja
	kc.llamar(t, http.MethodGet, "/movimientos-caja?limit=1", nil).json(t, &pag1)
	if len(pag1.Data) != 1 || pag1.NextCursor == nil {
		t.Fatalf("paginación de movimientos: %+v", pag1)
	}
	var pag2 openapi.PaginaMovimientosCaja
	kc.llamar(t, http.MethodGet, "/movimientos-caja?limit=1&cursor="+*pag1.NextCursor, nil).json(t, &pag2)
	if len(pag2.Data) != 1 || pag2.Data[0].Id == pag1.Data[0].Id {
		t.Errorf("la segunda página no repite: %+v", pag2.Data)
	}

	esperarError(t, kc.llamar(t, http.MethodPost, "/movimientos-caja/"+m2+"/anular", map[string]any{"motivo": "Error"}),
		http.StatusForbidden, "SIN_PERMISO")
	esperarError(t, ka2.llamar(t, http.MethodPost, "/movimientos-caja/"+m2+"/anular", map[string]any{"motivo": "Error"}),
		http.StatusForbidden, "SUCURSAL_NO_PERMITIDA")
	r = ka.llamar(t, http.MethodPost, "/movimientos-caja/"+m2+"/anular", map[string]any{"motivo": "Gasto duplicado"})
	esperar(t, r, http.StatusOK)
	var anulado openapi.MovimientoCaja
	r.json(t, &anulado)
	if anulado.Estado != "ANULADO" || dineroDe(anulado.MotivoAnulacion) != "Gasto duplicado" {
		t.Errorf("anulación: %+v", anulado)
	}
	esperarError(t, ka.llamar(t, http.MethodPost, "/movimientos-caja/"+m2+"/anular", map[string]any{"motivo": "Otra vez"}),
		http.StatusConflict, "CF005")

	// Resumen (supervisor) y cierre ciego: 100 inicial + 50 ingreso; el egreso anulado no cuenta
	r = ka.llamar(t, http.MethodGet, "/turnos/"+t1+"/resumen", nil)
	esperar(t, r, http.StatusOK)
	var res openapi.TurnoResumen
	r.json(t, &res)
	if res.EsperadoEfectivo != "150.00" {
		t.Errorf("esperado en efectivo: %+v", res)
	}
	efectivo := idMetodo(t, kc, "EFECTIVO")
	esperarError(t, kc.llamar(t, http.MethodPost, "/turnos/"+t1+"/cerrar", map[string]any{"tipo_cierre": "CIEGO",
		"declarado": []map[string]any{{"metodo_pago_id": idMetodo(t, kc, "YAPE"), "monto": "0.00"}}}), http.StatusUnprocessableEntity, "CF004")
	r = kc.llamar(t, http.MethodPost, "/turnos/"+t1+"/cerrar", map[string]any{"tipo_cierre": "CIEGO",
		"declarado":             []map[string]any{{"metodo_pago_id": efectivo, "monto": "145.00"}},
		"conteo_denominaciones": map[string]int{"100": 1, "20": 2, "5": 1}, "observaciones": "Faltan 5 soles"})
	esperar(t, r, http.StatusOK)
	cerrado := turnoDe(t, r)
	if cerrado.Estado != "CERRADO" || dineroDe(cerrado.MontoEsperado) != "150.00" || dineroDe(cerrado.MontoFinal) != "145.00" ||
		dineroDe(cerrado.Diferencia) != "-5.00" || cerrado.Arqueos == nil || len(*cerrado.Arqueos) != 1 || cerrado.CerradoPor == nil {
		t.Errorf("al cerrar, el cajero ve esperado y diferencia: %+v", cerrado)
	}
	esperar(t, kc.llamar(t, http.MethodGet, "/turnos/"+t1+"/resumen", nil), http.StatusOK)
	esperarError(t, kc.llamar(t, http.MethodPost, "/turnos/"+t1+"/cerrar", map[string]any{"tipo_cierre": "CIEGO",
		"declarado": []map[string]any{{"metodo_pago_id": efectivo, "monto": "1.00"}}}), http.StatusConflict, "CF005")
	esperarError(t, kc.llamar(t, http.MethodPost, "/movimientos-caja", map[string]any{"id": nuevoID(), "tipo": "INGRESO",
		"concepto_id": fondo, "monto": "1.00", "turno_caja_id": t1}), http.StatusUnprocessableEntity, "CAJA_CERRADA")
	esperarError(t, kc.llamar(t, http.MethodPost, "/movimientos-caja", map[string]any{"id": nuevoID(), "tipo": "INGRESO",
		"concepto_id": fondo, "monto": "1.00"}), http.StatusUnprocessableEntity, "CAJA_CERRADA")

	var turnos openapi.PaginaTurnos
	ka.llamar(t, http.MethodGet, "/turnos?estado=CERRADO&caja_id="+caja1+"&desde="+hoy()+"&hasta="+hoy(), nil).json(t, &turnos)
	if len(turnos.Data) != 1 || turnos.Data[0].Id.String() != t1 {
		t.Errorf("listado de turnos cerrados: %+v", turnos.Data)
	}
	var abiertos openapi.PaginaTurnos
	ka.llamar(t, http.MethodGet, "/turnos?estado=ABIERTO", nil).json(t, &abiertos)
	if len(abiertos.Data) != 0 {
		t.Errorf("no quedan turnos abiertos: %+v", abiertos.Data)
	}

	// Cerrar la única caja de la sucursal cerró y consolidó la jornada
	esperarError(t, kc.llamar(t, http.MethodGet, "/jornadas/actual", nil), http.StatusNotFound, "NO_ENCONTRADO")
	esperarError(t, kc.llamar(t, http.MethodPost, "/jornadas/"+j1+"/cerrar", nil), http.StatusForbidden, "SIN_PERMISO")
	esperarError(t, ka2.llamar(t, http.MethodPost, "/jornadas/"+j1+"/cerrar", nil), http.StatusForbidden, "SUCURSAL_NO_PERMITIDA")
	// Cerrarla a mano después es idempotente (POS con operaciones encoladas)
	r = ka.llamar(t, http.MethodPost, "/jornadas/"+j1+"/cerrar", map[string]any{"observaciones": "Día de prueba"})
	esperar(t, r, http.StatusOK)
	var consolidada openapi.Jornada
	r.json(t, &consolidada)
	if consolidada.Estado != "CERRADA" || consolidada.CerradaPor == nil || consolidada.CantidadVentas != 0 ||
		dineroDe(consolidada.TotalIngresos) != "50.00" || dineroDe(consolidada.TotalEgresos) != "0.00" {
		t.Errorf("jornada consolidada: %+v", consolidada)
	}
	var jornadas openapi.PaginaJornadas
	ka.llamar(t, http.MethodGet, "/jornadas?desde="+hoy()+"&hasta="+hoy(), nil).json(t, &jornadas)
	if len(jornadas.Data) != 1 || jornadas.Data[0].Id.String() != j1 {
		t.Errorf("listado de jornadas: %+v", jornadas.Data)
	}

	r = ka.llamar(t, http.MethodGet, "/cajas/kpis", nil)
	esperar(t, r, http.StatusOK)
	var kpis openapi.CajasKpis
	r.json(t, &kpis)
	if kpis.CajasTotales != 1 || kpis.AperturasHoy != 1 || kpis.EfectivoHoy != "50.00" || kpis.EfectivoMes != "50.00" {
		t.Errorf("KPIs de cajas: %+v", kpis)
	}
}

func productoParaVender(t *testing.T, k cliente, cuerpo map[string]any) string {
	t.Helper()
	return crearProducto(t, k, cuerpo).Variantes[0].Id.String()
}

func saldoLote(t *testing.T, sucursal, lote string) string {
	t.Helper()
	var s string
	if err := bd.QueryRow(context.Background(),
		`SELECT coalesce((SELECT sl.cantidad::text FROM stock_lotes sl JOIN lotes l ON l.id = sl.lote_id
		                   WHERE sl.sucursal_id = $1 AND l.codigo = $2), '0')`, sucursal, lote).Scan(&s); err != nil {
		t.Fatal(err)
	}
	return s
}

func TestVentasPOS(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s1, s2 := sucursalPorCodigo(t, admin.Perfil, "S01"), sucursalPorCodigo(t, admin.Perfil, "S02")
	ka, ka2 := como(admin, s1), como(admin, s2)
	cajero := loginCajeroPOS(t)
	kc := como(cajero, s1)
	efectivo, yape := idMetodo(t, kc, "EFECTIVO"), idMetodo(t, kc, "YAPE")

	prot := productoParaVender(t, ka, map[string]any{"nombre": "Proteína E2E 1 kg", "variantes": []map[string]any{{
		"codigo": "PROT-E2E", "precio_venta": "100.00", "costo_referencial": "60", "controla_lotes": true,
		"inventario_inicial": []map[string]any{
			{"sucursal_id": s1, "cantidad": "5", "costo_unitario": "60", "lote": map[string]any{"codigo": "E2E-VIEJO", "fecha_vencimiento": hoyMas(60)}},
			{"sucursal_id": s1, "cantidad": "5", "costo_unitario": "60", "lote": map[string]any{"codigo": "E2E-NUEVO", "fecha_vencimiento": hoyMas(300)}},
		}}}})
	bolsa := productoParaVender(t, ka, map[string]any{"nombre": "Bolsa plástica E2E",
		"variantes": []map[string]any{{"codigo": "BOLSA-E2E", "precio_venta": "0.10",
			"inventario_inicial": []map[string]any{{"sucursal_id": s1, "cantidad": "50", "costo_unitario": "0.02"}}}}})
	agua := productoParaVender(t, ka, map[string]any{"nombre": "Agua E2E 625 ml",
		"variantes": []map[string]any{{"codigo": "AGUA-E2E", "precio_venta": "2.00",
			"inventario_inicial": []map[string]any{{"sucursal_id": s1, "cantidad": "20", "costo_unitario": "0.80"}}}}})

	lineas := func(cant string) []map[string]any {
		return []map[string]any{{"variante_id": prot, "cantidad": cant, "precio_unitario": "100.00"}}
	}
	ticket := func(id string, ls []map[string]any, pagos []map[string]any, total string) map[string]any {
		return map[string]any{"id": id, "lineas": ls, "pagos": pagos, "total_esperado": total}
	}
	pagoEfectivo := func(monto string) []map[string]any {
		return []map[string]any{{"metodo_pago_id": efectivo, "monto": monto}}
	}

	// Sin turno abierto (la empresa exige caja abierta)
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas", ticket(nuevoID(), lineas("1"), pagoEfectivo("100.00"), "100.00")),
		http.StatusUnprocessableEntity, "CAJA_CERRADA")
	tu := nuevoID()
	rTurno := kc.llamar(t, http.MethodPost, "/turnos", map[string]any{"id": tu, "caja_id": cajero.Dispositivo.CajaId, "monto_inicial": "50.00"})
	esperar(t, rTurno, http.StatusCreated)
	j := turnoDe(t, rTurno).JornadaId.String()

	// Un producto por unidad no se vende fraccionado (medio pote)
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas", ticket(nuevoID(), lineas("0.5"), pagoEfectivo("50.00"), "50.00")),
		http.StatusBadRequest, "VALIDACION")

	// Venta 1: múltiples líneas y pago en efectivo con vuelto
	v1 := nuevoID()
	cuerpo := ticket(v1, []map[string]any{
		{"variante_id": prot, "cantidad": "2", "precio_unitario": "100.00"},
		{"variante_id": bolsa, "cantidad": "2", "precio_unitario": "0.10"},
		{"variante_id": agua, "cantidad": "1", "precio_unitario": "2.00"},
	}, []map[string]any{{"metodo_pago_id": efectivo, "monto": "202.20", "monto_recibido": "210.00"}}, "203.00")
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas", cuerpo), http.StatusUnprocessableEntity, "TOTAL_NO_CUADRA")
	cuerpo["total_esperado"] = "202.20"
	r := kc.llamar(t, http.MethodPost, "/ventas", cuerpo)
	esperar(t, r, http.StatusCreated)
	venta := ventaDe(t, r)
	if venta.NumeroCompleto != "T001-000001" || venta.Estado != "COMPLETADA" || venta.EstadoPago != "PAGADO" ||
		venta.Subtotal != "202.20" || venta.Total != "202.20" || venta.Vuelto != "7.80" ||
		venta.SaldoPendiente != "0.00" || len(venta.Lineas) != 3 ||
		venta.TurnoCajaId == nil || venta.TurnoCajaId.String() != tu || venta.Usuario.Nombre != "Cajero Sucursal 1" {
		t.Errorf("venta 1: %+v", venta)
	}
	if l := venta.Lineas[1]; l.Total != "0.20" {
		t.Errorf("línea de bolsas: %+v", l)
	}
	if saldoLote(t, s1, "E2E-VIEJO") != "3.000" || saldoLote(t, s1, "E2E-NUEVO") != "5.000" {
		t.Errorf("FEFO: sale primero el lote que vence antes (%s / %s)", saldoLote(t, s1, "E2E-VIEJO"), saldoLote(t, s1, "E2E-NUEVO"))
	}
	r = kc.llamar(t, http.MethodPost, "/ventas", cuerpo)
	esperar(t, r, http.StatusOK)
	if ventaDe(t, r).Id.String() != v1 || saldoLote(t, s1, "E2E-VIEJO") != "3.000" {
		t.Error("reenviar la misma venta no la duplica ni descuenta otra vez")
	}

	// Permisos del cajero: precio distinto, descuento, producto libre
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas", ticket(nuevoID(),
		[]map[string]any{{"variante_id": prot, "cantidad": "1", "precio_unitario": "90.00"}}, pagoEfectivo("90.00"), "90.00")),
		http.StatusForbidden, "SIN_PERMISO")
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas", ticket(nuevoID(),
		[]map[string]any{{"variante_id": prot, "cantidad": "1", "precio_unitario": "100.00", "descuento": "5.00"}}, pagoEfectivo("95.00"), "95.00")),
		http.StatusForbidden, "SIN_PERMISO")
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas", ticket(nuevoID(),
		[]map[string]any{{"descripcion": "Asesoría", "cantidad": "1", "precio_unitario": "20.00"}}, pagoEfectivo("20.00"), "20.00")),
		http.StatusForbidden, "SIN_PERMISO")

	// Admin (sin dispositivo: usa la caja única de la sucursal): ticket con descuento y producto libre
	r = ka.llamar(t, http.MethodPost, "/ventas", map[string]any{"id": nuevoID(),
		"lineas": []map[string]any{
			{"variante_id": prot, "cantidad": "1", "precio_unitario": "100.00", "descuento": "10.00"},
			{"descripcion": "Asesoría nutricional", "cantidad": "1", "precio_unitario": "20.00", "unidad_medida": "SRV"},
		}, "descuento_global": "5.00", "pagos": pagoEfectivo("105.00"), "total_esperado": "105.00",
		"vendedor_id": cajero.Perfil.Usuario.Id})
	esperar(t, r, http.StatusCreated)
	ticketDesc := ventaDe(t, r)
	if ticketDesc.Vendedor == nil || ticketDesc.Vendedor.Nombre != "Cajero Sucursal 1" {
		t.Errorf("vendedor del ticket: %+v", ticketDesc.Vendedor)
	}
	esperarError(t, ka.llamar(t, http.MethodPost, "/ventas", map[string]any{"id": nuevoID(),
		"lineas": lineas("1"), "pagos": pagoEfectivo("100.00"), "total_esperado": "100.00", "vendedor_id": nuevoID()}),
		http.StatusBadRequest, "VALIDACION")
	if ticketDesc.NumeroCompleto != "T001-000002" || ticketDesc.DescuentoItems != "10.00" || ticketDesc.DescuentoGlobal != "5.00" ||
		ticketDesc.Subtotal != "110.00" || ticketDesc.Total != "105.00" || ticketDesc.Lineas[1].VarianteId != nil || ticketDesc.Lineas[1].UnidadMedida != "SRV" {
		t.Errorf("ticket con descuentos y producto libre: %+v", ticketDesc)
	}

	// Validaciones de totales, stock y pagos (la transacción se revierte entera: no consume correlativo)
	esperarError(t, ka.llamar(t, http.MethodPost, "/ventas", map[string]any{"id": nuevoID(),
		"lineas": lineas("7"), "pagos": pagoEfectivo("700.01"), "total_esperado": "700.01"}), http.StatusUnprocessableEntity, "TOTAL_NO_CUADRA")
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas", ticket(nuevoID(), lineas("50"), pagoEfectivo("5000.00"), "5000.00")),
		http.StatusConflict, "CF002")
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas", ticket(nuevoID(), lineas("1"),
		[]map[string]any{{"metodo_pago_id": yape, "monto": "100.00"}}, "100.00")), http.StatusBadRequest, "VALIDACION")
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas", ticket(nuevoID(), lineas("1"), pagoEfectivo("100.01"), "100.00")),
		http.StatusUnprocessableEntity, "CF004")

	// Ticket con cliente nuevo (se guarda en el CRM) y pago mixto efectivo + Yape
	r = ka.llamar(t, http.MethodPost, "/ventas", map[string]any{"id": nuevoID(),
		"cliente": map[string]any{"tipo_documento": "6", "numero_documento": "20100070970", "nombre": "Gimnasio Andino S.A.C.",
			"direccion": "Jr. Asamblea 123, Huamanga"},
		"lineas": lineas("1"), "total_esperado": "100.00",
		"pagos": []map[string]any{{"metodo_pago_id": efectivo, "monto": "40.00"}, {"metodo_pago_id": yape, "monto": "60.00", "referencia": "OP-123456"}}})
	esperar(t, r, http.StatusCreated)
	ticketMixto := ventaDe(t, r)
	if ticketMixto.NumeroCompleto != "T001-000003" || ticketMixto.Cliente == nil || ticketMixto.Cliente.Id == nil || len(ticketMixto.Pagos) != 2 {
		t.Errorf("ticket con cliente guardado y pago mixto: %+v", ticketMixto)
	}

	// Crédito con cliente registrado y abonos
	var cliDemo string
	if err := bd.QueryRow(context.Background(), `SELECT id::text FROM clientes WHERE numero_documento = '12345678'`).Scan(&cliDemo); err != nil {
		t.Fatal(err)
	}
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas", ticket(nuevoID(), lineas("1"), pagoEfectivo("40.00"), "100.00")),
		http.StatusUnprocessableEntity, "CF004")
	credito := ticket(nuevoID(), lineas("1"), pagoEfectivo("40.00"), "100.00")
	credito["cliente_id"] = cliDemo
	r = kc.llamar(t, http.MethodPost, "/ventas", credito)
	esperar(t, r, http.StatusCreated)
	vc := ventaDe(t, r)
	if vc.EstadoPago != "PARCIAL" || vc.SaldoPendiente != "60.00" || vc.Cliente == nil || dineroDe(vc.Cliente.NumeroDocumento) != "12345678" {
		t.Errorf("venta al crédito: %+v", vc)
	}
	var conSaldo openapi.PaginaVentas
	kc.llamar(t, http.MethodGet, "/ventas?con_saldo=true", nil).json(t, &conSaldo)
	if len(conSaldo.Data) != 1 || conSaldo.Data[0].Id != vc.Id || dineroDe(conSaldo.Data[0].SaldoPendiente) != "60.00" {
		t.Errorf("ventas con saldo: %+v", conSaldo.Data)
	}
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas/"+vc.Id.String()+"/pagos", map[string]any{"metodo_pago_id": efectivo, "monto": "60.01"}),
		http.StatusUnprocessableEntity, "CF004")
	abono := nuevoID()
	r = kc.llamar(t, http.MethodPost, "/ventas/"+vc.Id.String()+"/pagos", map[string]any{"id": abono, "metodo_pago_id": efectivo,
		"monto": "60.00", "monto_recibido": "100.00"})
	esperar(t, r, http.StatusCreated)
	if x := ventaDe(t, r); x.EstadoPago != "PAGADO" || x.SaldoPendiente != "0.00" || len(x.Pagos) != 2 {
		t.Errorf("abono: %+v", x)
	}
	r = kc.llamar(t, http.MethodPost, "/ventas/"+vc.Id.String()+"/pagos", map[string]any{"id": abono, "metodo_pago_id": efectivo, "monto": "60.00"})
	esperar(t, r, http.StatusCreated)
	if x := ventaDe(t, r); len(x.Pagos) != 2 {
		t.Errorf("reenviar el abono no lo duplica: %+v", x.Pagos)
	}

	// Venta offline: numeración local de la serie de la caja y fecha del POS
	var serieT string
	if err := bd.QueryRow(context.Background(), `SELECT id::text FROM series WHERE sucursal_id = $1 AND serie = 'T001'`, s1).Scan(&serieT); err != nil {
		t.Fatal(err)
	}
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas", map[string]any{"id": nuevoID(), "es_offline": true,
		"lineas": lineas("1"), "pagos": pagoEfectivo("100.00"), "total_esperado": "100.00"}), http.StatusBadRequest, "VALIDACION")
	hace := time.Now().Add(-15 * time.Minute).UTC().Truncate(time.Second)
	// Cerca de la medianoche la venta offline cae en el día de negocio anterior (fecha_negocio sale de fecha_emision)
	offlineHoy := 0
	if hace.In(time.FixedZone("Lima", -5*3600)).Format(time.DateOnly) == hoy() {
		offlineHoy = 1
	}
	offline := map[string]any{"id": nuevoID(), "es_offline": true, "serie_id": serieT, "numero": 50,
		"fecha_emision": hace.Format(time.RFC3339), "turno_caja_id": tu, "lineas": lineas("1"), "pagos": pagoEfectivo("100.00"),
		"total_esperado": "100.00"}
	r = kc.llamar(t, http.MethodPost, "/ventas", offline)
	esperar(t, r, http.StatusCreated)
	if x := ventaDe(t, r); x.NumeroCompleto != "T001-000050" || !x.EsOffline || !x.FechaEmision.Equal(hace) {
		t.Errorf("venta offline: %+v", x)
	}
	offline["id"] = nuevoID()
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas", offline), http.StatusConflict, "DUPLICADO")
	r = kc.llamar(t, http.MethodPost, "/ventas", ticket(nuevoID(), lineas("1"), pagoEfectivo("100.00"), "100.00"))
	esperar(t, r, http.StatusCreated)
	if x := ventaDe(t, r); x.NumeroCompleto != "T001-000051" {
		t.Errorf("la serie continúa después del número offline: %s", x.NumeroCompleto)
	}

	// Historial: filtros, búsqueda y paginación (el supervisor ve todo el historial)
	var pag openapi.PaginaVentas
	ka.llamar(t, http.MethodGet, "/ventas?q=T001-000002", nil).json(t, &pag)
	if len(pag.Data) != 1 || pag.Data[0].NumeroCompleto != "T001-000002" {
		t.Errorf("filtro por número: %+v", pag.Data)
	}
	var porNumero openapi.PaginaVentas
	ka.llamar(t, http.MethodGet, "/ventas?q=t001-000001", nil).json(t, &porNumero)
	if len(porNumero.Data) != 1 || porNumero.Data[0].Id.String() != v1 || porNumero.Data[0].CantidadItems != 3 {
		t.Errorf("búsqueda por número: %+v", porNumero.Data)
	}
	var porCliente openapi.PaginaVentas
	ka.llamar(t, http.MethodGet, "/ventas?q=andino", nil).json(t, &porCliente)
	if len(porCliente.Data) != 1 || dineroDe(porCliente.Data[0].ClienteNombre) != "Gimnasio Andino S.A.C." {
		t.Errorf("búsqueda por cliente: %+v", porCliente.Data)
	}
	var delCajero openapi.PaginaVentas
	kc.llamar(t, http.MethodGet, "/ventas?usuario_id="+cajero.Perfil.Usuario.Id.String()+"&estado=COMPLETADA&desde="+hoy()+"&hasta="+hoy(), nil).json(t, &delCajero)
	if len(delCajero.Data) != 3+offlineHoy {
		t.Errorf("ventas del cajero hoy: %d", len(delCajero.Data))
	}
	var delCliente openapi.PaginaVentas
	ka.llamar(t, http.MethodGet, "/ventas?cliente_id="+cliDemo, nil).json(t, &delCliente)
	if len(delCliente.Data) != 1 || delCliente.Data[0].Id != vc.Id {
		t.Errorf("filtro por cliente: %+v", delCliente.Data)
	}
	vistos := map[string]bool{}
	var orden []openapi.VentaResumen
	cursor := ""
	for paginas := 0; paginas < 10; paginas++ {
		var p openapi.PaginaVentas
		ruta := "/ventas?limit=2"
		if cursor != "" {
			ruta += "&cursor=" + cursor
		}
		ka.llamar(t, http.MethodGet, ruta, nil).json(t, &p)
		for _, x := range p.Data {
			if vistos[x.Id.String()] {
				t.Errorf("venta repetida entre páginas: %s", x.NumeroCompleto)
			}
			vistos[x.Id.String()] = true
			orden = append(orden, x)
		}
		if p.NextCursor == nil {
			break
		}
		cursor = *p.NextCursor
	}
	if len(vistos) != 6 {
		t.Errorf("se esperaban 6 ventas en la sucursal, se paginaron %d", len(vistos))
	}
	for i := 1; i < len(orden); i++ {
		prev, cur := orden[i-1], orden[i]
		if prev.FechaEmision.Before(cur.FechaEmision) || (prev.FechaEmision.Equal(cur.FechaEmision) && prev.Id.String() <= cur.Id.String()) {
			t.Errorf("orden inválido entre %s (%s, %s) y %s (%s, %s)", prev.NumeroCompleto, prev.FechaEmision, prev.Id, cur.NumeroCompleto, cur.FechaEmision, cur.Id)
		}
	}
	if len(orden) == 6 && (orden[0].NumeroCompleto != "T001-000051" || orden[5].NumeroCompleto != "T001-000050") {
		t.Errorf("se esperaba T001-000051 primero y T001-000050 (offline anterior) último; primero=%s último=%s", orden[0].NumeroCompleto, orden[5].NumeroCompleto)
	}

	// Anulación total con reembolso al turno
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas/"+v1+"/anular", map[string]any{"motivo": "Cliente desiste"}),
		http.StatusForbidden, "SIN_PERMISO")
	esperarError(t, ka2.llamar(t, http.MethodPost, "/ventas/"+v1+"/anular", map[string]any{"motivo": "Cliente desiste"}),
		http.StatusForbidden, "SUCURSAL_NO_PERMITIDA")
	r = ka.llamar(t, http.MethodPost, "/ventas/"+v1+"/anular", map[string]any{"motivo": "Cliente desiste"})
	esperar(t, r, http.StatusOK)
	anulada := ventaDe(t, r)
	if anulada.Estado != "ANULADA" || anulada.AnuladaEn == nil || len(anulada.Devoluciones) != 1 || anulada.Devoluciones[0].Tipo != "ANULACION" ||
		anulada.Devoluciones[0].MontoReembolsado != "202.20" {
		t.Errorf("venta anulada: %+v", anulada)
	}
	if saldoLote(t, s1, "E2E-VIEJO") == "3.000" {
		t.Error("la anulación reingresa el stock a sus lotes")
	}
	esperarError(t, ka.llamar(t, http.MethodPost, "/ventas/"+v1+"/anular", map[string]any{"motivo": "Otra vez"}), http.StatusConflict, "CF005")

	// Devolución parcial con reembolso (idempotente) sobre una venta de 3 unidades
	r = kc.llamar(t, http.MethodPost, "/ventas", ticket(nuevoID(), lineas("3"), pagoEfectivo("300.00"), "300.00"))
	esperar(t, r, http.StatusCreated)
	v3 := ventaDe(t, r)
	dev := map[string]any{"id": nuevoID(), "tipo": "DEVOLUCION_PARCIAL", "motivo": "Producto dañado",
		"lineas":    []map[string]any{{"venta_detalle_id": v3.Lineas[0].Id, "cantidad": "1"}},
		"reembolso": map[string]any{"metodo_pago_id": efectivo, "monto": "100.00"}}
	esperarError(t, kc.llamar(t, http.MethodPost, "/ventas/"+v3.Id.String()+"/devoluciones", dev), http.StatusForbidden, "SIN_PERMISO")
	r = ka.llamar(t, http.MethodPost, "/ventas/"+v3.Id.String()+"/devoluciones", dev)
	esperar(t, r, http.StatusCreated)
	var devolucion openapi.Devolucion
	r.json(t, &devolucion)
	if devolucion.Total != "100.00" || devolucion.MontoReembolsado != "100.00" || !devolucion.ReintegraStock || len(devolucion.Lineas) != 1 {
		t.Errorf("devolución parcial: %+v", devolucion)
	}
	esperar(t, ka.llamar(t, http.MethodPost, "/ventas/"+v3.Id.String()+"/devoluciones", dev), http.StatusOK)
	esperarError(t, ka.llamar(t, http.MethodPost, "/ventas/"+v3.Id.String()+"/devoluciones", map[string]any{"id": nuevoID(),
		"tipo": "DEVOLUCION_PARCIAL", "motivo": "Exceso", "lineas": []map[string]any{{"venta_detalle_id": v3.Lineas[0].Id, "cantidad": "3"}}}),
		http.StatusUnprocessableEntity, "CF004")
	esperarError(t, ka.llamar(t, http.MethodPost, "/ventas/"+v3.Id.String()+"/anular", map[string]any{"motivo": "Ya no"}),
		http.StatusUnprocessableEntity, "CF004")
	r = ka.llamar(t, http.MethodGet, "/ventas/"+v3.Id.String(), nil)
	esperar(t, r, http.StatusOK)
	if x := ventaDe(t, r); dineroDe(x.Lineas[0].CantidadDevuelta) != "1" || len(x.Devoluciones) != 1 {
		t.Errorf("venta con devolución: %+v", x)
	}
	// Una venta no se lee desde otra sucursal, aunque se conozca el id
	esperarError(t, ka2.llamar(t, http.MethodGet, "/ventas/"+v3.Id.String(), nil), http.StatusForbidden, "SUCURSAL_NO_PERMITIDA")

	// Descuento a cliente: la venta queda a precio de lista y el descuento sale como egreso enlazado al ticket
	desc, gastoOp := idConcepto(t, kc, "DESCUENTO_CLIENTE"), idConcepto(t, kc, "GASTO_OPERATIVO")
	esperarError(t, kc.llamar(t, http.MethodPost, "/movimientos-caja", map[string]any{"id": nuevoID(), "tipo": "EGRESO",
		"concepto_id": desc, "monto": "10.00"}), http.StatusBadRequest, "VALIDACION")
	esperarError(t, kc.llamar(t, http.MethodPost, "/movimientos-caja", map[string]any{"id": nuevoID(), "tipo": "EGRESO",
		"concepto_id": desc, "monto": "300.01", "venta_id": v3.Id}), http.StatusUnprocessableEntity, "CF004")
	esperarError(t, kc.llamar(t, http.MethodPost, "/movimientos-caja", map[string]any{"id": nuevoID(), "tipo": "EGRESO",
		"concepto_id": gastoOp, "monto": "5.00", "venta_id": v3.Id}), http.StatusBadRequest, "VALIDACION")
	esperarError(t, ka2.llamar(t, http.MethodPost, "/movimientos-caja", map[string]any{"id": nuevoID(), "tipo": "EGRESO",
		"concepto_id": desc, "monto": "10.00", "venta_id": v3.Id}), http.StatusForbidden, "SUCURSAL_NO_PERMITIDA")
	r = kc.llamar(t, http.MethodPost, "/movimientos-caja", map[string]any{"id": nuevoID(), "tipo": "EGRESO",
		"concepto_id": desc, "monto": "10.00", "venta_id": v3.Id, "descripcion": "Cliente frecuente"})
	esperar(t, r, http.StatusCreated)
	var dmov openapi.MovimientoCaja
	r.json(t, &dmov)
	if dmov.VentaId == nil || *dmov.VentaId != v3.Id || dmov.VentaNumero == nil || *dmov.VentaNumero == "" || dmov.Concepto.Nombre != "Descuento a cliente" {
		t.Errorf("descuento enlazado al ticket: %+v", dmov)
	}
	var porVenta openapi.PaginaMovimientosCaja
	kc.llamar(t, http.MethodGet, "/movimientos-caja?venta_id="+v3.Id.String(), nil).json(t, &porVenta)
	if len(porVenta.Data) != 1 || porVenta.Data[0].Id != dmov.Id {
		t.Errorf("movimientos del ticket: %+v", porVenta.Data)
	}
	esperarError(t, kc.llamar(t, http.MethodPost, "/movimientos-caja", map[string]any{"id": nuevoID(), "tipo": "EGRESO",
		"concepto_id": desc, "monto": "290.01", "venta_id": v3.Id}), http.StatusUnprocessableEntity, "CF004")

	// KPIs del historial: completadas = ticket desc 105 + mixto 100 + crédito 100 + offline 100 + T001-000051 100 + 3 unidades 300
	r = ka.llamar(t, http.MethodGet, "/ventas/resumen", nil)
	esperar(t, r, http.StatusOK)
	var kpis openapi.VentasResumen
	r.json(t, &kpis)
	esperado := map[int][]string{1: {"805.00", "134.17", "705.00", "9"}, 0: {"705.00", "141.00", "605.00", "8"}}[offlineHoy]
	if kpis.CantidadVentas != 5+offlineHoy || kpis.Ingresos != esperado[0] || kpis.TicketPromedio != esperado[1] ||
		kpis.Devoluciones != "100.00" || kpis.VentasNetas != esperado[2] || kpis.Anuladas == nil || *kpis.Anuladas != 1 ||
		kpis.ProductosVendidos != esperado[3] {
		t.Errorf("resumen de ventas: %+v", kpis)
	}

	var rango openapi.VentasResumen
	ka.llamar(t, http.MethodGet, "/ventas/resumen?desde="+hoyMas(-1)+"&hasta="+hoy(), nil).json(t, &rango)
	if rango.CantidadVentas != 6 || rango.Ingresos != "805.00" {
		t.Errorf("resumen de ayer a hoy (incluye la venta offline en cualquier caso): %+v", rango)
	}
	esperarError(t, ka.llamar(t, http.MethodGet, "/ventas/resumen?desde="+hoy()+"&hasta="+hoyMas(-1), nil), http.StatusBadRequest, "VALIDACION")

	// Arqueo: el esperado en efectivo recoge cobros, abonos, vuelto y reembolsos
	r = ka.llamar(t, http.MethodGet, "/turnos/"+tu+"/resumen", nil)
	var res openapi.TurnoResumen
	r.json(t, &res)
	// 50 inicial + efectivo (202.20 + 105 + 40 + 40 + 60 + 100 + 100 + 300) − reembolsos (202.20 + 100) − descuento 10 = 685.00
	if res.EsperadoEfectivo != "685.00" {
		t.Errorf("esperado en efectivo del turno: %+v", res)
	}
	r = kc.llamar(t, http.MethodPost, "/turnos/"+tu+"/cerrar", map[string]any{"tipo_cierre": "CIEGO",
		"declarado": []map[string]any{{"metodo_pago_id": efectivo, "monto": "685.00"}}})
	esperar(t, r, http.StatusOK)
	if x := turnoDe(t, r); dineroDe(x.Diferencia) != "0.00" || x.Arqueos == nil || len(*x.Arqueos) != 2 {
		t.Errorf("cierre cuadrado (efectivo y Yape conciliado): %+v", x)
	}
	// Reporte de cierre: con la caja ya cerrada, el cajero lee las ventas y movimientos de la apertura que abrió
	var vturno openapi.PaginaVentas
	r = kc.llamar(t, http.MethodGet, "/ventas?limit=200&turno_id="+tu, nil)
	esperar(t, r, http.StatusOK)
	r.json(t, &vturno)
	if len(vturno.Data) < 6 {
		t.Errorf("ventas del turno cerrado para el reporte del cajero: %d", len(vturno.Data))
	}
	esperar(t, kc.llamar(t, http.MethodGet, "/movimientos-caja?turno_id="+tu, nil), http.StatusOK)
	// Enlace público del ticket (WhatsApp): el cliente lo abre sin sesión; uno alterado no sirve
	var enlace struct{ Token string }
	r = kc.llamar(t, http.MethodGet, "/ventas/"+vturno.Data[0].Id.String()+"/enlace-publico", nil)
	esperar(t, r, http.StatusOK)
	r.json(t, &enlace)
	var tpub struct {
		Venta   openapi.Venta
		Empresa openapi.Empresa
	}
	r = (cliente{}).llamar(t, http.MethodGet, "/tickets/"+enlace.Token, nil)
	esperar(t, r, http.StatusOK)
	r.json(t, &tpub)
	if tpub.Venta.Id != vturno.Data[0].Id || tpub.Empresa.NombreComercial == "" {
		t.Errorf("ticket público: %+v", tpub.Venta.NumeroCompleto)
	}
	alterado := []byte(enlace.Token)
	alterado[len(alterado)-1] ^= 1
	if alterado[len(alterado)-1] == '-' || alterado[len(alterado)-1] == '_' {
		alterado[len(alterado)-1] = 'A'
	}
	esperarError(t, (cliente{}).llamar(t, http.MethodGet, "/tickets/"+string(alterado), nil), http.StatusNotFound, "NO_ENCONTRADO")
	esperarError(t, kc.llamar(t, http.MethodGet, "/ventas?turno_id="+nuevoID(), nil), http.StatusNotFound, "NO_ENCONTRADO")
	r = ka.llamar(t, http.MethodPost, "/jornadas/"+j+"/cerrar", nil)
	esperar(t, r, http.StatusOK)
	var jornada openapi.Jornada
	r.json(t, &jornada)
	if jornada.CantidadVentas != 6 || jornada.TotalVentas != "805.00" {
		t.Errorf("jornada consolidada con las ventas: %+v", jornada)
	}
	var jp1, jp2 openapi.PaginaJornadas
	ka.llamar(t, http.MethodGet, "/jornadas?limit=1", nil).json(t, &jp1)
	if len(jp1.Data) != 1 || jp1.Data[0].Id.String() != j || jp1.NextCursor == nil {
		t.Fatalf("primera página de jornadas: %+v", jp1)
	}
	ka.llamar(t, http.MethodGet, "/jornadas?limit=1&cursor="+*jp1.NextCursor, nil).json(t, &jp2)
	if len(jp2.Data) != 1 || jp2.Data[0].Id.String() == j {
		t.Errorf("segunda página de jornadas: %+v", jp2.Data)
	}
	if p := obtenerProducto(t, ka, productoDe(t, prot)); stockDe(t, p.Variantes[0]) != "3" {
		t.Errorf("stock final de la proteína: 10 − 8 vendidas (la anulada reingresó) + 1 devuelta = 3, hay %s", stockDe(t, p.Variantes[0]))
	}
	var dash openapi.Dashboard
	ka.llamar(t, http.MethodGet, "/dashboard", nil).json(t, &dash)
	if len(dash.TopProductos) == 0 || dash.TopProductos[0].Descripcion != "Proteína E2E 1 kg" || dash.Jornada == nil || dash.Jornada.Estado != "CERRADA" {
		t.Errorf("dashboard tras el día de ventas: top %+v, jornada %+v", dash.TopProductos, dash.Jornada)
	}
	metodos := map[string]bool{}
	for _, c := range dash.CobrosPorMetodo {
		metodos[c.Metodo] = true
	}
	if !metodos["Efectivo"] || !metodos["Yape"] {
		t.Errorf("cobros por método: %+v", dash.CobrosPorMetodo)
	}
	TestInvarianteKardex(t)
}

func productoDe(t *testing.T, varianteID string) string {
	t.Helper()
	var id string
	if err := bd.QueryRow(context.Background(), `SELECT producto_id::text FROM producto_variantes WHERE id = $1`, varianteID).Scan(&id); err != nil {
		t.Fatal(err)
	}
	return id
}
