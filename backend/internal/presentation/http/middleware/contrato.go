package middleware

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"

	"github.com/getkin/kin-openapi/openapi3"
	"github.com/getkin/kin-openapi/openapi3filter"
	"github.com/getkin/kin-openapi/routers"
	"github.com/getkin/kin-openapi/routers/gorillamux"
	"github.com/gin-gonic/gin"

	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/presentation/http/respuesta"
)

const claveRuta = "openapi.ruta"

// El validador RFC 4122 de kin-openapi solo admite versiones 1-5; los IDs del
// sistema son UUIDv7 (RFC 9562), así que se acepta cualquier versión.
const formatoUUID = `^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$`

func init() {
	openapi3.DefineStringFormatValidator("uuid", openapi3.NewRegexpFormatValidator(formatoUUID))
	openapi3.DefineStringFormatValidator("email", openapi3.NewRegexpFormatValidator(openapi3.FormatOfStringForEmail))
}

// Contrato hace cumplir api/openapi.yaml en tiempo de ejecución: ubica la
// operación, valida parámetros y cuerpo antes del handler y deja la operación
// en el contexto (para x-permiso y seguridad). Si la operación existe en el
// contrato pero aún no tiene handler, NoRoute responde 501.
type Contrato struct {
	doc     *openapi3.T
	router  routers.Router
	prefijo string
}

func NuevoContrato(doc *openapi3.T, prefijo string) (*Contrato, error) {
	doc.Servers = nil
	r, err := gorillamux.NewRouter(doc)
	if err != nil {
		return nil, fmt.Errorf("contrato OpenAPI inválido: %w", err)
	}
	return &Contrato{doc: doc, router: r, prefijo: strings.TrimSuffix(prefijo, "/")}, nil
}

func (k *Contrato) Validar() gin.HandlerFunc {
	return func(c *gin.Context) {
		if !strings.HasPrefix(c.Request.URL.Path, k.prefijo+"/") {
			c.Next()
			return
		}

		req := c.Request.Clone(c.Request.Context())
		u := *c.Request.URL
		u.Path = strings.TrimPrefix(u.Path, k.prefijo)
		u.RawPath = ""
		req.URL = &url.URL{Path: u.Path, RawQuery: u.RawQuery}

		ruta, params, err := k.router.FindRoute(req)
		switch {
		case errors.Is(err, routers.ErrPathNotFound):
			c.Next()
			return
		case errors.Is(err, routers.ErrMethodNotAllowed):
			respuesta.Problem(c, http.StatusMethodNotAllowed, "METODO_NO_PERMITIDO", "Método no permitido",
				fmt.Sprintf("%s no está definido para %s", c.Request.Method, c.Request.URL.Path), nil)
			return
		case err != nil:
			respuesta.Error(c, err)
			return
		}

		var rawBody []byte
		esMultipart := strings.HasPrefix(strings.ToLower(c.GetHeader("Content-Type")), "multipart/form-data")
		if esMultipart && c.Request.Body != nil {
			b, err := io.ReadAll(io.LimitReader(c.Request.Body, 6<<20))
			if err != nil {
				respuesta.Error(c, shared.Validacion("No se pudo leer el archivo enviado"))
				return
			}
			rawBody = b
			req.Body = io.NopCloser(bytes.NewReader(rawBody))
		}

		entrada := &openapi3filter.RequestValidationInput{
			Request:    req,
			PathParams: params,
			Route:      ruta,
			Options: &openapi3filter.Options{
				MultiError:         true,
				AuthenticationFunc: openapi3filter.NoopAuthenticationFunc,
			},
		}
		if err := openapi3filter.ValidateRequest(c.Request.Context(), entrada); err != nil {
			respuesta.Error(c, shared.Validacion("La solicitud no cumple el contrato de la API", camposDe(err)...))
			return
		}
		if esMultipart {
			c.Request.Body = io.NopCloser(bytes.NewReader(rawBody))
		} else {
			c.Request.Body = req.Body
		}
		c.Set(claveRuta, ruta)
		c.Next()
	}
}

// NoRoute distingue "operación del contrato sin implementar" (501) de "ruta inexistente" (404).
func (k *Contrato) NoRoute() gin.HandlerFunc {
	return func(c *gin.Context) {
		if ruta, ok := RutaContrato(c); ok {
			respuesta.Error(c, shared.NoImplementado(fmt.Sprintf(
				"La operación %s está definida en el contrato pero aún no está implementada", OperationID(ruta))))
			return
		}
		respuesta.Problem(c, http.StatusNotFound, shared.CodigoNoEncontrado, "No encontrado",
			"La ruta "+c.Request.URL.Path+" no existe", nil)
	}
}

func RutaContrato(c *gin.Context) (*routers.Route, bool) {
	v, ok := c.Get(claveRuta)
	if !ok {
		return nil, false
	}
	r, ok := v.(*routers.Route)
	return r, ok
}

