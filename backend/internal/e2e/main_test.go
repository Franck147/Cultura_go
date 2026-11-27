// Package e2e prueba la API completa (router + casos de uso + PostgreSQL real).
// Sin CULTURAFIT_TEST_DB_URL levanta un PostgreSQL 17 embebido (descarga los
// binarios la primera vez). Con la variable, debe apuntar a una base VACÍA.
// `go test -short ./...` omite estas pruebas.
package e2e

import (
	"bytes"
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"log/slog"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	embeddedpostgres "github.com/fergusstrange/embedded-postgres"
	"github.com/getkin/kin-openapi/openapi3filter"
	"github.com/getkin/kin-openapi/routers"
	"github.com/getkin/kin-openapi/routers/gorillamux"
	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5/pgxpool"

	"culturafit/backend/internal/arranque"
	"culturafit/backend/internal/infrastructure/config"
	"culturafit/backend/internal/infrastructure/postgres"
	"culturafit/backend/internal/presentation/http/openapi"
)

const (
	adminEmail   = "admin@culturafit.test"
	cajeroEmail  = "cajero1@culturafit.test"
	passwordDemo = "CulturaFit#2026"
	pinCajero    = "1234"
)

var (
	servidor *httptest.Server
	bd       *pgxpool.Pool
	contrato routers.Router
)

func TestMain(m *testing.M) {
	flag.Parse()
	if testing.Short() {
		fmt.Println("e2e omitido (-short)")
		os.Exit(0)
	}
	codigo, err := ejecutar(m)
	if err != nil {
		fmt.Fprintln(os.Stderr, "e2e:", err)
		os.Exit(1)
	}
	os.Exit(codigo)
}

func ejecutar(m *testing.M) (int, error) {
	ctx := context.Background()
	dsn := os.Getenv("CULTURAFIT_TEST_DB_URL")
	if dsn == "" {
		pg, url, err := iniciarPostgres()
		if err != nil {
			return 0, err
		}
		defer func() { _ = pg.Stop() }()
		dsn = url
	}

	var err error
	if bd, err = postgres.NuevoPool(ctx, dsn, 10, "culturafit-e2e"); err != nil {
		return 0, err
	}
	defer bd.Close()

	mig := postgres.NuevoMigrador(bd)
	if _, err := mig.Aplicar(ctx, os.DirFS("../../../database/migrations")); err != nil {
		return 0, err
	}
	for _, s := range []string{"001_catalogos.sql", "002_demo_cultura_fit.sql"} {
		if err := mig.EjecutarScript(ctx, os.DirFS("../../../database/seeds"), s); err != nil {
			return 0, err
		}
	}

	uploadsDir, err := os.MkdirTemp("", "culturafit-uploads-")
	if err != nil {
		return 0, err
	}
	defer func() { _ = os.RemoveAll(uploadsDir) }()

	gin.SetMode(gin.TestMode)
	motor, err := arranque.Construir(arranque.Opciones{
		Config: config.Config{
			Version:          "e2e",
			AccessTTL:        15 * time.Minute,
			RefreshTTL:       24 * time.Hour,
			UploadsDir:       uploadsDir,
			IntegracionesKey: "clave-integraciones-e2e-32bytes!!",
		},
		Pool:        bd,
		Logger:      slog.New(slog.NewTextHandler(io.Discard, nil)),
		SecretoJWT:  []byte("secreto-e2e-de-al-menos-32-bytes!!"),
		CostoBcrypt: 4,
	})
	if err != nil {
		return 0, err
	}
	servidor = httptest.NewServer(motor)
	defer servidor.Close()

	doc, err := openapi.GetSwagger()
	if err != nil {
		return 0, err
	}
	doc.Servers = nil
	if contrato, err = gorillamux.NewRouter(doc); err != nil {
		return 0, err
	}
	return m.Run(), nil
}

