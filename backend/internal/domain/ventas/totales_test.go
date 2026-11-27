package ventas

import (
	"testing"

	"github.com/shopspring/decimal"

	"culturafit/backend/internal/domain/shared"
)

func d(s string) shared.Decimal { return decimal.RequireFromString(s) }

func linea(cant, precio, desc string) Linea {
	return Linea{Cantidad: d(cant), PrecioUnitario: d(precio), Descuento: d(desc)}
}

func igualA(t *testing.T, nombre string, got shared.Decimal, want string) {
	t.Helper()
	if !got.Equal(d(want)) {
		t.Errorf("%s = %s, se esperaba %s", nombre, got.StringFixed(2), want)
	}
}

func cuadra(t *testing.T, v Venta) {
	t.Helper()
	suma := shared.Cero
	for _, l := range v.Lineas {
		suma = suma.Add(l.Total)
	}
	if !suma.Equal(v.Subtotal) {
		t.Errorf("Σ líneas %s ≠ subtotal %s", suma, v.Subtotal)
	}
	if !v.Subtotal.Sub(v.DescuentoGlobal).Equal(v.Total) {
		t.Errorf("subtotal %s − descuento global %s ≠ total %s", v.Subtotal, v.DescuentoGlobal, v.Total)
	}
}

func TestCalcularSimple(t *testing.T) {
	v := Venta{Lineas: []Linea{linea("1", "389.00", "0")}}
	if err := Calcular(&v); err != nil {
		t.Fatal(err)
	}
	if v.Lineas[0].Item != 1 {
		t.Errorf("item por defecto: %+v", v.Lineas[0])
	}
	igualA(t, "subtotal", v.Subtotal, "389.00")
	igualA(t, "total", v.Total, "389.00")
	cuadra(t, v)
}

func TestCalcularScoopsYDescuento(t *testing.T) {
	v := Venta{DescuentoGlobal: d("5"), Lineas: []Linea{linea("3", "6", "2"), linea("1", "25", "0")}}
	if err := Calcular(&v); err != nil {
		t.Fatal(err)
	}
	igualA(t, "total línea 1", v.Lineas[0].Total, "16.00")
	igualA(t, "descuento_items", v.DescuentoItems, "2.00")
	igualA(t, "subtotal", v.Subtotal, "41.00")
	igualA(t, "total", v.Total, "36.00")
	cuadra(t, v)
}

func TestCalcularCantidadesFraccionariasRedondean(t *testing.T) {
	v := Venta{Lineas: []Linea{linea("0.333", "10.0000", "0"), linea("2.5", "3.3333", "0")}}
	if err := Calcular(&v); err != nil {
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
		"cantidad cero":         {Lineas: []Linea{linea("0", "10", "0")}},
		"precio negativo":       {Lineas: []Linea{linea("1", "-1", "0")}},
		"descuento > importe":   {Lineas: []Linea{linea("1", "10", "10.01")}},
		"descuento global > Σ":  {DescuentoGlobal: d("20.01"), Lineas: []Linea{linea("2", "10", "0")}},
		"descuento global neg.": {DescuentoGlobal: d("-1"), Lineas: []Linea{linea("2", "10", "0")}},
	}
	for nombre, v := range casos {
		if err := Calcular(&v); shared.Como(err).Tipo != shared.TipoValidacion {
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
	if n := (Venta{Serie: "T001", Numero: 123}).NumeroCompleto(); n != "T001-000123" {
		t.Errorf("numero completo: %s", n)
	}
}
