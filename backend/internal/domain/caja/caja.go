// Package caja modela cajas registradoras, jornadas por sucursal, turnos por
// caja con su arqueo (ciego o declarado) y movimientos manuales de caja.
package caja

import (
	"context"
	"fmt"
	"time"

	"culturafit/backend/internal/domain/shared"
)

type TipoCierre string

const (
	CierreCiego     TipoCierre = "CIEGO"
	CierreDeclarado TipoCierre = "DECLARADO"
)

type TipoMovimiento string

const (
	Ingreso TipoMovimiento = "INGRESO"
	Egreso  TipoMovimiento = "EGRESO"
)

const tipoEfectivo = "EFECTIVO"

type Caja struct {
	ID           shared.ID
	EmpresaID    shared.ID
	SucursalID   shared.ID
	Codigo       string
	Nombre       string
	Activo       bool
	TurnoAbierto *Turno
}

type Jornada struct {
	ID             shared.ID
	EmpresaID      shared.ID
	SucursalID     shared.ID
	Sucursal       string
	FechaOperacion time.Time
	Estado         string
	MontoInicial   shared.Decimal
	AbiertaPorID   shared.ID
	AbiertaPor     string
	AbiertaEn      time.Time
	CerradaPorID   *shared.ID
	CerradaPor     string
	CerradaEn      *time.Time
	Duracion       time.Duration
	CantidadVentas int
	TotalVentas    shared.Decimal
	TotalIngresos  shared.Decimal
	TotalEgresos   shared.Decimal
	Observaciones  string
}

func (j Jornada) Abierta() bool { return j.CerradaEn == nil }

type Arqueo struct {
	MetodoPagoID shared.ID
	Metodo       string
	Esperado     shared.Decimal
	Declarado    shared.Decimal
	Diferencia   shared.Decimal
}

type Turno struct {
	ID            shared.ID
	EmpresaID     shared.ID
	SucursalID    shared.ID
	CajaID        shared.ID
	Caja          string
	JornadaID     *shared.ID
	DispositivoID *shared.ID
	MontoInicial  shared.Decimal
	AbiertoPorID  shared.ID
	AbiertoPor    string
	AbiertoEn     time.Time
	CerradoPorID  *shared.ID
	CerradoPor    string
	CerradoEn     *time.Time
	TipoCierre    TipoCierre
	MontoFinal    *shared.Decimal
	MontoEsperado *shared.Decimal
	Diferencia    *shared.Decimal
	Arqueos       []Arqueo
	Observaciones string
}

func (t Turno) Abierto() bool { return t.CerradoEn == nil }

// ParaVer aplica el cierre ciego: mientras el turno está abierto, quien no
// supervisa caja no ve el esperado (lo descubre al cerrar, con la diferencia).
func (t Turno) ParaVer(supervisa bool) Turno {
	if t.Abierto() && !supervisa {
		t.MontoEsperado, t.Diferencia = nil, nil
	}
	return t
}

type ResumenMetodo struct {
	MetodoPagoID shared.ID
	Metodo       string
	Tipo         string
	MontoInicial shared.Decimal
	Cobros       shared.Decimal
	Ingresos     shared.Decimal
	Egresos      shared.Decimal
	Esperado     shared.Decimal
}

// EsperadoEfectivo suma el esperado de los métodos en efectivo.
func EsperadoEfectivo(rs []ResumenMetodo) shared.Decimal {
	total := shared.Cero
	for _, r := range rs {
		if r.Tipo == tipoEfectivo {
			total = total.Add(r.Esperado)
		}
	}
	return total
}

// EsperadoDe devuelve el esperado de un método (0 si no tuvo movimientos).
func EsperadoDe(rs []ResumenMetodo, metodoID shared.ID) shared.Decimal {
	for _, r := range rs {
		if r.MetodoPagoID == metodoID {
			return r.Esperado
		}
	}
	return shared.Cero
}

