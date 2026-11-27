package ventas

import (
	"fmt"

	"culturafit/backend/internal/domain/shared"
)

func Calcular(v *Venta) error {
	if len(v.Lineas) == 0 {
		return shared.Validacion("La venta no tiene líneas", campo("lineas", "al menos una línea"))
	}
	v.Subtotal, v.DescuentoItems = shared.Cero, shared.Cero
	for i := range v.Lineas {
		l := &v.Lineas[i]
		l.Item = i + 1
		c := fmt.Sprintf("lineas[%d]", i)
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
		l.Total = bruto.Sub(l.Descuento)
		v.Subtotal = v.Subtotal.Add(l.Total)
		v.DescuentoItems = v.DescuentoItems.Add(l.Descuento)
	}

	v.DescuentoGlobal = shared.RedondearMoneda(v.DescuentoGlobal)
	if v.DescuentoGlobal.IsNegative() {
		return shared.Validacion("Descuento global inválido", campo("descuento_global", "no puede ser negativo"))
	}
	if v.DescuentoGlobal.GreaterThan(v.Subtotal) {
		return shared.Validacion("El descuento global supera el importe de la venta", campo("descuento_global", "máximo "+v.Subtotal.StringFixed(2)))
	}
	v.Redondeo = shared.Cero
	v.Total = v.Subtotal.Sub(v.DescuentoGlobal)
	return nil
}

func (v Venta) VerificarTotal(esperado shared.Decimal) error {
	if !v.Total.Equal(esperado.Round(2)) {
		return shared.ReglaNegocio(shared.CodigoTotalNoCuadra, fmt.Sprintf(
			"El total calculado por el servidor (%s) no coincide con total_esperado (%s)",
			v.Total.StringFixed(2), esperado.StringFixed(2)))
	}
	return nil
}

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
