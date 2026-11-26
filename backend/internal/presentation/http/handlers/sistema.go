// Package handlers traduce HTTP <-> casos de uso. No contiene reglas de negocio:
// valida con el contrato (middleware), mapea DTOs generados a comandos y
// responde con los modelos de api/openapi.yaml.
package handlers

import (
	"context"
	"net/http"
	"time"

	"github.com/gin-gonic/gin"

	"culturafit/backend/internal/presentation/http/openapi"
)

// Verificador lo cumple *pgxpool.Pool; la presentación no conoce la infraestructura.
type Verificador interface {
	Ping(ctx context.Context) error
}

type Sistema struct {
	BD      Verificador
	Version string
}

func (h Sistema) Health(c *gin.Context) {
	ctx, cancel := context.WithTimeout(c.Request.Context(), 2*time.Second)
	defer cancel()

	r := openapi.Health{
		Status:       openapi.HealthStatusOk,
		BaseDatos:    openapi.HealthBaseDatosOk,
		Version:      h.Version,
		HoraServidor: time.Now().UTC(),
	}
	status := http.StatusOK
	if err := h.BD.Ping(ctx); err != nil {
		r.Status, r.BaseDatos, status = openapi.HealthStatusDegradado, openapi.HealthBaseDatosError, http.StatusServiceUnavailable
	}
	c.JSON(status, r)
}
