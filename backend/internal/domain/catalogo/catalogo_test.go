package catalogo

import (
	"testing"

	"github.com/shopspring/decimal"

	"culturafit/backend/internal/domain/shared"
)

func d(s string) decimal.Decimal { return decimal.RequireFromString(s) }

func TestNormalizarCodigoSku(t *testing.T) {
	casos := map[string]string{
		"Whey Choc 5lb":      "WHEY-CHOC-5LB",
		"  creatina  300 g ": "CREATINA-300-G",
		"Proteína Vegana ñ":  "PROTEINA-VEGANA-N",
		"--abc--":            "ABC",
	}
	for entrada, esperado := range casos {
		if r := NormalizarCodigoSku(entrada); r != esperado {
			t.Errorf("%q -> %q, se esperaba %q", entrada, r, esperado)
		}
	}
}

func TestNormalizarProducto(t *testing.T) {
	sku := shared.NuevoID()
	p := Producto{Nombre: "Whey", Variantes: []Variante{
		{ID: shared.NuevoID(), SkuID: &sku, PrecioVenta: d("389")},
		{ID: shared.NuevoID(), SkuID: &sku, PrecioVenta: d("6"), FactorSku: d("1")},
	}}
	if err := p.Normalizar(); err != nil {
		t.Fatal(err)
	}
	if p.Tipo != TipoBien || p.UnidadMedida != "NIU" || p.AfectacionIGV != "10" || !p.TieneVariantes {
		t.Errorf("valores por defecto: %+v", p)
	}
	if !p.Variantes[0].EsPrincipal || !p.Variantes[0].FactorSku.Equal(d("1")) {
		t.Error("la primera variante debe quedar como principal con factor 1")
	}

	servicio := Producto{Tipo: TipoServicio, Nombre: "Batido", Variantes: []Variante{{SkuID: &sku, PrecioVenta: d("12")}}}
	if err := servicio.Normalizar(); err == nil {
		t.Error("un servicio con SKU debe fallar")
	}
	combo := Producto{Tipo: TipoCombo, Nombre: "Combo", Variantes: []Variante{{PrecioVenta: d("100")}}}
	if err := combo.Normalizar(); err == nil {
		t.Error("un combo sin componentes debe fallar")
	}
	repetidos := Producto{Nombre: "X", Variantes: []Variante{
		{PrecioVenta: d("1"), CodigosBarra: []string{"775"}}, {PrecioVenta: d("1"), CodigosBarra: []string{"775"}}}}
	if err := repetidos.Normalizar(); err == nil {
		t.Error("códigos de barra repetidos deben fallar")
	}
	atr := shared.NuevoID()
	dosValores := Producto{Nombre: "X", Variantes: []Variante{{PrecioVenta: d("1"),
		Atributos: []ValorAsignado{{AtributoID: atr, ValorID: shared.NuevoID()}, {AtributoID: atr, ValorID: shared.NuevoID()}}}}}
	if err := dosValores.Normalizar(); err == nil {
		t.Error("dos valores del mismo atributo deben fallar")
	}
	minimo := d("400")
	caro := Producto{Nombre: "X", Variantes: []Variante{{PrecioVenta: d("389"), PrecioMinimo: &minimo}}}
	if err := caro.Normalizar(); err == nil {
		t.Error("precio mínimo mayor al de venta debe fallar")
	}
}

func TestMargen(t *testing.T) {
	// 118 con IGV = 100 de valor; costo 70 -> 30 %
	if m := Margen(d("118"), d("70"), d("18"), true); m == nil || !m.Equal(d("30")) {
		t.Errorf("margen gravado: %v", m)
	}
	if m := Margen(d("100"), d("70"), d("18"), false); m == nil || !m.Equal(d("30")) {
		t.Errorf("margen exonerado: %v", m)
	}
	if Margen(d("0"), d("1"), d("18"), true) != nil {
		t.Error("sin precio no hay margen")
	}
}
