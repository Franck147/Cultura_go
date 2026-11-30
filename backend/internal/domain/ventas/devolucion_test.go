package ventas

import (
	"testing"

	"culturafit/backend/internal/domain/shared"
)

func ventaDevolvible() Venta {
	a, b := shared.NuevoID(), shared.NuevoID()
	return Venta{Estado: Completada, Total: d("90.00"), TotalPagado: d("90.00"), DescuentoGlobal: d("10.00"),
		Lineas: []Linea{
			{ID: a, Item: 1, Descripcion: "Creatina", Cantidad: d("2"), Total: d("80.00")},
			{ID: b, Item: 2, Descripcion: "Shaker", Cantidad: d("1"), Total: d("20.00")},
		}}
}

func TestDevolucionParcialProrrateaDescuentoGlobal(t *testing.T) {
	v := ventaDevolvible()
	dv := Devolucion{Tipo: DevolucionParcial, ReintegraStock: true, MontoReembolsado: d("36"),
		Lineas: []LineaDevolucion{{VentaDetalleID: v.Lineas[0].ID, Cantidad: d("1")}}}
	if err := v.PrepararDevolucion(&dv); err != nil {
		t.Fatal(err)
	}
	// 40.00 × 90/100 = 36.00
	igualA(t, "total", dv.Total, "36.00")
	if !dv.ReintegraStock {
		t.Error("una devolución de mercadería reintegra stock")
	}
}

func TestDevolucionTotalCierraEnElTotalDeLaVenta(t *testing.T) {
	v := ventaDevolvible()
	v.Total, v.TotalPagado = d("89.99"), d("89.99")
	dv := Devolucion{Tipo: DevolucionTotal, Lineas: []LineaDevolucion{
		{VentaDetalleID: v.Lineas[0].ID, Cantidad: d("2")}, {VentaDetalleID: v.Lineas[1].ID, Cantidad: d("1")}}}
	if err := v.PrepararDevolucion(&dv); err != nil {
		t.Fatal(err)
	}
	igualA(t, "total", dv.Total, "89.99")
	if suma := dv.Lineas[0].Monto.Add(*dv.Lineas[1].Monto); !suma.Equal(dv.Total) {
		t.Errorf("los montos por línea (%s) deben sumar el total de la devolución", suma)
	}

	incompleta := Devolucion{Tipo: DevolucionTotal, Lineas: []LineaDevolucion{{VentaDetalleID: v.Lineas[0].ID, Cantidad: d("2")}}}
	if err := v.PrepararDevolucion(&incompleta); shared.Como(err).Codigo != shared.CodigoReglaNegocio {
		t.Errorf("una DEVOLUCION_TOTAL incompleta debe rechazarse: %v", err)
	}
}

func TestDevolucionRespetaLoYaDevuelto(t *testing.T) {
	v := ventaDevolvible()
	v.Lineas[0].CantidadDevuelta = d("2")
	v.Devoluciones = []Devolucion{{Estado: "REGISTRADA", Total: d("72.00"), MontoReembolsado: d("72.00")}}
	exceso := Devolucion{Tipo: DevolucionParcial, Lineas: []LineaDevolucion{{VentaDetalleID: v.Lineas[0].ID, Cantidad: d("1")}}}
	if err := v.PrepararDevolucion(&exceso); shared.Como(err).Codigo != shared.CodigoReglaNegocio {
		t.Errorf("no se devuelve más de lo vendido: %v", err)
	}
	// el resto de la venta (shaker) cierra en 90 − 72 = 18
	resto := Devolucion{Tipo: DevolucionTotal, MontoReembolsado: d("18.01"),
		Lineas: []LineaDevolucion{{VentaDetalleID: v.Lineas[1].ID, Cantidad: d("1")}}}
	if err := v.PrepararDevolucion(&resto); shared.Como(err).Codigo != shared.CodigoReglaNegocio {
		t.Errorf("el reembolso no supera lo cobrado pendiente: %v", err)
	}
	resto.MontoReembolsado = d("18")
	if err := v.PrepararDevolucion(&resto); err != nil {
		t.Fatal(err)
	}
	igualA(t, "total", resto.Total, "18.00")
}

func TestDevolucionValidaciones(t *testing.T) {
	v := ventaDevolvible()
	ajena := Devolucion{Tipo: DevolucionParcial, Lineas: []LineaDevolucion{{VentaDetalleID: shared.NuevoID(), Cantidad: d("1")}}}
	if err := v.PrepararDevolucion(&ajena); shared.Como(err).Tipo != shared.TipoValidacion {
		t.Errorf("línea ajena: %v", err)
	}
	rebaja := Devolucion{Tipo: DevolucionPrecio, ReintegraStock: true,
		Lineas: []LineaDevolucion{{VentaDetalleID: v.Lineas[0].ID, Cantidad: d("1")}}}
	if err := v.PrepararDevolucion(&rebaja); shared.Como(err).Tipo != shared.TipoValidacion {
		t.Errorf("una rebaja sin monto: %v", err)
	}
	monto := d("5")
	rebaja.Lineas[0].Monto = &monto
	if err := v.PrepararDevolucion(&rebaja); err != nil || rebaja.ReintegraStock || !rebaja.Total.Equal(d("5")) {
		t.Errorf("rebaja de precio: %+v %v", rebaja, err)
	}
	v.Estado = Anulada
	if err := v.PrepararDevolucion(&rebaja); shared.Como(err).Codigo != shared.CodigoReglaNegocio {
		t.Errorf("venta anulada: %v", err)
	}
}

func TestDevolucionDescuentaDescuentoCaja(t *testing.T) {
	v := ventaDevolvible()
	v.Total, v.TotalPagado, v.DescuentoGlobal, v.DescuentoCaja = d("100.00"), d("100.00"), d("0"), d("20.00")

	exceso := Devolucion{Tipo: DevolucionTotal, MontoReembolsado: d("80.01"), Lineas: []LineaDevolucion{
		{VentaDetalleID: v.Lineas[0].ID, Cantidad: d("2")}, {VentaDetalleID: v.Lineas[1].ID, Cantidad: d("1")},
	}}
	if err := v.PrepararDevolucion(&exceso); shared.Como(err).Codigo != shared.CodigoReglaNegocio {
		t.Errorf("no debe reembolsar el descuento ya entregado en caja: %v", err)
	}

	neto := Devolucion{Tipo: DevolucionTotal, MontoReembolsado: d("80.00"), Lineas: []LineaDevolucion{
		{VentaDetalleID: v.Lineas[0].ID, Cantidad: d("2")}, {VentaDetalleID: v.Lineas[1].ID, Cantidad: d("1")},
	}}
	if err := v.PrepararDevolucion(&neto); err != nil {
		t.Errorf("reembolso neto cobrado debe aceptarse: %v", err)
	}
}
