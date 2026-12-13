// Package caja implementa los casos de uso de cajas registradoras, jornadas
// por sucursal, turnos con arqueo (cierre ciego) y movimientos manuales.
package caja

import (
	"context"
	"time"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/application/contexto"
	domain "culturafit/backend/internal/domain/caja"
	"culturafit/backend/internal/domain/shared"
)

const (
	// PermisoSupervisar: quien cierra la jornada supervisa la caja y puede ver
	// el esperado de un turno abierto (el cajero no: cierre ciego).
	PermisoSupervisar = "jornadas.cerrar"
	permisoEgreso     = "caja.egreso"
	// permisoFinanzas: sin él (cajero) solo se informa el efectivo del día.
	permisoFinanzas = "reportes.financieros"
)

// otraCajaActiva devuelve la primera caja activa de la sucursal distinta de
// excluir. Regla: una sucursal opera con una sola caja para que el efectivo
// del día no se reparta entre turnos paralelos y se descuadre.
func (s *Servicio) otraCajaActiva(ctx context.Context, a shared.Actor, excluir shared.ID) (*domain.Caja, error) {
	cs, err := s.d.Caja.Cajas(ctx, a.EmpresaID, a.SucursalID)
	if err != nil {
		return nil, err
	}
	for i := range cs {
		if cs[i].Activo && cs[i].ID != excluir {
			return &cs[i], nil
		}
	}
	return nil, nil
}

func unaCajaPorSucursal(c *domain.Caja) error {
	return shared.ReglaNegocio(shared.CodigoReglaNegocio,
		"La sucursal ya tiene la caja activa "+c.Nombre+": solo se permite una caja por sucursal (desactívela antes)")
}

type Dependencias struct {
	Tx       application.TxManager
	Caja     domain.Repositorio
	Contexto contexto.Consultas
	Reloj    application.Reloj
}

type Servicio struct{ d Dependencias }

func NuevoServicio(d Dependencias) *Servicio {
	if d.Reloj == nil {
		d.Reloj = application.RelojSistema{}
	}
	return &Servicio{d: d}
}

func actor(ctx context.Context) (shared.Actor, error) {
	a, ok := application.ActorDesde(ctx)
	if !ok || !a.Autenticado() {
		return a, shared.NoAutenticado(shared.CodigoNoAutenticado, "Se requiere autenticación")
	}
	return a, nil
}

// EnSucursal exige que el documento pertenezca a la sucursal activa del actor.
func EnSucursal(a shared.Actor, sucursalID shared.ID) error {
	if a.SucursalID != sucursalID {
		return shared.SinPermiso(shared.CodigoSucursalNoPermitida, "El documento pertenece a otra sucursal; cambie la sucursal activa")
	}
	return nil
}

func esNoEncontrado(err error) bool {
	return err != nil && shared.Como(err).Tipo == shared.TipoNoEncontrado
}

func esDuplicado(err error) bool {
	return err != nil && shared.Como(err).Codigo == shared.CodigoDuplicado
}

func cajaCerrada(msg string) error { return shared.ReglaNegocio(shared.CodigoCajaCerrada, msg) }

func campo(c, m string) shared.ErrorCampo { return shared.ErrorCampo{Campo: c, Mensaje: m} }

// ---------------------------------------------------------------- Cajas

func (s *Servicio) Cajas(ctx context.Context) ([]domain.Caja, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	cs, err := s.d.Caja.Cajas(ctx, a.EmpresaID, a.SucursalID)
	for i := range cs {
		if cs[i].TurnoAbierto != nil {
			t := cs[i].TurnoAbierto.ParaVer(a.Tiene(PermisoSupervisar))
			cs[i].TurnoAbierto = &t
		}
	}
	return cs, err
}

type CajaCmd struct {
	Codigo, Nombre *string
	Activo         *bool
}

func (s *Servicio) CrearCaja(ctx context.Context, cmd CajaCmd) (domain.Caja, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Caja{}, err
	}
	if cmd.Codigo == nil || cmd.Nombre == nil {
		return domain.Caja{}, shared.Validacion("Código y nombre son obligatorios", campo("codigo", "obligatorio"), campo("nombre", "obligatorio"))
	}
	c := domain.Caja{ID: shared.NuevoID(), EmpresaID: a.EmpresaID, SucursalID: a.SucursalID, Codigo: *cmd.Codigo,
		Nombre: *cmd.Nombre, Activo: cmd.Activo == nil || *cmd.Activo}
	if err := s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if c.Activo {
			otra, err := s.otraCajaActiva(ctx, a, c.ID)
			if err != nil {
				return err
			}
			if otra != nil {
				return unaCajaPorSucursal(otra)
			}
		}
		return s.d.Caja.CrearCaja(ctx, c)
	}); err != nil {
		return c, err
	}
	return s.d.Caja.Caja(ctx, a.EmpresaID, c.ID)
}

