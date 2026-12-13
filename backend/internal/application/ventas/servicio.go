// Package ventas implementa los casos de uso del POS y del historial de
// ventas: registrar (online u offline, idempotente), consultar, abonar,
// anular y devolver.
package ventas

import (
	"context"
	"fmt"
	"time"

	"culturafit/backend/internal/application"
	cajaapp "culturafit/backend/internal/application/caja"
	"culturafit/backend/internal/application/contexto"
	"culturafit/backend/internal/domain/auth"
	"culturafit/backend/internal/domain/caja"
	"culturafit/backend/internal/domain/shared"
	domain "culturafit/backend/internal/domain/ventas"
)

const (
	permisoPrecioLibre = "ventas.precio_libre"
	permisoDescuento   = "ventas.descuento"
	permisoCredito     = "ventas.credito"
)

type Dependencias struct {
	Tx       application.TxManager
	Ventas   domain.Repositorio
	Caja     *cajaapp.Servicio
	CajaRepo caja.Repositorio
	Contexto contexto.Consultas
	Reloj    application.Reloj
	// Empleados acota el historial de un cliente a las sucursales del usuario.
	Empleados auth.EmpleadoRepositorio
	// SecretoTicket firma los enlaces públicos de tickets (/t/{token}).
	SecretoTicket []byte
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

func campo(c, m string) shared.ErrorCampo { return shared.ErrorCampo{Campo: c, Mensaje: m} }

func esNoEncontrado(err error) bool {
	return err != nil && shared.Como(err).Tipo == shared.TipoNoEncontrado
}

func esDuplicado(err error) bool {
	return err != nil && shared.Como(err).Codigo == shared.CodigoDuplicado
}

func exigir(a shared.Actor, permiso, motivo string) error {
	if a.Tiene(permiso) {
		return nil
	}
	return shared.SinPermiso(shared.CodigoSinPermiso, motivo+" requiere el permiso "+permiso)
}

func serieInvalida(msg string) error { return shared.ReglaNegocio(shared.CodigoSerieInvalida, msg) }

func cajaCerrada(msg string) error { return shared.ReglaNegocio(shared.CodigoCajaCerrada, msg) }

// ---------------------------------------------------------------- Registrar

type LineaCmd struct {
	VarianteID     *shared.ID
	Descripcion    string
	Cantidad       shared.Decimal
	PrecioUnitario shared.Decimal
	Descuento      shared.Decimal
	UnidadMedida   string
}

type PagoCmd struct {
	ID            *shared.ID
	MetodoPagoID  shared.ID
	Monto         shared.Decimal
	MontoRecibido *shared.Decimal
	Referencia    string
}

type ClienteCmd struct {
	TipoDocumento   string
	NumeroDocumento string
	Nombre          string
	Direccion       string
	Guardar         bool
}

// RegistrarVenta llega del POS (online u offline).
type RegistrarVenta struct {
	ID              shared.ID
	SerieID         *shared.ID
	Numero          *int
	TurnoID         *shared.ID
	ClienteID       *shared.ID
	Cliente         *ClienteCmd
	VendedorID      *shared.ID
	Origen          string
	EsOffline       bool
	DesdeSync       bool
	FechaEmision    *time.Time
	DescuentoGlobal shared.Decimal
	Observaciones   string
	Lineas          []LineaCmd
	Pagos           []PagoCmd
	TotalEsperado   shared.Decimal
}

// Registrar procesa una venta en una sola transacción: recalcula totales
// (deben coincidir con total_esperado), resuelve cliente, turno, serie
// y número, inserta la venta en BORRADOR con líneas y pagos y la confirma con
// fn_confirmar_venta (stock FEFO). Reenviar el mismo id
// devuelve la venta existente (existente = true).
func (s *Servicio) Registrar(ctx context.Context, cmd RegistrarVenta) (domain.Venta, bool, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Venta{}, false, err
	}
	if previa, ok, err := s.ventaExistente(ctx, a, cmd.ID); ok || err != nil {
		return previa, ok, err
	}

	v := domain.Venta{ID: cmd.ID, EmpresaID: a.EmpresaID, SucursalID: a.SucursalID, UsuarioID: a.UsuarioID,
		Origen: "POS", EsOffline: cmd.EsOffline, Moneda: "PEN", Estado: domain.Borrador, FechaEmision: s.d.Reloj.Ahora(),
		DescuentoGlobal: cmd.DescuentoGlobal, Observaciones: cmd.Observaciones}
	if cmd.Origen != "" {
		v.Origen = cmd.Origen
	}
	if cmd.EsOffline {
		if cmd.FechaEmision == nil || cmd.SerieID == nil || cmd.Numero == nil {
			return v, false, shared.Validacion("Una venta offline trae serie_id, numero y fecha_emision del POS",
				campo("serie_id", "obligatorio offline"), campo("numero", "obligatorio offline"), campo("fecha_emision", "obligatorio offline"))
		}
		if *cmd.Numero <= 0 {
			return v, false, shared.Validacion("El número de comprobante offline debe ser mayor a cero",
				campo("numero", "debe ser mayor a cero"))
		}
		if cmd.FechaEmision.After(s.d.Reloj.Ahora().Add(5 * time.Minute)) {
			return v, false, shared.Validacion("La fecha de emisión offline no puede estar en el futuro",
				campo("fecha_emision", "fecha futura"))
		}
		v.FechaEmision = *cmd.FechaEmision
	} else if cmd.Numero != nil {
		return v, false, shared.Validacion("El número lo asigna el servidor en ventas online", campo("numero", "solo ventas offline"))
	}
	v.FechaNegocio = shared.FechaNegocio(v.FechaEmision)
	if a.DispositivoID != (shared.ID{}) {
		dis := a.DispositivoID
		v.DispositivoID = &dis
	}
	if v.DescuentoGlobal.IsPositive() {
		if err := exigir(a, permisoDescuento, "Aplicar un descuento"); err != nil {
			return v, false, err
		}
	}

	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		empresa, err := s.d.Contexto.Empresa(ctx, a.EmpresaID)
		if err != nil {
			return err
		}
		cfg := empresa.Configuracion
		if err := s.armarLineas(ctx, a, &v, cmd.Lineas, v.EsOffline && (cmd.DesdeSync || a.DispositivoID != (shared.ID{}))); err != nil {
			return err
		}
		if err := domain.Calcular(&v); err != nil {
			return err
		}
		if err := v.VerificarTotal(cmd.TotalEsperado); err != nil {
			return err
		}
		if err := s.resolverCliente(ctx, a, &v, cmd); err != nil {
			return err
		}
		if cmd.VendedorID != nil {
			if _, ok, err := s.d.Ventas.EsEmpleado(ctx, a.EmpresaID, *cmd.VendedorID); err != nil {
				return err
			} else if !ok {
				return shared.Validacion("Vendedor inexistente", campo("vendedor_id", "no es empleado activo de la empresa"))
			}
			v.VendedorID = cmd.VendedorID
		}

		t, err := s.d.Caja.TurnoOperativo(ctx, cmd.TurnoID, cmd.EsOffline, cmd.FechaEmision)
		if err != nil {
			return err
		}
		if t != nil {
			v.TurnoCajaID, v.CajaID, v.JornadaID = &t.ID, &t.CajaID, t.JornadaID
		}
		if v.JornadaID == nil {
			if j, err := s.d.CajaRepo.JornadaAbierta(ctx, a.SucursalID); err == nil {
				v.JornadaID = &j.ID
			} else if !esNoEncontrado(err) {
				return err
			}
		}
		if err := s.numerar(ctx, a, &v, cmd); err != nil {
			return err
		}
		if err := s.armarPagos(ctx, a, &v, cmd.Pagos); err != nil {
			return err
		}
		if err := s.d.Ventas.Insertar(ctx, v); err != nil {
			return err
		}
		permitirNeg := cfg.PermitirStockNegativo || (v.EsOffline && (cmd.DesdeSync || a.DispositivoID != (shared.ID{})))
		return s.d.Ventas.Confirmar(ctx, v.ID, permitirNeg)
	})
	if esDuplicado(err) { // reenvío concurrente con el mismo id
		if previa, ok, errEx := s.ventaExistente(ctx, a, cmd.ID); errEx != nil {
			return domain.Venta{}, false, errEx
		} else if ok {
			return previa, true, nil
		}
	}
	if err != nil {
		return domain.Venta{}, false, err
	}
	v, err = s.d.Ventas.PorID(ctx, a.EmpresaID, v.ID)
	return v, false, err
}