// ValidarDeclarado: el efectivo es obligatorio; los métodos digitales omitidos
// se dan por conciliados (lo hace fn_cerrar_turno). Un monto declarado para un
// método sin movimientos en el turno no tendría dónde registrarse: se rechaza.
func ValidarDeclarado(rs []ResumenMetodo, declarado map[shared.ID]shared.Decimal) error {
	if len(declarado) == 0 {
		return shared.Validacion("Declare al menos el efectivo contado", shared.ErrorCampo{Campo: "declarado", Mensaje: "vacío"})
	}
	en := map[shared.ID]ResumenMetodo{}
	for _, r := range rs {
		en[r.MetodoPagoID] = r
	}
	for id, monto := range declarado {
		if monto.IsNegative() {
			return shared.Validacion("Monto declarado negativo", shared.ErrorCampo{Campo: "declarado.monto", Mensaje: "≥ 0"})
		}
		if _, ok := en[id]; !ok && !monto.IsZero() {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, fmt.Sprintf(
				"El método de pago %s no tuvo movimientos en el turno; no se puede declarar %s", id, monto.StringFixed(2)))
		}
	}
	for _, r := range rs {
		if _, ok := declarado[r.MetodoPagoID]; !ok && r.Tipo == tipoEfectivo {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "Debe declarar el efectivo contado ("+r.Metodo+")")
		}
	}
	return nil
}

type Concepto struct {
	ID        shared.ID
	Tipo      TipoMovimiento
	Codigo    string
	Nombre    string
	EsSistema bool
	Activo    bool
}

type Movimiento struct {
	ID              shared.ID
	EmpresaID       shared.ID
	SucursalID      shared.ID
	TurnoCajaID     *shared.ID
	JornadaID       *shared.ID
	Tipo            TipoMovimiento
	ConceptoID      shared.ID
	Concepto        string
	MetodoPagoID    shared.ID
	MetodoPago      string
	Monto           shared.Decimal
	Descripcion     string
	DocumentoRef    string
	CompraID        *shared.ID
	DevolucionID    *shared.ID
	VentaID         *shared.ID // ticket al que corresponde (descuento a cliente)
	VentaNumero     string
	UsuarioID       shared.ID
	Usuario         string
	DispositivoID   *shared.ID
	Estado          string
	Fecha           time.Time
	FechaNegocio    time.Time
	MotivoAnulacion string
}

// ConceptoDescuento es el concepto de sistema con el que se registra en Gastos
// el descuento dado a un cliente: la venta se cobra a precio de lista.
const ConceptoDescuento = "DESCUENTO_CLIENTE"

// VentaDescontable es lo que hace falta de un ticket para descontarle un monto.
type VentaDescontable struct {
	SucursalID shared.ID
	Numero     string
	Estado     string
	Total      shared.Decimal
	Descontado shared.Decimal // descuentos ya registrados (no anulados)
}

// ValidarDescuento: el descuento sale como egreso, se enlaza a un ticket
// vigente de la misma sucursal y, sumado a los anteriores, no supera su total.
func (m Movimiento) ValidarDescuento(c Concepto, v *VentaDescontable) error {
	esDescuento := c.Codigo == ConceptoDescuento
	switch {
	case !esDescuento && m.VentaID != nil:
		return shared.Validacion("Solo un descuento a cliente se enlaza a un ticket",
			shared.ErrorCampo{Campo: "venta_id", Mensaje: "use el concepto Descuento a cliente"})
	case !esDescuento:
		return nil
	case m.VentaID == nil || v == nil:
		return shared.Validacion("Indique el ticket del descuento", shared.ErrorCampo{Campo: "venta_id", Mensaje: "obligatorio"})
	case v.SucursalID != m.SucursalID:
		return shared.SinPermiso(shared.CodigoSucursalNoPermitida, "El ticket pertenece a otra sucursal")
	case v.Estado != "COMPLETADA":
		return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El ticket "+v.Numero+" no está vigente")
	}
	if disponible := v.Total.Sub(v.Descontado); m.Monto.GreaterThan(disponible) {
		return shared.ReglaNegocio(shared.CodigoReglaNegocio,
			"El descuento supera lo que queda del ticket "+v.Numero+" ("+disponible.StringFixed(2)+")")
	}
	return nil
}

// Validar comprueba el movimiento contra su concepto.
func (m Movimiento) Validar(c Concepto) error {
	if m.Tipo != Ingreso && m.Tipo != Egreso {
		return shared.Validacion("Tipo de movimiento inválido", shared.ErrorCampo{Campo: "tipo", Mensaje: "INGRESO o EGRESO"})
	}
	if !m.Monto.IsPositive() {
		return shared.Validacion("Monto inválido", shared.ErrorCampo{Campo: "monto", Mensaje: "debe ser mayor que cero"})
	}
	if !c.Activo {
		return shared.Validacion("Concepto inactivo", shared.ErrorCampo{Campo: "concepto_id", Mensaje: "inactivo"})
	}
	if c.Tipo != m.Tipo {
		return shared.Validacion("El concepto no corresponde al tipo de movimiento",
			shared.ErrorCampo{Campo: "concepto_id", Mensaje: "es de " + string(c.Tipo)})
	}
	return nil
}