func (s *Servicio) ActualizarCaja(ctx context.Context, id shared.ID, cmd CajaCmd) (domain.Caja, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Caja{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		c, err := s.d.Caja.Caja(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		if err := EnSucursal(a, c.SucursalID); err != nil {
			return err
		}
		if cmd.Codigo != nil {
			c.Codigo = *cmd.Codigo
		}
		if cmd.Nombre != nil {
			c.Nombre = *cmd.Nombre
		}
		if cmd.Activo != nil {
			if !*cmd.Activo && c.TurnoAbierto != nil {
				return shared.ReglaNegocio(shared.CodigoReglaNegocio, "La caja está abierta; ciérrela antes de desactivarla")
			}
			if *cmd.Activo && !c.Activo {
				otra, err := s.otraCajaActiva(ctx, a, c.ID)
				if err != nil {
					return err
				}
				if otra != nil {
					return unaCajaPorSucursal(otra)
				}
			}
			c.Activo = *cmd.Activo
		}
		return s.d.Caja.ActualizarCaja(ctx, c)
	})
	if err != nil {
		return domain.Caja{}, err
	}
	c, err := s.d.Caja.Caja(ctx, a.EmpresaID, id)
	if err == nil && c.TurnoAbierto != nil {
		t := c.TurnoAbierto.ParaVer(a.Tiene(PermisoSupervisar))
		c.TurnoAbierto = &t
	}
	return c, err
}

func (s *Servicio) Kpis(ctx context.Context) (domain.Kpis, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Kpis{}, err
	}
	k, err := s.d.Caja.Kpis(ctx, a.EmpresaID, a.SucursalID, shared.FechaNegocio(s.d.Reloj.Ahora()))
	if err == nil && !a.Tiene(permisoFinanzas) {
		k.EfectivoMes = shared.Decimal{}
	}
	return k, err
}

// ---------------------------------------------------------------- Jornadas

func (s *Servicio) Jornadas(ctx context.Context, f domain.FiltroJornadas) (application.Pagina[domain.Jornada], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.Jornada]{}, err
	}
	f.EmpresaID, f.SucursalID = a.EmpresaID, a.SucursalID
	items, sig, err := s.d.Caja.Jornadas(ctx, f)
	return application.Pagina[domain.Jornada]{Items: items, Siguiente: sig}, err
}

func (s *Servicio) JornadaActual(ctx context.Context) (domain.Jornada, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Jornada{}, err
	}
	j, err := s.d.Caja.JornadaAbierta(ctx, a.SucursalID)
	if esNoEncontrado(err) {
		return j, shared.NoEncontrado("La sucursal no tiene una jornada abierta")
	}
	return j, err
}

type AbrirJornada struct {
	ID             shared.ID
	MontoInicial   *shared.Decimal
	FechaOperacion *time.Time
}

// AbrirJornada es idempotente por id. Una sola jornada abierta por sucursal.
func (s *Servicio) AbrirJornada(ctx context.Context, cmd AbrirJornada) (domain.Jornada, bool, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Jornada{}, false, err
	}
	if previa, ok, err := s.jornadaExistente(ctx, a, cmd.ID); ok || err != nil {
		return previa, ok, err
	}
	j := domain.Jornada{ID: cmd.ID, EmpresaID: a.EmpresaID, SucursalID: a.SucursalID, AbiertaPorID: a.UsuarioID,
		FechaOperacion: shared.FechaNegocio(s.d.Reloj.Ahora())}
	if cmd.FechaOperacion != nil {
		j.FechaOperacion = *cmd.FechaOperacion
	}
	if cmd.MontoInicial != nil {
		if cmd.MontoInicial.IsNegative() {
			return j, false, shared.Validacion("Monto inicial negativo", campo("monto_inicial", "≥ 0"))
		}
		j.MontoInicial = *cmd.MontoInicial
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		abierta, err := s.d.Caja.JornadaAbierta(ctx, a.SucursalID)
		switch {
		case err == nil:
			return shared.Conflicto(shared.CodigoDuplicado, "La sucursal ya tiene abierta la jornada del "+
				abierta.FechaOperacion.Format("02/01/2006")+"; ciérrela antes de abrir otra")
		case !esNoEncontrado(err):
			return err
		}
		return s.d.Caja.AbrirJornada(ctx, j)
	})
	if esDuplicado(err) { // reenvío concurrente con el mismo id
		if previa, ok, errEx := s.jornadaExistente(ctx, a, cmd.ID); errEx != nil {
			return domain.Jornada{}, false, errEx
		} else if ok {
			return previa, true, nil
		}
	}
	if err != nil {
		return domain.Jornada{}, false, err
	}
	j, err = s.d.Caja.Jornada(ctx, a.EmpresaID, j.ID)
	return j, false, err
}