func (s *Servicio) ventaExistente(ctx context.Context, a shared.Actor, id shared.ID) (domain.Venta, bool, error) {
	v, err := s.d.Ventas.PorID(ctx, a.EmpresaID, id)
	if esNoEncontrado(err) {
		return v, false, nil
	}
	if err != nil {
		return v, false, err
	}
	return v, true, cajaapp.EnSucursal(a, v.SucursalID)
}

// armarLineas toma descripción y código del catálogo. Un
// precio distinto al de lista (o un producto libre) exige ventas.precio_libre;
// un descuento, ventas.descuento.
func (s *Servicio) armarLineas(ctx context.Context, a shared.Actor, v *domain.Venta, lineas []LineaCmd, offlineConfiable bool) error {
	var ids []shared.ID
	for _, l := range lineas {
		if l.VarianteID != nil {
			ids = append(ids, *l.VarianteID)
		}
	}
	vars, err := s.d.Ventas.Variantes(ctx, a.EmpresaID, a.SucursalID, ids)
	if err != nil {
		return err
	}
	for i, lc := range lineas {
		c := fmt.Sprintf("lineas[%d]", i)
		l := domain.Linea{ID: shared.NuevoID(), Cantidad: lc.Cantidad, PrecioUnitario: lc.PrecioUnitario, Descuento: lc.Descuento,
			UnidadMedida: lc.UnidadMedida, Descripcion: lc.Descripcion}
		if l.Descuento.IsPositive() {
			if err := exigir(a, permisoDescuento, "Aplicar un descuento"); err != nil {
				return err
			}
		}
		if lc.VarianteID == nil {
			if err := exigir(a, permisoPrecioLibre, "Vender un producto libre"); err != nil {
				return err
			}
			if l.Descripcion == "" {
				return shared.Validacion("Un producto libre necesita descripción", campo(c+".descripcion", "obligatoria sin variante_id"))
			}
			if l.UnidadMedida == "" {
				l.UnidadMedida = "UND"
			}
		} else {
			vv, ok := vars[*lc.VarianteID]
			if !ok {
				return shared.Validacion("Variante inexistente", campo(c+".variante_id", lc.VarianteID.String()))
			}
			if vv.Linea == "INSUMO" {
				return shared.ReglaNegocio(shared.CodigoReglaNegocio, "Los insumos ("+vv.Descripcion+") no se venden directamente")
			}
			if !offlineConfiable {
				if !vv.Activa {
					return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El producto "+vv.Descripcion+" está inactivo")
				}
				if !l.PrecioUnitario.Equal(vv.PrecioLista) {
					if err := exigir(a, permisoPrecioLibre, fmt.Sprintf("Vender %s a un precio distinto al de lista (%s)",
						vv.Descripcion, vv.PrecioLista.StringFixed(2))); err != nil {
						return err
					}
				}
			}
			pid := vv.ProductoID
			l.VarianteID, l.ProductoID, l.Codigo, l.Descripcion = &vv.ID, &pid, vv.Codigo, vv.Descripcion
			l.UnidadMedida = vv.UnidadMedida
		}
		// Unidades, paquetes y scoops se venden enteros (no medio shaker); kilos, litros, etc. sí admiten fracción
		if !offlineConfiable && unidadEntera(l.UnidadMedida) && !l.Cantidad.IsInteger() {
			return shared.Validacion(fmt.Sprintf("%s se vende por unidades enteras", l.Descripcion),
				campo(c+".cantidad", "sin decimales para la unidad "+l.UnidadMedida))
		}
		v.Lineas = append(v.Lineas, l)
	}
	return nil
}

