package cotizaciones

import (
	"context"
	"fmt"
	"time"

	"culturafit/backend/internal/application"
	cajaapp "culturafit/backend/internal/application/caja"
	"culturafit/backend/internal/application/contexto"
	ventasapp "culturafit/backend/internal/application/ventas"
	domain "culturafit/backend/internal/domain/cotizaciones"
	"culturafit/backend/internal/domain/shared"
	domainVentas "culturafit/backend/internal/domain/ventas"
)

type Dependencias struct {
	Tx           application.TxManager
	Cotizaciones domain.Repositorio
	VentasRepo   domainVentas.Repositorio
	VentasSvc    *ventasapp.Servicio
	Contexto     contexto.Consultas
	Reloj        application.Reloj
}

type Servicio struct{ d Dependencias }

func NuevoServicio(d Dependencias) *Servicio {
	if d.Reloj == nil {
		d.Reloj = application.RelojSistema{}
	}
	return &Servicio{d: d}
}

type LineaCmd struct {
	VarianteID     *shared.ID
	Descripcion    string
	UnidadMedida   string
	Cantidad       shared.Decimal
	PrecioUnitario shared.Decimal
	Descuento      shared.Decimal
}

type GuardarCmd struct {
	ClienteID        *shared.ID
	Cliente          *ventasapp.ClienteCmd
	ClienteTelefono  string
	VendedorID       *shared.ID
	FechaVencimiento *time.Time
	DescuentoGlobal  shared.Decimal
	Estado           *domain.Estado
	Observaciones    string
	Terminos         string
	Lineas           []LineaCmd
}

func (s *Servicio) Listar(ctx context.Context, f domain.Filtro) (application.Pagina[domain.Resumen], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.Resumen]{}, err
	}
	f.EmpresaID, f.SucursalID = a.EmpresaID, a.SucursalID
	items, sig, err := s.d.Cotizaciones.Listar(ctx, f)
	return application.Pagina[domain.Resumen]{Items: items, Siguiente: sig}, err
}

func (s *Servicio) Obtener(ctx context.Context, id shared.ID) (domain.Cotizacion, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Cotizacion{}, err
	}
	c, err := s.d.Cotizaciones.PorID(ctx, a.EmpresaID, id)
	if err != nil {
		return domain.Cotizacion{}, err
	}
	return c, cajaapp.EnSucursal(a, c.SucursalID)
}

func (s *Servicio) Crear(ctx context.Context, cmd GuardarCmd) (domain.Cotizacion, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Cotizacion{}, err
	}
	c := domain.Cotizacion{
		ID: shared.NuevoID(), EmpresaID: a.EmpresaID, SucursalID: a.SucursalID, UsuarioID: a.UsuarioID,
		VendedorID: cmd.VendedorID, FechaEmision: s.d.Reloj.Ahora(), FechaVencimiento: cmd.FechaVencimiento,
		Moneda: "PEN", DescuentoGlobal: cmd.DescuentoGlobal, Estado: domain.EstadoEnviada,
		Observaciones: cmd.Observaciones, Terminos: cmd.Terminos,
	}
	if cmd.Estado != nil && *cmd.Estado == domain.EstadoBorrador {
		c.Estado = domain.EstadoBorrador
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if err := s.armarLineas(ctx, a, &c, cmd.Lineas); err != nil {
			return err
		}
		if err := c.CalcularTotales(); err != nil {
			return err
		}
		if err := s.resolverCliente(ctx, a, &c, cmd); err != nil {
			return err
		}
		num, err := s.d.Cotizaciones.SiguienteNumero(ctx, a.EmpresaID)
		if err != nil {
			return err
		}
		c.Numero = num
		return s.d.Cotizaciones.Insertar(ctx, c)
	})
	if err != nil {
		return domain.Cotizacion{}, err
	}
	return s.d.Cotizaciones.PorID(ctx, a.EmpresaID, c.ID)
}

