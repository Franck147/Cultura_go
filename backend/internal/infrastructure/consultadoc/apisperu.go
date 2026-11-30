package consultadoc

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/url"
	"strings"

	"culturafit/backend/internal/domain/clientes"
	"culturafit/backend/internal/domain/shared"
)

// URL base de apisperu (dniruc.apisperu.com). El DNI se consulta en
// {base}/dni/{numero}?token=… y el RUC en {base}/ruc/{numero}?token=…
const urlApisperuDefecto = "https://dniruc.apisperu.com/api/v1"

const (
	ProveedorDecolecta = "DECOLECTA"
	ProveedorApisperu  = "APISPERU"
)

// proveedorDe resuelve el proveedor configurado; si no se indicó, lo deduce de la URL.
func proveedorDe(proveedor, endpoint string) string {
	p := strings.ToUpper(strings.TrimSpace(proveedor))
	if p == ProveedorApisperu || p == ProveedorDecolecta {
		return p
	}
	if strings.Contains(strings.ToLower(endpoint), "apisperu") {
		return ProveedorApisperu
	}
	return ProveedorDecolecta
}

// baseApisperu admite la URL base o la de un recurso (…/api/v1/dni) y devuelve la base.
// Sin URL, o con la de Decolecta que viene por defecto, usa la de apisperu.
func baseApisperu(endpoint string) string {
	e := strings.TrimRight(strings.TrimSpace(endpoint), "/")
	if e == "" || strings.Contains(strings.ToLower(e), "decolecta") {
		return urlApisperuDefecto
	}
	if i := strings.Index(e, "?"); i >= 0 {
		e = strings.TrimRight(e[:i], "/")
	}
	for _, sufijo := range []string{"/dni", "/ruc"} {
		e = strings.TrimSuffix(e, sufijo)
	}
	return e
}

type payloadApisperu struct {
	Success         *bool  `json:"success"`
	Message         string `json:"message"`
	Dni             string `json:"dni"`
	Nombres         string `json:"nombres"`
	ApellidoPaterno string `json:"apellidoPaterno"`
	ApellidoMaterno string `json:"apellidoMaterno"`
}

func (d *Decolecta) consultarApisperu(ctx context.Context, endpoint, token, numero string) (clientes.ConsultaDocumento, []byte, error) {
	return d.consultarApisperuBase(ctx, baseApisperu(endpoint), token, numero)
}

func (d *Decolecta) consultarApisperuBase(ctx context.Context, base, token, numero string) (clientes.ConsultaDocumento, []byte, error) {
	u, err := url.Parse(base + "/dni/" + url.PathEscape(numero))
	if err != nil {
		return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("URL de consulta DNI inválida")
	}
	q := u.Query()
	q.Set("token", token)
	u.RawQuery = q.Encode()

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, u.String(), nil)
	if err != nil {
		return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("No se pudo preparar la consulta DNI")
	}
	req.Header.Set("Accept", "application/json")
	resp, err := d.cliente().Do(req)
	if err != nil {
		// No se incluye el error original: lleva la URL con el token
		return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("Error de conexión al consultar el DNI")
	}
	defer resp.Body.Close()
	crudo, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("Error leyendo la respuesta de la consulta DNI")
	}

	switch {
	case resp.StatusCode == http.StatusUnauthorized || resp.StatusCode == http.StatusForbidden:
		return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("El token de apisperu es inválido o venció: revísalo en Configuración → Integraciones")
	case resp.StatusCode == http.StatusNotFound || resp.StatusCode == http.StatusUnprocessableEntity:
		return clientes.ConsultaDocumento{}, nil, shared.NoEncontrado("DNI no encontrado en RENIEC")
	case resp.StatusCode < 200 || resp.StatusCode >= 300:
		return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("El servicio de consulta DNI respondió con error")
	}

	var p payloadApisperu
	if err := json.Unmarshal(crudo, &p); err != nil {
		return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("Respuesta inesperada del servicio de consulta DNI")
	}
	if p.Success != nil && !*p.Success {
		if strings.Contains(strings.ToLower(p.Message), "token") {
			return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("El token de apisperu es inválido o venció: revísalo en Configuración → Integraciones")
		}
		return clientes.ConsultaDocumento{}, nil, shared.NoEncontrado("DNI no encontrado en RENIEC")
	}
	nombres, paterno, materno := limpio(p.Nombres), limpio(p.ApellidoPaterno), limpio(p.ApellidoMaterno)
	partes := make([]string, 0, 3)
	for _, s := range []string{paterno, materno, nombres} {
		if s != "" {
			partes = append(partes, s)
		}
	}
	if len(partes) == 0 {
		return clientes.ConsultaDocumento{}, nil, shared.NoEncontrado("DNI no encontrado en RENIEC")
	}
	return clientes.ConsultaDocumento{
		Tipo:              "DNI",
		Numero:            numero,
		NombreRazonSocial: strings.Join(partes, " "),
		Nombres:           nombres,
		ApellidoPaterno:   paterno,
		ApellidoMaterno:   materno,
		Fuente:            "RENIEC",
		Proveedor:         "apisperu",
	}, crudo, nil
}

// limpio quita espacios sobrantes y deja el texto en mayúsculas, como en RENIEC.
func limpio(s string) string {
	return strings.ToUpper(strings.Join(strings.Fields(s), " "))
}