// resolverCliente: cliente registrado o datos del adquiriente; con `guardar`
// (por defecto) y documento, se crea o actualiza en el CRM.
func (s *Servicio) resolverCliente(ctx context.Context, a shared.Actor, v *domain.Venta, cmd RegistrarVenta) error {
	switch {
	case cmd.ClienteID != nil:
		c, err := s.d.Ventas.Cliente(ctx, a.EmpresaID, *cmd.ClienteID)
		if esNoEncontrado(err) {
			return shared.Validacion("Cliente inexistente", campo("cliente_id", "no pertenece a la empresa"))
		}
		if err != nil {
			return err
		}
		v.Cliente = &c
	case cmd.Cliente != nil:
		c := domain.Cliente{TipoDocumento: cmd.Cliente.TipoDocumento, NumeroDocumento: cmd.Cliente.NumeroDocumento,
			Nombre: cmd.Cliente.Nombre, Direccion: cmd.Cliente.Direccion}
		if cmd.Cliente.Guardar && c.NumeroDocumento != "" && c.TipoDocumento != "0" {
			id, err := s.d.Ventas.GuardarCliente(ctx, a.EmpresaID, a.SucursalID, c)
			if err != nil {
				return err
			}
			c.ID = &id
		}
		v.Cliente = &c
	}
	return nil
}

