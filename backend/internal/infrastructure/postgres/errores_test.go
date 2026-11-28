package postgres

import (
	"errors"
	"testing"

	"github.com/jackc/pgx/v5/pgconn"

	"culturafit/backend/internal/domain/shared"
)

func TestTraducirCheckViolation(t *testing.T) {
	casos := []struct {
		constraint string
		esperado   string
	}{
		{
			constraint: "proveedores_check",
			esperado:   "el número de documento del proveedor no es válido (verifica DNI de 8 dígitos o RUC válido de 11 dígitos)",
		},
		{
			constraint: "clientes_check",
			esperado:   "el número de documento del cliente no es válido (verifica DNI de 8 dígitos o RUC válido de 11 dígitos)",
		},
		{
			constraint: "empresas_ruc_check",
			esperado:   "el RUC de la empresa no es válido",
		},
		{
			constraint: "otro_check",
			esperado:   "los datos ingresados no cumplen las reglas de validación",
		},
	}

	for _, tc := range casos {
		err := Traducir(&pgconn.PgError{
			Code:           "23514",
			ConstraintName: tc.constraint,
			Message:        `new row for relation "x" violates check constraint "` + tc.constraint + `"`,
		})
		var se *shared.Error
		if !errors.As(err, &se) {
			t.Fatalf("se esperaba *shared.Error, obtenido %T", err)
		}
		if se.Tipo != shared.TipoValidacion || se.Codigo != shared.CodigoValidacion {
			t.Errorf("constraint %s: tipo/codigo = %v/%s", tc.constraint, se.Tipo, se.Codigo)
		}
		if se.Mensaje != tc.esperado {
			t.Errorf("constraint %s: mensaje = %q, esperaba %q", tc.constraint, se.Mensaje, tc.esperado)
		}
	}
}
