package postgres

import (
	"context"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

type LimitadorBD struct {
	pool    *pgxpool.Pool
	maximo  int
	ventana time.Duration
}

func NuevoLimitadorBD(pool *pgxpool.Pool, maximo int, ventana time.Duration) *LimitadorBD {
	return &LimitadorBD{pool: pool, maximo: maximo, ventana: ventana}
}

func (l *LimitadorBD) Permitido(clave string) bool {
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	var fallos int
	var inicio time.Time
	err := l.pool.QueryRow(ctx, `SELECT fallos, inicio_ventana FROM intentos_acceso WHERE clave = $1`, clave).Scan(&fallos, &inicio)
	if err != nil {
		return true
	}
	if time.Since(inicio) > l.ventana {
		_, _ = l.pool.Exec(ctx, `DELETE FROM intentos_acceso WHERE clave = $1`, clave)
		return true
	}
	return fallos < l.maximo
}

func (l *LimitadorBD) RegistrarFallo(clave string) {
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	corte := time.Now().Add(-l.ventana)
	_, _ = l.pool.Exec(ctx, `
		INSERT INTO intentos_acceso (clave, fallos, inicio_ventana, updated_at)
		VALUES ($1, 1, now(), now())
		ON CONFLICT (clave) DO UPDATE
		SET fallos = CASE WHEN intentos_acceso.inicio_ventana < $2 THEN 1 ELSE intentos_acceso.fallos + 1 END,
		    inicio_ventana = CASE WHEN intentos_acceso.inicio_ventana < $2 THEN now() ELSE intentos_acceso.inicio_ventana END,
		    updated_at = now()`, clave, corte)
}

func (l *LimitadorBD) Reiniciar(clave string) {
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	_, _ = l.pool.Exec(ctx, `DELETE FROM intentos_acceso WHERE clave = $1`, clave)
}