// numerar: offline, la serie y el número vienen de la caja del dispositivo;
// online, se usa la serie indicada o la de la caja del turno y se reserva el
// siguiente correlativo (fn_siguiente_correlativo).
func (s *Servicio) numerar(ctx context.Context, a shared.Actor, v *domain.Venta, cmd RegistrarVenta) error {
	var serie domain.Serie
	var err error
	if cmd.SerieID != nil {
		serie, err = s.d.Ventas.Serie(ctx, a.EmpresaID, *cmd.SerieID)
		if esNoEncontrado(err) {
			return shared.Validacion("Serie inexistente", campo("serie_id", "no pertenece a la empresa"))
		}
		if err != nil {
			return err
		}
		switch {
		case serie.SucursalID != v.SucursalID:
			return serieInvalida("La serie " + serie.Serie + " es de otra sucursal")
		case !serie.Activa && !cmd.EsOffline:
			return serieInvalida("La serie " + serie.Serie + " está inactiva")
		case serie.CajaID != nil && v.CajaID != nil && *serie.CajaID != *v.CajaID:
			return serieInvalida("La serie " + serie.Serie + " pertenece a otra caja")
		}
	} else {
		serie, err = s.d.Ventas.SerieDeCaja(ctx, v.SucursalID, v.CajaID)
		if esNoEncontrado(err) {
			return serieInvalida("No hay una serie activa para la caja")
		}
		if err != nil {
			return err
		}
	}
	v.SerieID, v.Serie = serie.ID, serie.Serie
	if cmd.EsOffline {
		v.Numero = *cmd.Numero
		return nil
	}
	v.Numero, err = s.d.Ventas.SiguienteNumero(ctx, serie.ID)
	return err
}

func (s *Servicio) armarPagos(ctx context.Context, a shared.Actor, v *domain.Venta, pagos []PagoCmd) error {
	metodos, err := s.metodos(ctx, a)
	if err != nil {
		return err
	}
	for i, pc := range pagos {
		p, err := s.pago(a, metodos, pc, fmt.Sprintf("pagos[%d]", i), v.EsOffline)
		if err != nil {
			return err
		}
		p.TurnoCajaID, p.Fecha, p.FechaNegocio = v.TurnoCajaID, v.FechaEmision, v.FechaNegocio
		v.Pagos = append(v.Pagos, p)
	}
	pagado, err := v.AplicarPagos()
	if err != nil {
		return err
	}
	if pagado.LessThan(v.Total) {
		if err := exigir(a, permisoCredito, "Vender al crédito"); err != nil {
			return err
		}
		if v.Cliente == nil || v.Cliente.ID == nil {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "Una venta con saldo pendiente requiere un cliente registrado")
		}
	}
	return nil
}

func (s *Servicio) metodos(ctx context.Context, a shared.Actor) (map[shared.ID]contexto.MetodoPago, error) {
	ms, err := s.d.Contexto.MetodosPago(ctx, a.EmpresaID, a.SucursalID)
	if err != nil {
		return nil, err
	}
	res := make(map[shared.ID]contexto.MetodoPago, len(ms))
	for _, m := range ms {
		res[m.ID] = m
	}
	return res, nil
}

