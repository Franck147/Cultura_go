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
	Entorno      string
	Version      string
	HTTPAddr     string
	DatabaseURL  string
	DBMaxConns   int32
	JWTSecret    string
	AccessTTL    time.Duration
	RefreshTTL   time.Duration
	CORSOrigenes []string
	// ProxiesConfiables: IPs/CIDR de los proxies (Traefik, Nginx, BFF) cuyo
	// X-Forwarded-For se acepta para conocer la IP real del cliente.
	ProxiesConfiables []string
	ZonaHoraria       string
	TimeoutApagado    time.Duration
	IntegracionesKey  string
	DniAPIToken       string
	DniAPIURL         string
	// DniAPIProveedor: DECOLECTA o APISPERU; vacío = deducir de DniAPIURL
	DniAPIProveedor   string
	UploadsDir        string
	UploadsBaseURL    string
	R2Endpoint        string
	R2Bucket          string
	R2AccessKeyID     string
	R2SecretAccessKey string
	R2PublicURL       string
	AppPublicURL      string
	SMTPHost          string
	SMTPPort          int
	SMTPUser          string
	SMTPPass          string
	SMTPFrom          string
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
		// Por defecto, loopback y redes privadas (red interna de Docker): un cliente
		// público nunca llega desde ellas, así que no puede falsear su IP.
		ProxiesConfiables: lista(valor("PROXIES_CONFIABLES", "127.0.0.1/32,::1/128,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,fc00::/7")),
		ZonaHoraria:       valor("ZONA_HORARIA", "America/Lima"),
		IntegracionesKey:  os.Getenv("INTEGRACIONES_KEY"),
		DniAPIToken:       os.Getenv("DNI_API_TOKEN"),
		DniAPIURL:         valor("DNI_API_URL", "https://api.decolecta.com/v1/reniec/dni"),
		DniAPIProveedor:   os.Getenv("DNI_API_PROVEEDOR"),
		UploadsDir:        valor("UPLOADS_DIR", "./uploads"),
		UploadsBaseURL:    strings.TrimRight(os.Getenv("UPLOADS_BASE_URL"), "/"),
		R2Endpoint:        strings.TrimRight(os.Getenv("R2_ENDPOINT"), "/"),
		R2Bucket:          os.Getenv("R2_BUCKET"),
		R2AccessKeyID:     os.Getenv("R2_ACCESS_KEY_ID"),
		R2SecretAccessKey: os.Getenv("R2_SECRET_ACCESS_KEY"),
		R2PublicURL:       strings.TrimRight(os.Getenv("R2_PUBLIC_URL"), "/"),
		AppPublicURL:      strings.TrimRight(valor("APP_PUBLIC_URL", "http://localhost:3000"), "/"),
		SMTPHost:          os.Getenv("SMTP_HOST"),
		SMTPUser:          os.Getenv("SMTP_USER"),
		SMTPPass:          os.Getenv("SMTP_PASS"),
		SMTPFrom:          valor("SMTP_FROM", os.Getenv("SMTP_USER")),
	}
	var errs []error
	var err error
	if p, err := entero32("SMTP_PORT", 587); err != nil {
		errs = append(errs, err)
	} else {
		c.SMTPPort = int(p)
	}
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
