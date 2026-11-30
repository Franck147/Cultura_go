package cxp

import (
	"context"
	"fmt"
	"strings"
	"time"

	"culturafit/backend/internal/application"
	cajaapp "culturafit/backend/internal/application/caja"
	"culturafit/backend/internal/domain/catalogo"
	domainCaja "culturafit/backend/internal/domain/caja"
	domain "culturafit/backend/internal/domain/cxp"
	"culturafit/backend/internal/domain/shared"
)

type Dependencias struct {
	Tx       application.TxManager
	CXP      domain.Repositorio
	Catalogo catalogo.Repositorio
	Caja     *cajaapp.Servicio
	Reloj    application.Reloj
}

type Servicio struct{ d Dependencias }

func NuevoServicio(d Dependencias) *Servicio {
	if d.Reloj == nil {
		d.Reloj = application.RelojSistema{}
	}
	return &Servicio{d: d}
}

type CrearCmd struct {
	ProveedorID         shared.ID
	CompraID            *shared.ID
	DocumentoReferencia string
	Concepto            string
	FechaEmision        time.Time
	FechaVencimiento    *time.Time
	MontoTotal          shared.Decimal
	Observaciones       string
}

type RegistrarPagoCmd struct {
	MetodoPagoID        shared.ID
	Monto               shared.Decimal
	Referencia          string
	Observacion         string
	RegistrarEgresoCaja bool
}

func (s *Servicio) Listar(ctx context.Context, f domain.Filtro) (application.Pagina[domain.CuentaPorPagar], domain.ResumenKPI, error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.CuentaPorPagar]{}, domain.ResumenKPI{}, err
	}
	f.EmpresaID, f.SucursalID = a.EmpresaID, a.SucursalID
	items, sig, err := s.d.CXP.Listar(ctx, f)
	if err != nil {
		return application.Pagina[domain.CuentaPorPagar]{}, domain.ResumenKPI{}, err
	}
	resumen, err := s.d.CXP.Resumen(ctx, a.EmpresaID, a.SucursalID)
	return application.Pagina[domain.CuentaPorPagar]{Items: items, Siguiente: sig}, resumen, err
}

func (s *Servicio) Obtener(ctx context.Context, id shared.ID) (domain.CuentaPorPagar, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.CuentaPorPagar{}, err
	}
	c, err := s.d.CXP.PorID(ctx, a.EmpresaID, id)
	if err != nil {
		return domain.CuentaPorPagar{}, err
	}
	return c, cajaapp.EnSucursal(a, c.SucursalID)
}

func (s *Servicio) Crear(ctx context.Context, cmd CrearCmd) (domain.CuentaPorPagar, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.CuentaPorPagar{}, err
	}
	if !cmd.MontoTotal.IsPositive() {
		return domain.CuentaPorPagar{}, shared.Validacion("Monto total inválido", shared.ErrorCampo{Campo: "monto_total", Mensaje: "debe ser mayor a cero"})
	}
	concepto := strings.TrimSpace(cmd.Concepto)
	if concepto == "" {
		return domain.CuentaPorPagar{}, shared.Validacion("Concepto requerido", shared.ErrorCampo{Campo: "concepto", Mensaje: "obligatorio"})
	}
	c := domain.CuentaPorPagar{
		ID: shared.NuevoID(), EmpresaID: a.EmpresaID, SucursalID: a.SucursalID,
		ProveedorID: cmd.ProveedorID, CompraID: cmd.CompraID,
		DocumentoReferencia: strings.TrimSpace(cmd.DocumentoReferencia),
		Concepto: concepto, FechaEmision: cmd.FechaEmision, FechaVencimiento: cmd.FechaVencimiento,
		Moneda: "PEN", MontoTotal: cmd.MontoTotal, Estado: domain.EstadoPendiente,
		Observaciones: strings.TrimSpace(cmd.Observaciones), UsuarioID: a.UsuarioID,
	}
	if c.FechaEmision.IsZero() {
		c.FechaEmision = shared.FechaNegocio(s.d.Reloj.Ahora())
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if _, err := s.d.Catalogo.ProveedorPorID(ctx, a.EmpresaID, cmd.ProveedorID); err != nil {
			if shared.Como(err).Tipo == shared.TipoNoEncontrado {
				return shared.Validacion("Proveedor inexistente", shared.ErrorCampo{Campo: "proveedor_id", Mensaje: "no pertenece a la empresa"})
			}
			return err
		}
		if cmd.CompraID != nil {
			ok, err := s.d.CXP.CompraEnSucursal(ctx, a.EmpresaID, a.SucursalID, *cmd.CompraID)
			if err != nil {
				return err
			}
			if !ok {
				return shared.Validacion("Compra inexistente", shared.ErrorCampo{Campo: "compra_id", Mensaje: "no pertenece a la sucursal activa"})
			}
		}
		return s.d.CXP.Crear(ctx, c)
	})
	if err != nil {
		return domain.CuentaPorPagar{}, err
	}
	return s.d.CXP.PorID(ctx, a.EmpresaID, c.ID)
}

