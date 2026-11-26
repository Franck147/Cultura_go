// Package sincronizacion expone los casos de uso de pull/push del POS offline.
package sincronizacion

import (
	"context"

	"culturafit/backend/internal/domain/shared"
	domain "culturafit/backend/internal/domain/sincronizacion"
)

type Lote struct {
	ID            shared.ID
	DispositivoID shared.ID
	Operaciones   []domain.Operacion
}

// Aplicador ejecuta una operación concreta (venta.crear, turno.cerrar, ...)
// reutilizando los casos de uso online; uno por tipo de operación.
type Aplicador interface {
	Tipo() string
	Aplicar(ctx context.Context, op domain.Operacion) (entidadID *shared.ID, err error)
}

// Servicio son los casos de uso de Sync (Fase 3).
type Servicio interface {
	Pull(ctx context.Context, cursor int64, limite int) (domain.Cambios, error)
	Push(ctx context.Context, lote Lote) ([]domain.Resultado, error)
	VersionActual(ctx context.Context) (int64, error)
}