func (s *Servicio) Actualizar(ctx context.Context, id shared.ID, cmd GuardarCmd) (domain.Cotizacion, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Cotizacion{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		actual, err := s.d.Cotizaciones.PorID(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		if err := cajaapp.EnSucursal(a, actual.SucursalID); err != nil {
			return err
		}
		if actual.Estado == domain.EstadoConvertida || actual.Estado == domain.EstadoAnulada {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "La cotización ya está "+string(actual.Estado)+" y no se puede editar")
		}
		actual.VendedorID = cmd.VendedorID
		actual.FechaVencimiento = cmd.FechaVencimiento
		actual.DescuentoGlobal = cmd.DescuentoGlobal
		actual.Observaciones = cmd.Observaciones
		actual.Terminos = cmd.Terminos
		if cmd.Estado != nil {
			switch *cmd.Estado {
			case domain.EstadoBorrador, domain.EstadoEnviada, domain.EstadoAceptada, domain.EstadoRechazada, domain.EstadoVencida, domain.EstadoAnulada:
				actual.Estado = *cmd.Estado
			default:
				return shared.Validacion("Estado inválido para cotización", shared.ErrorCampo{Campo: "estado", Mensaje: "no permitido"})
			}
		}
		if len(cmd.Lineas) > 0 {
			actual.Lineas = nil
			if err := s.armarLineas(ctx, a, &actual, cmd.Lineas); err != nil {
				return err
			}
			if err := actual.CalcularTotales(); err != nil {
				return err
			}
		}
		if cmd.ClienteID != nil || cmd.Cliente != nil {
			actual.Cliente = nil
			if err := s.resolverCliente(ctx, a, &actual, cmd); err != nil {
				return err
			}
		} else if cmd.ClienteTelefono != "" && actual.Cliente != nil {
			actual.Cliente.Telefono = cmd.ClienteTelefono
		}
		return s.d.Cotizaciones.Actualizar(ctx, actual)
	})
	if err != nil {
		return domain.Cotizacion{}, err
	}
	return s.d.Cotizaciones.PorID(ctx, a.EmpresaID, id)
}

type ConvertirCmd struct {
	SerieID       *shared.ID
	TurnoCajaID   *shared.ID
	Observaciones string
	Pagos         []ventasapp.PagoCmd
}

func (s *Servicio) ConvertirAVenta(ctx context.Context, id shared.ID, cmd ConvertirCmd) (domainVentas.Venta, error) {
	a, err := actor(ctx)
	if err != nil {
		return domainVentas.Venta{}, err
	}
	cot, err := s.d.Cotizaciones.PorID(ctx, a.EmpresaID, id)
	if err != nil {
		return domainVentas.Venta{}, err
	}
	if err := cajaapp.EnSucursal(a, cot.SucursalID); err != nil {
		return domainVentas.Venta{}, err
	}
	if cot.Estado == domain.EstadoConvertida {
		return domainVentas.Venta{}, shared.Conflicto(shared.CodigoYaAplicado, "La cotización ya fue convertida en venta")
	}
	if cot.Estado == domain.EstadoAnulada || cot.Estado == domain.EstadoRechazada {
		return domainVentas.Venta{}, shared.ReglaNegocio(shared.CodigoReglaNegocio, "No se puede convertir una cotización "+string(cot.Estado))
	}

	reg := ventasapp.RegistrarVenta{
		ID:              shared.NuevoID(),
		SerieID:         cmd.SerieID,
		TurnoID:         cmd.TurnoCajaID,
		VendedorID:      cot.VendedorID,
		Origen:          "POS",
		DescuentoGlobal: cot.DescuentoGlobal,
		TotalEsperado:   cot.Total,
		Observaciones:   fmt.Sprintf("Cotización %s. %s", cot.Numero, cmd.Observaciones),
		Pagos:           cmd.Pagos,
	}
	if cot.Cliente != nil {
		if cot.Cliente.ID != nil {
			reg.ClienteID = cot.Cliente.ID
		} else if cot.Cliente.Nombre != "" {
			tipoDoc := cot.Cliente.TipoDocumento
			if tipoDoc == "" {
				tipoDoc = "0"
			}
			reg.Cliente = &ventasapp.ClienteCmd{
				TipoDocumento:   tipoDoc,
				NumeroDocumento: cot.Cliente.NumeroDocumento,
				Nombre:          cot.Cliente.Nombre,
				Guardar:         cot.Cliente.NumeroDocumento != "" && tipoDoc != "0",
			}
		}
	}
	for _, l := range cot.Lineas {
		reg.Lineas = append(reg.Lineas, ventasapp.LineaCmd{
			VarianteID:     l.VarianteID,
			Descripcion:    l.Descripcion,
			UnidadMedida:   l.UnidadMedida,
			Cantidad:       l.Cantidad,
			PrecioUnitario: l.PrecioUnitario,
			Descuento:      l.Descuento,
		})
	}

	venta, _, err := s.d.VentasSvc.Registrar(ctx, reg)
	if err != nil {
		return domainVentas.Venta{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		return s.d.Cotizaciones.ActualizarEstado(ctx, a.EmpresaID, cot.ID, domain.EstadoConvertida, &venta.ID)
	})
	if err != nil {
		return domainVentas.Venta{}, err
	}
	return venta, nil
}

