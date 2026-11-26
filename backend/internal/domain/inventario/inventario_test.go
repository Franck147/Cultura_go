package inventario

import (
	"testing"

	"github.com/shopspring/decimal"
)

func d(s string) decimal.Decimal { return decimal.RequireFromString(s) }

func TestCalcularCompraFactura(t *testing.T) {
	c := Compra{TipoDocumento: "FACTURA", OtrosCargos: d("10"), Detalles: []DetalleCompra{
		{Cantidad: d("5"), CostoUnitario: d("110")},
		{Cantidad: d("3"), CostoUnitario: d("33.333333"), Descuento: d("1")},
	}}
	if err := c.Calcular(d("18")); err != nil {
		t.Fatal(err)
	}
	// línea 1: 550.00 + 99.00 ; línea 2: 99.999999 - 1 = 99.00 + 17.82
	if !c.Detalles[0].Total.Equal(d("649")) || !c.Detalles[1].Subtotal.Equal(d("99")) || !c.Detalles[1].IGV.Equal(d("17.82")) {
		t.Errorf("líneas: %+v", c.Detalles)
	}
	if !c.Subtotal.Equal(d("649")) || !c.IGV.Equal(d("116.82")) || !c.Total.Equal(d("775.82")) || !c.TipoCambio.Equal(d("1")) {
		t.Errorf("cabecera: subtotal %s igv %s total %s", c.Subtotal, c.IGV, c.Total)
	}
	if c.Detalles[1].Item != 2 {
		t.Error("los ítems se numeran desde 1")
	}
}

func TestCalcularCompraSinIGVYErrores(t *testing.T) {
	c := Compra{TipoDocumento: "BOLETA", Detalles: []DetalleCompra{{Cantidad: d("2"), CostoUnitario: d("10")}}}
	if err := c.Calcular(d("18")); err != nil || !c.IGV.IsZero() || !c.Total.Equal(d("20")) {
		t.Errorf("boleta sin IGV: %v %s", err, c.Total)
	}
	mal := Compra{TipoDocumento: "FACTURA", Detalles: []DetalleCompra{{Cantidad: d("1"), CostoUnitario: d("5"), Descuento: d("6")}}}
	if err := mal.Calcular(d("18")); err == nil {
		t.Error("descuento mayor a la línea debe fallar")
	}
	if err := (&Compra{}).Calcular(d("18")); err == nil {
		t.Error("compra sin líneas debe fallar")
	}
}

func TestValidarAjuste(t *testing.T) {
	ok := Ajuste{Tipo: AjusteMerma, Detalles: []DetalleAjuste{{Diferencia: d("-1")}}}
	if err := ok.Validar(); err != nil {
		t.Error(err)
	}
	for _, a := range []Ajuste{
		{Tipo: AjusteMerma, Detalles: []DetalleAjuste{{Diferencia: d("2")}}},
		{Tipo: AjusteStockInicial, Detalles: []DetalleAjuste{{Diferencia: d("-2")}}},
		{Tipo: AjusteManual, Detalles: []DetalleAjuste{{Diferencia: d("0")}}},
		{Tipo: AjusteManual},
	} {
		if err := a.Validar(); err == nil {
			t.Errorf("debía fallar: %+v", a)
		}
	}
}