// pago valida el método (habilitado en la sucursal), el vuelto (solo efectivo)
// y la referencia (Yape/Plin/voucher; offline no se exige: ya se cobró).
func (s *Servicio) pago(a shared.Actor, metodos map[shared.ID]contexto.MetodoPago, pc PagoCmd, c string, offline bool) (domain.Pago, error) {
	m, ok := metodos[pc.MetodoPagoID]
	if !ok || !m.Habilitado {
		return domain.Pago{}, shared.Validacion("Método de pago no habilitado en la sucursal", campo(c+".metodo_pago_id", pc.MetodoPagoID.String()))
	}
	if pc.MontoRecibido != nil && !m.PermiteVuelto {
		return domain.Pago{}, shared.Validacion("Solo el efectivo admite monto recibido y vuelto", campo(c+".monto_recibido", "solo efectivo"))
	}
	if m.RequiereReferencia && pc.Referencia == "" && !offline {
		return domain.Pago{}, shared.Validacion("Indique el número de operación de "+m.Nombre, campo(c+".referencia", "obligatoria"))
	}
	p := domain.Pago{ID: shared.NuevoID(), MetodoPagoID: m.ID, Metodo: m.Nombre, TipoMetodo: m.Tipo, Monto: pc.Monto,
		MontoRecibido: pc.MontoRecibido, Referencia: pc.Referencia, UsuarioID: a.UsuarioID}
	if pc.ID != nil {
		p.ID = *pc.ID
	}
	return p, nil
}

// ---------------------------------------------------------------- Consultas

func (s *Servicio) Obtener(ctx context.Context, id shared.ID) (domain.Venta, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Venta{}, err
	}
	v, err := s.d.Ventas.PorID(ctx, a.EmpresaID, id)
	if err != nil {
		return domain.Venta{}, err
	}
	return v, cajaapp.EnSucursal(a, v.SucursalID)
}

func (s *Servicio) Listar(ctx context.Context, f domain.FiltroVentas) (application.Pagina[domain.Venta], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.Venta]{}, err
	}
	f.EmpresaID, f.SucursalID = a.EmpresaID, a.SucursalID
	if cajaapp.SoloSuCaja(a) && !f.ConSaldo && f.TurnoID != nil {
		// Reporte de cierre: el cajero ve todas las ventas de una apertura que él abrió
		if err := cajaapp.TurnoPropio(ctx, s.d.CajaRepo, a, *f.TurnoID); err != nil {
			return application.Pagina[domain.Venta]{}, err
		}
		f.UsuarioID, f.Sucursales = nil, nil
	} else if cajaapp.SoloSuCaja(a) && !f.ConSaldo {
		// El cajero solo ve sus ventas de la caja abierta (salvo los créditos por cobrar)
		t, err := cajaapp.TurnoAbiertoEn(ctx, s.d.CajaRepo, a)
		if err != nil || t == nil {
			return application.Pagina[domain.Venta]{Items: []domain.Venta{}}, err
		}
		f.TurnoID, f.UsuarioID, f.Sucursales = &t.ID, &a.UsuarioID, nil
	}
	items, sig, err := s.d.Ventas.Listar(ctx, f)
	return application.Pagina[domain.Venta]{Items: items, Siguiente: sig}, err
}

// ComprasCliente lista las ventas de un cliente en todas las sucursales
// asignadas al usuario (los clientes se comparten entre sucursales).
func (s *Servicio) ComprasCliente(ctx context.Context, clienteID shared.ID, limite int, cursor string) (application.Pagina[domain.Venta], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.Venta]{}, err
	}
	f := domain.FiltroVentas{EmpresaID: a.EmpresaID, ClienteID: &clienteID, Limite: limite, Cursor: cursor, Sucursales: []shared.ID{}}
	switch {
	case s.d.Empleados != nil:
		emp, err := s.d.Empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, a.EmpresaID)
		if err != nil {
			return application.Pagina[domain.Venta]{}, err
		}
		f.Sucursales = emp.Sucursales
	case a.SucursalID != (shared.ID{}):
		f.Sucursales = []shared.ID{a.SucursalID}
	}
	items, sig, err := s.d.Ventas.Listar(ctx, f)
	return application.Pagina[domain.Venta]{Items: items, Siguiente: sig}, err
}