func (s *Servicio) armarLineas(ctx context.Context, a shared.Actor, c *domain.Cotizacion, lineas []LineaCmd) error {
	var ids []shared.ID
	for _, l := range lineas {
		if l.VarianteID != nil {
			ids = append(ids, *l.VarianteID)
		}
	}
	vars, err := s.d.VentasRepo.Variantes(ctx, a.EmpresaID, a.SucursalID, ids)
	if err != nil {
		return err
	}
	for i, lc := range lineas {
		l := domain.Linea{
			ID: shared.NuevoID(), Cantidad: lc.Cantidad, PrecioUnitario: lc.PrecioUnitario,
			Descuento: lc.Descuento, UnidadMedida: lc.UnidadMedida, Descripcion: lc.Descripcion,
		}
		if lc.VarianteID == nil {
			if l.Descripcion == "" {
				return shared.Validacion("Un ítem libre requiere descripción", shared.ErrorCampo{
					Campo: fmt.Sprintf("lineas[%d].descripcion", i), Mensaje: "obligatoria sin variante_id",
				})
			}
			if l.UnidadMedida == "" {
				l.UnidadMedida = "UND"
			}
		} else {
			vv, ok := vars[*lc.VarianteID]
			if !ok {
				return shared.Validacion("Variante inexistente", shared.ErrorCampo{
					Campo: fmt.Sprintf("lineas[%d].variante_id", i), Mensaje: lc.VarianteID.String(),
				})
			}
			pid := vv.ProductoID
			l.VarianteID, l.ProductoID, l.Codigo, l.Descripcion = &vv.ID, &pid, vv.Codigo, vv.Descripcion
			l.UnidadMedida = vv.UnidadMedida
		}
		c.Lineas = append(c.Lineas, l)
	}
	return nil
}

func (s *Servicio) resolverCliente(ctx context.Context, a shared.Actor, c *domain.Cotizacion, cmd GuardarCmd) error {
	switch {
	case cmd.ClienteID != nil:
		cl, err := s.d.VentasRepo.Cliente(ctx, a.EmpresaID, *cmd.ClienteID)
		if err != nil {
			if shared.Como(err).Tipo == shared.TipoNoEncontrado {
				return shared.Validacion("Cliente inexistente", shared.ErrorCampo{Campo: "cliente_id", Mensaje: "no pertenece a la empresa"})
			}
			return err
		}
		c.Cliente = &domain.Cliente{
			ID: cl.ID, TipoDocumento: cl.TipoDocumento, NumeroDocumento: cl.NumeroDocumento,
			Nombre: cl.Nombre, Telefono: cmd.ClienteTelefono,
		}
	case cmd.Cliente != nil:
		c.Cliente = &domain.Cliente{
			TipoDocumento: cmd.Cliente.TipoDocumento, NumeroDocumento: cmd.Cliente.NumeroDocumento,
			Nombre: cmd.Cliente.Nombre, Telefono: cmd.ClienteTelefono,
		}
	}
	return nil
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
