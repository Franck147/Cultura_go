// Package config carga la configuración desde variables de entorno (12-factor).
package config

import (
	"errors"
	"fmt"
	"os"
	"strconv"
	"strings"
	"time"
)

type Config struct {
	Entorno        string
	Version        string
	HTTPAddr       string
	DatabaseURL    string
	DBMaxConns     int32
	JWTSecret      string
	AccessTTL      time.Duration
	RefreshTTL     time.Duration
	CORSOrigenes   []string
	ZonaHoraria    string
	TimeoutApagado time.Duration
}

func (c Config) Produccion() bool { return c.Entorno == "produccion" }

func Cargar() (Config, error) {
	c := Config{
		Entorno:      valor("APP_ENTORNO", "desarrollo"),
		Version:      valor("APP_VERSION", "dev"),
		HTTPAddr:     valor("HTTP_ADDR", ":8080"),
		DatabaseURL:  os.Getenv("DATABASE_URL"),
		JWTSecret:    os.Getenv("JWT_SECRET"),
		CORSOrigenes: lista(valor("CORS_ORIGENES", "http://localhost:3000")),
		ZonaHoraria:  valor("ZONA_HORARIA", "America/Lima"),
	}
	var errs []error
	var err error
	if c.DBMaxConns, err = entero32("DB_MAX_CONNS", 10); err != nil {
		errs = append(errs, err)
	}
	if c.AccessTTL, err = duracion("ACCESS_TTL", 15*time.Minute); err != nil {
		errs = append(errs, err)
	}
	if c.RefreshTTL, err = duracion("REFRESH_TTL", 30*24*time.Hour); err != nil {
		errs = append(errs, err)
	}
	if c.TimeoutApagado, err = duracion("TIMEOUT_APAGADO", 15*time.Second); err != nil {
		errs = append(errs, err)
	}
	if c.DatabaseURL == "" {
		errs = append(errs, errors.New("DATABASE_URL es obligatoria"))
	}
	if c.Produccion() && len(c.JWTSecret) < 32 {
		errs = append(errs, errors.New("JWT_SECRET debe tener al menos 32 caracteres en producción"))
	}
	if _, err := time.LoadLocation(c.ZonaHoraria); err != nil {
		errs = append(errs, fmt.Errorf("ZONA_HORARIA inválida: %w", err))
	}
	return c, errors.Join(errs...)
}

func valor(clave, defecto string) string {
	if v, ok := os.LookupEnv(clave); ok && v != "" {
		return v
	}
	return defecto
}

func lista(v string) []string {
	var r []string
	for _, p := range strings.Split(v, ",") {
		if p = strings.TrimSpace(p); p != "" {
			r = append(r, p)
		}
	}
	return r
}

func entero32(clave string, defecto int32) (int32, error) {
	v := os.Getenv(clave)
	if v == "" {
		return defecto, nil
	}
	n, err := strconv.ParseInt(v, 10, 32)
	if err != nil || n <= 0 {
		return 0, fmt.Errorf("%s debe ser un entero positivo", clave)
	}
	return int32(n), nil
}

func duracion(clave string, defecto time.Duration) (time.Duration, error) {
	v := os.Getenv(clave)
	if v == "" {
		return defecto, nil
	}
	d, err := time.ParseDuration(v)
	if err != nil || d <= 0 {
		return 0, fmt.Errorf("%s debe ser una duración válida (p. ej. 15m, 720h)", clave)
	}
	return d, nil
}
