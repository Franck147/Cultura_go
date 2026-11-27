package httpapi_test

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/getkin/kin-openapi/openapi3"
	"github.com/gin-gonic/gin"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/shared"
	httpapi "culturafit/backend/internal/presentation/http"
	"culturafit/backend/internal/presentation/http/openapi"
)

type bdFalsa struct{ err error }

func (b bdFalsa) Ping(context.Context) error { return b.err }

type authFalso struct{ actor shared.Actor }

func (a authFalso) Autenticar(_ context.Context, token string, _ *shared.ID) (shared.Actor, error) {
	if token != "valido" {
		return shared.Actor{}, shared.NoAutenticado(shared.CodigoTokenExpirado, "token expirado")
	}
	return a.actor, nil
}

func nuevoRouter(t *testing.T, bd error, auth *authFalso) *gin.Engine {
	t.Helper()
	gin.SetMode(gin.TestMode)
	d := httpapi.Dependencias{Logger: slog.New(slog.NewTextHandler(io.Discard, nil)), Version: "test", BD: bdFalsa{bd}}
	if auth != nil {
		d.Autenticador = *auth
	}
	r, err := httpapi.NuevoRouter(d)
	if err != nil {
		t.Fatal(err)
	}
	return r
}

func hacer(r http.Handler, metodo, ruta, cuerpo string, cabeceras map[string]string) *httptest.ResponseRecorder {
	req := httptest.NewRequest(metodo, ruta, strings.NewReader(cuerpo))
	if cuerpo != "" {
		req.Header.Set("Content-Type", "application/json")
	}
	for k, v := range cabeceras {
		req.Header.Set(k, v)
	}
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)
	return w
}

// validarProblem comprueba que la respuesta de error cumpla el esquema Problem del contrato.
func validarProblem(t *testing.T, w *httptest.ResponseRecorder, status int, codigo string) map[string]any {
	t.Helper()
	if w.Code != status {
		t.Fatalf("status %d, se esperaba %d: %s", w.Code, status, w.Body.String())
	}
	if ct := w.Header().Get("Content-Type"); !strings.HasPrefix(ct, "application/problem+json") {
		t.Errorf("Content-Type = %q", ct)
	}
	var cuerpo map[string]any
	if err := json.Unmarshal(w.Body.Bytes(), &cuerpo); err != nil {
		t.Fatal(err)
	}
	doc, _ := openapi.GetSwagger()
	if err := doc.Components.Schemas["Problem"].Value.VisitJSON(cuerpo, openapi3.MultiErrors()); err != nil {
		t.Errorf("la respuesta no cumple el esquema Problem: %v", err)
	}
	if cuerpo["code"] != codigo {
		t.Errorf("code = %v, se esperaba %s", cuerpo["code"], codigo)
	}
	if cuerpo["trace_id"] == "" || w.Header().Get("X-Request-Id") == "" {
		t.Error("falta trace_id / X-Request-Id")
	}
	return cuerpo
}

func TestHealth(t *testing.T) {
	w := hacer(nuevoRouter(t, nil, nil), http.MethodGet, "/api/v1/health", "", nil)
	if w.Code != http.StatusOK {
		t.Fatalf("status %d: %s", w.Code, w.Body.String())
	}
	var h map[string]any
	_ = json.Unmarshal(w.Body.Bytes(), &h)
	doc, _ := openapi.GetSwagger()
	if err := doc.Components.Schemas["Health"].Value.VisitJSON(h); err != nil {
		t.Errorf("respuesta fuera de contrato: %v", err)
	}

	w = hacer(nuevoRouter(t, errors.New("caída"), nil), http.MethodGet, "/api/v1/health", "", nil)
	if w.Code != http.StatusServiceUnavailable || !strings.Contains(w.Body.String(), `"degradado"`) {
		t.Fatalf("con BD caída: %d %s", w.Code, w.Body.String())
	}
}

func TestOperacionDelContratoSinImplementarDevuelve501(t *testing.T) {
	w := hacer(nuevoRouter(t, nil, nil), http.MethodPost, "/api/v1/auth/login",
		`{"email":"admin@culturafit.test","password":"12345678"}`, nil)
	validarProblem(t, w, http.StatusNotImplemented, shared.CodigoNoImplementado)
}

func TestRutaFueraDelContratoDevuelve404(t *testing.T) {
	validarProblem(t, hacer(nuevoRouter(t, nil, nil), http.MethodGet, "/api/v1/no-existe", "", nil),
		http.StatusNotFound, shared.CodigoNoEncontrado)
}

func TestMetodoNoDefinidoDevuelve405(t *testing.T) {
	validarProblem(t, hacer(nuevoRouter(t, nil, nil), http.MethodDelete, "/api/v1/health", "", nil),
		http.StatusMethodNotAllowed, "METODO_NO_PERMITIDO")
}

