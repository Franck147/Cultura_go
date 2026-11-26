package postgres

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"io/fs"
	"path"
	"regexp"
	"sort"
	"strconv"

	"github.com/jackc/pgx/v5/pgxpool"
)

const llaveBloqueoMigraciones = 7272_2026

var patronMigracion = regexp.MustCompile(`^(\d+)_[a-z0-9_]+\.sql$`)

type Migracion struct {
	Version  int
	Nombre   string
	Checksum string
	sql      string
}

type Migrador struct {
	pool *pgxpool.Pool
}

func NuevoMigrador(pool *pgxpool.Pool) *Migrador { return &Migrador{pool: pool} }

// Cargar lee database/migrations: NNN_nombre.sql, numeración continua desde 1.
func Cargar(fsys fs.FS) ([]Migracion, error) {
	entradas, err := fs.ReadDir(fsys, ".")
	if err != nil {
		return nil, err
	}
	var ms []Migracion
	for _, e := range entradas {
		m := patronMigracion.FindStringSubmatch(e.Name())
		if e.IsDir() || m == nil {
			continue
		}
		contenido, err := fs.ReadFile(fsys, e.Name())
		if err != nil {
			return nil, err
		}
		v, _ := strconv.Atoi(m[1])
		// El checksum ignora CRLF/LF: un checkout en Windows no debe "modificar" migraciones.
		contenido = bytes.ReplaceAll(contenido, []byte("\r\n"), []byte("\n"))
		suma := sha256.Sum256(contenido)
		ms = append(ms, Migracion{Version: v, Nombre: e.Name(), Checksum: hex.EncodeToString(suma[:]), sql: string(contenido)})
	}
	sort.Slice(ms, func(i, j int) bool { return ms[i].Version < ms[j].Version })
	for i, m := range ms {
		if m.Version != i+1 {
			return nil, fmt.Errorf("numeración de migraciones discontinua en %s (se esperaba %03d)", m.Nombre, i+1)
		}
	}
	return ms, nil
}

// Aplicar ejecuta las migraciones pendientes, cada una en su transacción, bajo
// un advisory lock (dos despliegues simultáneos no migran a la vez). Falla si
// una migración ya aplicada fue modificada (checksum distinto).
func (m *Migrador) Aplicar(ctx context.Context, fsys fs.FS) (aplicadas []string, err error) {
	ms, err := Cargar(fsys)
	if err != nil {
		return nil, err
	}

	conn, err := m.pool.Acquire(ctx)
	if err != nil {
		return nil, err
	}
	defer conn.Release()

	if _, err := conn.Exec(ctx, `SELECT pg_advisory_lock($1)`, llaveBloqueoMigraciones); err != nil {
		return nil, err
	}
	defer func() {
		_, _ = conn.Exec(context.WithoutCancel(ctx), `SELECT pg_advisory_unlock($1)`, llaveBloqueoMigraciones)
	}()

	if _, err := conn.Exec(ctx, `
		CREATE TABLE IF NOT EXISTS schema_migraciones (
			version     integer PRIMARY KEY,
			nombre      text NOT NULL,
			checksum    char(64) NOT NULL,
			aplicada_en timestamptz NOT NULL DEFAULT now()
		)`); err != nil {
		return nil, err
	}

	previas := map[int]string{}
	filas, err := conn.Query(ctx, `SELECT version, checksum FROM schema_migraciones`)
	if err != nil {
		return nil, err
	}
	for filas.Next() {
		var v int
		var c string
		if err := filas.Scan(&v, &c); err != nil {
			filas.Close()
			return nil, err
		}
		previas[v] = c
	}
	filas.Close()
	if err := filas.Err(); err != nil {
		return nil, err
	}

	for _, mg := range ms {
		if c, ok := previas[mg.Version]; ok {
			if c != mg.Checksum {
				return aplicadas, fmt.Errorf("la migración %s ya aplicada fue modificada; cree una nueva en su lugar", mg.Nombre)
			}
			continue
		}
		tx, err := conn.Begin(ctx)
		if err != nil {
			return aplicadas, err
		}
		if _, err := tx.Exec(ctx, mg.sql); err != nil {
			_ = tx.Rollback(ctx)
			return aplicadas, fmt.Errorf("%s: %w", mg.Nombre, err)
		}
		if _, err := tx.Exec(ctx, `INSERT INTO schema_migraciones (version, nombre, checksum) VALUES ($1, $2, $3)`,
			mg.Version, mg.Nombre, mg.Checksum); err != nil {
			_ = tx.Rollback(ctx)
			return aplicadas, err
		}
		if err := tx.Commit(ctx); err != nil {
			return aplicadas, fmt.Errorf("%s: %w", mg.Nombre, err)
		}
		aplicadas = append(aplicadas, mg.Nombre)
	}
	return aplicadas, nil
}

// EjecutarScript corre un archivo SQL idempotente (seeds) en una transacción.
func (m *Migrador) EjecutarScript(ctx context.Context, fsys fs.FS, nombre string) error {
	contenido, err := fs.ReadFile(fsys, path.Clean(nombre))
	if err != nil {
		return err
	}
	tx, err := m.pool.Begin(ctx)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(context.WithoutCancel(ctx)) }()
	if _, err := tx.Exec(ctx, string(contenido)); err != nil {
		return fmt.Errorf("%s: %w", nombre, err)
	}
	return tx.Commit(ctx)
}
