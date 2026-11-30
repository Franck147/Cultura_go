// Package sincronizacion implementa el protocolo offline del POS
// (docs/sync-offline.md): estado, pull de cambios con cursor seguro y push de
// operaciones locales que reutiliza los mismos casos de uso que la API online.
package sincronizacion

import (
	"context"
	"encoding/json"
	"log/slog"
	"slices"
	"time"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/auth"
	"culturafit/backend/internal/domain/shared"
	domain "culturafit/backend/internal/domain/sincronizacion"
)

// Aplicador ejecuta un tipo de operación offline (venta.crear, turno.cerrar…)
// con el caso de uso online equivalente. Devuelve el id de la entidad afectada
// (también cuando falla, si pudo leerlo de los datos).
type Aplicador interface {
	Tipo() string
	Entidad() (entidad, accion string)
	Aplicar(ctx context.Context, datos json.RawMessage) (shared.ID, error)
}

type Dependencias struct {
	Tx          application.TxManager
	Sync        domain.Repositorio
	Empleados   auth.EmpleadoRepositorio
	Aplicadores []Aplicador
	Reloj       application.Reloj
	Logger      *slog.Logger
}

type Servicio struct {
	d           Dependencias
	aplicadores map[string]Aplicador
}

func NuevoServicio(d Dependencias) *Servicio {
	if d.Reloj == nil {
		d.Reloj = application.RelojSistema{}
	}
	if d.Logger == nil {
		d.Logger = slog.Default()
	}
	s := &Servicio{d: d, aplicadores: map[string]Aplicador{}}
	for _, a := range d.Aplicadores {
		s.aplicadores[a.Tipo()] = a
	}
	return s
}

func actor(ctx context.Context) (shared.Actor, error) {
	a, ok := application.ActorDesde(ctx)
	if !ok || !a.Autenticado() {
		return a, shared.NoAutenticado(shared.CodigoNoAutenticado, "Se requiere autenticación")
	}
	return a, nil
}

// ---------------------------------------------------------------- Estado y pull

type Estado struct {
	Hora          time.Time
	Version       int64
	DispositivoID *shared.ID
}

func (s *Servicio) Estado(ctx context.Context) (Estado, error) {
	a, err := actor(ctx)
	if err != nil {
		return Estado{}, err
	}
	v, err := s.d.Sync.VersionActual(ctx)
	e := Estado{Hora: s.d.Reloj.Ahora(), Version: v}
	if a.DispositivoID != (shared.ID{}) {
		d := a.DispositivoID
		e.DispositivoID = &d
	}
	return e, err
}

type Pagina struct {
	Filas  []domain.Fila
	Cursor int64
	HayMas bool
	Hora   time.Time
}

// Pull devuelve los cambios con version_sync > cursor. El cursor de respuesta
// solo avanza hasta el último cambio anterior a ahora − VentanaSegura.
func (s *Servicio) Pull(ctx context.Context, cursor int64, limite int) (Pagina, error) {
	a, err := actor(ctx)
	if err != nil {
		return Pagina{}, err
	}
	if limite <= 0 {
		limite = 1000
	}
	limite = min(max(limite, 100), 5000)
	todasSucursales := false
	if s.d.Empleados != nil {
		emp, err := s.d.Empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, a.EmpresaID)
		if err != nil {
			return Pagina{}, err
		}
		todasSucursales = emp.TodasSucursales
	}
	ahora := s.d.Reloj.Ahora()
	filas, err := s.d.Sync.Pull(ctx, a.EmpresaID, a.SucursalID, todasSucursales, cursor, limite+1)
	if err != nil {
		return Pagina{}, err
	}
	pagina, nuevo, hayMas := domain.CortarPagina(filas, limite, cursor, ahora.Add(-domain.VentanaSegura))
	if !a.Tiene("productos.ver_costos") {
		sanitizarCostosPull(pagina)
	}
	if a.DispositivoID != (shared.ID{}) {
		if err := s.d.Sync.MarcarPull(ctx, a.DispositivoID, nuevo, ahora); err != nil {
			return Pagina{}, err
		}
	}
	return Pagina{Filas: pagina, Cursor: nuevo, HayMas: hayMas, Hora: ahora}, nil
}

// ---------------------------------------------------------------- Push

type Lote struct {
	ID            shared.ID
	DispositivoID shared.ID
	Operaciones   []domain.Operacion
}