func TestValidacionDelCuerpoSegunContrato(t *testing.T) {
	venta := `{"id":"no-es-uuid","origen":"INVALIDO","lineas":[],"pagos":[],"total_esperado":"10"}`
	w := hacer(nuevoRouter(t, nil, nil), http.MethodPost, "/api/v1/ventas", venta,
		map[string]string{"X-Sucursal-Id": "0193b2c4-1d2e-7a00-8000-000000000001"})
	p := validarProblem(t, w, http.StatusBadRequest, shared.CodigoValidacion)
	errores, _ := p["errors"].([]any)
	if len(errores) < 3 {
		t.Errorf("se esperaban varios errores de campo (id, origen, lineas, total_esperado): %s", w.Body.String())
	}
}

func TestCabeceraDeSucursalObligatoria(t *testing.T) {
	w := hacer(nuevoRouter(t, nil, nil), http.MethodGet, "/api/v1/inventario/stock", "", nil)
	p := validarProblem(t, w, http.StatusBadRequest, shared.CodigoValidacion)
	if !strings.Contains(w.Body.String(), "X-Sucursal-Id") {
		t.Errorf("el error debe señalar X-Sucursal-Id: %v", p)
	}
}

func TestSeguridadSegunContrato(t *testing.T) {
	cajero := &authFalso{actor: shared.Actor{UsuarioID: shared.NuevoID(), Permisos: []string{"ventas.ver"}}}
	r := nuevoRouter(t, nil, cajero)
	suc := map[string]string{"X-Sucursal-Id": "0193b2c4-1d2e-7a00-8000-000000000001"}

	validarProblem(t, hacer(r, http.MethodGet, "/api/v1/ventas", "", suc), http.StatusUnauthorized, shared.CodigoNoAutenticado)

	conToken := map[string]string{"X-Sucursal-Id": suc["X-Sucursal-Id"], "Authorization": "Bearer vencido"}
	validarProblem(t, hacer(r, http.MethodGet, "/api/v1/ventas", "", conToken), http.StatusUnauthorized, shared.CodigoTokenExpirado)

	conToken["Authorization"] = "Bearer valido"
	validarProblem(t, hacer(r, http.MethodGet, "/api/v1/ventas", "", conToken), http.StatusNotImplemented, shared.CodigoNoImplementado)
	validarProblem(t, hacer(r, http.MethodGet, "/api/v1/inventario/kardex?sku_id=0193b2c4-1d2e-7a00-8000-000000000002", "", conToken),
		http.StatusForbidden, shared.CodigoSinPermiso)

	if w := hacer(r, http.MethodGet, "/api/v1/health", "", nil); w.Code != http.StatusOK {
		t.Errorf("health es público y respondió %d", w.Code)
	}

	reqCookie := httptest.NewRequest(http.MethodGet, "/api/v1/ventas", nil)
	reqCookie.Header.Set("X-Sucursal-Id", suc["X-Sucursal-Id"])
	reqCookie.AddCookie(&http.Cookie{Name: "cf_access_token", Value: "valido"})
	wc := httptest.NewRecorder()
	r.ServeHTTP(wc, reqCookie)
	validarProblem(t, wc, http.StatusNotImplemented, shared.CodigoNoImplementado)
}

func TestErroresValidacionEnEspanol(t *testing.T) {
	w := hacer(nuevoRouter(t, nil, nil), http.MethodPost, "/api/v1/auth/login", `{"email":"no-email","password":"123"}`, nil)
	p := validarProblem(t, w, http.StatusBadRequest, shared.CodigoValidacion)
	cuerpo := w.Body.String()
	if strings.Contains(cuerpo, "minimum string length is") || strings.Contains(cuerpo, "doesn't match the format") {
		t.Errorf("se esperaban mensajes traducidos al español, llegó: %v (%s)", p, cuerpo)
	}
}

func TestActorLlegaAlHandler(t *testing.T) {
	actor := shared.Actor{UsuarioID: shared.NuevoID(), EmpresaID: shared.NuevoID(), Permisos: []string{"dashboard.ver"}}
	r := nuevoRouter(t, nil, &authFalso{actor: actor})
	var visto shared.Actor
	r.GET("/api/v1/dashboard", func(c *gin.Context) {
		visto, _ = application.ActorDesde(c.Request.Context())
		c.JSON(http.StatusOK, gin.H{})
	})
	w := hacer(r, http.MethodGet, "/api/v1/dashboard", "", map[string]string{
		"Authorization": "Bearer valido", "X-Sucursal-Id": "0193b2c4-1d2e-7a00-8000-000000000001"})
	if w.Code != http.StatusOK || visto.UsuarioID != actor.UsuarioID || visto.IP == "" {
		t.Fatalf("status %d, actor %+v", w.Code, visto)
	}
}
