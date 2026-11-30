package consultadoc

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/clientes"
	"culturafit/backend/internal/domain/shared"
)

const urlDecolectaDefecto = "https://api.decolecta.com/v1/reniec/dni"

// ProveedorEmpresaFunc lee la integración CONSULTA_DNI de la empresa: token,
// endpoint y proveedor (DECOLECTA o APISPERU; vacío = deducir de la URL).
type ProveedorEmpresaFunc func(ctx context.Context, empresaID shared.ID) (token, endpoint, proveedor string, ok bool, err error)

// Decolecta consulta el DNI en RENIEC a través de Decolecta o de apisperu.
type Decolecta struct {
	URLBase          string
	Token            string
	Proveedor        string // por defecto (variable DNI_API_PROVEEDOR); vacío = deducir de la URL
	Cliente          *http.Client
	ProveedorEmpresa ProveedorEmpresaFunc
}

var _ clientes.Consultor = (*Decolecta)(nil)

func NuevoDecolecta(urlBase, token string, proveedor ProveedorEmpresaFunc) *Decolecta {
	return NuevoConsultorDocumentos(urlBase, token, "", proveedor)
}

// NuevoConsultorDocumentos crea el consultor con un proveedor por defecto.
func NuevoConsultorDocumentos(urlBase, token, proveedorDefecto string, proveedor ProveedorEmpresaFunc) *Decolecta {
	if strings.TrimSpace(urlBase) == "" && proveedorDe(proveedorDefecto, "") == ProveedorApisperu {
		urlBase = urlApisperuDefecto
	}
	if strings.TrimSpace(urlBase) == "" {
		urlBase = urlDecolectaDefecto
	}
	return &Decolecta{
		URLBase:          strings.TrimRight(urlBase, "/"),
		Token:            strings.TrimSpace(token),
		Proveedor:        proveedorDefecto,
		Cliente:          &http.Client{Timeout: 8 * time.Second},
		ProveedorEmpresa: proveedor,
	}
}

func (d *Decolecta) Consultar(ctx context.Context, tipo, numero string) (clientes.ConsultaDocumento, []byte, error) {
	if tipo != "DNI" {
		return clientes.ConsultaDocumento{}, nil, shared.Validacion("Solo se admite consulta de DNI",
			shared.ErrorCampo{Campo: "tipo", Mensaje: "debe ser DNI"})
	}

	token, endpoint, proveedor := d.Token, d.URLBase, d.Proveedor
	if d.ProveedorEmpresa != nil {
		if actor, ok := application.ActorDesde(ctx); ok && actor.EmpresaID != (shared.ID{}) {
			t, u, p, encontrado, err := d.ProveedorEmpresa(ctx, actor.EmpresaID)
			if err != nil {
				return clientes.ConsultaDocumento{}, nil, err
			}
			if encontrado && strings.TrimSpace(t) != "" {
				token = strings.TrimSpace(t)
				proveedor = p
				endpoint = strings.TrimRight(strings.TrimSpace(u), "/")
				if endpoint == "" && proveedorDe(p, "") != ProveedorApisperu {
					endpoint = urlDecolectaDefecto
				}
			}
		}
	}
	if token == "" {
		return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("La consulta de DNI no está configurada: agrega el token en Configuración → Integraciones")
	}
	if proveedorDe(proveedor, endpoint) == ProveedorApisperu {
		return d.consultarApisperu(ctx, endpoint, token, numero)
	}

	u, err := url.Parse(endpoint)
	if err != nil {
		return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("URL de consulta DNI inválida")
	}
	q := u.Query()
	q.Set("numero", numero)
	u.RawQuery = q.Encode()

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, u.String(), nil)
	if err != nil {
		return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("No se pudo preparar la consulta DNI")
	}
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Accept", "application/json")

	resp, err := d.cliente().Do(req)
	if err != nil {
		return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("Error de conexión al consultar RENIEC")
	}
	defer resp.Body.Close()

	crudo, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("Error leyendo respuesta de RENIEC")
	}

	if resp.StatusCode == http.StatusNotFound || resp.StatusCode == http.StatusUnprocessableEntity {
		return clientes.ConsultaDocumento{}, nil, shared.NoEncontrado("DNI no encontrado en RENIEC")
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("El proveedor RENIEC respondió con error")
	}

	c, ok := parsearDecolecta(numero, crudo)
	if !ok {
		return clientes.ConsultaDocumento{}, nil, shared.ServicioExterno("Respuesta inesperada del proveedor RENIEC")
	}
	return c, crudo, nil
}

type payloadDecolecta struct {
	Data            *payloadDecolecta `json:"data"`
	Nombres         string            `json:"nombres"`
	FirstName       string            `json:"first_name"`
	ApellidoPaterno string            `json:"apellidoPaterno"`
	FirstLastName   string            `json:"first_last_name"`
	ApellidoMaterno string            `json:"apellidoMaterno"`
	SecondLastName  string            `json:"second_last_name"`
	NombreCompleto  string            `json:"nombreCompleto"`
	FullName        string            `json:"full_name"`
	Direccion       string            `json:"direccion"`
	Ubigeo          string            `json:"ubigeo"`
}

func parsearDecolecta(numero string, crudo []byte) (clientes.ConsultaDocumento, bool) {
	var p payloadDecolecta
	if err := json.Unmarshal(crudo, &p); err != nil {
		return clientes.ConsultaDocumento{}, false
	}
	if p.Data != nil {
		p = *p.Data
	}
	nombres := primeroNoVacio(p.Nombres, p.FirstName)
	paterno := primeroNoVacio(p.ApellidoPaterno, p.FirstLastName)
	materno := primeroNoVacio(p.ApellidoMaterno, p.SecondLastName)
	completo := primeroNoVacio(p.NombreCompleto, p.FullName)
	if completo == "" {
		partes := make([]string, 0, 3)
		for _, s := range []string{paterno, materno, nombres} {
			if strings.TrimSpace(s) != "" {
				partes = append(partes, strings.TrimSpace(s))
			}
		}
		completo = strings.Join(partes, " ")
	}
	if strings.TrimSpace(completo) == "" {
		return clientes.ConsultaDocumento{}, false
	}
	return clientes.ConsultaDocumento{
		Tipo:              "DNI",
		Numero:            numero,
		NombreRazonSocial: strings.TrimSpace(completo),
		Nombres:           strings.TrimSpace(nombres),
		ApellidoPaterno:   strings.TrimSpace(paterno),
		ApellidoMaterno:   strings.TrimSpace(materno),
		Direccion:         strings.TrimSpace(p.Direccion),
		Ubigeo:            strings.TrimSpace(p.Ubigeo),
		Fuente:            "RENIEC",
		Proveedor:         "decolecta",
	}, true
}

func (d *Decolecta) cliente() *http.Client {
	if d.Cliente != nil {
		return d.Cliente
	}
	return &http.Client{Timeout: 8 * time.Second}
}

func primeroNoVacio(vs ...string) string {
	for _, v := range vs {
		if strings.TrimSpace(v) != "" {
			return v
		}
	}
	return ""
}
