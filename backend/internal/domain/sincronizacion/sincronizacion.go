// Package sincronizacion modela la sincronización offline-first del POS: pull
// de cambios por versión con cursor seguro y push idempotente de operaciones
// locales (ver docs/sync-offline.md).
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

// Final indica si el estado es definitivo (no se vuelve a ejecutar al reenviar).
func (e EstadoOperacion) Final() bool { return e == Aplicada || e == Rechazada || e == Conflicto }

// Exitosa: la operación quedó aplicada (ahora o antes); sus dependientes pueden correr.
func (e EstadoOperacion) Exitosa() bool { return e == Aplicada || e == Duplicada }

// TablasPull son las tablas que el POS replica localmente (Drift), en orden de dependencias.
var TablasPull = []string{
	"empresa_configuracion", "sucursales", "cajas", "series", "metodos_pago", "sucursal_metodos_pago",
	"cuentas_cobro", "conceptos_caja", "roles", "rol_permisos", "empleados", "empleado_sucursales",
	"impresoras", "categorias", "marcas", "atributos", "atributo_valores", "skus", "productos",
	"producto_variantes", "variante_valores", "codigos_barra", "producto_imagenes", "combo_componentes",
	"variante_precios_sucursal", "clientes", "stock",
}

// VentanaSegura: el cursor solo avanza sobre filas cambiadas antes de
// ahora − VentanaSegura. Ninguna transacción dura más de 30 s, así que una fila
// aún invisible no puede tener una versión menor que otra de hace 2 minutos.
const VentanaSegura = 2 * time.Minute

// Fila es un cambio para el POS: una fila de TablasPull o una eliminación física.
type Fila struct {
	Tabla       string
	ID          shared.ID
	Version     int64
	Actualizada time.Time
	Datos       json.RawMessage // nil en eliminaciones
}

func (f Fila) Eliminada() bool { return f.Datos == nil }

// CortarPagina recibe hasta limite+1 filas ordenadas por versión y devuelve la
// página, el cursor seguro y si hay más. El cursor avanza solo sobre el prefijo
// de filas anteriores a `corte`; las recientes se entregan igual (el upsert del
// POS es idempotente) y se reenvían en el siguiente pull. Si el cursor no pudo
// avanzar, hayMas es false para que el POS no repita la misma página en bucle.
func CortarPagina(filas []Fila, limite int, cursor int64, corte time.Time) (pagina []Fila, nuevo int64, hayMas bool) {
	pagina = filas
	if len(filas) > limite {
		pagina = filas[:limite]
	}
	nuevo = cursor
	for _, f := range pagina {
		if !f.Actualizada.Before(corte) {
			break
		}
		nuevo = f.Version
	}
	return pagina, nuevo, len(filas) > limite && nuevo > cursor
}

// ClasificarError traduce el error de un caso de uso a estado de operación:
// errores transitorios (internos, reintentar, sesión) → OMITIDA para reintentar;
// "ya aplicado" (CF005) → DUPLICADA; otros conflictos de estado (stock,
// inmutable, duplicado) → CONFLICTO para revisión humana; el resto
// (validación, reglas, permisos) → RECHAZADA.
func ClasificarError(err error) EstadoOperacion {
	e := shared.Como(err)
	switch {
	case e.Tipo == shared.TipoInterno, e.Tipo == shared.TipoNoAutenticado, e.Codigo == "REINTENTAR",
		e.Tipo == shared.TipoServicioExterno:
		return Omitida
	case e.Codigo == shared.CodigoYaAplicado:
		return Duplicada // p. ej. el turno ya se cerró: la intención está cumplida
	case e.Tipo == shared.TipoConflicto:
		return Conflicto
	}
	return Rechazada
}

type Operacion struct {
	ID             shared.ID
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
	Error       error
}

type Lote struct {
	ID            shared.ID
	EmpresaID     shared.ID
	DispositivoID shared.ID
	UsuarioID     shared.ID
	Total         int
}

// Registro es lo que se guarda en sync_operaciones (solo estados finales).
type Registro struct {
	Operacion   Operacion
	LoteID      shared.ID
	EmpresaID   shared.ID
	Dispositivo shared.ID
	Entidad     string // VENTA, DEVOLUCION, MOVIMIENTO_CAJA, CLIENTE, JORNADA, TURNO_CAJA
	Accion      string // CREAR, ACTUALIZAR, ANULAR, CERRAR
	EntidadID   shared.ID
	Estado      EstadoOperacion
	Error       *shared.Error
}

type Repositorio interface {
	// Pull devuelve hasta `limite` filas con version_sync > cursor de TablasPull
	// y de sync_eliminaciones, ordenadas por versión (datos filtrados por sucursal).
	Pull(ctx context.Context, empresaID, sucursalID shared.ID, todasSucursales bool, cursor int64, limite int) ([]Fila, error)
	VersionActual(ctx context.Context) (int64, error)
	MarcarPull(ctx context.Context, dispositivoID shared.ID, cursor int64, en time.Time) error

	DispositivoDeEmpresa(ctx context.Context, empresaID, sucursalID, dispositivoID shared.ID) (bool, error)
	RegistrarLote(ctx context.Context, l Lote) error
	CerrarLote(ctx context.Context, loteID shared.ID, aplicadas, rechazadas int, en time.Time) error
	// Resultados previos de operaciones ya registradas (reenvíos), por id.
	Previas(ctx context.Context, empresaID shared.ID, ids []shared.ID) (map[shared.ID]Resultado, error)
	GuardarOperacion(ctx context.Context, r Registro) error
}