// OperationID devuelve el operationId tal como está en api/openapi.yaml
// (oapi-codegen capitaliza la primera letra en la copia embebida).
func OperationID(r *routers.Route) string {
	id := r.Operation.OperationID
	if id == "" {
		return id
	}
	return strings.ToLower(id[:1]) + id[1:]
}

// PermisoRequerido devuelve la extensión x-permiso de la operación ("" si no exige).
func PermisoRequerido(r *routers.Route) string {
	if r == nil || r.Operation == nil {
		return ""
	}
	if v, ok := r.Operation.Extensions["x-permiso"].(string); ok {
		return v
	}
	return ""
}

// RequiereAutenticacion es false solo si la operación declara `security: []`.
func RequiereAutenticacion(r *routers.Route) bool {
	if r == nil || r.Operation == nil {
		return true
	}
	if r.Operation.Security != nil {
		return len(*r.Operation.Security) > 0
	}
	return len(r.Spec.Security) > 0
}

func camposDe(err error) []shared.ErrorCampo {
	var multi openapi3.MultiError
	if !errors.As(err, &multi) {
		multi = openapi3.MultiError{err}
	}
	var campos []shared.ErrorCampo
	for _, e := range multi {
		campos = append(campos, camposDeSolicitud(e)...)
	}
	return campos
}

func camposDeSolicitud(err error) []shared.ErrorCampo {
	var reqErr *openapi3filter.RequestError
	if !errors.As(err, &reqErr) {
		return []shared.ErrorCampo{{Campo: "solicitud", Mensaje: err.Error()}}
	}
	base := "cuerpo"
	if reqErr.Parameter != nil {
		base = reqErr.Parameter.In + "." + reqErr.Parameter.Name
	}

	var internos openapi3.MultiError
	if !errors.As(reqErr.Err, &internos) {
		internos = openapi3.MultiError{reqErr.Err}
	}
	var campos []shared.ErrorCampo
	for _, e := range internos {
		var sch *openapi3.SchemaError
		if !errors.As(e, &sch) {
			mensaje := reqErr.Reason
			if mensaje == "" && e != nil {
				mensaje = e.Error()
			}
			campos = append(campos, shared.ErrorCampo{Campo: base, Mensaje: mensaje})
			continue
		}
		campo := base
		if ptr := sch.JSONPointer(); len(ptr) > 0 {
			campo = strings.Join(ptr, ".")
		}
		campos = append(campos, shared.ErrorCampo{Campo: campo, Mensaje: traducirRazonOpenAPI(razonMasProfunda(sch))})
	}
	return campos
}

func razonMasProfunda(sch *openapi3.SchemaError) string {
	for {
		var interno *openapi3.SchemaError
		if sch.Origin == nil || !errors.As(sch.Origin, &interno) {
			return sch.Reason
		}
		sch = interno
	}
}

func traducirRazonOpenAPI(s string) string {
	switch {
	case strings.HasPrefix(s, "property ") && strings.HasSuffix(s, " is missing"):
		prop := strings.TrimSuffix(strings.TrimPrefix(s, "property \""), "\" is missing")
		return "El campo '" + prop + "' es obligatorio"
	case strings.HasPrefix(s, "minimum string length is "):
		return "Longitud mínima requerida: " + strings.TrimPrefix(s, "minimum string length is ") + " caracteres"
	case strings.HasPrefix(s, "maximum string length is "):
		return "Longitud máxima permitida: " + strings.TrimPrefix(s, "maximum string length is ") + " caracteres"
	case strings.HasPrefix(s, "minimum number of items is "):
		return "Cantidad mínima de elementos: " + strings.TrimPrefix(s, "minimum number of items is ")
	case strings.HasPrefix(s, "maximum number of items is "):
		return "Cantidad máxima de elementos: " + strings.TrimPrefix(s, "maximum number of items is ")
	case strings.HasPrefix(s, "number must be at least "):
		return "El valor mínimo es " + strings.TrimPrefix(s, "number must be at least ")
	case strings.HasPrefix(s, "number must be most "):
		return "El valor máximo es " + strings.TrimPrefix(s, "number must be most ")
	case strings.Contains(s, "value is not one of the allowed values"):
		return "El valor no está entre las opciones permitidas"
	case strings.HasPrefix(s, "string doesn't match the format "):
		return "El formato del texto es inválido (" + strings.Trim(strings.TrimPrefix(s, "string doesn't match the format "), `"`) + ")"
	case strings.HasPrefix(s, "string doesn't match the regular expression "):
		return "El formato del valor no es válido"
	case strings.Contains(s, "value must be "):
		return "Tipo de dato inválido (" + strings.TrimPrefix(s, "value must be ") + ")"
	case strings.HasPrefix(s, "parameter ") && strings.Contains(s, "is required"):
		return "El parámetro requerido falta en la solicitud"
	case strings.Contains(s, "property \"") && strings.Contains(s, "is unsupported"):
		return "Se envió un campo no permitido"
	case strings.Contains(s, "header is required"):
		return "Falta una cabecera obligatoria en la solicitud"
	default:
		return s
	}
}