func (s *Servicio) jornadaExistente(ctx context.Context, a shared.Actor, id shared.ID) (domain.Jornada, bool, error) {
	j, err := s.d.Caja.Jornada(ctx, a.EmpresaID, id)
	if esNoEncontrado(err) {
		return j, false, nil
	}
	if err != nil {
		return j, false, err
	}
	return j, true, EnSucursal(a, j.SucursalID)
}

func (s *Servicio) CerrarJornada(ctx context.Context, id shared.ID, observaciones string) (domain.Jornada, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Jornada{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		j, err := s.d.Caja.Jornada(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		if err := EnSucursal(a, j.SucursalID); err != nil {
			return err
		}
		if j.Estado != "ABIERTA" { // ya la cerró el cierre de caja
			return nil
		}
		return s.d.Caja.CerrarJornada(ctx, id, a.UsuarioID, observaciones)
	})
	if err != nil {
		return domain.Jornada{}, err
	}
	return s.d.Caja.Jornada(ctx, a.EmpresaID, id)
}

// ---------------------------------------------------------------- Turnos

// SoloSuCaja: quien no supervisa la caja (el cajero) solo ve lo que hizo
// durante la apertura de caja en curso de su sucursal.
func SoloSuCaja(a shared.Actor) bool { return !a.Tiene(PermisoSupervisar) }

// TurnoAbiertoSucursal: la caja abierta de la sucursal activa (solo se permite
// una por sucursal); nil si no hay ninguna.
func (s *Servicio) TurnoAbiertoSucursal(ctx context.Context, a shared.Actor) (*domain.Turno, error) {
	return TurnoAbiertoEn(ctx, s.d.Caja, a)
}

func TurnoAbiertoEn(ctx context.Context, repo domain.Repositorio, a shared.Actor) (*domain.Turno, error) {
	if a.SucursalID == (shared.ID{}) {
		return nil, nil
	}
	cs, err := repo.Cajas(ctx, a.EmpresaID, a.SucursalID)
	if err != nil {
		return nil, err
	}
	for _, c := range cs {
		if c.TurnoAbierto != nil {
			return c.TurnoAbierto, nil
		}
	}
	return nil, nil
}

// TurnoPropio: el cajero solo puede pedir el detalle (ventas, movimientos) de
// una apertura de caja de su sucursal que abrió él; sirve para su reporte de cierre.
func TurnoPropio(ctx context.Context, repo domain.Repositorio, a shared.Actor, turnoID shared.ID) error {
	t, err := repo.Turno(ctx, a.EmpresaID, turnoID)
	if err != nil {
		return err
	}
	if err := EnSucursal(a, t.SucursalID); err != nil {
		return err
	}
	if t.AbiertoPorID != a.UsuarioID {
		return shared.SinPermiso(shared.CodigoSinPermiso, "Solo puedes ver el reporte de las cajas que abriste")
	}
	return nil
}

func (s *Servicio) Turnos(ctx context.Context, f domain.FiltroTurnos) (application.Pagina[domain.Turno], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.Turno]{}, err
	}
	f.EmpresaID, f.SucursalID = a.EmpresaID, a.SucursalID
	if SoloSuCaja(a) {
		f.Estado = "ABIERTO" // el historial de aperturas y cierres es del supervisor
	}
	items, sig, err := s.d.Caja.Turnos(ctx, f)
	for i := range items {
		items[i] = items[i].ParaVer(a.Tiene(PermisoSupervisar))
	}
	return application.Pagina[domain.Turno]{Items: items, Siguiente: sig}, err
}