// Anulable: solo movimientos manuales registrados de un turno aún abierto
// (los reembolsos de devoluciones y pagos de compras se revierten con su documento).
func (m Movimiento) Anulable(turnoAbierto bool) error {
	switch {
	case m.Estado != "REGISTRADO":
		return shared.Conflicto(shared.CodigoYaAplicado, "El movimiento ya está anulado")
	case m.DevolucionID != nil || m.CompraID != nil:
		return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El movimiento pertenece a una devolución o compra; revierta ese documento")
	case m.TurnoCajaID != nil && !turnoAbierto:
		return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El turno del movimiento ya fue cerrado y arqueado")
	}
	return nil
}

type Kpis struct {
	CajasTotales int
	AperturasHoy int
	EfectivoHoy  shared.Decimal
	EfectivoMes  shared.Decimal
}

type FiltroJornadas struct {
	EmpresaID, SucursalID shared.ID
	Desde, Hasta          *time.Time
	Limite                int
	Cursor                string
}

type FiltroTurnos struct {
	EmpresaID, SucursalID shared.ID
	CajaID                *shared.ID
	Estado                string
	Desde, Hasta          *time.Time
	Limite                int
	Cursor                string
}

type FiltroMovimientos struct {
	EmpresaID, SucursalID shared.ID
	TurnoID               *shared.ID
	VentaID               *shared.ID
	Tipo                  string
	Desde, Hasta          *time.Time
	Limite                int
	Cursor                string
}

type Repositorio interface {
	Cajas(ctx context.Context, empresaID, sucursalID shared.ID) ([]Caja, error)
	Caja(ctx context.Context, empresaID, id shared.ID) (Caja, error)
	CrearCaja(ctx context.Context, c Caja) error
	ActualizarCaja(ctx context.Context, c Caja) error
	Kpis(ctx context.Context, empresaID, sucursalID shared.ID, hoy time.Time) (Kpis, error)
	CajaDeDispositivo(ctx context.Context, dispositivoID shared.ID) (*shared.ID, error)

	Jornada(ctx context.Context, empresaID, id shared.ID) (Jornada, error)
	JornadaAbierta(ctx context.Context, sucursalID shared.ID) (Jornada, error)
	Jornadas(ctx context.Context, f FiltroJornadas) ([]Jornada, string, error)
	AbrirJornada(ctx context.Context, j Jornada) error
	CerrarJornada(ctx context.Context, id, usuarioID shared.ID, observaciones string) error

	Turno(ctx context.Context, empresaID, id shared.ID) (Turno, error)
	TurnoAbiertoDeCaja(ctx context.Context, cajaID shared.ID) (Turno, error)
	Turnos(ctx context.Context, f FiltroTurnos) ([]Turno, string, error)
	AbrirTurno(ctx context.Context, t Turno) error
	ResumenTurno(ctx context.Context, turnoID shared.ID) ([]ResumenMetodo, error)
	CerrarTurno(ctx context.Context, turnoID, usuarioID shared.ID, tipo TipoCierre, declarado map[shared.ID]shared.Decimal, conteo map[string]int, observaciones string) error

	Conceptos(ctx context.Context, empresaID shared.ID) ([]Concepto, error)
	Concepto(ctx context.Context, empresaID, id shared.ID) (Concepto, error)
	MetodoEfectivo(ctx context.Context, empresaID shared.ID) (shared.ID, error)
	Movimiento(ctx context.Context, empresaID, id shared.ID) (Movimiento, error)
	Movimientos(ctx context.Context, f FiltroMovimientos) ([]Movimiento, string, error)
	RegistrarMovimiento(ctx context.Context, m Movimiento) error
	AnularMovimiento(ctx context.Context, id, usuarioID shared.ID, motivo string) error
	// VentaDescontable bloquea el ticket (FOR UPDATE) para que dos descuentos
	// simultáneos no superen juntos su total.
	VentaDescontable(ctx context.Context, empresaID, ventaID shared.ID) (VentaDescontable, error)
}
