// Comando migrate: aplica database/migrations (con control de checksum) y,
// opcionalmente, los seeds idempotentes.
//
//	go run ./cmd/migrate                       # solo migraciones
//	go run ./cmd/migrate -seeds catalogos      # + catálogos base y permisos (producción)
//	go run ./cmd/migrate -seeds catalogos,demo # + datos demo (solo desarrollo)
package main

import (
	"context"
	"flag"
	"fmt"
	"log/slog"
	"os"
	"strings"
	"time"

	"culturafit/backend/internal/infrastructure/postgres"
)

var seedsConocidos = map[string]string{
	"catalogos":          "001_catalogos.sql",
	"demo":               "002_demo_cultura_fit.sql",
	"ubigeo":             "003_ubigeo_peru.sql",
	"culturafit_real":    "004_catalogo_culturafit_real.sql",
	"productos_fotos":    "005_catalogo_productos_fotos.sql",
	"catalogo_mayorista": "006_catalogo_mayorista.sql",
}

func main() {
	dirMigraciones := flag.String("migraciones", "../database/migrations", "carpeta de migraciones")
	dirSeeds := flag.String("dir-seeds", "../database/seeds", "carpeta de seeds")
	seeds := flag.String("seeds", "", "seeds a ejecutar, separados por coma: catalogos,ubigeo,demo,culturafit_real,productos_fotos,catalogo_mayorista")
	flag.Parse()

	if err := run(*dirMigraciones, *dirSeeds, *seeds); err != nil {
		slog.Error("migración fallida", "error", err)
		os.Exit(1)
	}
}

func run(dirMigraciones, dirSeeds, seeds string) error {
	url := os.Getenv("DATABASE_URL")
	if url == "" {
		return fmt.Errorf("DATABASE_URL es obligatoria")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Minute)
	defer cancel()

	pool, err := postgres.NuevoPool(ctx, url, 2, "culturafit-migrate")
	if err != nil {
		return err
	}
	defer pool.Close()

	m := postgres.NuevoMigrador(pool)
	aplicadas, err := m.Aplicar(ctx, os.DirFS(dirMigraciones))
	for _, a := range aplicadas {
		slog.Info("migración aplicada", "archivo", a)
	}
	if err != nil {
		return err
	}
	if len(aplicadas) == 0 {
		slog.Info("esquema al día")
	}

	for _, s := range strings.Split(seeds, ",") {
		if s = strings.TrimSpace(s); s == "" {
			continue
		}
		archivo, ok := seedsConocidos[s]
		if !ok {
			return fmt.Errorf("seed desconocido %q (use: catalogos, ubigeo, demo, culturafit_real, productos_fotos, catalogo_mayorista)", s)
		}
		if err := m.EjecutarScript(ctx, os.DirFS(dirSeeds), archivo); err != nil {
			return err
		}
		slog.Info("seed aplicado", "archivo", archivo)
	}
	return nil
}