func (s *Servicio) Turno(ctx context.Context, id shared.ID) (domain.Turno, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Turno{}, err
	}
	t, err := s.d.Caja.Turno(ctx, a.EmpresaID, id)
	if err != nil {
		return domain.Turno{}, err
	}
	if err := EnSucursal(a, t.SucursalID); err != nil {
		return domain.Turno{}, err
	}
	return t.ParaVer(a.Tiene(PermisoSupervisar)), nil
}

type AbrirTurno struct {
	ID           shared.ID
	CajaID       shared.ID
	MontoInicial *shared.Decimal
}

// AbrirTurno es idempotente por id. Exige jornada abierta en la sucursal y
// una caja activa de la sucursal sin otro turno abierto.
func (s *Servicio) AbrirTurno(ctx context.Context, cmd AbrirTurno) (domain.Turno, bool, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Turno{}, false, err
	}
	if previo, ok, err := s.turnoExistente(ctx, a, cmd.ID); ok || err != nil {
		return previo, ok, err
	}
	t := domain.Turno{ID: cmd.ID, EmpresaID: a.EmpresaID, SucursalID: a.SucursalID, CajaID: cmd.CajaID, AbiertoPorID: a.UsuarioID}
	if a.DispositivoID != (shared.ID{}) {
		dis := a.DispositivoID
		t.DispositivoID = &dis
	}
	if cmd.MontoInicial != nil {
		if cmd.MontoInicial.IsNegative() {
			return t, false, shared.Validacion("Monto inicial negativo", campo("monto_inicial", "≥ 0"))
		}
		t.MontoInicial = *cmd.MontoInicial
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		c, err := s.d.Caja.Caja(ctx, a.EmpresaID, cmd.CajaID)
		if esNoEncontrado(err) {
			return shared.Validacion("Caja inexistente", campo("caja_id", "no pertenece a la empresa"))
		}
		if err != nil {
			return err
		}
		if err := EnSucursal(a, c.SucursalID); err != nil {
			return err
		}
		if !c.Activo {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "La caja "+c.Nombre+" está inactiva")
		}
		if c.TurnoAbierto != nil {
			return shared.Conflicto(shared.CodigoDuplicado, "La caja "+c.Nombre+" ya está abierta por "+c.TurnoAbierto.AbiertoPor)
		}
		cs, err := s.d.Caja.Cajas(ctx, a.EmpresaID, a.SucursalID)
		if err != nil {
			return err
		}
		for _, otra := range cs {
			if otra.ID != c.ID && otra.TurnoAbierto != nil {
				return shared.ReglaNegocio(shared.CodigoReglaNegocio, "La sucursal ya tiene abierta la caja "+otra.Nombre+
					": solo se permite una caja abierta por sucursal")
			}
		}
		j, err := s.jornadaParaTurno(ctx, a, t.MontoInicial)
		if err != nil {
			return err
		}
		t.JornadaID = &j.ID
		return s.d.Caja.AbrirTurno(ctx, t)
	})
	if esDuplicado(err) {
		if previo, ok, errEx := s.turnoExistente(ctx, a, cmd.ID); errEx != nil {
			return domain.Turno{}, false, errEx
		} else if ok {
			return previo, true, nil
		}
	}
	if err != nil {
		return domain.Turno{}, false, err
	}
	t, err = s.d.Caja.Turno(ctx, a.EmpresaID, t.ID)
	return t.ParaVer(a.Tiene(PermisoSupervisar)), false, err
}

// jornadaParaTurno: la jornada se gestiona sola al abrir y cerrar la caja.
// Usa la jornada abierta de hoy; si no hay, la abre. Una jornada de un día
// anterior que quedó abierta (sin turnos, ya verificado) se cierra primero.
// Debe llamarse dentro de la transacción de AbrirTurno.
func (s *Servicio) jornadaParaTurno(ctx context.Context, a shared.Actor, montoInicial shared.Decimal) (domain.Jornada, error) {
	hoy := shared.FechaNegocio(s.d.Reloj.Ahora())
	j, err := s.d.Caja.JornadaAbierta(ctx, a.SucursalID)
	switch {
	case err == nil && !j.FechaOperacion.Before(hoy):
		return j, nil
	case err == nil:
		if err := s.d.Caja.CerrarJornada(ctx, j.ID, a.UsuarioID, "Cerrada automáticamente al abrir la caja de un nuevo día"); err != nil {
			return j, err
		}
	case !esNoEncontrado(err):
		return j, err
	}
	j = domain.Jornada{ID: shared.NuevoID(), EmpresaID: a.EmpresaID, SucursalID: a.SucursalID,
		AbiertaPorID: a.UsuarioID, FechaOperacion: hoy, MontoInicial: montoInicial}
	if err := s.d.Caja.AbrirJornada(ctx, j); err != nil {
		return j, err
	}
	return j, nil
}

