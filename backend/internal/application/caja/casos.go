// Package caja expone los casos de uso de jornadas, turnos, arqueos y
// movimientos de caja.
package caja

import (
	"context"

	domain "culturafit/backend/internal/domain/caja"
	"culturafit/backend/internal/domain/shared"
)

type CerrarTurno struct {
	TurnoID       shared.ID
	TipoCierre    domain.TipoCierre
	Declarado     map[shared.ID]shared.Decimal
	Conteo        map[string]int
	Observaciones string
}

// Servicio son los casos de uso de Caja (Fase 3).
type Servicio interface {
	JornadaActual(ctx context.Context) (domain.Jornada, error)
	AbrirJornada(ctx context.Context, j domain.Jornada) (domain.Jornada, bool, error)
	CerrarJornada(ctx context.Context, id shared.ID) (domain.Jornada, error)
	AbrirTurno(ctx context.Context, t domain.Turno) (domain.Turno, bool, error)
	ResumenTurno(ctx context.Context, turnoID shared.ID) ([]domain.ResumenMetodo, error)
	CerrarTurno(ctx context.Context, cmd CerrarTurno) (domain.Turno, error)
	RegistrarMovimiento(ctx context.Context, m domain.Movimiento) (domain.Movimiento, bool, error)
	AnularMovimiento(ctx context.Context, id shared.ID, motivo string) error
}
