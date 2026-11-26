// Package application define los puertos transversales de los casos de uso:
// transacciones, reloj y el actor de la petición. Cada subpaquete expone los
// casos de uso de un módulo como interfaz (lo que consume la presentación).
package application

import (
	"context"
	"time"

	"culturafit/backend/internal/domain/shared"
)

// TxManager ejecuta fn dentro de una transacción de base de datos. La
// implementación fija el contexto de auditoría (usuario, empresa, IP) del
// Actor presente en ctx. Los repositorios usan la transacción de ctx si existe.
type TxManager interface {
	EnTransaccion(ctx context.Context, fn func(ctx context.Context) error) error
}

type Reloj interface {
	Ahora() time.Time
}

type RelojSistema struct{}

func (RelojSistema) Ahora() time.Time { return time.Now() }

type claveActor struct{}

func ConActor(ctx context.Context, a shared.Actor) context.Context {
	return context.WithValue(ctx, claveActor{}, a)
}

func ActorDesde(ctx context.Context) (shared.Actor, bool) {
	a, ok := ctx.Value(claveActor{}).(shared.Actor)
	return a, ok
}

// Pagina es el resultado de un listado paginado por cursor.
type Pagina[T any] struct {
	Items     []T
	Siguiente string
}
