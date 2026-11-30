package ventas

import (
	"fmt"

	"github.com/shopspring/decimal"

	"culturafit/backend/internal/domain/shared"
)

const (
	DevolucionTotal   = "DEVOLUCION_TOTAL"
	DevolucionParcial = "DEVOLUCION_PARCIAL"
	DevolucionPrecio  = "DESCUENTO"
)

// PrepararDevolucion valida una devolución contra la venta y completa sus
// montos. Reglas:
//   - solo ventas COMPLETADAS; cada línea pertenece a la venta y no se devuelve
//     más de lo pendiente (vendido − ya devuelto);
//   - el monto por defecto es proporcional a la línea original, con el
//     descuento global prorrateado; si la venta queda devuelta por completo, el
//     total absorbe el redondeo para cerrar exactamente en el total de la venta;
//   - DEVOLUCION_TOTAL debe incluir todo lo pendiente; DESCUENTO (rebaja de
//     precio) no reintegra stock;
//   - el reembolso no supera la devolución ni lo efectivamente cobrado.
func (v Venta) PrepararDevolucion(d *Devolucion) error {
	if v.Estado != Completada {
		return shared.ReglaNegocio(shared.CodigoReglaNegocio, "Solo se registran devoluciones de ventas COMPLETADAS")
	}
	switch d.Tipo {
	case DevolucionTotal, DevolucionParcial:
	case DevolucionPrecio:
		d.ReintegraStock = false
	default:
		return shared.Validacion("Tipo de devolución inválido", campo("tipo", "DEVOLUCION_TOTAL, DEVOLUCION_PARCIAL o DESCUENTO"))
	}
	if len(d.Lineas) == 0 {
		return shared.Validacion("La devolución no tiene líneas", campo("lineas", "al menos una"))
	}

	sumaLineas := shared.Cero
	porID := map[shared.ID]Linea{}
	for _, l := range v.Lineas {
		porID[l.ID] = l
		sumaLineas = sumaLineas.Add(l.Total)
	}
	factor := shared.Cero
	if sumaLineas.IsPositive() {
		factor = v.Total.Div(sumaLineas)
	}

	vistas := map[shared.ID]bool{}
	todoDevuelto := true
	total := shared.Cero
	for i, dl := range d.Lineas {
		c := fmt.Sprintf("lineas[%d]", i)
		lv, ok := porID[dl.VentaDetalleID]
		if !ok {
			return shared.Validacion("La línea no pertenece a la venta", campo(c+".venta_detalle_id", dl.VentaDetalleID.String()))
		}
		if vistas[dl.VentaDetalleID] {
			return shared.Validacion("Línea repetida en la devolución", campo(c+".venta_detalle_id", "repetida"))
		}
		vistas[dl.VentaDetalleID] = true
		if !dl.Cantidad.IsPositive() {
			return shared.Validacion("Cantidad inválida", campo(c+".cantidad", "debe ser mayor que cero"))
		}
		pendiente := lv.Cantidad.Sub(lv.CantidadDevuelta)
		if dl.Cantidad.GreaterThan(pendiente) {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, fmt.Sprintf(
				"La línea %d (%s) solo tiene %s unidades por devolver", lv.Item, lv.Descripcion, pendiente.String()))
		}
		if dl.Cantidad.LessThan(pendiente) {
			todoDevuelto = false
		}
		if d.Tipo == DevolucionPrecio && dl.Monto == nil {
			return shared.Validacion("Una rebaja de precio necesita el monto por línea", campo(c+".monto", "obligatorio en DESCUENTO"))
		}
		var monto shared.Decimal
		if dl.Monto != nil {
			if dl.Monto.IsNegative() || dl.Monto.GreaterThan(lv.Total) {
				return shared.Validacion("Monto de devolución inválido", campo(c+".monto", "entre 0 y "+lv.Total.StringFixed(2)))
			}
			monto = shared.RedondearMoneda(*dl.Monto)
		} else {
			monto = shared.RedondearMoneda(lv.Total.Mul(dl.Cantidad).Div(lv.Cantidad).Mul(factor))
		}
		total = total.Add(monto)
		d.Lineas[i].Monto = &monto
	}
	for _, l := range v.Lineas {
		if !vistas[l.ID] && l.Cantidad.GreaterThan(l.CantidadDevuelta) {
			todoDevuelto = false
		}
	}
	if d.Tipo == DevolucionTotal && !todoDevuelto {
		return shared.ReglaNegocio(shared.CodigoReglaNegocio, "Una DEVOLUCION_TOTAL debe incluir todo lo pendiente; use DEVOLUCION_PARCIAL")
	}

	devuelto, reembolsado := v.TotalDevuelto()
	disponible := v.Total.Sub(devuelto)
	if todoDevuelto && d.Tipo != DevolucionPrecio && total.Sub(disponible).Abs().LessThanOrEqual(centimos(len(d.Lineas))) {
		// el redondeo se absorbe en la última línea
		ultima := &d.Lineas[len(d.Lineas)-1]
		ajustada := ultima.Monto.Add(disponible.Sub(total))
		if !ajustada.IsNegative() {
			ultima.Monto = &ajustada
			total = disponible
		}
	}
	if total.GreaterThan(disponible) {
		return shared.ReglaNegocio(shared.CodigoReglaNegocio, fmt.Sprintf(
			"La devolución (%s) supera lo pendiente de la venta (%s)", total.StringFixed(2), disponible.StringFixed(2)))
	}
	d.Total = total

	if d.MontoReembolsado.IsNegative() {
		return shared.Validacion("Reembolso inválido", campo("reembolso.monto", "no puede ser negativo"))
	}
	if d.MontoReembolsado.GreaterThan(total) {
		return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El reembolso no puede superar el total de la devolución")
	}
	cobrado := v.TotalPagado.Sub(v.DescuentoCaja).Sub(reembolsado)
	if cobrado.IsNegative() {
		cobrado = shared.Cero
	}
	if d.MontoReembolsado.GreaterThan(cobrado) {
		return shared.ReglaNegocio(shared.CodigoReglaNegocio, fmt.Sprintf(
			"El reembolso (%s) supera lo cobrado neto pendiente de reembolsar (%s)", d.MontoReembolsado.StringFixed(2), cobrado.StringFixed(2)))
	}
	return nil
}

// centimos: tolerancia de redondeo (un céntimo por línea prorrateada).
func centimos(n int) shared.Decimal { return decimal.New(int64(n), -2) }
