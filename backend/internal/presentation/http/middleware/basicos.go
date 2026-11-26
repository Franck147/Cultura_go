// Package middleware contiene la cadena HTTP transversal: request-id,
// recuperación de pánicos, registro de accesos, CORS y validación del contrato.
package middleware

import (
	"fmt"
	"log/slog"
	"net/http"
	"runtime/debug"
	"slices"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"

	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/presentation/http/respuesta"
)

const cabeceraRequestID = "X-Request-Id"

func RequestID() gin.HandlerFunc {
	return func(c *gin.Context) {
		id := c.GetHeader(cabeceraRequestID)
		if _, err := uuid.Parse(id); err != nil {
			id = shared.NuevoID().String()
		}
		c.Set(respuesta.ClaveRequestID, id)
		c.Header(cabeceraRequestID, id)
		c.Next()
	}
}

func Recuperacion(log *slog.Logger) gin.HandlerFunc {
	return func(c *gin.Context) {
		defer func() {
			if r := recover(); r != nil {
				log.ErrorContext(c.Request.Context(), "pánico en handler",
					"panic", fmt.Sprint(r), "stack", string(debug.Stack()),
					respuesta.ClaveRequestID, c.GetString(respuesta.ClaveRequestID))
				respuesta.Problem(c, http.StatusInternalServerError, shared.CodigoInterno, "Error interno",
					"Ocurrió un error inesperado. Comparta el trace_id con soporte.", nil)
			}
		}()
		c.Next()
	}
}

func Registro(log *slog.Logger) gin.HandlerFunc {
	return func(c *gin.Context) {
		inicio := time.Now()
		c.Next()
		status := c.Writer.Status()
		nivel := slog.LevelInfo
		switch {
		case status >= 500:
			nivel = slog.LevelError
		case status >= 400:
			nivel = slog.LevelWarn
		}
		log.Log(c.Request.Context(), nivel, "http",
			"metodo", c.Request.Method,
			"ruta", c.Request.URL.Path,
			"status", status,
			"ms", time.Since(inicio).Milliseconds(),
			"ip", c.ClientIP(),
			"bytes", c.Writer.Size(),
			respuesta.ClaveRequestID, c.GetString(respuesta.ClaveRequestID))
	}
}

// CORS para el panel web (Next.js). La app Flutter no lo necesita.
func CORS(origenes []string) gin.HandlerFunc {
	todos := slices.Contains(origenes, "*")
	return func(c *gin.Context) {
		origen := c.GetHeader("Origin")
		if origen != "" && (todos || slices.Contains(origenes, origen)) {
			h := c.Writer.Header()
			h.Set("Access-Control-Allow-Origin", origen)
			h.Add("Vary", "Origin")
			h.Set("Access-Control-Allow-Credentials", "true")
			h.Set("Access-Control-Expose-Headers", strings.Join([]string{cabeceraRequestID, "Content-Disposition"}, ", "))
			if c.Request.Method == http.MethodOptions {
				h.Set("Access-Control-Allow-Methods", "GET, POST, PATCH, PUT, DELETE, OPTIONS")
				h.Set("Access-Control-Allow-Headers", "Authorization, Content-Type, X-Sucursal-Id, X-Request-Id")
				h.Set("Access-Control-Max-Age", "600")
				c.AbortWithStatus(http.StatusNoContent)
				return
			}
		}
		c.Next()
	}
}