// cerrarJornadaSiLibre cierra la jornada del turno recién cerrado cuando ya no
// queda ninguna caja abierta en la sucursal. Dentro de la transacción de CerrarTurno.
func (s *Servicio) cerrarJornadaSiLibre(ctx context.Context, a shared.Actor, t domain.Turno) error {
	if t.JornadaID == nil {
		return nil
	}
	j, err := s.d.Caja.Jornada(ctx, a.EmpresaID, *t.JornadaID)
	if err != nil || j.Estado != "ABIERTA" {
		return err
	}
	cs, err := s.d.Caja.Cajas(ctx, a.EmpresaID, t.SucursalID)
	if err != nil {
		return err
	}
	for _, c := range cs {
		if c.TurnoAbierto != nil {
			return nil
		}
	}
	return s.d.Caja.CerrarJornada(ctx, j.ID, a.UsuarioID, "")
}

func (s *Servicio) turnoExistente(ctx context.Context, a shared.Actor, id shared.ID) (domain.Turno, bool, error) {
	t, err := s.d.Caja.Turno(ctx, a.EmpresaID, id)
	if esNoEncontrado(err) {
		return t, false, nil
	}
	if err != nil {
		return t, false, err
	}
	return t.ParaVer(a.Tiene(PermisoSupervisar)), true, EnSucursal(a, t.SucursalID)
}

// ResumenTurno: esperado por método. Con el turno abierto solo lo ve quien
// supervisa la caja (cierre ciego); cerrado, cualquiera con el permiso.
func (s *Servicio) ResumenTurno(ctx context.Context, id shared.ID) ([]domain.ResumenMetodo, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	t, err := s.d.Caja.Turno(ctx, a.EmpresaID, id)
	if err != nil {
		return nil, err
	}
	if err := EnSucursal(a, t.SucursalID); err != nil {
		return nil, err
	}
	if t.Abierto() && !a.Tiene(PermisoSupervisar) {
		return nil, shared.SinPermiso(shared.CodigoSinPermiso, "Cierre ciego: el esperado se muestra al cerrar la caja")
	}
	return s.d.Caja.ResumenTurno(ctx, id)
}

type CerrarTurno struct {
	TurnoID       shared.ID
	TipoCierre    domain.TipoCierre
	Declarado     map[shared.ID]shared.Decimal
	Conteo        map[string]int
	Observaciones string
}

// CerrarTurno: lo cierra quien lo abrió o un supervisor. El esperado lo
// recalcula la base (fn_cerrar_turno) y se devuelve junto con la diferencia.
func (s *Servicio) CerrarTurno(ctx context.Context, cmd CerrarTurno) (domain.Turno, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Turno{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		t, err := s.d.Caja.Turno(ctx, a.EmpresaID, cmd.TurnoID)
		if err != nil {
			return err
		}
		if err := EnSucursal(a, t.SucursalID); err != nil {
			return err
		}
		if !t.Abierto() {
			return shared.Conflicto(shared.CodigoYaAplicado, "La caja ya está cerrada")
		}
		if t.AbiertoPorID != a.UsuarioID && !a.Tiene(PermisoSupervisar) {
			return shared.SinPermiso(shared.CodigoSinPermiso, "Solo quien abrió la caja o un supervisor puede cerrarla")
		}
		rs, err := s.d.Caja.ResumenTurno(ctx, t.ID)
		if err != nil {
			return err
		}
		metodos, err := s.d.Contexto.MetodosPago(ctx, a.EmpresaID, a.SucursalID)
		if err != nil {
			return err
		}
		metodosValidos := make(map[shared.ID]bool, len(metodos))
		for _, m := range metodos {
			metodosValidos[m.ID] = true
		}
		for id := range cmd.Declarado {
			if !metodosValidos[id] {
				return shared.Validacion("Método de pago inexistente", campo("declarado.metodo_pago_id", id.String()))
			}
		}
		if err := domain.ValidarDeclarado(rs, cmd.Declarado); err != nil {
			return err
		}
		if err := s.d.Caja.CerrarTurno(ctx, t.ID, a.UsuarioID, cmd.TipoCierre, cmd.Declarado, cmd.Conteo, cmd.Observaciones); err != nil {
			return err
		}
		return s.cerrarJornadaSiLibre(ctx, a, t)
	})
	if err != nil {
		return domain.Turno{}, err
	}
	return s.d.Caja.Turno(ctx, a.EmpresaID, cmd.TurnoID)
}

