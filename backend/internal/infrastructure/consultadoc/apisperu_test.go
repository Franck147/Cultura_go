package consultadoc

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/shared"
)

// Simula dniruc.apisperu.com: GET {base}/dni/{numero}?token=…
func servidorApisperu(t *testing.T) *httptest.Server {
	t.Helper()
	return httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		if r.URL.Query().Get("token") != "tok-ok" {
			w.WriteHeader(http.StatusUnauthorized)
			_, _ = w.Write([]byte(`{"success":false,"message":"Token inválido"}`))
			return
		}
		switch r.URL.Path {
		case "/api/v1/dni/12345678":
			_, _ = w.Write([]byte(`{"success":true,"dni":"12345678","nombres":"juan  carlos","apellidoPaterno":"perez","apellidoMaterno":"quispe","codVerifica":5}`))
		default:
			_, _ = w.Write([]byte(`{"success":false,"message":"No se encontraron resultados."}`))
		}
	}))
}

func TestApisperu(t *testing.T) {
	srv := servidorApisperu(t)
	defer srv.Close()
	base := srv.URL + "/api/v1"

	t.Run("consulta y deja el nombre en mayúsculas", func(t *testing.T) {
		d := NuevoConsultorDocumentos(base, "tok-ok", "APISPERU", nil)
		res, crudo, err := d.consultarApisperuBase(context.Background(), base, "tok-ok", "12345678")
		if err != nil {
			t.Fatal(err)
		}
		if res.NombreRazonSocial != "PEREZ QUISPE JUAN CARLOS" || res.Nombres != "JUAN CARLOS" || res.ApellidoMaterno != "QUISPE" ||
			res.Fuente != "RENIEC" || res.Proveedor != "apisperu" || len(crudo) == 0 {
			t.Fatalf("resultado inesperado: %+v", res)
		}
	})

	t.Run("DNI inexistente y token inválido", func(t *testing.T) {
		d := NuevoConsultorDocumentos(base, "tok-ok", "APISPERU", nil)
		if _, _, err := d.consultarApisperuBase(context.Background(), base, "tok-ok", "00000000"); shared.Como(err).Tipo != shared.TipoNoEncontrado {
			t.Fatalf("esperaba no encontrado, obtuve %v", err)
		}
		_, _, err := d.consultarApisperuBase(context.Background(), base, "malo", "12345678")
		if shared.Como(err).Tipo != shared.TipoServicioExterno || !strings.Contains(err.Error(), "token") {
			t.Fatalf("esperaba error de token, obtuve %v", err)
		}
		if strings.Contains(err.Error(), "malo") {
			t.Fatal("el mensaje no debe exponer el token")
		}
	})

	t.Run("el proveedor se elige por la integración de la empresa", func(t *testing.T) {
		empID := shared.NuevoID()
		ctx := application.ConActor(context.Background(), shared.Actor{EmpresaID: empID, UsuarioID: shared.NuevoID()})
		var usado string
		d := NuevoDecolecta("", "", func(_ context.Context, id shared.ID) (string, string, string, bool, error) {
			return "tok-ok", "https://dniruc.apisperu.com/api/v1/dni", "APISPERU", true, nil
		})
		d.Cliente = &http.Client{Transport: redirigir{destino: srv.URL, visto: &usado}}
		res, _, err := d.Consultar(ctx, "DNI", "12345678")
		if err != nil {
			t.Fatal(err)
		}
		if res.NombreRazonSocial != "PEREZ QUISPE JUAN CARLOS" || usado != "/api/v1/dni/12345678" {
			t.Fatalf("resultado %+v, ruta %q", res, usado)
		}
	})

	t.Run("deducción del proveedor y de la URL base", func(t *testing.T) {
		casos := []struct{ prov, url, esperado string }{
			{"", "https://dniruc.apisperu.com/api/v1/dni", ProveedorApisperu},
			{"", "https://api.decolecta.com/v1/reniec/dni", ProveedorDecolecta},
			{"apisperu", "", ProveedorApisperu},
			{"DECOLECTA", "https://dniruc.apisperu.com/api/v1", ProveedorDecolecta},
		}
		for _, c := range casos {
			if got := proveedorDe(c.prov, c.url); got != c.esperado {
				t.Errorf("proveedorDe(%q, %q) = %s, esperaba %s", c.prov, c.url, got, c.esperado)
			}
		}
		for entrada, base := range map[string]string{
			"https://dniruc.apisperu.com/api/v1/dni":          "https://dniruc.apisperu.com/api/v1",
			"https://dniruc.apisperu.com/api/v1/dni/?token=x": "https://dniruc.apisperu.com/api/v1",
			"https://dniruc.apisperu.com/api/v1/":             "https://dniruc.apisperu.com/api/v1",
			"https://api.decolecta.com/v1/reniec/dni":         urlApisperuDefecto,
			"": urlApisperuDefecto,
		} {
			if got := baseApisperu(entrada); got != base {
				t.Errorf("baseApisperu(%q) = %q, esperaba %q", entrada, got, base)
			}
		}
	})
}

// redirigir envía al servidor de prueba las peticiones dirigidas a apisperu.
type redirigir struct {
	destino string
	visto   *string
}

func (r redirigir) RoundTrip(req *http.Request) (*http.Response, error) {
	*r.visto = req.URL.Path
	nueva := req.Clone(req.Context())
	u := *req.URL
	u.Scheme, u.Host = "http", strings.TrimPrefix(r.destino, "http://")
	nueva.URL = &u
	nueva.Host = u.Host
	return http.DefaultTransport.RoundTrip(nueva)
}