// Resumen: KPIs del historial entre dos fechas de negocio (por defecto, hoy).
func (s *Servicio) Resumen(ctx context.Context, desde, hasta *time.Time) (domain.Resumen, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Resumen{}, err
	}
	hoy := shared.FechaNegocio(s.d.Reloj.Ahora())
	h := hoy
	if hasta != nil {
		h = *hasta
	}
	dsd := h
	if desde != nil {
		dsd = *desde
		if hasta == nil && dsd.After(h) {
			h = dsd
		}
	}
	if dsd.After(h) {
		return domain.Resumen{}, shared.Validacion("Rango de fechas inválido", campo("query.desde", "posterior a hasta"))
	}
	if cajaapp.SoloSuCaja(a) {
		t, err := cajaapp.TurnoAbiertoEn(ctx, s.d.CajaRepo, a)
		if err != nil || t == nil {
			return domain.Resumen{}, err
		}
		desdeT := shared.FechaNegocio(t.AbiertoEn)
		return s.d.Ventas.Resumen(ctx, a.EmpresaID, a.SucursalID, desdeT, hoy, &t.ID, &a.UsuarioID)
	}
	return s.d.Ventas.Resumen(ctx, a.EmpresaID, a.SucursalID, dsd, h, nil, nil)
}

// ---------------------------------------------------------------- Abonos, anulación y devoluciones

// Abonar registra un pago a una venta al crédito en el turno abierto.
// Reenviar el mismo id de pago no lo duplica.
func (s *Servicio) Abonar(ctx context.Context, ventaID shared.ID, pc PagoCmd) (domain.Venta, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Venta{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		v, err := s.d.Ventas.PorID(ctx, a.EmpresaID, ventaID)
		if err != nil {
			return err
		}
		if err := cajaapp.EnSucursal(a, v.SucursalID); err != nil {
			return err
		}
		if pc.ID != nil {
			for _, p := range v.Pagos {
				if p.ID == *pc.ID {
					return nil
				}
			}
		}
		if v.Estado != domain.Completada {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "Solo se abonan ventas COMPLETADAS")
		}
		if !v.SaldoPendiente.IsPositive() {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "La venta no tiene saldo pendiente")
		}
		if !pc.Monto.IsPositive() {
			return shared.Validacion("Monto inválido", campo("monto", "debe ser mayor que cero"))
		}
		if pc.Monto.GreaterThan(v.SaldoPendiente) {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El abono ("+pc.Monto.StringFixed(2)+
				") supera el saldo pendiente ("+v.SaldoPendiente.StringFixed(2)+")")
		}
		if pc.MontoRecibido != nil && pc.MontoRecibido.LessThan(pc.Monto) {
			return shared.Validacion("El monto recibido es menor que el abono", campo("monto_recibido", "≥ monto"))
		}
		metodos, err := s.metodos(ctx, a)
		if err != nil {
			return err
		}
		p, err := s.pago(a, metodos, pc, "pago", false)
		if err != nil {
			return err
		}
		t, err := s.d.Caja.TurnoOperativo(ctx, nil, false, nil)
		if err != nil {
			return err
		}
		if t != nil {
			p.TurnoCajaID = &t.ID
		}
		p.Fecha = s.d.Reloj.Ahora()
		p.FechaNegocio = shared.FechaNegocio(p.Fecha)
		return s.d.Ventas.InsertarPago(ctx, a.EmpresaID, v.SucursalID, v.ID, p)
	})
	if err != nil {
		return domain.Venta{}, err
	}
	return s.d.Ventas.PorID(ctx, a.EmpresaID, ventaID)
}

// Anular: anulación total con fn_anular_venta (reingresa stock a los mismos
// lotes y, si se reembolsa, registra el egreso por método en el turno abierto).
func (s *Servicio) Anular(ctx context.Context, ventaID shared.ID, motivo string, reembolsar bool) (domain.Venta, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Venta{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		v, err := s.d.Ventas.PorID(ctx, a.EmpresaID, ventaID)
		if err != nil {
			return err
		}
		if err := cajaapp.EnSucursal(a, v.SucursalID); err != nil {
			return err
		}
		if v.Estado == domain.Anulada {
			return shared.Conflicto(shared.CodigoYaAplicado, "La venta ya está anulada")
		}
		var turno *shared.ID
		if reembolsar && v.TotalPagado.IsPositive() {
			t, err := s.d.Caja.TurnoOperativo(ctx, nil, false, nil)
			if err != nil {
				return err
			}
			if t == nil {
				return cajaCerrada("Para reembolsar lo cobrado abra la caja")
			}
			turno = &t.ID
		}
		return s.d.Ventas.Anular(ctx, v.ID, a.UsuarioID, motivo, turno)
	})
	if err != nil {
		return domain.Venta{}, err
	}
	return s.d.Ventas.PorID(ctx, a.EmpresaID, ventaID)
}