// TurnoOperativo resuelve el turno en el que se registra una operación de
// caja (venta, abono, reembolso, movimiento): el indicado o, si se omite, el
// turno abierto de la caja del dispositivo (o de la única caja activa de la
// sucursal, o en sucursales multi-caja el turno abierto propio / único abierto).
// Si una venta offline referencia un turno que ya fue cerrado mientras estuvo
// desconectada, se redirige al turno abierto actual de esa caja o queda sin
// turno (nil) para no corromper el arqueo del turno cerrado.
// Debe llamarse dentro de la transacción del caso de uso.
// TurnoOperativo resuelve el turno donde se registra una operación. Offline,
// fecha es el momento real en que ocurrió en el POS: si fue antes del cierre
// del turno indicado, pertenece a ese turno (su efectivo ya estaba en el cajón
// al contar); si fue después, va al turno abierto de la misma caja.
func (s *Servicio) TurnoOperativo(ctx context.Context, turnoID *shared.ID, offline bool, fecha *time.Time) (*domain.Turno, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	if turnoID != nil {
		t, err := s.d.Caja.Turno(ctx, a.EmpresaID, *turnoID)
		if esNoEncontrado(err) {
			return nil, shared.Validacion("Turno inexistente", campo("turno_caja_id", "no pertenece a la empresa"))
		}
		if err != nil {
			return nil, err
		}
		if err := EnSucursal(a, t.SucursalID); err != nil {
			return nil, err
		}
		if !t.Abierto() {
			if !offline {
				return nil, cajaCerrada("La caja indicada ya está cerrada")
			}
			// Venta tardía: ocurrió durante el turno y llegó después del cierre
			if fecha != nil && t.CerradoEn != nil && !fecha.After(*t.CerradoEn) {
				return &t, nil
			}
			nuevo, err := s.d.Caja.TurnoAbiertoDeCaja(ctx, t.CajaID)
			if err == nil && nuevo.SucursalID == a.SucursalID {
				return &nuevo, nil
			}
			if err != nil && !esNoEncontrado(err) {
				return nil, err
			}
			// Sin turno abierto en la caja: se conserva el turno de origen para
			// que la operación no quede fuera de todo arqueo y reporte por turno.
			return &t, nil
		}
		return &t, nil
	}

	var cajaID *shared.ID
	if a.DispositivoID != (shared.ID{}) {
		if cajaID, err = s.d.Caja.CajaDeDispositivo(ctx, a.DispositivoID); err != nil && !esNoEncontrado(err) {
			return nil, err
		}
	}
	if cajaID == nil {
		cajas, err := s.d.Contexto.CajasActivas(ctx, a.SucursalID)
		if err != nil {
			return nil, err
		}
		if len(cajas) == 1 {
			cajaID = &cajas[0]
		} else if len(cajas) > 1 {
			abiertos, _, err := s.d.Caja.Turnos(ctx, domain.FiltroTurnos{
				EmpresaID:  a.EmpresaID,
				SucursalID: a.SucursalID,
				Estado:     "ABIERTO",
				Limite:     50,
			})
			if err != nil {
				return nil, err
			}
			var propios []domain.Turno
			for _, ab := range abiertos {
				if ab.AbiertoPorID == a.UsuarioID {
					propios = append(propios, ab)
				}
			}
			if len(propios) == 1 {
				return &propios[0], nil
			}
			if len(abiertos) == 1 {
				return &abiertos[0], nil
			}
			if len(abiertos) > 1 {
				return nil, cajaCerrada("Hay varias cajas abiertas en la sucursal; indique la caja")
			}
		}
	}
	if cajaID != nil {
		t, err := s.d.Caja.TurnoAbiertoDeCaja(ctx, *cajaID)
		if err == nil && t.SucursalID == a.SucursalID {
			return &t, nil
		}
		if err != nil && !esNoEncontrado(err) {
			return nil, err
		}
	}
	empresa, err := s.d.Contexto.Empresa(ctx, a.EmpresaID)
	if err != nil {
		return nil, err
	}
	if empresa.Configuracion.RequiereCajaAbierta {
		return nil, cajaCerrada("La caja está cerrada; ábrala antes de operar")
	}
	return nil, nil
}

