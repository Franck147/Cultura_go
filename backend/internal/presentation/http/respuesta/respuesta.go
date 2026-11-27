// Package respuesta escribe respuestas JSON y errores Problem Details (RFC 9457)
// a partir de errores de dominio.
package respuesta

import (
	"log/slog"
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"

	"culturafit/backend/internal/domain/shared"
)

const (
	ClaveRequestID = "request_id"
	TipoProblema   = "application/problem+json"
)

type CampoProblema struct {
	Campo   string `json:"campo"`
	Mensaje string `json:"mensaje"`
}

// Problema sigue el esquema Problem de api/openapi.yaml.
type Problema struct {
	Type     string          `json:"type"`
	Title    string          `json:"title"`
	Status   int             `json:"status"`
	Code     string          `json:"code"`
	Detail   string          `json:"detail,omitempty"`
	Instance string          `json:"instance,omitempty"`
	TraceID  string          `json:"trace_id,omitempty"`
	Errors   []CampoProblema `json:"errors,omitempty"`
}

var estados = map[shared.Tipo]struct {
	status int
	titulo string
}{
	shared.TipoValidacion:         {http.StatusBadRequest, "Solicitud inválida"},
	shared.TipoNoAutenticado:      {http.StatusUnauthorized, "No autenticado"},
	shared.TipoSinPermiso:         {http.StatusForbidden, "Sin permiso"},
	shared.TipoNoEncontrado:       {http.StatusNotFound, "No encontrado"},
	shared.TipoConflicto:          {http.StatusConflict, "Conflicto"},
	shared.TipoReglaNegocio:       {http.StatusUnprocessableEntity, "Regla de negocio incumplida"},
	shared.TipoDemasiadosIntentos: {http.StatusTooManyRequests, "Demasiados intentos"},
	shared.TipoServicioExterno:    {http.StatusServiceUnavailable, "Servicio externo no disponible"},
	shared.TipoNoImplementado:     {http.StatusNotImplemented, "No implementado"},
	shared.TipoArchivoGrande:      {http.StatusRequestEntityTooLarge, "Archivo demasiado grande"},
	shared.TipoInterno:            {http.StatusInternalServerError, "Error interno"},
}

// Error traduce cualquier error a Problem JSON. Los internos se registran con
// su causa y al cliente solo le llega un mensaje genérico con el trace_id.
func Error(c *gin.Context, err error) {
	e := shared.Como(err)
	est, ok := estados[e.Tipo]
	if !ok {
		est = estados[shared.TipoInterno]
	}
	detalle := e.Mensaje
	if e.Tipo == shared.TipoInterno {
		slog.ErrorContext(c.Request.Context(), "error interno",
			"error", err, "ruta", c.FullPath(), ClaveRequestID, c.GetString(ClaveRequestID))
		detalle = "Ocurrió un error inesperado. Comparta el trace_id con soporte."
	}
	campos := make([]CampoProblema, 0, len(e.Campos))
	for _, f := range e.Campos {
		campos = append(campos, CampoProblema{Campo: f.Campo, Mensaje: f.Mensaje})
	}
	Problem(c, est.status, e.Codigo, est.titulo, detalle, campos)
}

// Construir arma el Problem de un error sin escribirlo (p. ej. el resultado de
// cada operación de un lote de sincronización). Oculta el detalle de los internos.
func Construir(err error, instancia, traceID string) Problema {
	e := shared.Como(err)
	est, ok := estados[e.Tipo]
	if !ok {
		est = estados[shared.TipoInterno]
	}
	detalle := e.Mensaje
	if e.Tipo == shared.TipoInterno {
		slog.Error("error interno en operación", "error", err, ClaveRequestID, traceID)
		detalle = "Ocurrió un error inesperado. Comparta el trace_id con soporte."
	}
	p := Problema{Type: "urn:culturafit:problema:" + strings.ToLower(e.Codigo), Title: est.titulo, Status: est.status,
		Code: e.Codigo, Detail: detalle, Instance: instancia, TraceID: traceID}
	for _, f := range e.Campos {
		p.Errors = append(p.Errors, CampoProblema{Campo: f.Campo, Mensaje: f.Mensaje})
	}
	return p
}

func Problem(c *gin.Context, status int, codigo, titulo, detalle string, campos []CampoProblema) {
	c.Header("Content-Type", TipoProblema)
	c.AbortWithStatusJSON(status, Problema{
		Type:     "urn:culturafit:problema:" + strings.ToLower(codigo),
		Title:    titulo,
		Status:   status,
		Code:     codigo,
		Detail:   detalle,
		Instance: c.Request.URL.Path,
		TraceID:  c.GetString(ClaveRequestID),
		Errors:   campos,
	})
}

func JSON(c *gin.Context, status int, cuerpo any) {
	c.JSON(status, cuerpo)
}
