package ventas

import (
	"testing"

	"github.com/shopspring/decimal"

	"culturafit/backend/internal/domain/shared"
)

func d(s string) shared.Decimal { return decimal.RequireFromString(s) }

var tasas = Tasas{IGVPorcentaje: d("18"), ICBPERMonto: d("0.50")}

func linea(cant, precio, desc string, af Afectacion) Linea {
	return Linea{Cantidad: d(cant), PrecioUnitario: d(precio), Descuento: d(desc), Afectacion: af}
}

func igualA(t *testing.T, nombre string, got shared.Decimal, want string) {
	t.Helper()
	if !got.Equal(d(want)) {
		t.Errorf("%s = %s, se esperaba %s", nombre, got.StringFixed(2), want)
	}
}

// invariantes que también verifica fn_confirmar_venta
func cuadra(t *testing.T, v Venta) {
	t.Helper()
	suma := shared.Cero
	for _, l := range v.Lineas {
		if !l.ValorVenta.Add(l.IGV).Add(l.ICBPER).Equal(l.Total) {
			t.Errorf("línea %d: valor %s + igv %s + icbper %s ≠ total %s", l.Item, l.ValorVenta, l.IGV, l.ICBPER, l.Total)
		}
		suma = suma.Add(l.Total)
	}
	if !suma.Sub(v.DescuentoGlobal).Equal(v.Total) {
		t.Errorf("Σ líneas %s − descuento global %s ≠ total %s", suma, v.DescuentoGlobal, v.Total)
	}
	if !v.OpGravadas.Add(v.IGV).Add(v.OpExoneradas).Add(v.OpInafectas).Add(v.ICBPER).Equal(v.Total) {
		t.Errorf("cabecera no cuadra: %+v", v)
	}
}

func TestCalcularGravadoSimple(t *testing.T) {
	v := Venta{Lineas: []Linea{linea("1", "389.00", "0", "")}}
	if err := Calcular(&v, tasas); err != nil {
		t.Fatal(err)
	}
	l := v.Lineas[0]
	if l.Item != 1 || l.Afectacion != Gravado {
		t.Errorf("item/afectación por defecto: %+v", l)
	}
	igualA(t, "valor_venta", l.ValorVenta, "329.66")
	igualA(t, "igv", l.IGV, "59.34")
	igualA(t, "valor_unitario", l.ValorUnitario, "329.661017")
	igualA(t, "op_gravadas", v.OpGravadas, "329.66")
	igualA(t, "total", v.Total, "389.00")
	cuadra(t, v)
}

func TestCalcularScoopsYDescuentoDeLinea(t *testing.T) {
	// 3 scoops a 6.00 con S/ 2.00 de descuento + 1 shaker a 25.00
	v := Venta{Lineas: []Linea{linea("3", "6", "2", Gravado), linea("1", "25", "0", Gravado)}}
	if err := Calcular(&v, tasas); err != nil {
		t.Fatal(err)
	}
	igualA(t, "total línea 1", v.Lineas[0].Total, "16.00")
	igualA(t, "valor línea 1", v.Lineas[0].ValorVenta, "13.56")
	igualA(t, "descuento_items", v.DescuentoItems, "2.00")
	igualA(t, "total", v.Total, "41.00")
	igualA(t, "op_gravadas", v.OpGravadas, "34.75")
	igualA(t, "igv", v.IGV, "6.25")
	cuadra(t, v)
}

func TestCalcularMixtoConDescuentoGlobalEIcbper(t *testing.T) {
	bolsa := linea("2", "0.10", "0", Gravado)
	bolsa.AplicaICBPER = true
	v := Venta{DescuentoGlobal: d("10"), Lineas: []Linea{
		linea("1", "119.00", "0", Gravado),
		linea("1.5", "20.00", "0", Exonerado),
		linea("1", "11.00", "0", Inafecto),
		bolsa,
	}}
	if err := Calcular(&v, tasas); err != nil {
		t.Fatal(err)
	}
	igualA(t, "icbper línea bolsa", v.Lineas[3].ICBPER, "1.00")
	igualA(t, "total línea bolsa", v.Lineas[3].Total, "1.20")
	igualA(t, "icbper", v.ICBPER, "1.00")
	// Importes: gravado 119.20, exonerado 30.00, inafecto 11.00 → 160.20; descuento 10 prorrateado
	igualA(t, "total", v.Total, "151.20")
	igualA(t, "op_exoneradas", v.OpExoneradas, "28.13")
	igualA(t, "op_inafectas", v.OpInafectas, "10.31")
	// gravado 119.20 − 7.44 = 111.76 → 94.71 + 17.05
	igualA(t, "op_gravadas", v.OpGravadas, "94.71")
	igualA(t, "igv", v.IGV, "17.05")
	cuadra(t, v)
}

