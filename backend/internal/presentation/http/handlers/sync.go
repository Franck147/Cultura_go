package handlers

import (
	"context"
	"encoding/json"
	"net/http"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"

	"culturafit/backend/internal/application"
	cajaapp "culturafit/backend/internal/application/caja"
	clientesapp "culturafit/backend/internal/application/clientes"
	app "culturafit/backend/internal/application/sincronizacion"
	ventasapp "culturafit/backend/internal/application/ventas"
	"culturafit/backend/internal/domain/shared"
	domain "culturafit/backend/internal/domain/sincronizacion"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

func exigirPermisoSync(ctx context.Context, permiso string) error {
	a, ok := application.ActorDesde(ctx)
	if !ok || !a.Autenticado() {
		return shared.NoAutenticado(shared.CodigoNoAutenticado, "Se requiere autenticación")
	}
	if !a.Tiene(permiso) {
		return shared.SinPermiso(shared.CodigoSinPermiso, "Su rol no tiene el permiso "+permiso)
	}
	return nil
}

// Sync: protocolo offline del POS (docs/sync-offline.md).
type Sync struct {
	Svc *app.Servicio
}

func (h Sync) Estado(c *gin.Context) {
	e, err := h.Svc.Estado(c.Request.Context())
	responder(c, http.StatusOK, e, err, func(x app.Estado) openapi.SyncEstado {
		return openapi.SyncEstado{HoraServidor: x.Hora, VersionActual: strconv.FormatInt(x.Version, 10),
			ZonaHoraria: "America/Lima", DispositivoId: x.DispositivoID}
	})
}

type eliminacionSync struct {
	Tabla string    `json:"tabla"`
	ID    shared.ID `json:"id"`
}

func (h Sync) Pull(c *gin.Context) {
	var cursor int64
	if v := c.Query("cursor"); v != "" {
		cursor, _ = strconv.ParseInt(v, 10, 64) // el contrato ya validó ^[0-9]{0,19}$
	}
	p, err := h.Svc.Pull(c.Request.Context(), cursor, queryEntero(c, "limit", 1000))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	cambios := make(map[string][]json.RawMessage, len(domain.TablasPull))
	for _, t := range domain.TablasPull {
		cambios[t] = []json.RawMessage{}
	}
	eliminaciones := []eliminacionSync{}
	for _, f := range p.Filas {
		if f.Eliminada() {
			eliminaciones = append(eliminaciones, eliminacionSync{Tabla: f.Tabla, ID: f.ID})
			continue
		}
		cambios[f.Tabla] = append(cambios[f.Tabla], f.Datos)
	}
	c.JSON(http.StatusOK, gin.H{"cursor": strconv.FormatInt(p.Cursor, 10), "has_more": p.HayMas, "hora_servidor": p.Hora,
		"cambios": cambios, "eliminaciones": eliminaciones})
}

type operacionPush struct {
	ID             shared.ID       `json:"id"`
	SecuenciaLocal int64           `json:"secuencia_local"`
	Tipo           string          `json:"tipo"`
	CreadoEn       time.Time       `json:"creado_en"`
	DependeDe      []shared.ID     `json:"depende_de"`
	Datos          json.RawMessage `json:"datos"`
}

type resultadoPush struct {
	ID        shared.ID           `json:"id"`
	Tipo      string              `json:"tipo"`
	Estado    string              `json:"estado"`
	EntidadID *shared.ID          `json:"entidad_id,omitempty"`
	Error     *respuesta.Problema `json:"error,omitempty"`
}

func (h Sync) Push(c *gin.Context) {
	var req struct {
		LoteID        shared.ID       `json:"lote_id"`
		DispositivoID shared.ID       `json:"dispositivo_id"`
		Operaciones   []operacionPush `json:"operaciones"`
	}
	if !leer(c, &req) {
		return
	}
	lote := app.Lote{ID: req.LoteID, DispositivoID: req.DispositivoID}
	for _, o := range req.Operaciones {
		lote.Operaciones = append(lote.Operaciones, domain.Operacion{ID: o.ID, SecuenciaLocal: o.SecuenciaLocal, Tipo: o.Tipo,
			CreadoEn: o.CreadoEn, DependeDe: o.DependeDe, Datos: o.Datos})
	}
	rs, recibido, err := h.Svc.Push(c.Request.Context(), lote)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	salida := make([]resultadoPush, len(rs))
	for i, r := range rs {
		salida[i] = resultadoPush{ID: r.OperacionID, Tipo: r.Tipo, Estado: string(r.Estado), EntidadID: r.EntidadID}
		if r.Error != nil {
			p := respuesta.Construir(r.Error, c.Request.URL.Path, c.GetString(respuesta.ClaveRequestID))
			salida[i].Error = &p
		}
	}
	c.JSON(http.StatusOK, gin.H{"lote_id": req.LoteID, "recibido_en": recibido, "resultados": salida})
}

// ---------------------------------------------------------------- Aplicadores

// aplicador ejecuta un tipo de operación offline con el mismo caso de uso (y
// la misma conversión de datos) que su endpoint online.
type aplicador struct {
	tipo, entidad, accion string
	fn                    func(ctx context.Context, datos json.RawMessage) (shared.ID, error)
}

func (a aplicador) Tipo() string              { return a.tipo }
func (a aplicador) Entidad() (string, string) { return a.entidad, a.accion }
func (a aplicador) Aplicar(ctx context.Context, d json.RawMessage) (shared.ID, error) {
	return a.fn(ctx, d)
}

func decodificar(datos json.RawMessage, v any) error {
	if err := json.Unmarshal(datos, v); err != nil {
		return shared.Validacion("Datos de la operación inválidos", shared.ErrorCampo{Campo: "datos", Mensaje: err.Error()})
	}
	return nil
}

func (k *conv) error() error {
	if len(k.errs) == 0 {
		return nil
	}
	return shared.Validacion("Valores inválidos en la operación", k.errs...)
}

// AplicadoresSync conecta cada tipo de operación de docs/sync-offline.md con su caso de uso.
func AplicadoresSync(ventas *ventasapp.Servicio, caja *cajaapp.Servicio, clientes *clientesapp.Servicio) []app.Aplicador {
	return []app.Aplicador{
		aplicador{"venta.crear", "VENTA", "CREAR", func(ctx context.Context, d json.RawMessage) (shared.ID, error) {
			var req openapi.VentaCrear
			if err := decodificar(d, &req); err != nil {
				return shared.ID{}, err
			}
			if err := exigirPermisoSync(ctx, "ventas.crear"); err != nil {
				return req.Id, err
			}
			k := &conv{}
			cmd := ventaCmd(k, req)
			cmd.DesdeSync = true
			if err := k.error(); err != nil {
				return req.Id, err
			}
			_, _, err := ventas.Registrar(ctx, cmd)
			return req.Id, err
		}},
		aplicador{"venta.anular", "VENTA", "ANULAR", func(ctx context.Context, d json.RawMessage) (shared.ID, error) {
			var req struct {
				openapi.AnularVentaRequest
				VentaID shared.ID `json:"venta_id"`
			}
			if err := decodificar(d, &req); err != nil {
				return shared.ID{}, err
			}
			if err := exigirPermisoSync(ctx, "ventas.anular"); err != nil {
				return req.VentaID, err
			}
			_, err := ventas.Anular(ctx, req.VentaID, req.Motivo, req.Reembolsar == nil || *req.Reembolsar)
			return req.VentaID, err
		}},
		aplicador{"venta.abonar", "VENTA", "ACTUALIZAR", func(ctx context.Context, d json.RawMessage) (shared.ID, error) {
			var req struct {
				openapi.PagoInput
				VentaID shared.ID `json:"venta_id"`
			}
			if err := decodificar(d, &req); err != nil {
				return shared.ID{}, err
			}
			if err := exigirPermisoSync(ctx, "ventas.credito"); err != nil {
				return req.VentaID, err
			}
			k := &conv{}
			p := pagoCmd(k, req.PagoInput)
			if err := k.error(); err != nil {
				return req.VentaID, err
			}
			_, err := ventas.Abonar(ctx, req.VentaID, p)
			return req.VentaID, err
		}},
		aplicador{"devolucion.crear", "DEVOLUCION", "CREAR", func(ctx context.Context, d json.RawMessage) (shared.ID, error) {
			var req struct {
				openapi.DevolucionCrear
				VentaID shared.ID `json:"venta_id"`
			}
			if err := decodificar(d, &req); err != nil {
				return shared.ID{}, err
			}
			if err := exigirPermisoSync(ctx, "ventas.devolucion"); err != nil {
				return req.Id, err
			}
			k := &conv{}
			cmd := devolucionCmd(k, req.DevolucionCrear)
			if err := k.error(); err != nil {
				return req.Id, err
			}
			_, _, err := ventas.Devolver(ctx, req.VentaID, cmd)
			return req.Id, err
		}},
		aplicador{"movimiento_caja.crear", "MOVIMIENTO_CAJA", "CREAR", func(ctx context.Context, d json.RawMessage) (shared.ID, error) {
			var req openapi.MovimientoCajaCrear
			if err := decodificar(d, &req); err != nil {
				return shared.ID{}, err
			}
			perm := "caja.ingreso"
			if string(req.Tipo) == "EGRESO" {
				perm = "caja.egreso"
			}
			if err := exigirPermisoSync(ctx, perm); err != nil {
				return req.Id, err
			}
			k := &conv{}
			cmd := movimientoCmd(k, req)
			if err := k.error(); err != nil {
				return req.Id, err
			}
			_, _, err := caja.RegistrarMovimiento(ctx, cmd)
			return req.Id, err
		}},
		// cliente.guardar: crea o, si el id ya existe, actualiza. Si el documento
		// ya existe con otro id, devuelve ese id para que el POS remapee.
		aplicador{"cliente.guardar", "CLIENTE", "CREAR", func(ctx context.Context, d json.RawMessage) (shared.ID, error) {
			var req openapi.ClienteInput
			if err := decodificar(d, &req); err != nil {
				return shared.ID{}, err
			}
			k := &conv{}
			cmd := clienteCmd(k, req)
			if err := k.error(); err != nil {
				return shared.ID{}, err
			}
			if req.Id != nil {
				if _, err := clientes.Obtener(ctx, *req.Id); err == nil {
					if err := exigirPermisoSync(ctx, "clientes.editar"); err != nil {
						return *req.Id, err
					}
					cmd.ID = nil
					c, err := clientes.Actualizar(ctx, *req.Id, cmd)
					return c.ID, err
				}
			}
			if err := exigirPermisoSync(ctx, "clientes.crear"); err != nil {
				if req.Id != nil {
					return *req.Id, err
				}
				return shared.ID{}, err
			}
			c, _, err := clientes.Crear(ctx, cmd)
			return c.ID, err
		}},
		// jornada.abrir: si la sucursal ya tiene otra jornada abierta (abierta
		// online), se fusiona: APLICADA con el id de la existente.
		aplicador{"jornada.abrir", "JORNADA", "CREAR", func(ctx context.Context, d json.RawMessage) (shared.ID, error) {
			var req openapi.JornadaAbrir
			if err := decodificar(d, &req); err != nil {
				return shared.ID{}, err
			}
			if err := exigirPermisoSync(ctx, "jornadas.abrir"); err != nil {
				return req.Id, err
			}
			k := &conv{}
			cmd := cajaapp.AbrirJornada{ID: req.Id, MontoInicial: k.decP("monto_inicial", req.MontoInicial), FechaOperacion: fechaP(req.FechaOperacion)}
			if err := k.error(); err != nil {
				return req.Id, err
			}
			j, _, err := caja.AbrirJornada(ctx, cmd)
			if err != nil && shared.Como(err).Codigo == shared.CodigoDuplicado {
				if actual, e := caja.JornadaActual(ctx); e == nil {
					return actual.ID, nil
				}
			}
			if err != nil {
				return req.Id, err
			}
			return j.ID, nil
		}},
		aplicador{"jornada.cerrar", "JORNADA", "CERRAR", func(ctx context.Context, d json.RawMessage) (shared.ID, error) {
			var req struct {
				JornadaID     shared.ID `json:"jornada_id"`
				Observaciones *string   `json:"observaciones"`
			}
			if err := decodificar(d, &req); err != nil {
				return shared.ID{}, err
			}
			if err := exigirPermisoSync(ctx, "jornadas.cerrar"); err != nil {
				return req.JornadaID, err
			}
			_, err := caja.CerrarJornada(ctx, req.JornadaID, texto(req.Observaciones))
			return req.JornadaID, err
		}},
		aplicador{"turno.abrir", "TURNO_CAJA", "CREAR", func(ctx context.Context, d json.RawMessage) (shared.ID, error) {
			var req openapi.TurnoAbrir
			if err := decodificar(d, &req); err != nil {
				return shared.ID{}, err
			}
			if err := exigirPermisoSync(ctx, "turnos.abrir"); err != nil {
				return req.Id, err
			}
			k := &conv{}
			cmd := cajaapp.AbrirTurno{ID: req.Id, CajaID: req.CajaId, MontoInicial: k.decP("monto_inicial", req.MontoInicial)}
			if err := k.error(); err != nil {
				return req.Id, err
			}
			_, _, err := caja.AbrirTurno(ctx, cmd)
			return req.Id, err
		}},
		aplicador{"turno.cerrar", "TURNO_CAJA", "CERRAR", func(ctx context.Context, d json.RawMessage) (shared.ID, error) {
			var req struct {
				openapi.TurnoCerrar
				TurnoID shared.ID `json:"turno_id"`
			}
			if err := decodificar(d, &req); err != nil {
				return shared.ID{}, err
			}
			if err := exigirPermisoSync(ctx, "turnos.cerrar"); err != nil {
				return req.TurnoID, err
			}
			k := &conv{}
			cmd := cerrarTurnoCmd(k, req.TurnoID, req.TurnoCerrar)
			if err := k.error(); err != nil {
				return req.TurnoID, err
			}
			_, err := caja.CerrarTurno(ctx, cmd)
			return req.TurnoID, err
		}},
	}
}
