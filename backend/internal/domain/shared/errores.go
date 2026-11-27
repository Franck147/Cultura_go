// Package shared contiene tipos de dominio transversales: identificadores,
// actor de la operación y errores de negocio. No depende de infraestructura.
package shared

import (
	"errors"
	"fmt"
)

type Tipo int

const (
	TipoInterno Tipo = iota
	TipoValidacion
	TipoNoAutenticado
	TipoSinPermiso
	TipoNoEncontrado
	TipoConflicto
	TipoReglaNegocio
	TipoDemasiadosIntentos
	TipoServicioExterno
	TipoNoImplementado
	TipoArchivoGrande
)

// Códigos estables expuestos al cliente (campo `code` del Problem JSON).
const (
	CodigoInmutable           = "CF001"
	CodigoStockInsuficiente   = "CF002"
	CodigoSerieInvalida       = "CF003"
	CodigoReglaNegocio        = "CF004"
	CodigoYaAplicado          = "CF005"
	CodigoNoEncontradoBD      = "CF404"
	CodigoValidacion          = "VALIDACION"
	CodigoArchivoGrande       = "ARCHIVO_MUY_GRANDE"
	CodigoNoAutenticado       = "NO_AUTENTICADO"
	CodigoTokenExpirado       = "TOKEN_EXPIRADO"
	CodigoSinPermiso          = "SIN_PERMISO"
	CodigoSucursalNoPermitida = "SUCURSAL_NO_PERMITIDA"
	CodigoNoEncontrado        = "NO_ENCONTRADO"
	CodigoDuplicado           = "DUPLICADO"
	CodigoTotalNoCuadra       = "TOTAL_NO_CUADRA"
	CodigoCajaCerrada         = "CAJA_CERRADA"
	CodigoNoImplementado      = "NO_IMPLEMENTADO"
	CodigoServicioExterno     = "SERVICIO_EXTERNO"
	CodigoInterno             = "ERROR_INTERNO"
)

// Error es el error de dominio que atraviesa las capas; la presentación lo
// traduce a HTTP según su Tipo y expone Codigo/Mensaje al cliente.
type Error struct {
	Tipo    Tipo
	Codigo  string
	Mensaje string
	Campos  []ErrorCampo
	Causa   error
}

type ErrorCampo struct {
	Campo   string
	Mensaje string
}

func (e *Error) Error() string {
	if e.Causa != nil {
		return fmt.Sprintf("%s: %s: %v", e.Codigo, e.Mensaje, e.Causa)
	}
	return e.Codigo + ": " + e.Mensaje
}

func (e *Error) Unwrap() error { return e.Causa }

// Is permite errors.Is(err, shared.ErrNoEncontrado) comparando por código.
func (e *Error) Is(objetivo error) bool {
	var otro *Error
	return errors.As(objetivo, &otro) && otro.Codigo == e.Codigo
}

func nuevo(t Tipo, codigo, mensaje string) *Error {
	return &Error{Tipo: t, Codigo: codigo, Mensaje: mensaje}
}

func NoEncontrado(mensaje string) *Error { return nuevo(TipoNoEncontrado, CodigoNoEncontrado, mensaje) }
func Conflicto(codigo, mensaje string) *Error {
	return nuevo(TipoConflicto, codigo, mensaje)
}
func ReglaNegocio(codigo, mensaje string) *Error {
	return nuevo(TipoReglaNegocio, codigo, mensaje)
}
func Validacion(mensaje string, campos ...ErrorCampo) *Error {
	e := nuevo(TipoValidacion, CodigoValidacion, mensaje)
	e.Campos = campos
	return e
}
func NoAutenticado(codigo, mensaje string) *Error {
	return nuevo(TipoNoAutenticado, codigo, mensaje)
}
func SinPermiso(codigo, mensaje string) *Error { return nuevo(TipoSinPermiso, codigo, mensaje) }
func ServicioExterno(mensaje string) *Error {
	return nuevo(TipoServicioExterno, CodigoServicioExterno, mensaje)
}
func NoImplementado(mensaje string) *Error {
	return nuevo(TipoNoImplementado, CodigoNoImplementado, mensaje)
}
func ArchivoMuyGrande(mensaje string) *Error {
	return nuevo(TipoArchivoGrande, CodigoArchivoGrande, mensaje)
}

// Centinelas para comparar con errors.Is.
var (
	ErrNoEncontrado      = NoEncontrado("recurso no encontrado")
	ErrStockInsuficiente = Conflicto(CodigoStockInsuficiente, "stock insuficiente")
	ErrInmutable         = Conflicto(CodigoInmutable, "registro inmutable")
	ErrYaAplicado        = Conflicto(CodigoYaAplicado, "operación ya aplicada")
	ErrDuplicado         = Conflicto(CodigoDuplicado, "registro duplicado")
)

// Como devuelve el *Error contenido en err, o un error interno que lo envuelve.
func Como(err error) *Error {
	var e *Error
	if errors.As(err, &e) {
		return e
	}
	return &Error{Tipo: TipoInterno, Codigo: CodigoInterno, Mensaje: "error interno", Causa: err}
}