// ---------------------------------------------------------------- Movimientos

func (s *Servicio) Conceptos(ctx context.Context) ([]domain.Concepto, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	return s.d.Caja.Conceptos(ctx, a.EmpresaID)
}

func (s *Servicio) Movimientos(ctx context.Context, f domain.FiltroMovimientos) (application.Pagina[domain.Movimiento], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.Movimiento]{}, err
	}
	f.EmpresaID, f.SucursalID = a.EmpresaID, a.SucursalID
	if SoloSuCaja(a) && f.TurnoID != nil {
		// Reporte de cierre de una apertura que él mismo abrió
		if err := TurnoPropio(ctx, s.d.Caja, a, *f.TurnoID); err != nil {
			return application.Pagina[domain.Movimiento]{}, err
		}
	} else if SoloSuCaja(a) {
		t, err := s.TurnoAbiertoSucursal(ctx, a)
		if err != nil || t == nil {
			return application.Pagina[domain.Movimiento]{Items: []domain.Movimiento{}}, err
		}
		f.TurnoID = &t.ID
	}
	items, sig, err := s.d.Caja.Movimientos(ctx, f)
	return application.Pagina[domain.Movimiento]{Items: items, Siguiente: sig}, err
}

type RegistrarMovimiento struct {
	ID           shared.ID
	Tipo         domain.TipoMovimiento
	ConceptoID   shared.ID
	MetodoPagoID *shared.ID
	Monto        shared.Decimal
	Descripcion  string
	DocumentoRef string
	TurnoID      *shared.ID
	VentaID      *shared.ID // ticket del descuento a cliente
	Fecha        *time.Time // solo offline
}

