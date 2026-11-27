package dashboard

import (
	"testing"
	"time"

	"github.com/shopspring/decimal"
)

func TestCompletarTendencia(t *testing.T) {
	hoy := time.Date(2026, 11, 27, 0, 0, 0, 0, time.UTC)
	puntos := []PuntoTendencia{
		{Fecha: hoy, Total: decimal.NewFromInt(100)},
		{Fecha: hoy.AddDate(0, 0, -3), Total: decimal.NewFromInt(50)},
	}
	r := CompletarTendencia(puntos, hoy, 7)
	if len(r) != 7 || !r[0].Fecha.Equal(hoy.AddDate(0, 0, -6)) || !r[6].Fecha.Equal(hoy) {
		t.Fatalf("rango: %+v", r)
	}
	if !r[6].Total.Equal(decimal.NewFromInt(100)) || !r[3].Total.Equal(decimal.NewFromInt(50)) || !r[1].Total.IsZero() {
		t.Errorf("valores: %+v", r)
	}
}