func (s *Servicio) RegistrarPago(ctx context.Context, id shared.ID, cmd RegistrarPagoCmd) (domain.CuentaPorPagar, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.CuentaPorPagar{}, err
	}
	if !cmd.Monto.IsPositive() {
		return domain.CuentaPorPagar{}, shared.Validacion("Monto inválido", shared.ErrorCampo{Campo: "monto", Mensaje: "debe ser mayor a cero"})
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		c, err := s.d.CXP.PorID(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		if err := cajaapp.EnSucursal(a, c.SucursalID); err != nil {
			return err
		}
		if c.Estado == domain.EstadoAnulada || c.Estado == domain.EstadoPagada {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "La cuenta por pagar ya está "+string(c.Estado))
		}
		if cmd.Monto.GreaterThan(c.SaldoPendiente) {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, fmt.Sprintf(
				"El pago (%s) supera el saldo pendiente (%s)", cmd.Monto.StringFixed(2), c.SaldoPendiente.StringFixed(2)))
		}
		okMetodo, err := s.d.CXP.MetodoPagoEnSucursal(ctx, a.EmpresaID, c.SucursalID, cmd.MetodoPagoID)
		if err != nil {
			return err
		}
		if !okMetodo {
			return shared.Validacion("Método de pago inválido", shared.ErrorCampo{Campo: "metodo_pago_id", Mensaje: "no está habilitado en la sucursal"})
		}
		p := domain.Pago{
			ID: shared.NuevoID(), CuentaPorPagarID: c.ID, SucursalID: c.SucursalID,
			MetodoPagoID: cmd.MetodoPagoID, Monto: cmd.Monto, Referencia: strings.TrimSpace(cmd.Referencia),
			Observacion: strings.TrimSpace(cmd.Observacion), UsuarioID: a.UsuarioID, Fecha: s.d.Reloj.Ahora(),
		}
		if cmd.RegistrarEgresoCaja && s.d.Caja != nil {
			conceptos, err := s.d.Caja.Conceptos(ctx)
			if err != nil {
				return err
			}
			var conceptoID shared.ID
			for _, con := range conceptos {
				if con.Codigo == "PAGO_PROVEEDOR" && con.Tipo == domainCaja.Egreso {
					conceptoID = con.ID
					break
				}
			}
			if conceptoID == (shared.ID{}) {
				return shared.ReglaNegocio(shared.CodigoReglaNegocio, "Falta el concepto de caja PAGO_PROVEEDOR")
			}
			mov, _, err := s.d.Caja.RegistrarMovimiento(ctx, cajaapp.RegistrarMovimiento{
				ID:           shared.NuevoID(),
				Tipo:         domainCaja.Egreso,
				ConceptoID:   conceptoID,
				MetodoPagoID: &cmd.MetodoPagoID,
				Monto:        cmd.Monto,
				DocumentoRef: c.DocumentoReferencia,
				Descripcion:  fmt.Sprintf("Pago CxP %s (%s)", c.ProveedorNombre, c.Concepto),
			})
			if err != nil {
				return err
			}
			p.TurnoCajaID = mov.TurnoCajaID
			p.MovimientoCajaID = &mov.ID
		}
		return s.d.CXP.RegistrarPago(ctx, a.EmpresaID, p)
	})
	if err != nil {
		return domain.CuentaPorPagar{}, err
	}
	return s.d.CXP.PorID(ctx, a.EmpresaID, id)
}

func (s *Servicio) Anular(ctx context.Context, id shared.ID, motivo string) (domain.CuentaPorPagar, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.CuentaPorPagar{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		c, err := s.d.CXP.PorID(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		if err := cajaapp.EnSucursal(a, c.SucursalID); err != nil {
			return err
		}
		if c.Estado == domain.EstadoAnulada {
			return shared.Conflicto(shared.CodigoYaAplicado, "La cuenta por pagar ya está anulada")
		}
		if c.MontoPagado.IsPositive() {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "No se puede anular una cuenta con pagos registrados")
		}
		return s.d.CXP.Anular(ctx, a.EmpresaID, id, a.UsuarioID, motivo)
	})
	if err != nil {
		return domain.CuentaPorPagar{}, err
	}
	return s.d.CXP.PorID(ctx, a.EmpresaID, id)
}

func actor(ctx context.Context) (shared.Actor, error) {
	a, ok := application.ActorDesde(ctx)
	if !ok || !a.Autenticado() {
		return a, shared.NoAutenticado(shared.CodigoNoAutenticado, "Se requiere autenticación")
	}
	if a.SucursalID == (shared.ID{}) {
		return a, shared.Validacion("Seleccione una sucursal", shared.ErrorCampo{Campo: "header.X-Sucursal-Id", Mensaje: "requerida"})
	}
	return a, nil
}
