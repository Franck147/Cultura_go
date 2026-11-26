package postgres

import (
	"context"
	"errors"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"culturafit/backend/internal/application"
)

type claveTx struct{}

// DuracionMaximaTx acota cualquier transacción de negocio. La sincronización
// depende de este límite: el cursor del pull solo avanza sobre cambios más
// antiguos que VentanaSeguraSync, y ninguna transacción puede seguir abierta
// tanto tiempo (ver docs/sync-offline.md).
const (
	DuracionMaximaTx  = 30 * time.Second
	VentanaSeguraSync = 2 * time.Minute
)

// TxManager implementa application.TxManager. Al abrir la transacción fija
// app.usuario_id, app.empresa_id y app.ip (SET LOCAL) para que los triggers de
// auditoría de la base registren quién hizo cada cambio.
type TxManager struct {
	pool *pgxpool.Pool
}

func NuevoTxManager(pool *pgxpool.Pool) *TxManager { return &TxManager{pool: pool} }

var _ application.TxManager = (*TxManager)(nil)

func (m *TxManager) EnTransaccion(ctx context.Context, fn func(ctx context.Context) error) error {
	if _, ok := ctx.Value(claveTx{}).(pgx.Tx); ok {
		return fn(ctx)
	}

	ctx, cancelar := context.WithTimeout(ctx, DuracionMaximaTx)
	defer cancelar()

	tx, err := m.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return Traducir(err)
	}
	defer func() { _ = tx.Rollback(context.WithoutCancel(ctx)) }()

	if actor, ok := application.ActorDesde(ctx); ok {
		_, err = tx.Exec(ctx,
			`SELECT set_config('app.usuario_id', $1, true),
			        set_config('app.empresa_id', $2, true),
			        set_config('app.ip', $3, true)`,
			textoID(actor.UsuarioID), textoID(actor.EmpresaID), actor.IP)
		if err != nil {
			return Traducir(err)
		}
	}

	if err := fn(context.WithValue(ctx, claveTx{}, tx)); err != nil {
		return err
	}
	return Traducir(tx.Commit(ctx))
}

// Conexion devuelve la transacción activa en ctx o, si no hay, el pool.
func Conexion(ctx context.Context, pool *pgxpool.Pool) DBTX {
	if tx, ok := ctx.Value(claveTx{}).(pgx.Tx); ok {
		return tx
	}
	return pool
}

func textoID(id uuid.UUID) string {
	if id == uuid.Nil {
		return ""
	}
	return id.String()
}

// EnTx indica si ctx lleva una transacción (útil en pruebas y aserciones).
func EnTx(ctx context.Context) bool {
	_, ok := ctx.Value(claveTx{}).(pgx.Tx)
	return ok
}

var errSinTx = errors.New("operación requiere transacción")

// ExigirTx devuelve la transacción de ctx o un error si no existe; las
// operaciones que llaman funciones fn_* de varios pasos deben usarla.
func ExigirTx(ctx context.Context) (pgx.Tx, error) {
	tx, ok := ctx.Value(claveTx{}).(pgx.Tx)
	if !ok {
		return nil, errSinTx
	}
	return tx, nil
}
