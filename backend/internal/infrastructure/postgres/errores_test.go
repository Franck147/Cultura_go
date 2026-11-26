package postgres

import (
	"errors"
	"fmt"
	"testing"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"

	"culturafit/backend/internal/domain/shared"
)

func TestTraducirCodigosDelMotor(t *testing.T) {
	casos := []struct {
		sqlstate string
		tipo     shared.Tipo
		codigo   string
	}{
		{"CF001", shared.TipoConflicto, shared.CodigoInmutable},
		{"CF002", shared.TipoConflicto, shared.CodigoStockInsuficiente},
		{"CF003", shared.TipoReglaNegocio, shared.CodigoSerieInvalida},
		{"CF004", shared.TipoReglaNegocio, shared.CodigoReglaNegocio},
		{"CF005", shared.TipoConflicto, shared.CodigoYaAplicado},
		{"CF404", shared.TipoNoEncontrado, shared.CodigoNoEncontrado},
		{"23505", shared.TipoConflicto, shared.CodigoDuplicado},
		{"23514", shared.TipoValidacion, shared.CodigoValidacion},
		{"40P01", shared.TipoConflicto, "REINTENTAR"},
		{"XX000", shared.TipoInterno, shared.CodigoInterno},
	}
	for _, c := range casos {
		err := Traducir(fmt.Errorf("envuelto: %w", &pgconn.PgError{Code: c.sqlstate, Message: "detalle del motor"}))
		e := shared.Como(err)
		if e.Tipo != c.tipo || e.Codigo != c.codigo {
			t.Errorf("%s -> (%v, %s), se esperaba (%v, %s)", c.sqlstate, e.Tipo, e.Codigo, c.tipo, c.codigo)
		}
	}
}

func TestTraducirSinFilasYCentinelas(t *testing.T) {
	if !errors.Is(Traducir(pgx.ErrNoRows), shared.ErrNoEncontrado) {
		t.Error("pgx.ErrNoRows debe ser shared.ErrNoEncontrado")
	}
	if !errors.Is(Traducir(&pgconn.PgError{Code: "CF002"}), shared.ErrStockInsuficiente) {
		t.Error("CF002 debe ser shared.ErrStockInsuficiente")
	}
	if Traducir(nil) != nil {
		t.Error("nil debe seguir siendo nil")
	}
}
