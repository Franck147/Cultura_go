package postgres

import (
	"encoding/base64"
	"encoding/json"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"culturafit/backend/internal/domain/shared"
)

// base agrupa el pool para los repositorios: cada consulta usa la transacción
// de ctx si existe (TxManager) o el pool.
type base struct {
	pool *pgxpool.Pool
}

type escaner interface {
	Scan(dest ...any) error
}

// Los cursores de paginación son el último id (UUIDv7 = orden de creación) en base64url.
func cursorAID(cursor string) (*uuid.UUID, error) {
	if cursor == "" {
		return nil, nil
	}
	b, err := base64.RawURLEncoding.DecodeString(cursor)
	if err != nil {
		return nil, shared.Validacion("Cursor inválido", shared.ErrorCampo{Campo: "query.cursor", Mensaje: "no reconocido"})
	}
	id, err := uuid.FromBytes(b)
	if err != nil {
		return nil, shared.Validacion("Cursor inválido", shared.ErrorCampo{Campo: "query.cursor", Mensaje: "no reconocido"})
	}
	return &id, nil
}

func idACursor(id uuid.UUID) string { return base64.RawURLEncoding.EncodeToString(id[:]) }

// Cursor compuesto (clave de orden + id) para listados alfabéticos.
type cursorClave struct {
	Clave string    `json:"k"`
	ID    uuid.UUID `json:"i"`
}

func claveACursor(clave string, id uuid.UUID) string {
	b, _ := json.Marshal(cursorClave{Clave: clave, ID: id})
	return base64.RawURLEncoding.EncodeToString(b)
}

// cursorAClave devuelve (nil, nil) sin cursor; los parámetros van a
// `($n::text IS NULL OR (clave, id) > ($n, $m))`.
func cursorAClave(cursor string) (*string, *uuid.UUID, error) {
	if cursor == "" {
		return nil, nil, nil
	}
	b, err := base64.RawURLEncoding.DecodeString(cursor)
	var c cursorClave
	if err == nil {
		err = json.Unmarshal(b, &c)
	}
	if err != nil {
		return nil, nil, shared.Validacion("Cursor inválido", shared.ErrorCampo{Campo: "query.cursor", Mensaje: "no reconocido"})
	}
	return &c.Clave, &c.ID, nil
}

type cursorFecha struct {
	Fecha time.Time `json:"f"`
	ID    uuid.UUID `json:"i"`
}

func fechaACursor(fecha time.Time, id uuid.UUID) string {
	b, _ := json.Marshal(cursorFecha{Fecha: fecha.UTC(), ID: id})
	return base64.RawURLEncoding.EncodeToString(b)
}

func cursorAFecha(cursor string) (*time.Time, *uuid.UUID, error) {
	if cursor == "" {
		return nil, nil, nil
	}
	b, err := base64.RawURLEncoding.DecodeString(cursor)
	var c cursorFecha
	if err == nil {
		err = json.Unmarshal(b, &c)
	}
	if err != nil || c.Fecha.IsZero() {
		return nil, nil, shared.Validacion("Cursor inválido", shared.ErrorCampo{Campo: "query.cursor", Mensaje: "no reconocido"})
	}
	f := c.Fecha.UTC()
	return &f, &c.ID, nil
}

// paginar recorta a `limite` y calcula el siguiente cursor con la función dada.
func paginar[T any](items []T, limite int, cursor func(T) string) ([]T, string) {
	if len(items) <= limite {
		return items, ""
	}
	items = items[:limite]
	return items, cursor(items[limite-1])
}

func nuloSiCero(id uuid.UUID) *uuid.UUID {
	if id == uuid.Nil {
		return nil
	}
	return &id
}

func limiteValido(limite int) int {
	switch {
	case limite <= 0:
		return 50
	case limite > 200:
		return 200
	}
	return limite
}

func nuloSiVacio(s string) *string {
	if s == "" {
		return nil
	}
	return &s
}