// RegistrarMovimiento: ingreso o egreso manual, idempotente por id. Un egreso
// exige caja.egreso y, en efectivo, no puede superar el efectivo esperado del turno.
func (s *Servicio) RegistrarMovimiento(ctx context.Context, cmd RegistrarMovimiento) (domain.Movimiento, bool, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Movimiento{}, false, err
	}
	if previo, ok, err := s.movimientoExistente(ctx, a, cmd.ID); ok || err != nil {
		return previo, ok, err
	}
	if cmd.Tipo == domain.Egreso && !a.Tiene(permisoEgreso) {
		return domain.Movimiento{}, false, shared.SinPermiso(shared.CodigoSinPermiso, "Su rol no tiene el permiso "+permisoEgreso)
	}
	offline := cmd.Fecha != nil
	ahora := s.d.Reloj.Ahora()
	m := domain.Movimiento{ID: cmd.ID, EmpresaID: a.EmpresaID, SucursalID: a.SucursalID, Tipo: cmd.Tipo, ConceptoID: cmd.ConceptoID,
		Monto: cmd.Monto, Descripcion: cmd.Descripcion, DocumentoRef: cmd.DocumentoRef, VentaID: cmd.VentaID, UsuarioID: a.UsuarioID, Fecha: ahora}
	if offline {
		m.Fecha = *cmd.Fecha
	}
	m.FechaNegocio = shared.FechaNegocio(m.Fecha)
	if a.DispositivoID != (shared.ID{}) {
		dis := a.DispositivoID
		m.DispositivoID = &dis
	}

	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		c, err := s.d.Caja.Concepto(ctx, a.EmpresaID, cmd.ConceptoID)
		if esNoEncontrado(err) {
			return shared.Validacion("Concepto inexistente", campo("concepto_id", "no pertenece a la empresa"))
		}
		if err != nil {
			return err
		}
		if err := m.Validar(c); err != nil {
			return err
		}
		var venta *domain.VentaDescontable
		if m.VentaID != nil {
			v, err := s.d.Caja.VentaDescontable(ctx, a.EmpresaID, *m.VentaID)
			if esNoEncontrado(err) {
				return shared.Validacion("Ticket inexistente", campo("venta_id", "no pertenece a la empresa"))
			}
			if err != nil {
				return err
			}
			venta = &v
		}
		if err := m.ValidarDescuento(c, venta); err != nil {
			return err
		}
		if m.MetodoPagoID, err = s.metodo(ctx, a, cmd.MetodoPagoID); err != nil {
			return err
		}
		t, err := s.TurnoOperativo(ctx, cmd.TurnoID, offline, cmd.Fecha)
		if err != nil {
			return err
		}
		if t != nil {
			m.TurnoCajaID, m.JornadaID = &t.ID, t.JornadaID
			if m.Tipo == domain.Egreso && !offline {
				// Dos egresos simultáneos no deben pasar ambos la validación de efectivo disponible
				if err := s.d.Caja.BloquearTurno(ctx, t.ID); err != nil {
					return err
				}
				rs, err := s.d.Caja.ResumenTurno(ctx, t.ID)
				if err != nil {
					return err
				}
				if disponible := domain.EsperadoDe(rs, m.MetodoPagoID); m.Monto.GreaterThan(disponible) && esEfectivo(rs, m.MetodoPagoID) {
					return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El egreso supera el efectivo disponible en caja ("+disponible.StringFixed(2)+")")
				}
			}
		} else if j, err := s.d.Caja.JornadaAbierta(ctx, a.SucursalID); err == nil {
			m.JornadaID = &j.ID
		} else if !esNoEncontrado(err) {
			return err
		}
		return s.d.Caja.RegistrarMovimiento(ctx, m)
	})
	if esDuplicado(err) {
		if previo, ok, errEx := s.movimientoExistente(ctx, a, cmd.ID); errEx != nil {
			return domain.Movimiento{}, false, errEx
		} else if ok {
			return previo, true, nil
		}
	}
	if err != nil {
		return domain.Movimiento{}, false, err
	}
	m, err = s.d.Caja.Movimiento(ctx, a.EmpresaID, m.ID)
	return m, false, err
}

func esEfectivo(rs []domain.ResumenMetodo, metodoID shared.ID) bool {
	for _, r := range rs {
		if r.MetodoPagoID == metodoID {
			return r.Tipo == "EFECTIVO"
		}
	}
	return false
}

// metodo valida el método de pago (habilitado en la sucursal) o devuelve el efectivo.
func (s *Servicio) metodo(ctx context.Context, a shared.Actor, id *shared.ID) (shared.ID, error) {
	if id == nil {
		return s.d.Caja.MetodoEfectivo(ctx, a.EmpresaID)
	}
	ms, err := s.d.Contexto.MetodosPago(ctx, a.EmpresaID, a.SucursalID)
	if err != nil {
		return shared.ID{}, err
	}
	for _, m := range ms {
		if m.ID == *id && m.Habilitado {
			return m.ID, nil
		}
	}
	return shared.ID{}, shared.Validacion("Método de pago no habilitado en la sucursal", campo("metodo_pago_id", id.String()))
}

func (s *Servicio) movimientoExistente(ctx context.Context, a shared.Actor, id shared.ID) (domain.Movimiento, bool, error) {
	m, err := s.d.Caja.Movimiento(ctx, a.EmpresaID, id)
	if esNoEncontrado(err) {
		return m, false, nil
	}
	if err != nil {
		return m, false, err
	}
	return m, true, EnSucursal(a, m.SucursalID)
}

func (s *Servicio) AnularMovimiento(ctx context.Context, id shared.ID, motivo string) (domain.Movimiento, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Movimiento{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		m, err := s.d.Caja.Movimiento(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		if err := EnSucursal(a, m.SucursalID); err != nil {
			return err
		}
		abierto := true
		if m.TurnoCajaID != nil {
			t, err := s.d.Caja.Turno(ctx, a.EmpresaID, *m.TurnoCajaID)
			if err != nil {
				return err
			}
			abierto = t.Abierto()
		}
		if err := m.Anulable(abierto); err != nil {
			return err
		}
		return s.d.Caja.AnularMovimiento(ctx, id, a.UsuarioID, motivo)
	})
	if err != nil {
		return domain.Movimiento{}, err
	}
	return s.d.Caja.Movimiento(ctx, a.EmpresaID, id)
}
