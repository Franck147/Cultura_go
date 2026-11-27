package ventas

import (
	"fmt"

	"github.com/shopspring/decimal"

	"culturafit/backend/internal/domain/shared"
)

// Tasas vigentes de la empresa (empresa_configuracion).
type Tasas struct {
	IGVPorcentaje shared.Decimal // 18.00
	ICBPERMonto   shared.Decimal // 0.50 por bolsa
}

var cien = decimal.NewFromInt(100)

// Calcular es la calculadora de impuestos del servidor (dominio puro, sin E/S).
// Los precios y descuentos llegan con IGV, que es lo que ve el cliente en el
// POS. Por línea fija valor unitario y de venta (sin IGV), IGV, ICBPER y total;
// en cabecera, las operaciones gravadas/exoneradas/inafectas, el IGV, el ICBPER
// y el total, prorrateando el descuento global entre los grupos de afectación.
//
// Invariantes (las exige también fn_confirmar_venta):
//
//	línea:    total = round2(cantidad × precio) − descuento + icbper;  valor_venta + igv = total − icbper
//	cabecera: total = Σ total de líneas − descuento_global
//	          total = op_gravadas + igv + op_exoneradas + op_inafectas + icbper
func Calcular(v *Venta, t Tasas) error {
	if len(v.Lineas) == 0 {
		return shared.Validacion("La venta no tiene líneas", campo("lineas", "al menos una línea"))
	}
	if t.IGVPorcentaje.IsNegative() || t.ICBPERMonto.IsNegative() {
		return shared.Validacion("Tasas de impuestos inválidas", campo("configuracion", "IGV e ICBPER ≥ 0"))
	}
	uno := decimal.NewFromInt(1).Add(t.IGVPorcentaje.Div(cien))

	importes := map[Afectacion]shared.Decimal{}
	v.DescuentoItems, v.ICBPER = shared.Cero, shared.Cero
	for i := range v.Lineas {
		l := &v.Lineas[i]
		l.Item = i + 1
		c := fmt.Sprintf("lineas[%d]", i)
		if l.Afectacion == "" {
			l.Afectacion = Gravado
		}
		if !l.Afectacion.Valida() {
			return shared.Validacion("Afectación de IGV inválida", campo(c+".afectacion_igv", "10, 20, 30 o 40"))
		}
		if !l.Cantidad.IsPositive() {
			return shared.Validacion("Cantidad inválida", campo(c+".cantidad", "debe ser mayor que cero"))
		}
		if l.PrecioUnitario.IsNegative() {
			return shared.Validacion("Precio inválido", campo(c+".precio_unitario", "no puede ser negativo"))
		}
		if l.Descuento.IsNegative() {
			return shared.Validacion("Descuento inválido", campo(c+".descuento", "no puede ser negativo"))
		}
		bruto := shared.RedondearMoneda(l.Cantidad.Mul(l.PrecioUnitario))
		l.Descuento = shared.RedondearMoneda(l.Descuento)
		if l.Descuento.GreaterThan(bruto) {
			return shared.Validacion("El descuento supera el importe de la línea", campo(c+".descuento", "máximo "+bruto.StringFixed(2)))
		}
		importe := bruto.Sub(l.Descuento)

		if l.Afectacion == Gravado {
			l.ValorUnitario = l.PrecioUnitario.Div(uno).Round(6)
			l.ValorVenta = shared.RedondearMoneda(importe.Div(uno))
			l.IGV = importe.Sub(l.ValorVenta)
		} else {
			l.ValorUnitario = l.PrecioUnitario.Round(6)
			l.ValorVenta = importe
			l.IGV = shared.Cero
		}
		l.ICBPER = shared.Cero
		if l.AplicaICBPER {
			l.ICBPER = shared.RedondearMoneda(l.Cantidad.Mul(t.ICBPERMonto))
		}
		l.Total = importe.Add(l.ICBPER)

		importes[l.Afectacion] = importes[l.Afectacion].Add(importe)
		v.DescuentoItems = v.DescuentoItems.Add(l.Descuento)
		v.ICBPER = v.ICBPER.Add(l.ICBPER)
	}

	suma := shared.Cero
	for _, imp := range importes {
		suma = suma.Add(imp)
	}
	v.DescuentoGlobal = shared.RedondearMoneda(v.DescuentoGlobal)
	if v.DescuentoGlobal.IsNegative() {
		return shared.Validacion("Descuento global inválido", campo("descuento_global", "no puede ser negativo"))
	}
	if v.DescuentoGlobal.GreaterThan(suma) {
		return shared.Validacion("El descuento global supera el importe de la venta", campo("descuento_global", "máximo "+suma.StringFixed(2)))
	}

	// Prorrateo del descuento global; el último grupo absorbe el redondeo.
	orden := make([]Afectacion, 0, 4)
	for _, a := range []Afectacion{Gravado, Exonerado, Inafecto, Exportacion} {
		if importes[a].IsPositive() {
			orden = append(orden, a)
		}
	}
	v.OpGravadas, v.OpExoneradas, v.OpInafectas, v.IGV = shared.Cero, shared.Cero, shared.Cero, shared.Cero
	restante := v.DescuentoGlobal
	for i, a := range orden {
		dg := restante
		if i < len(orden)-1 {
			dg = shared.RedondearMoneda(v.DescuentoGlobal.Mul(importes[a]).Div(suma))
		}
		restante = restante.Sub(dg)
		neto := importes[a].Sub(dg)
		switch a {
		case Gravado:
			v.OpGravadas = shared.RedondearMoneda(neto.Div(uno))
			v.IGV = neto.Sub(v.OpGravadas)
		case Exonerado:
			v.OpExoneradas = neto
		default: // inafecto y exportación: sin IGV (la base no distingue exportaciones)
			v.OpInafectas = v.OpInafectas.Add(neto)
		}
	}

	v.IGVPorcentaje = t.IGVPorcentaje
	v.Redondeo = shared.Cero
	v.Total = v.OpGravadas.Add(v.IGV).Add(v.OpExoneradas).Add(v.OpInafectas).Add(v.ICBPER)
	return nil
}

