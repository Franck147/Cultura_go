package handlers

import (
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	openapi_types "github.com/oapi-codegen/runtime/types"
	"github.com/shopspring/decimal"

	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

// leer decodifica el cuerpo JSON (ya validado por el contrato) en v.
func leer(c *gin.Context, v any) bool {
	if err := c.ShouldBindJSON(v); err != nil {
		respuesta.Error(c, shared.Validacion("Cuerpo JSON inválido", shared.ErrorCampo{Campo: "cuerpo", Mensaje: err.Error()}))
		return false
	}
	return true
}

func paramID(c *gin.Context, nombre string) (shared.ID, bool) {
	id, err := uuid.Parse(c.Param(nombre))
	if err != nil {
		respuesta.Error(c, shared.Validacion("Identificador inválido", shared.ErrorCampo{Campo: "path." + nombre, Mensaje: "debe ser un UUID"}))
		return id, false
	}
	return id, true
}

func queryEntero(c *gin.Context, nombre string, defecto int) int {
	if v, err := strconv.Atoi(c.Query(nombre)); err == nil {
		return v
	}
	return defecto
}

func opcional(s string) *string {
	if s == "" {
		return nil
	}
	return &s
}

func texto(p *string) string {
	if p == nil {
		return ""
	}
	return *p
}

func siguiente(cursor string) *string { return opcional(cursor) }

// lista evita serializar slices nil como `null` donde el contrato exige arrays.
func lista[T any](s []T) []T {
	if s == nil {
		return []T{}
	}
	return s
}

// nuevo y agregar permiten llenar los structs anónimos que genera oapi-codegen
// para objetos en línea del contrato (p. ej. Venta.cliente, Devolucion.lineas).
func nuevo[T any](p **T) *T {
	*p = new(T)
	return *p
}

func agregar[T any](s *[]T) *T {
	var cero T
	*s = append(*s, cero)
	return &(*s)[len(*s)-1]
}

func mapear[A, B any](xs []A, f func(A) B) []B {
	r := make([]B, len(xs))
	for i, x := range xs {
		r[i] = f(x)
	}
	return r
}

// ---------------------------------------------------------------- Conversión de entrada

// conv acumula errores de conversión (el contrato ya valida los patrones, así
// que en la práctica no ocurren) para responder un único 400.
type conv struct{ errs []shared.ErrorCampo }

func (k *conv) dec(campo, s string) shared.Decimal {
	d, err := decimal.NewFromString(s)
	if err != nil {
		k.errs = append(k.errs, shared.ErrorCampo{Campo: campo, Mensaje: "número decimal inválido"})
	}
	return d
}

func (k *conv) decP(campo string, s *string) *shared.Decimal {
	if s == nil {
		return nil
	}
	d := k.dec(campo, *s)
	return &d
}

func (k *conv) fallo(c *gin.Context) bool {
	if len(k.errs) == 0 {
		return false
	}
	respuesta.Error(c, shared.Validacion("Valores numéricos inválidos", k.errs...))
	return true
}

func fechaP(f *openapi_types.Date) *time.Time {
	if f == nil {
		return nil
	}
	t := f.Time
	return &t
}

// queryFecha lee `YYYY-MM-DD` (validado por el contrato).
func queryFecha(c *gin.Context, nombre string) *time.Time {
	v := c.Query(nombre)
	if v == "" {
		return nil
	}
	t, err := time.Parse(time.DateOnly, v)
	if err != nil {
		return nil
	}
	return &t
}

func queryBool(c *gin.Context, nombre string) *bool {
	v, ok := c.GetQuery(nombre)
	if !ok {
		return nil
	}
	b, err := strconv.ParseBool(v)
	if err != nil {
		return nil
	}
	return &b
}

func queryID(c *gin.Context, nombre string) *shared.ID {
	id, err := uuid.Parse(c.Query(nombre))
	if err != nil {
		return nil
	}
	return &id
}

func queryTexto(c *gin.Context, nombre string) *string {
	v, ok := c.GetQuery(nombre)
	if !ok || v == "" {
		return nil
	}
	return &v
}

// ---------------------------------------------------------------- Formato de salida

func dinero(d shared.Decimal) string { return d.StringFixed(2) }

func dineroP(d *shared.Decimal) *string {
	if d == nil {
		return nil
	}
	s := dinero(*d)
	return &s
}

// cantidad: hasta 3 decimales, sin ceros sobrantes ("10", "1.5").
func cantidad(d shared.Decimal) string { return d.Round(3).String() }

func cantidadP(d *shared.Decimal) *string {
	if d == nil {
		return nil
	}
	s := cantidad(*d)
	return &s
}

func decimalTxt(d shared.Decimal) string { return d.Round(6).String() }

func decimalP(d *shared.Decimal) *string {
	if d == nil {
		return nil
	}
	s := decimalTxt(*d)
	return &s
}

func fechaOut(t time.Time) openapi_types.Date { return openapi_types.Date{Time: t} }

func fechaOutP(t *time.Time) *openapi_types.Date {
	if t == nil {
		return nil
	}
	f := fechaOut(*t)
	return &f
}

func refP(id *shared.ID, nombre string) *openapi.Referencia {
	if id == nil {
		return nil
	}
	return &openapi.Referencia{Id: *id, Nombre: nombre}
}

func entero(n int) *int { return &n }
