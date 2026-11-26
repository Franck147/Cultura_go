// Package caja modela jornadas por sucursal, turnos por caja, arqueos y
// movimientos manuales de efectivo.
package caja

import (
	"context"
	"time"

	"culturafit/backend/internal/domain/shared"
)

type TipoCierre string

const (
	CierreCiego     TipoCierre = "CIEGO"
	CierreDeclarado TipoCierre = "DECLARADO"
)

type Jornada struct {
	ID             shared.ID
	EmpresaID      shared.ID
	SucursalID     shared.ID
	FechaOperacion time.Time
	MontoInicial   shared.Decimal
	AbiertaPor     shared.ID
	AbiertaEn      time.Time
	CerradaEn      *time.Time
}

func (j Jornada) Abierta() bool { return j.CerradaEn == nil }

type Turno struct {
	ID           shared.ID
	EmpresaID    shared.ID
	SucursalID   shared.ID
	CajaID       shared.ID
	JornadaID    *shared.ID
	MontoInicial shared.Decimal
	AbiertoPor   shared.ID
	AbiertoEn    time.Time
	CerradoEn    *time.Time
	TipoCierre   TipoCierre
}

func (t Turno) Abierto() bool { return t.CerradoEn == nil }

// MostrarEsperado: en cierre ciego el cajero no ve el esperado hasta cerrar.
func (t Turno) MostrarEsperado(puedeSupervisar bool) bool {
	return !t.Abierto() || puedeSupervisar || t.TipoCierre != CierreCiego
}

type ResumenMetodo struct {
	MetodoPagoID shared.ID
	Metodo       string
	Tipo         string
	MontoInicial shared.Decimal
	Cobros       shared.Decimal
	Ingresos     shared.Decimal
	Egresos      shared.Decimal
	Esperado     shared.Decimal
}

type Movimiento struct {
	ID           shared.ID
	EmpresaID    shared.ID
	SucursalID   shared.ID
	TurnoCajaID  *shared.ID
	JornadaID    *shared.ID
	Tipo         string
	ConceptoID   shared.ID
	MetodoPagoID shared.ID
	Monto        shared.Decimal
	Descripcion  string
	DocumentoRef string
	UsuarioID    shared.ID
	Fecha        time.Time
}

type Repositorio interface {
	JornadaAbierta(ctx context.Context, sucursalID shared.ID) (Jornada, error)
	AbrirJornada(ctx context.Context, j Jornada) (existente bool, err error)
	CerrarJornada(ctx context.Context, id, usuarioID shared.ID) error
	TurnoAbiertoDeCaja(ctx context.Context, cajaID shared.ID) (Turno, error)
	AbrirTurno(ctx context.Context, t Turno) (existente bool, err error)
	ResumenTurno(ctx context.Context, turnoID shared.ID) ([]ResumenMetodo, error)
	CerrarTurno(ctx context.Context, turnoID, usuarioID shared.ID, tipo TipoCierre, declarado map[shared.ID]shared.Decimal, conteo map[string]int, observaciones string) error
	RegistrarMovimiento(ctx context.Context, m Movimiento) (existente bool, err error)
	AnularMovimiento(ctx context.Context, id, usuarioID shared.ID) error
}
