package caja

import (
	"testing"
	"time"

	"github.com/shopspring/decimal"

	"culturafit/backend/internal/domain/shared"
)

func d(s string) shared.Decimal { return decimal.RequireFromString(s) }

func TestCierreCiegoOcultaElEsperado(t *testing.T) {
	esperado, dif := d("150"), d("0")
	abierto := Turno{MontoEsperado: &esperado, Diferencia: &dif}
	if v := abierto.ParaVer(false); v.MontoEsperado != nil || v.Diferencia != nil {
		t.Error("el cajero no ve el esperado de un turno abierto")
	}
	if v := abierto.ParaVer(true); v.MontoEsperado == nil {
		t.Error("el supervisor sí lo ve")
	}
	ahora := time.Now()
	cerrado := abierto
	cerrado.CerradoEn = &ahora
	if v := cerrado.ParaVer(false); v.MontoEsperado == nil || v.Diferencia == nil {
		t.Error("al cerrar, el cajero ve esperado y diferencia")
	}
}

func TestValidarDeclarado(t *testing.T) {
	efectivo, yape, plin := shared.NuevoID(), shared.NuevoID(), shared.NuevoID()
	rs := []ResumenMetodo{
		{MetodoPagoID: efectivo, Metodo: "Efectivo", Tipo: "EFECTIVO", Esperado: d("120")},
		{MetodoPagoID: yape, Metodo: "Yape", Tipo: "BILLETERA", Esperado: d("30")},
	}
	if !EsperadoEfectivo(rs).Equal(d("120")) || !EsperadoDe(rs, yape).Equal(d("30")) || !EsperadoDe(rs, plin).IsZero() {
		t.Error("esperado por método")
	}
	if err := ValidarDeclarado(rs, map[shared.ID]shared.Decimal{efectivo: d("118.50")}); err != nil {
		t.Errorf("Yape omitido se da por conciliado: %v", err)
	}
	if err := ValidarDeclarado(rs, map[shared.ID]shared.Decimal{yape: d("30")}); shared.Como(err).Codigo != shared.CodigoReglaNegocio {
		t.Errorf("el efectivo es obligatorio: %v", err)
	}
	if err := ValidarDeclarado(rs, map[shared.ID]shared.Decimal{efectivo: d("120"), plin: d("5")}); shared.Como(err).Codigo != shared.CodigoReglaNegocio {
		t.Errorf("un método sin movimientos no admite monto: %v", err)
	}
	if err := ValidarDeclarado(rs, map[shared.ID]shared.Decimal{efectivo: d("-1")}); shared.Como(err).Tipo != shared.TipoValidacion {
		t.Errorf("monto negativo: %v", err)
	}
}

func TestMovimientoValidarYAnulable(t *testing.T) {
	gasto := Concepto{Tipo: Egreso, Activo: true}
	m := Movimiento{Tipo: Egreso, Monto: d("20"), Estado: "REGISTRADO"}
	if err := m.Validar(gasto); err != nil {
		t.Fatal(err)
	}
	if err := (Movimiento{Tipo: Ingreso, Monto: d("20")}).Validar(gasto); shared.Como(err).Tipo != shared.TipoValidacion {
		t.Errorf("concepto de otro tipo: %v", err)
	}
	if err := (Movimiento{Tipo: Egreso, Monto: d("0")}).Validar(gasto); shared.Como(err).Tipo != shared.TipoValidacion {
		t.Errorf("monto cero: %v", err)
	}
	turno := shared.NuevoID()
	m.TurnoCajaID = &turno
	if err := m.Anulable(true); err != nil {
		t.Errorf("movimiento manual de turno abierto: %v", err)
	}
	if err := m.Anulable(false); shared.Como(err).Codigo != shared.CodigoReglaNegocio {
		t.Errorf("turno cerrado: %v", err)
	}
	dev := shared.NuevoID()
	reembolso := m
	reembolso.DevolucionID = &dev
	if err := reembolso.Anulable(true); shared.Como(err).Codigo != shared.CodigoReglaNegocio {
		t.Errorf("reembolso de devolución: %v", err)
	}
	m.Estado = "ANULADO"
	if err := m.Anulable(true); shared.Como(err).Codigo != shared.CodigoYaAplicado {
		t.Errorf("ya anulado: %v", err)
	}
}