func TestCalcularCantidadesFraccionariasRedondean(t *testing.T) {
	v := Venta{Lineas: []Linea{linea("0.333", "10.0000", "0", Gravado), linea("2.5", "3.3333", "0", Gravado)}}
	if err := Calcular(&v, tasas); err != nil {
		t.Fatal(err)
	}
	igualA(t, "total línea 1", v.Lineas[0].Total, "3.33")
	igualA(t, "total línea 2", v.Lineas[1].Total, "8.33")
	igualA(t, "total", v.Total, "11.66")
	cuadra(t, v)
}

func TestCalcularRechazaEntradasInvalidas(t *testing.T) {
	casos := map[string]Venta{
		"sin líneas":            {},
		"cantidad cero":         {Lineas: []Linea{linea("0", "10", "0", "")}},
		"precio negativo":       {Lineas: []Linea{linea("1", "-1", "0", "")}},
		"descuento > importe":   {Lineas: []Linea{linea("1", "10", "10.01", "")}},
		"afectación inválida":   {Lineas: []Linea{linea("1", "10", "0", "99")}},
		"descuento global > Σ":  {DescuentoGlobal: d("20.01"), Lineas: []Linea{linea("2", "10", "0", "")}},
		"descuento global neg.": {DescuentoGlobal: d("-1"), Lineas: []Linea{linea("2", "10", "0", "")}},
	}
	for nombre, v := range casos {
		if err := Calcular(&v, tasas); shared.Como(err).Tipo != shared.TipoValidacion {
			t.Errorf("%s: se esperaba error de validación, se obtuvo %v", nombre, err)
		}
	}
}

func TestVerificarTotal(t *testing.T) {
	v := Venta{Total: d("389.00")}
	if err := v.VerificarTotal(d("389")); err != nil {
		t.Errorf("389 = 389.00: %v", err)
	}
	if err := v.VerificarTotal(d("388.99")); shared.Como(err).Codigo != shared.CodigoTotalNoCuadra {
		t.Errorf("se esperaba TOTAL_NO_CUADRA, se obtuvo %v", err)
	}
}

func TestAplicarPagos(t *testing.T) {
	recibido := d("400")
	v := Venta{Total: d("389.00"), Pagos: []Pago{{Monto: d("300"), MontoRecibido: &recibido}, {Monto: d("89")}}}
	pagado, err := v.AplicarPagos()
	if err != nil || !pagado.Equal(d("389")) {
		t.Fatalf("pago mixto: %s %v", pagado, err)
	}
	v.Pagos = append(v.Pagos, Pago{Monto: d("0.01")})
	if _, err := v.AplicarPagos(); shared.Como(err).Codigo != shared.CodigoReglaNegocio {
		t.Errorf("exceso de pago: %v", err)
	}
	poco := d("10")
	v.Pagos = []Pago{{Monto: d("20"), MontoRecibido: &poco}}
	if _, err := v.AplicarPagos(); shared.Como(err).Tipo != shared.TipoValidacion {
		t.Errorf("recibido < monto: %v", err)
	}
	v.Pagos = nil
	if pagado, err := v.AplicarPagos(); err != nil || !pagado.IsZero() {
		t.Errorf("crédito sin pagos: %s %v", pagado, err)
	}
}

func TestNumeroCompleto(t *testing.T) {
	if n := (Venta{Serie: "B001", Numero: 123}).NumeroCompleto(); n != "B001-000123" {
		t.Errorf("numero completo: %s", n)
	}
}
