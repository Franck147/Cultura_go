package consultadoc

import (
	"context"
	"net/http"
	"net/http/httptest"
	"testing"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/shared"
)

func TestDecolectaConsultar(t *testing.T) {
	t.Run("formato plano", func(t *testing.T) {
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.Header.Get("Authorization") != "Bearer tok-demo" {
				t.Errorf("Authorization inesperado: %q", r.Header.Get("Authorization"))
			}
			if r.URL.Query().Get("numero") != "44556677" {
				t.Errorf("numero inesperado: %q", r.URL.Query().Get("numero"))
			}
			_, _ = w.Write([]byte(`{"nombres":"JUAN CARLOS","apellidoPaterno":"PEREZ","apellidoMaterno":"LOPEZ"}`))
		}))
		defer srv.Close()

		d := NuevoDecolecta(srv.URL, "tok-demo", nil)
		res, _, err := d.Consultar(context.Background(), "DNI", "44556677")
		if err != nil {
			t.Fatal(err)
		}
		if res.NombreRazonSocial != "PEREZ LOPEZ JUAN CARLOS" || res.Nombres != "JUAN CARLOS" || res.Fuente != "RENIEC" {
			t.Fatalf("resultado inesperado: %+v", res)
		}
	})

	t.Run("formato envuelto en data y por empresa", func(t *testing.T) {
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.Header.Get("Authorization") != "Bearer tok-emp" {
				t.Errorf("Authorization inesperado: %q", r.Header.Get("Authorization"))
			}
			_, _ = w.Write([]byte(`{"success":true,"data":{"first_name":"ANA","first_last_name":"GARCIA","second_last_name":"RUIZ","full_name":"GARCIA RUIZ ANA"}}`))
		}))
		defer srv.Close()

		empID := shared.NuevoID()
		ctx := application.ConActor(context.Background(), shared.Actor{EmpresaID: empID, UsuarioID: shared.NuevoID()})
		d := NuevoDecolecta("", "", func(_ context.Context, id shared.ID) (string, string, string, bool, error) {
			if id == empID {
				return "tok-emp", srv.URL, "", true, nil
			}
			return "", "", "", false, nil
		})
		res, _, err := d.Consultar(ctx, "DNI", "12345678")
		if err != nil {
			t.Fatal(err)
		}
		if res.NombreRazonSocial != "GARCIA RUIZ ANA" || res.ApellidoPaterno != "GARCIA" {
			t.Fatalf("resultado inesperado: %+v", res)
		}
	})

	t.Run("404 y 500 y sin token", func(t *testing.T) {
		srv404 := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
			w.WriteHeader(http.StatusNotFound)
		}))
		defer srv404.Close()
		if _, _, err := NuevoDecolecta(srv404.URL, "tok", nil).Consultar(context.Background(), "DNI", "00000000"); shared.Como(err).Tipo != shared.TipoNoEncontrado {
			t.Fatalf("esperado TipoNoEncontrado, obtuvo %v", err)
		}

		srv500 := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
			w.WriteHeader(http.StatusInternalServerError)
		}))
		defer srv500.Close()
		if _, _, err := NuevoDecolecta(srv500.URL, "tok", nil).Consultar(context.Background(), "DNI", "00000000"); shared.Como(err).Tipo != shared.TipoServicioExterno {
			t.Fatalf("esperado TipoServicioExterno, obtuvo %v", err)
		}

		if _, _, err := NuevoDecolecta("", "", nil).Consultar(context.Background(), "DNI", "00000000"); shared.Como(err).Tipo != shared.TipoServicioExterno {
			t.Fatalf("esperado TipoServicioExterno sin token, obtuvo %v", err)
		}
	})
}
