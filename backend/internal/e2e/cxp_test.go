package e2e

import (
	"net/http"
	"testing"
	"time"

	"culturafit/backend/internal/presentation/http/openapi"
)

func TestCuentasPorPagarYCompraCredito(t *testing.T) {
	admin := login(t, adminEmail, passwordDemo, nil)
	s2 := sucursalPorCodigo(t, admin.Perfil, "S02")
	k := como(admin, s2)

	// Proveedor
	rp := k.llamar(t, http.MethodPost, "/proveedores", map[string]any{
		"ruc":          "20555666777",
		"razon_social": "Importadora Fit E2E SAC",
	})
	if rp.status != http.StatusCreated && rp.status != http.StatusConflict {
		t.Fatalf("proveedor: %d %s", rp.status, rp.cuerpo)
	}
	var provs struct{ Data []openapi.Proveedor }
	k.llamar(t, http.MethodGet, "/proveedores?q=Importadora", nil).json(t, &provs)
	if len(provs.Data) == 0 {
		t.Fatal("proveedor no encontrado")
	}
	provID := provs.Data[0].Id

	varID := productoParaVender(t, k, map[string]any{
		"nombre": "BCAA Compra Crédito E2E",
		"variantes": []map[string]any{{
			"codigo": "BCAA-CRED-E2E", "precio_venta": "110.00",
			"inventario_inicial": []map[string]any{{"sucursal_id": s2, "cantidad": "1", "costo_unitario": "60"}},
		}},
	})

	// Compra al crédito -> auto-genera CxP
	hoyTxt := time.Now().Format(time.DateOnly)
	venceTxt := time.Now().AddDate(0, 0, 15).Format(time.DateOnly)
	rComp := k.llamar(t, http.MethodPost, "/compras", map[string]any{
		"proveedor_id":      provID,
		"tipo_documento":    "FACTURA",
		"serie":             "F001",
		"numero":            "998877",
		"fecha_emision":     hoyTxt,
		"fecha_vencimiento": venceTxt,
		"condicion_pago":    "CREDITO",
		"registrar":         true,
		"detalles": []map[string]any{
			{"variante_id": varID, "cantidad": "5", "costo_unitario": "60.0000"},
		},
	})
	esperar(t, rComp, http.StatusCreated)
	var compra openapi.Compra
	rComp.json(t, &compra)

	var pag openapi.PaginaCuentasPorPagar
	esperar(t, k.llamar(t, http.MethodGet, "/cuentas-por-pagar?proveedor_id="+provID.String(), nil), http.StatusOK)
	k.llamar(t, http.MethodGet, "/cuentas-por-pagar?proveedor_id="+provID.String(), nil).json(t, &pag)
	if len(pag.Data) == 0 || pag.Data[0].CompraId == nil || *pag.Data[0].CompraId != compra.Id {
		t.Fatalf("se esperaba CxP automática para la compra a crédito: %+v", pag.Data)
	}
	cxp := pag.Data[0]
	if cxp.MontoTotal != "300.00" || cxp.SaldoPendiente != "300.00" || cxp.Estado != "PENDIENTE" {
		t.Fatalf("estado inicial CxP: %+v", cxp)
	}

	// Abono sin tocar caja (transferencia bancaria directa)
	transf := idMetodo(t, k, "TRANSFERENCIA")
	rPago1 := k.llamar(t, http.MethodPost, "/cuentas-por-pagar/"+cxp.Id.String()+"/pagos", map[string]any{
		"metodo_pago_id":        transf,
		"monto":                 "120.00",
		"referencia":            "OP-5501",
		"registrar_egreso_caja": false,
	})
	esperar(t, rPago1, http.StatusCreated)
	rPago1.json(t, &cxp)
	if cxp.Estado != "PARCIAL" || cxp.SaldoPendiente != "180.00" || cxp.MontoPagado != "120.00" {
		t.Fatalf("CxP tras pago parcial: %+v", cxp)
	}

	// Pago excedente rechazado
	esperarError(t, k.llamar(t, http.MethodPost, "/cuentas-por-pagar/"+cxp.Id.String()+"/pagos", map[string]any{
		"metodo_pago_id": transf, "monto": "181.00", "registrar_egreso_caja": false,
	}), http.StatusUnprocessableEntity, "CF004")

	// Liquidación
	rPago2 := k.llamar(t, http.MethodPost, "/cuentas-por-pagar/"+cxp.Id.String()+"/pagos", map[string]any{
		"metodo_pago_id": transf, "monto": "180.00", "registrar_egreso_caja": false,
	})
	esperar(t, rPago2, http.StatusCreated)
	rPago2.json(t, &cxp)
	if cxp.Estado != "PAGADA" || cxp.SaldoPendiente != "0.00" {
		t.Fatalf("CxP liquidada: %+v", cxp)
	}

	// Compra debe reflejar monto_pagado = 300.00
	var compAct openapi.Compra
	k.llamar(t, http.MethodGet, "/compras/"+compra.Id.String(), nil).json(t, &compAct)
	if dineroDe(compAct.MontoPagado) != "300.00" {
		t.Errorf("compra monto_pagado esperado 300.00, obtuvo %v", dineroDe(compAct.MontoPagado))
	}
}
