// Comando api: servidor REST de Cultura Fit (composition root).
package main

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"culturafit/backend/internal/arranque"
	"culturafit/backend/internal/infrastructure/config"
	"culturafit/backend/internal/infrastructure/postgres"
	"culturafit/backend/internal/infrastructure/security"
)

func main() {
	if err := run(); err != nil {
		slog.Error("el servidor terminó con error", "error", err)
		os.Exit(1)
	}
}

func run() error {
	cfg, err := config.Cargar()
	if err != nil {
		return err
	}

	nivel := slog.LevelDebug
	if cfg.Produccion() {
		nivel = slog.LevelInfo
	}
	logger := slog.New(slog.NewJSONHandler(os.Stdout, &slog.HandlerOptions{Level: nivel})).
		With("servicio", "culturafit-api", "version", cfg.Version)
	slog.SetDefault(logger)

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	pool, err := postgres.NuevoPool(ctx, cfg.DatabaseURL, cfg.DBMaxConns, "culturafit-api")
	if err != nil {
		return err
	}
	defer pool.Close()

	secreto := []byte(cfg.JWTSecret)
	if len(secreto) == 0 {
		logger.Warn("JWT_SECRET vacío: se usa un secreto aleatorio y las sesiones no sobreviven a un reinicio")
		secreto = security.SecretoAleatorio()
	}

	router, err := arranque.Construir(arranque.Opciones{Config: cfg, Pool: pool, Logger: logger, SecretoJWT: secreto})
	if err != nil {
		return err
	}

	srv := &http.Server{
		Addr:              cfg.HTTPAddr,
		Handler:           router,
		ReadHeaderTimeout: 10 * time.Second,
		ReadTimeout:       30 * time.Second,
		WriteTimeout:      60 * time.Second,
		IdleTimeout:       120 * time.Second,
		MaxHeaderBytes:    1 << 20,
	}

	errServidor := make(chan error, 1)
	go func() {
		logger.Info("escuchando", "addr", cfg.HTTPAddr, "entorno", cfg.Entorno)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			errServidor <- err
		}
		close(errServidor)
	}()

	select {
	case err := <-errServidor:
		return err
	case <-ctx.Done():
	}

	logger.Info("apagando", "timeout", cfg.TimeoutApagado.String())
	ctxApagado, cancel := context.WithTimeout(context.Background(), cfg.TimeoutApagado)
	defer cancel()
	return srv.Shutdown(ctxApagado)
}