type ReembolsoCmd struct {
	MetodoPagoID shared.ID
	Monto        shared.Decimal
}

type DevolucionCmd struct {
	ID             shared.ID
	Tipo           string
	Motivo         string
	ReintegraStock bool
	Lineas         []domain.LineaDevolucion
	Reembolso      *ReembolsoCmd
}

// Devolver registra una devolución total o parcial (idempotente por id):
// reintegra stock con fn_aplicar_inventario_devolucion y, si hay reembolso,
// registra el egreso de caja en el turno abierto.
func (s *Servicio) Devolver(ctx context.Context, ventaID shared.ID, cmd DevolucionCmd) (domain.Devolucion, bool, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Devolucion{}, false, err
	}
	if previa, ok, err := s.devolucionExistente(ctx, a, ventaID, cmd.ID); ok || err != nil {
		return previa, ok, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		v, err := s.d.Ventas.PorID(ctx, a.EmpresaID, ventaID)
		if err != nil {
			return err
		}
		if err := cajaapp.EnSucursal(a, v.SucursalID); err != nil {
			return err
		}
		d := domain.Devolucion{ID: cmd.ID, EmpresaID: a.EmpresaID, VentaID: v.ID, SucursalID: v.SucursalID, UsuarioID: a.UsuarioID,
			Tipo: cmd.Tipo, Motivo: cmd.Motivo, ReintegraStock: cmd.ReintegraStock,
			Lineas: cmd.Lineas, Fecha: s.d.Reloj.Ahora(), Estado: "REGISTRADA", Documento: v.NumeroCompleto()}
		if cmd.Reembolso != nil {
			metodos, err := s.metodos(ctx, a)
			if err != nil {
				return err
			}
			if m, ok := metodos[cmd.Reembolso.MetodoPagoID]; !ok || !m.Habilitado {
				return shared.Validacion("Método de reembolso no habilitado en la sucursal", campo("reembolso.metodo_pago_id", cmd.Reembolso.MetodoPagoID.String()))
			}
			d.MetodoReembolsoID, d.MontoReembolsado = &cmd.Reembolso.MetodoPagoID, cmd.Reembolso.Monto
		}
		if err := v.PrepararDevolucion(&d); err != nil {
			return err
		}
		if d.MontoReembolsado.IsPositive() {
			t, err := s.d.Caja.TurnoOperativo(ctx, nil, false, nil)
			if err != nil {
				return err
			}
			if t == nil {
				return cajaCerrada("Para reembolsar abra la caja")
			}
			d.TurnoCajaID, d.JornadaID = &t.ID, t.JornadaID
		}
		if err := s.d.Ventas.InsertarDevolucion(ctx, d); err != nil {
			return err
		}
		if d.ReintegraStock {
			return s.d.Ventas.AplicarInventarioDevolucion(ctx, d.ID)
		}
		return nil
	})
	if esDuplicado(err) {
		if previa, ok, errEx := s.devolucionExistente(ctx, a, ventaID, cmd.ID); errEx != nil {
			return domain.Devolucion{}, false, errEx
		} else if ok {
			return previa, true, nil
		}
	}
	if err != nil {
		return domain.Devolucion{}, false, err
	}
	d, err := s.d.Ventas.Devolucion(ctx, a.EmpresaID, cmd.ID)
	return d, false, err
}

func (s *Servicio) devolucionExistente(ctx context.Context, a shared.Actor, ventaID, id shared.ID) (domain.Devolucion, bool, error) {
	d, err := s.d.Ventas.Devolucion(ctx, a.EmpresaID, id)
	if esNoEncontrado(err) {
		return d, false, nil
	}
	if err != nil {
		return d, false, err
	}
	if d.VentaID != ventaID {
		return d, false, shared.Conflicto(shared.CodigoDuplicado, "El id de la devolución ya se usó en otra venta")
	}
	return d, true, cajaapp.EnSucursal(a, d.SucursalID)
}

func unidadEntera(u string) bool {
	switch u {
	case "UND", "PAQ", "SRV":
		return true
	}
	return false
}
