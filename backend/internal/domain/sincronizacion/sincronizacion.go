// Package sincronizacion modela la sincronización offline-first del POS: pull de cambios
// por versión y push idempotente de operaciones locales.
package sincronizacion

import (
	"context"
	"encoding/json"
	"time"

	"culturafit/backend/internal/domain/shared"
)

type EstadoOperacion string

const (
	Aplicada  EstadoOperacion = "APLICADA"
	Duplicada EstadoOperacion = "DUPLICADA"
	Rechazada EstadoOperacion = "RECHAZADA"
	Conflicto EstadoOperacion = "CONFLICTO"
	Omitida   EstadoOperacion = "OMITIDA"
)

// TablasPull son las tablas que el POS replica localmente (Drift), en orden de dependencias.
var TablasPull = []string{
	"empresa_configuracion", "sucursales", "cajas", "series", "metodos_pago", "sucursal_metodos_pago",
	"cuentas_cobro", "conceptos_caja", "roles", "rol_permisos", "empleados", "empleado_sucursales",
	"impresoras", "categorias", "marcas", "atributos", "atributo_valores", "skus", "productos",
	"producto_variantes", "variante_valores", "codigos_barra", "producto_imagenes", "combo_componentes",
	"variante_precios_sucursal", "clientes", "stock",
}

type Operacion struct {
	ID             shared.ID
	LoteID         shared.ID
	DispositivoID  shared.ID
	SecuenciaLocal int64
	Tipo           string
	CreadoEn       time.Time
	DependeDe      []shared.ID
	Datos          json.RawMessage
}

type Resultado struct {
	OperacionID shared.ID
	Tipo        string
	Estado      EstadoOperacion
	EntidadID   *shared.ID
	Error       *shared.Error
}

type Eliminacion struct {
	Tabla string
	ID    shared.ID
}

type Cambios struct {
	Cursor     int64
	HayMas     bool
	Filas      map[string][]json.RawMessage
	Eliminadas []Eliminacion
}

type Repositorio interface {
	// Pull devuelve filas con version_sync > cursor hasta un punto seguro
	// (sin transacciones en vuelo con versiones menores).
	Pull(ctx context.Context, empresaID, sucursalID shared.ID, cursor int64, limite int) (Cambios, error)
	VersionActual(ctx context.Context) (int64, error)
	// RegistrarOperacion inserta la operación; si ya existía devuelve su resultado previo.
	RegistrarOperacion(ctx context.Context, op Operacion) (previo *Resultado, err error)
	GuardarResultado(ctx context.Context, r Resultado) error
}