func iniciarPostgres() (*embeddedpostgres.EmbeddedPostgres, string, error) {
	l, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return nil, "", err
	}
	puerto := l.Addr().(*net.TCPAddr).Port
	_ = l.Close()

	dir, err := os.MkdirTemp("", "culturafit-e2e-")
	if err != nil {
		return nil, "", err
	}
	pg := embeddedpostgres.NewDatabase(embeddedpostgres.DefaultConfig().
		Version(embeddedpostgres.V17).
		Port(uint32(puerto)).
		Database("culturafit").
		Username("postgres").
		Password("postgres").
		Encoding("UTF8").
		Locale("C").
		RuntimePath(filepath.Join(dir, "runtime")).
		DataPath(filepath.Join(dir, "data")).
		StartTimeout(90 * time.Second).
		Logger(io.Discard))
	if err := pg.Start(); err != nil {
		return nil, "", fmt.Errorf("no se pudo iniciar PostgreSQL embebido: %w", err)
	}
	return pg, fmt.Sprintf("postgres://postgres:postgres@127.0.0.1:%d/culturafit?sslmode=disable", puerto), nil
}

// ---------------------------------------------------------------- Cliente HTTP de prueba

type cliente struct {
	token    string
	sucursal string
}

type resp struct {
	status int
	cuerpo []byte
}

func (r resp) json(t *testing.T, v any) {
	t.Helper()
	if err := json.Unmarshal(r.cuerpo, v); err != nil {
		t.Fatalf("respuesta no es JSON: %v\n%s", err, r.cuerpo)
	}
}

func (r resp) codigo(t *testing.T) string {
	t.Helper()
	var p struct{ Code string }
	_ = json.Unmarshal(r.cuerpo, &p)
	return p.Code
}

// llamar hace la petición y valida la respuesta (status, cabeceras y cuerpo)
// contra api/openapi.yaml: cualquier desvío del contrato hace fallar la prueba.
func (k cliente) llamar(t *testing.T, metodo, ruta string, cuerpo any) resp {
	t.Helper()
	var datos []byte
	if cuerpo != nil {
		var err error
		if datos, err = json.Marshal(cuerpo); err != nil {
			t.Fatal(err)
		}
	}
	req, _ := http.NewRequest(metodo, servidor.URL+"/api/v1"+ruta, bytes.NewReader(datos))
	if cuerpo != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	if k.token != "" {
		req.Header.Set("Authorization", "Bearer "+k.token)
	}
	if k.sucursal != "" {
		req.Header.Set("X-Sucursal-Id", k.sucursal)
	}
	res, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	body, _ := io.ReadAll(res.Body)

	validarContrato(t, req, datos, res, body)
	return resp{status: res.StatusCode, cuerpo: body}
}

func validarContrato(t *testing.T, req *http.Request, datos []byte, res *http.Response, body []byte) {
	t.Helper()
	copia := req.Clone(context.Background())
	copia.URL = &url.URL{Path: strings.TrimPrefix(req.URL.Path, "/api/v1"), RawQuery: req.URL.RawQuery}
	copia.Body = io.NopCloser(bytes.NewReader(datos))
	ruta, params, err := contrato.FindRoute(copia)
	if err != nil {
		t.Fatalf("%s %s no está en el contrato: %v", req.Method, req.URL.Path, err)
	}
	err = openapi3filter.ValidateResponse(context.Background(), &openapi3filter.ResponseValidationInput{
		RequestValidationInput: &openapi3filter.RequestValidationInput{Request: copia, PathParams: params, Route: ruta},
		Status:                 res.StatusCode,
		Header:                 res.Header,
		Body:                   io.NopCloser(bytes.NewReader(body)),
		Options:                &openapi3filter.Options{IncludeResponseStatus: true, MultiError: true},
	})
	if err != nil {
		t.Errorf("%s %s -> %d no cumple el contrato: %v\n%s", req.Method, req.URL.Path, res.StatusCode, err, body)
	}
}

func esperar(t *testing.T, r resp, status int) {
	t.Helper()
	if r.status != status {
		t.Fatalf("status %d, se esperaba %d: %s", r.status, status, r.cuerpo)
	}
}

func esperarError(t *testing.T, r resp, status int, codigo string) {
	t.Helper()
	esperar(t, r, status)
	if c := r.codigo(t); c != codigo {
		t.Fatalf("code %q, se esperaba %q: %s", c, codigo, r.cuerpo)
	}
}
