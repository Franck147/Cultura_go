package postgres

import (
	"errors"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"

	"culturafit/backend/internal/domain/shared"
)

// Traducir convierte errores de pgx y del motor (SQLSTATE) en errores de
// dominio. Los códigos CFxxx son los que levantan triggers y funciones fn_*.
func Traducir(err error) error {
	if err == nil {
		return nil
	}
	if errors.Is(err, pgx.ErrNoRows) {
		return &shared.Error{Tipo: shared.TipoNoEncontrado, Codigo: shared.CodigoNoEncontrado, Mensaje: "recurso no encontrado", Causa: err}
	}

	var pg *pgconn.PgError
	if !errors.As(err, &pg) {
		return err
	}

	e := &shared.Error{Mensaje: pg.Message, Causa: err}
	switch pg.Code {
	case "CF001":
		e.Tipo, e.Codigo = shared.TipoConflicto, shared.CodigoInmutable
	case "CF002":
		e.Tipo, e.Codigo = shared.TipoConflicto, shared.CodigoStockInsuficiente
	case "CF003":
		e.Tipo, e.Codigo = shared.TipoReglaNegocio, shared.CodigoSerieInvalida
	case "CF004":
		e.Tipo, e.Codigo = shared.TipoReglaNegocio, shared.CodigoReglaNegocio
	case "CF005":
		e.Tipo, e.Codigo = shared.TipoConflicto, shared.CodigoYaAplicado
	case "CF404":
		e.Tipo, e.Codigo = shared.TipoNoEncontrado, shared.CodigoNoEncontrado
	case "23505":
		e.Tipo, e.Codigo = shared.TipoConflicto, shared.CodigoDuplicado
		e.Mensaje = "ya existe un registro con esos datos (" + pg.ConstraintName + ")"
	case "23503":
		e.Tipo, e.Codigo = shared.TipoReglaNegocio, shared.CodigoReglaNegocio
		e.Mensaje = "referencia inexistente (" + pg.ConstraintName + ")"
	case "23514":
		e.Tipo, e.Codigo = shared.TipoValidacion, shared.CodigoValidacion
		switch pg.ConstraintName {
		case "proveedores_check":
			e.Mensaje = "el número de documento del proveedor no es válido (verifica DNI de 8 dígitos o RUC válido de 11 dígitos)"
		case "clientes_check":
			e.Mensaje = "el número de documento del cliente no es válido (verifica DNI de 8 dígitos o RUC válido de 11 dígitos)"
		case "empresas_ruc_check":
			e.Mensaje = "el RUC de la empresa no es válido"
		default:
			e.Mensaje = "los datos ingresados no cumplen las reglas de validación"
		}
	case "23502", "22P02", "22003":
		e.Tipo, e.Codigo = shared.TipoValidacion, shared.CodigoValidacion
		e.Mensaje = "datos inválidos o incompletos"
	case "40001", "40P01":
		e.Tipo, e.Codigo = shared.TipoConflicto, "REINTENTAR"
		e.Mensaje = "conflicto de concurrencia, reintente la operación"
	default:
		e.Tipo, e.Codigo, e.Mensaje = shared.TipoInterno, shared.CodigoInterno, "error de base de datos"
	}
	return e
}