// VerificarTotal compara el total recalculado con el que mostró el POS.
func (v Venta) VerificarTotal(esperado shared.Decimal) error {
	if !v.Total.Equal(esperado.Round(2)) {
		return shared.ReglaNegocio(shared.CodigoTotalNoCuadra, fmt.Sprintf(
			"El total calculado por el servidor (%s) no coincide con total_esperado (%s)",
			v.Total.StringFixed(2), esperado.StringFixed(2)))
	}
	return nil
}

// AplicarPagos valida los pagos y devuelve el total aplicado. Un pago en
// efectivo puede traer monto_recibido (el vuelto es la diferencia); los pagos
// no pueden exceder el total: el excedente se expresa como vuelto.
func (v Venta) AplicarPagos() (pagado shared.Decimal, err error) {
	for i, p := range v.Pagos {
		c := fmt.Sprintf("pagos[%d]", i)
		if !p.Monto.IsPositive() {
			return pagado, shared.Validacion("Monto de pago inválido", campo(c+".monto", "debe ser mayor que cero"))
		}
		if p.MontoRecibido != nil && p.MontoRecibido.LessThan(p.Monto) {
			return pagado, shared.Validacion("El monto recibido es menor que el aplicado", campo(c+".monto_recibido", "≥ monto"))
		}
		pagado = pagado.Add(p.Monto)
	}
	if pagado.GreaterThan(v.Total) {
		return pagado, shared.ReglaNegocio(shared.CodigoReglaNegocio, fmt.Sprintf(
			"Los pagos (%s) exceden el total (%s); registre el vuelto con monto_recibido",
			pagado.StringFixed(2), v.Total.StringFixed(2)))
	}
	return pagado, nil
}

func campo(c, m string) shared.ErrorCampo { return shared.ErrorCampo{Campo: c, Mensaje: m} }
