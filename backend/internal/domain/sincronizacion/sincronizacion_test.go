package sincronizacion

import (
	"encoding/json"
	"testing"
	"time"

	"culturafit/backend/internal/domain/shared"
)

func filas(ahora time.Time, edades ...time.Duration) []Fila {
	fs := make([]Fila, len(edades))
	for i, e := range edades {
		fs[i] = Fila{Tabla: "productos", ID: shared.NuevoID(), Version: int64(10 + i), Actualizada: ahora.Add(-e), Datos: json.RawMessage(`{}`)}
	}
	return fs
}

func TestCortarPaginaAvanzaSoloSobreElPrefijoSeguro(t *testing.T) {
	ahora := time.Now()
	corte := ahora.Add(-VentanaSegura)
	viejo, reciente := 10*time.Minute, 10*time.Second

	// 3 filas viejas y 2 recientes, todas caben: el cursor queda en la última vieja
	p, c, mas := CortarPagina(filas(ahora, viejo, viejo, viejo, reciente, reciente), 10, 5, corte)
	if len(p) != 5 || c != 12 || mas {
		t.Errorf("prefijo seguro: %d filas, cursor %d, hayMas %v", len(p), c, mas)
	}

	// Una reciente en medio corta el avance aunque detrás haya viejas
	if _, c, _ := CortarPagina(filas(ahora, viejo, reciente, viejo), 10, 5, corte); c != 10 {
		t.Errorf("el cursor no salta una fila reciente: %d", c)
	}

	// Página llena y cursor avanzado: hay más
	if p, c, mas := CortarPagina(filas(ahora, viejo, viejo, viejo), 2, 5, corte); len(p) != 2 || c != 11 || !mas {
		t.Errorf("página llena: %d filas, cursor %d, hayMas %v", len(p), c, mas)
	}

	// Página llena pero todo reciente: no avanza y no pide más (evita el bucle)
	if p, c, mas := CortarPagina(filas(ahora, reciente, reciente, reciente), 2, 5, corte); len(p) != 2 || c != 5 || mas {
		t.Errorf("todo reciente: %d filas, cursor %d, hayMas %v", len(p), c, mas)
	}

	if p, c, mas := CortarPagina(nil, 10, 7, corte); len(p) != 0 || c != 7 || mas {
		t.Error("sin cambios el cursor se mantiene")
	}
}

func TestClasificarError(t *testing.T) {
	casos := map[EstadoOperacion][]error{
		Rechazada: {shared.Validacion("x"), shared.ReglaNegocio(shared.CodigoTotalNoCuadra, "x"), shared.SinPermiso(shared.CodigoSinPermiso, "x"), shared.NoEncontrado("x")},
		Conflicto: {shared.Conflicto(shared.CodigoStockInsuficiente, "x"), shared.ErrDuplicado},
		Duplicada: {shared.ErrYaAplicado},
		Omitida:   {shared.Conflicto("REINTENTAR", "x"), &shared.Error{Tipo: shared.TipoInterno}, shared.NoAutenticado(shared.CodigoTokenExpirado, "x")},
	}
	for esperado, errs := range casos {
		for _, err := range errs {
			if got := ClasificarError(err); got != esperado {
				t.Errorf("%v → %s, se esperaba %s", err, got, esperado)
			}
		}
	}
	if !Aplicada.Final() || Omitida.Final() || !Duplicada.Exitosa() || Rechazada.Exitosa() {
		t.Error("estados finales/exitosos")
	}
}
