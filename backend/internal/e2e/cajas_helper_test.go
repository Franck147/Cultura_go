package e2e

import (
	"net/http"
	"testing"

	"culturafit/backend/internal/presentation/http/openapi"
)

// cajaExclusiva crea una caja propia para la prueba respetando la regla de una
// caja activa por sucursal: desactiva las cajas activas de la sucursal y, al
// terminar la prueba, desactiva la nueva y restaura las anteriores.
func cajaExclusiva(t *testing.T, k cliente, codigo, nombre string) openapi.Caja {
	t.Helper()
	var lista struct{ Data []openapi.Caja }
	r := k.llamar(t, http.MethodGet, "/cajas", nil)
	esperar(t, r, http.StatusOK)
	r.json(t, &lista)
	var previas []string
	for _, c := range lista.Data {
		if c.Activo {
			esperar(t, k.llamar(t, http.MethodPatch, "/cajas/"+c.Id.String(), map[string]any{"activo": false}), http.StatusOK)
			previas = append(previas, c.Id.String())
		}
	}
	r = k.llamar(t, http.MethodPost, "/cajas", map[string]any{"codigo": codigo, "nombre": nombre})
	esperar(t, r, http.StatusCreated)
	var caja openapi.Caja
	r.json(t, &caja)
	t.Cleanup(func() {
		k.llamar(t, http.MethodPatch, "/cajas/"+caja.Id.String(), map[string]any{"activo": false})
		for _, id := range previas {
			esperar(t, k.llamar(t, http.MethodPatch, "/cajas/"+id, map[string]any{"activo": true}), http.StatusOK)
		}
	})
	return caja
}