// Push aplica cada operación en su propia transacción, en orden de
// secuencia_local. Reenviar el lote (o una operación) es idempotente: lo ya
// aplicado responde DUPLICADA y lo rechazado repite su resultado. Una
// operación cuya dependencia no se aplicó queda OMITIDA y se reintenta luego.
func (s *Servicio) Push(ctx context.Context, lote Lote) ([]domain.Resultado, time.Time, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, time.Time{}, err
	}
	recibido := s.d.Reloj.Ahora()
	if a.DispositivoID != (shared.ID{}) && a.DispositivoID != lote.DispositivoID {
		return nil, recibido, shared.SinPermiso(shared.CodigoSinPermiso, "El lote pertenece a otro dispositivo que el de la sesión")
	}
	if ok, err := s.d.Sync.DispositivoDeEmpresa(ctx, a.EmpresaID, a.SucursalID, lote.DispositivoID); err != nil {
		return nil, recibido, err
	} else if !ok {
		return nil, recibido, shared.Validacion("Dispositivo no registrado en la sucursal activa",
			shared.ErrorCampo{Campo: "dispositivo_id", Mensaje: "registre el equipo en esta sucursal con POST /dispositivos"})
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		return s.d.Sync.RegistrarLote(ctx, domain.Lote{ID: lote.ID, EmpresaID: a.EmpresaID, DispositivoID: lote.DispositivoID,
			UsuarioID: a.UsuarioID, Total: len(lote.Operaciones)})
	})
	if err != nil {
		return nil, recibido, err
	}

	ops := slices.Clone(lote.Operaciones)
	slices.SortStableFunc(ops, func(x, y domain.Operacion) int { return int(x.SecuenciaLocal - y.SecuenciaLocal) })
	ids := make([]shared.ID, 0, len(ops))
	for _, op := range ops {
		ids = append(ids, op.ID)
		ids = append(ids, op.DependeDe...)
	}
	previas, err := s.d.Sync.Previas(ctx, a.EmpresaID, ids)
	if err != nil {
		return nil, recibido, err
	}

	estados := map[shared.ID]domain.EstadoOperacion{}
	for id, r := range previas {
		estados[id] = r.Estado
	}
	resultados := make([]domain.Resultado, 0, len(ops))
	aplicadas, rechazadas := 0, 0
	for _, op := range ops {
		r := s.aplicar(ctx, a, lote, op, previas, estados)
		estados[op.ID] = r.Estado
		switch {
		case r.Estado.Exitosa():
			aplicadas++
		case r.Estado == domain.Rechazada || r.Estado == domain.Conflicto:
			rechazadas++
		}
		resultados = append(resultados, r)
	}
	if err := s.d.Sync.CerrarLote(ctx, lote.ID, aplicadas, rechazadas, s.d.Reloj.Ahora()); err != nil {
		return nil, recibido, err
	}
	return resultados, recibido, nil
}

func (s *Servicio) aplicar(ctx context.Context, a shared.Actor, lote Lote, op domain.Operacion,
	previas map[shared.ID]domain.Resultado, estados map[shared.ID]domain.EstadoOperacion) domain.Resultado {
	r := domain.Resultado{OperacionID: op.ID, Tipo: op.Tipo}
	if p, ok := previas[op.ID]; ok && p.Estado.Final() {
		r.Estado, r.EntidadID, r.Error = p.Estado, p.EntidadID, p.Error
		if p.Estado == domain.Aplicada {
			r.Estado = domain.Duplicada
		}
		return r
	}
	for _, dep := range op.DependeDe {
		if !estados[dep].Exitosa() {
			r.Estado = domain.Omitida
			r.Error = shared.ReglaNegocio(shared.CodigoReglaNegocio, "Depende de la operación "+dep.String()+", que no se aplicó")
			return r
		}
	}
	ap, ok := s.aplicadores[op.Tipo]
	if !ok {
		r.Estado, r.Error = domain.Rechazada, shared.Validacion("Tipo de operación desconocido: "+op.Tipo)
		return r
	}

	entidadID, err := ap.Aplicar(ctx, op.Datos)
	if entidadID != (shared.ID{}) {
		r.EntidadID = &entidadID
	}
	r.Estado = domain.Aplicada
	if err != nil {
		r.Estado, r.Error = domain.ClasificarError(err), err
	}
	if r.Estado == domain.Omitida {
		return r // no se registra: se reintentará
	}
	entidad, accion := ap.Entidad()
	reg := domain.Registro{Operacion: op, LoteID: lote.ID, EmpresaID: a.EmpresaID, Dispositivo: lote.DispositivoID,
		Entidad: entidad, Accion: accion, Estado: r.Estado}
	if r.EntidadID != nil {
		reg.EntidadID = *r.EntidadID
	}
	if r.Estado == domain.Duplicada {
		reg.Estado = domain.Aplicada
	}
	if err != nil && r.Estado != domain.Duplicada {
		reg.Error = shared.Como(err)
	}
	if err := s.d.Sync.GuardarOperacion(ctx, reg); err != nil {
		s.d.Logger.Error("no se pudo registrar la operación de sync", "operacion", op.ID, "error", err)
	}
	return r
}

func sanitizarCostosPull(filas []domain.Fila) {
	for i := range filas {
		f := &filas[i]
		if len(f.Datos) == 0 {
			continue
		}
		var campo string
		switch f.Tabla {
		case "producto_variantes":
			campo = "costo_referencial"
		case "stock":
			campo = "costo_promedio"
		default:
			continue
		}
		var m map[string]any
		if err := json.Unmarshal(f.Datos, &m); err != nil {
			continue
		}
		if _, ok := m[campo]; !ok {
			continue
		}
		delete(m, campo)
		if b, err := json.Marshal(m); err == nil {
			f.Datos = b
		}
	}
}
