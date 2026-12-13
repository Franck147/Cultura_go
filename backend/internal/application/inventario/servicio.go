// Package inventario implementa los casos de uso de stock, Kardex, ajustes,
// transferencias entre sucursales y compras.
package inventario

import (
	"context"
	"time"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/application/contexto"
	"culturafit/backend/internal/domain/auth"
	"culturafit/backend/internal/domain/catalogo"
	domainCXP "culturafit/backend/internal/domain/cxp"
	domain "culturafit/backend/internal/domain/inventario"
	"culturafit/backend/internal/domain/shared"
)

const permisoVerCostos = "productos.ver_costos"

// permisoRetirar: solo quien ajusta (administración, supervisor, almacenero)
// puede bajar stock. Con inventario.ingresar (cajero) únicamente se suma.
const permisoRetirar = "inventario.ajustar"

func soloEntradas(a shared.Actor, detalles []domain.DetalleAjuste) error {
	if a.Tiene(permisoRetirar) {
		return nil
	}
	for _, d := range detalles {
		if d.Diferencia.IsNegative() {
			return shared.SinPermiso(shared.CodigoSinPermiso,
				"Su rol solo puede ingresar stock; para retirar o corregir a la baja pida al almacenero o al administrador")
		}
	}
	return nil
}

type Dependencias struct {
	Tx         application.TxManager
	Inventario domain.Repositorio
	Catalogo   catalogo.Repositorio
	Productos  catalogo.ProductoRepositorio
	Contexto   contexto.Consultas
	CXP        domainCXP.Repositorio
	Empleados  auth.EmpleadoRepositorio
}

type Servicio struct{ d Dependencias }

func NuevoServicio(d Dependencias) *Servicio { return &Servicio{d: d} }

func actor(ctx context.Context) (shared.Actor, error) {
	a, ok := application.ActorDesde(ctx)
	if !ok || !a.Autenticado() {
		return a, shared.NoAutenticado(shared.CodigoNoAutenticado, "Se requiere autenticación")
	}
	return a, nil
}

// enSucursal exige que el documento pertenezca a la sucursal activa del actor.
func enSucursal(a shared.Actor, sucursalID shared.ID) error {
	if a.SucursalID != sucursalID {
		return shared.SinPermiso(shared.CodigoSucursalNoPermitida, "El documento pertenece a otra sucursal; cambie la sucursal activa")
	}
	return nil
}

// ---------------------------------------------------------------- Consultas

func (s *Servicio) Stock(ctx context.Context, f domain.FiltroStock) (application.Pagina[domain.StockVariante], bool, error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.StockVariante]{}, false, err
	}
	f.EmpresaID, f.SucursalID = a.EmpresaID, a.SucursalID
	items, sig, err := s.d.Inventario.Stock(ctx, f)
	return application.Pagina[domain.StockVariante]{Items: items, Siguiente: sig}, a.Tiene(permisoVerCostos), err
}

func (s *Servicio) sucursalesPermitidas(ctx context.Context, a shared.Actor, forzarTodas bool) ([]shared.ID, error) {
	if !forzarTodas && a.SucursalID != (shared.ID{}) {
		return []shared.ID{a.SucursalID}, nil
	}
	// Quien transfiere stock entre sedes (almacenero) consulta el stock de todas, aunque
	// esté asignado a una sola: lo necesita para decidir qué enviar. Solo lectura.
	if a.Tiene("inventario.transferir") {
		return s.d.Inventario.SucursalesActivas(ctx, a.EmpresaID)
	}
	if s.d.Empleados == nil {
		if a.SucursalID != (shared.ID{}) {
			return []shared.ID{a.SucursalID}, nil
		}
		return nil, nil
	}
	emp, err := s.d.Empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, a.EmpresaID)
	if err != nil {
		return nil, err
	}
	return emp.Sucursales, nil
}

func (s *Servicio) StockGlobal(ctx context.Context, f domain.FiltroStockGlobal) (application.Pagina[domain.StockGlobalItem], bool, error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.StockGlobalItem]{}, false, err
	}
	sucs, err := s.sucursalesPermitidas(ctx, a, false)
	if err != nil {
		return application.Pagina[domain.StockGlobalItem]{}, false, err
	}
	f.EmpresaID, f.Sucursales = a.EmpresaID, sucs
	items, sig, err := s.d.Inventario.StockGlobal(ctx, f)
	if err != nil {
		return application.Pagina[domain.StockGlobalItem]{}, false, err
	}
	verCostos := a.Tiene(permisoVerCostos)
	if !verCostos {
		for i := range items {
			items[i].ValorTotal = nil
			for j := range items[i].PorSucursal {
				items[i].PorSucursal[j].CostoPromedio = nil
			}
		}
	}
	return application.Pagina[domain.StockGlobalItem]{Items: items, Siguiente: sig}, verCostos, nil
}

func (s *Servicio) StockProductoSucursales(ctx context.Context, productoID shared.ID) (domain.StockProductoSucursales, bool, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.StockProductoSucursales{}, false, err
	}
	sucs, err := s.sucursalesPermitidas(ctx, a, a.SucursalID == (shared.ID{}))
	if err != nil {
		return domain.StockProductoSucursales{}, false, err
	}
	res, err := s.d.Inventario.StockProductoSucursales(ctx, a.EmpresaID, productoID, sucs)
	if err != nil {
		return domain.StockProductoSucursales{}, false, err
	}
	verCostos := a.Tiene(permisoVerCostos)
	if !verCostos {
		for i := range res.Variantes {
			for j := range res.Variantes[i].PorSucursal {
				res.Variantes[i].PorSucursal[j].CostoPromedio = nil
			}
		}
	}
	return res, verCostos, nil
}

func (s *Servicio) ConfigurarStock(ctx context.Context, skuID shared.ID, minimo, maximo *shared.Decimal, ubicacion *string) (domain.StockConfig, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.StockConfig{}, err
	}
	var r domain.StockConfig
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if _, err := s.d.Catalogo.SkuPorID(ctx, a.EmpresaID, skuID); err != nil {
			return err
		}
		var err error
		r, err = s.d.Inventario.ConfigurarStock(ctx, a.EmpresaID, a.SucursalID, skuID, minimo, maximo, ubicacion)
		return err
	})
	return r, err
}

func (s *Servicio) Kardex(ctx context.Context, f domain.FiltroKardex) (application.Pagina[domain.MovimientoKardex], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.MovimientoKardex]{}, err
	}
	if _, err := s.d.Catalogo.SkuPorID(ctx, a.EmpresaID, f.SkuID); err != nil {
		return application.Pagina[domain.MovimientoKardex]{}, err
	}
	f.EmpresaID, f.SucursalID = a.EmpresaID, a.SucursalID
	items, sig, err := s.d.Inventario.Kardex(ctx, f)
	if !a.Tiene(permisoVerCostos) {
		for i := range items {
			items[i] = items[i].SinCostos()
		}
	}
	return application.Pagina[domain.MovimientoKardex]{Items: items, Siguiente: sig}, err
}

func (s *Servicio) LotesPorVencer(ctx context.Context, dias *int) ([]domain.LotePorVencer, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	return s.d.Inventario.LotesPorVencer(ctx, a.EmpresaID, a.SucursalID, dias)
}

func (s *Servicio) Reposicion(ctx context.Context) ([]domain.Reposicion, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	return s.d.Inventario.Reposicion(ctx, a.EmpresaID, a.SucursalID)
}

// ---------------------------------------------------------------- Ajustes

type LoteCmd struct {
	Codigo      string
	Vencimiento *time.Time
	Fabricacion *time.Time
}

type DetalleAjusteCmd struct {
	SkuID          shared.ID
	LoteID         *shared.ID
	Lote           *LoteCmd
	CantidadFisica *shared.Decimal
	Diferencia     *shared.Decimal
	CostoUnitario  *shared.Decimal
	Observacion    string
}

type AjusteCmd struct {
	ID       *shared.ID
	Tipo     domain.TipoAjuste
	Motivo   string
	Aplicar  bool
	Detalles []DetalleAjusteCmd
}

// CrearAjuste: con `cantidad_fisica` (conteo) calcula la diferencia contra el
// saldo actual (del lote si se indica). Las líneas sin diferencia se omiten.
func (s *Servicio) CrearAjuste(ctx context.Context, cmd AjusteCmd) (domain.Ajuste, bool, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Ajuste{}, false, err
	}
	if cmd.ID != nil {
		if previo, err := s.d.Inventario.Ajuste(ctx, a.EmpresaID, *cmd.ID); err == nil {
			return previo, true, enSucursal(a, previo.SucursalID)
		}
	}
	aj := domain.Ajuste{ID: shared.NuevoID(), EmpresaID: a.EmpresaID, SucursalID: a.SucursalID, Tipo: cmd.Tipo,
		Motivo: cmd.Motivo, UsuarioID: a.UsuarioID}
	if cmd.ID != nil {
		aj.ID = *cmd.ID
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		for _, dc := range cmd.Detalles {
			sku, err := s.d.Catalogo.SkuPorID(ctx, a.EmpresaID, dc.SkuID)
			if err != nil {
				return referencia(err, "detalles.sku_id")
			}
			d := domain.DetalleAjuste{ID: shared.NuevoID(), SkuID: sku.ID, LoteID: dc.LoteID, CostoUnitario: dc.CostoUnitario,
				Observacion: dc.Observacion}
			if dc.Lote != nil {
				id, err := s.d.Inventario.AsegurarLote(ctx, a.EmpresaID, sku.ID, dc.Lote.Codigo, dc.Lote.Vencimiento, dc.Lote.Fabricacion)
				if err != nil {
					return err
				}
				d.LoteID = &id
			}
			switch {
			case dc.CantidadFisica != nil:
				saldo, err := s.d.Inventario.Saldo(ctx, a.SucursalID, sku.ID, d.LoteID)
				if err != nil {
					return err
				}
				d.CantidadSistema, d.CantidadFisica = &saldo, dc.CantidadFisica
				d.Diferencia = dc.CantidadFisica.Sub(saldo)
			case dc.Diferencia != nil:
				d.Diferencia = *dc.Diferencia
			default:
				return shared.Validacion("Cada línea necesita cantidad_fisica o diferencia", campo("detalles", "sin cantidad"))
			}
			if d.Diferencia.IsZero() {
				continue
			}
			if err := cmd.Tipo.Admite(d.Diferencia); err != nil {
				return err
			}
			if sku.ControlaLotes && d.Diferencia.IsPositive() && d.LoteID == nil {
				return shared.Validacion("El SKU "+sku.Codigo+" controla lotes: las entradas necesitan lote", campo("detalles.lote", "obligatorio"))
			}
			aj.Detalles = append(aj.Detalles, d)
		}
		if err := aj.Validar(); err != nil {
			return err
		}
		if err := soloEntradas(a, aj.Detalles); err != nil {
			return err
		}
		if err := s.d.Inventario.CrearAjuste(ctx, aj); err != nil {
			return err
		}
		if cmd.Aplicar {
			return s.d.Inventario.AplicarAjuste(ctx, aj.ID, a.UsuarioID)
		}
		return nil
	})
	if err != nil {
		return domain.Ajuste{}, false, err
	}
	r, err := s.d.Inventario.Ajuste(ctx, a.EmpresaID, aj.ID)
	return r, false, err
}

func (s *Servicio) AplicarAjuste(ctx context.Context, id shared.ID) (domain.Ajuste, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Ajuste{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		aj, err := s.d.Inventario.Ajuste(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		if err := enSucursal(a, aj.SucursalID); err != nil {
			return err
		}
		if err := soloEntradas(a, aj.Detalles); err != nil {
			return err
		}
		return s.d.Inventario.AplicarAjuste(ctx, id, a.UsuarioID)
	})
	if err != nil {
		return domain.Ajuste{}, err
	}
	return s.d.Inventario.Ajuste(ctx, a.EmpresaID, id)
}

func (s *Servicio) Ajuste(ctx context.Context, id shared.ID) (domain.Ajuste, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Ajuste{}, err
	}
	aj, err := s.d.Inventario.Ajuste(ctx, a.EmpresaID, id)
	if err != nil {
		return domain.Ajuste{}, err
	}
	return aj, enSucursal(a, aj.SucursalID)
}

func (s *Servicio) Ajustes(ctx context.Context, f domain.FiltroDocumentos) (application.Pagina[domain.Ajuste], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.Ajuste]{}, err
	}
	f.EmpresaID, f.SucursalID = a.EmpresaID, a.SucursalID
	items, sig, err := s.d.Inventario.Ajustes(ctx, f)
	return application.Pagina[domain.Ajuste]{Items: items, Siguiente: sig}, err
}

// ---------------------------------------------------------------- Transferencias

type DetalleTransferenciaCmd struct {
	SkuID    shared.ID
	LoteID   *shared.ID
	Cantidad shared.Decimal
}

type TransferenciaCmd struct {
	ID                *shared.ID
	SucursalDestinoID shared.ID
	Observaciones     string
	Despachar         bool
	Detalles          []DetalleTransferenciaCmd
}

func (s *Servicio) CrearTransferencia(ctx context.Context, cmd TransferenciaCmd) (domain.Transferencia, bool, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Transferencia{}, false, err
	}
	if cmd.ID != nil {
		if previo, err := s.d.Inventario.Transferencia(ctx, a.EmpresaID, *cmd.ID); err == nil {
			return previo, true, enSucursal(a, previo.SucursalOrigenID)
		}
	}
	if cmd.SucursalDestinoID == a.SucursalID {
		return domain.Transferencia{}, false, shared.ReglaNegocio(shared.CodigoReglaNegocio, "El destino debe ser otra sucursal")
	}
	t := domain.Transferencia{ID: shared.NuevoID(), EmpresaID: a.EmpresaID, SucursalOrigenID: a.SucursalID,
		SucursalDestinoID: cmd.SucursalDestinoID, CreadoPorID: a.UsuarioID, Observaciones: cmd.Observaciones}
	if cmd.ID != nil {
		t.ID = *cmd.ID
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		destino, err := s.d.Contexto.Sucursales(ctx, a.EmpresaID, []shared.ID{cmd.SucursalDestinoID})
		if err != nil {
			return err
		}
		if len(destino) == 0 || !destino[0].Activo {
			return shared.Validacion("Sucursal de destino inválida", campo("sucursal_destino_id", "no existe o está inactiva"))
		}
		for _, dc := range cmd.Detalles {
			if _, err := s.d.Catalogo.SkuPorID(ctx, a.EmpresaID, dc.SkuID); err != nil {
				return referencia(err, "detalles.sku_id")
			}
			t.Detalles = append(t.Detalles, domain.DetalleTransferencia{ID: shared.NuevoID(), SkuID: dc.SkuID, LoteID: dc.LoteID,
				CantidadEnviada: dc.Cantidad})
		}
		if err := s.d.Inventario.CrearTransferencia(ctx, t); err != nil {
			return err
		}
		if cmd.Despachar {
			return s.d.Inventario.DespacharTransferencia(ctx, t.ID, a.UsuarioID)
		}
		return nil
	})
	if err != nil {
		return domain.Transferencia{}, false, err
	}
	r, err := s.d.Inventario.Transferencia(ctx, a.EmpresaID, t.ID)
	return r, false, err
}

func (s *Servicio) DespacharTransferencia(ctx context.Context, id shared.ID) (domain.Transferencia, error) {
	return s.operarTransferencia(ctx, id, func(ctx context.Context, a shared.Actor, t domain.Transferencia) error {
		if err := enSucursal(a, t.SucursalOrigenID); err != nil {
			return err
		}
		return s.d.Inventario.DespacharTransferencia(ctx, id, a.UsuarioID)
	})
}

// RecibirTransferencia: solo la sucursal de destino recibe. `recibidos` nil = todo.
func (s *Servicio) RecibirTransferencia(ctx context.Context, id shared.ID, recibidos map[shared.ID]shared.Decimal) (domain.Transferencia, error) {
	return s.operarTransferencia(ctx, id, func(ctx context.Context, a shared.Actor, t domain.Transferencia) error {
		if err := enSucursal(a, t.SucursalDestinoID); err != nil {
			return err
		}
		for detalle := range recibidos {
			encontrado := false
			for _, d := range t.Detalles {
				encontrado = encontrado || d.ID == detalle
			}
			if !encontrado {
				return shared.Validacion("Detalle ajeno a la transferencia", campo("recibidos.detalle_id", detalle.String()))
			}
		}
		return s.d.Inventario.RecibirTransferencia(ctx, id, a.UsuarioID, recibidos)
	})
}

func (s *Servicio) operarTransferencia(ctx context.Context, id shared.ID,
	fn func(context.Context, shared.Actor, domain.Transferencia) error) (domain.Transferencia, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Transferencia{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		t, err := s.d.Inventario.Transferencia(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		return fn(ctx, a, t)
	})
	if err != nil {
		return domain.Transferencia{}, err
	}
	return s.d.Inventario.Transferencia(ctx, a.EmpresaID, id)
}

func (s *Servicio) Transferencia(ctx context.Context, id shared.ID) (domain.Transferencia, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Transferencia{}, err
	}
	t, err := s.d.Inventario.Transferencia(ctx, a.EmpresaID, id)
	if err != nil {
		return domain.Transferencia{}, err
	}
	// La ven la sucursal que envía y la que recibe.
	if a.SucursalID != t.SucursalOrigenID && a.SucursalID != t.SucursalDestinoID {
		return domain.Transferencia{}, enSucursal(a, t.SucursalOrigenID)
	}
	return t, nil
}

func (s *Servicio) Transferencias(ctx context.Context, f domain.FiltroDocumentos) (application.Pagina[domain.Transferencia], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.Transferencia]{}, err
	}
	f.EmpresaID, f.SucursalID = a.EmpresaID, a.SucursalID
	items, sig, err := s.d.Inventario.Transferencias(ctx, f)
	return application.Pagina[domain.Transferencia]{Items: items, Siguiente: sig}, err
}

// ---------------------------------------------------------------- Compras

type CompraCmd struct {
	Compra                domain.Compra
	Registrar             bool
	GenerarCuentaPorPagar *bool
}

func (s *Servicio) CrearCompra(ctx context.Context, cmd CompraCmd) (domain.Compra, bool, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Compra{}, false, err
	}
	c := cmd.Compra
	if c.ID != (shared.ID{}) {
		if previo, err := s.d.Inventario.Compra(ctx, a.EmpresaID, c.ID); err == nil {
			return previo, true, enSucursal(a, previo.SucursalID)
		}
	} else {
		c.ID = shared.NuevoID()
	}
	c.EmpresaID, c.SucursalID, c.UsuarioID = a.EmpresaID, a.SucursalID, a.UsuarioID

	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if c.ProveedorID != nil {
			if _, err := s.d.Catalogo.ProveedorPorID(ctx, a.EmpresaID, *c.ProveedorID); err != nil {
				return referencia(err, "proveedor_id")
			}
		}
		ids := make([]shared.ID, len(c.Detalles))
		for i, d := range c.Detalles {
			ids[i] = d.VarianteID
		}
		descs, err := s.d.Productos.Descripciones(ctx, a.EmpresaID, ids)
		if err != nil {
			return err
		}
		for i := range c.Detalles {
			d, ok := descs[c.Detalles[i].VarianteID]
			if !ok {
				return shared.Validacion("Variante inexistente", campo("detalles.variante_id", c.Detalles[i].VarianteID.String()))
			}
			if d.Tipo == catalogo.TipoCombo {
				return shared.ReglaNegocio(shared.CodigoReglaNegocio, "Los combos no se compran: compre sus componentes")
			}
			c.Detalles[i].ID = shared.NuevoID()
			c.Detalles[i].Descripcion = d.Descripcion
		}
		if err := c.Calcular(); err != nil {
			return err
		}
		if err := s.d.Inventario.CrearCompra(ctx, c); err != nil {
			return err
		}
		if cmd.Registrar {
			if err := s.d.Inventario.RegistrarCompra(ctx, c.ID, a.UsuarioID); err != nil {
				return err
			}
		}
		crearCXP := cmd.GenerarCuentaPorPagar != nil && *cmd.GenerarCuentaPorPagar
		if cmd.GenerarCuentaPorPagar == nil && c.CondicionPago == "CREDITO" && c.ProveedorID != nil && cmd.Registrar {
			crearCXP = true
		}
		if crearCXP && s.d.CXP != nil && c.ProveedorID != nil {
			docRef := c.TipoDocumento
			if c.Serie != "" || c.Numero != "" {
				docRef = c.Serie + "-" + c.Numero
			}
			if err := s.d.CXP.Crear(ctx, domainCXP.CuentaPorPagar{
				ID: shared.NuevoID(), EmpresaID: a.EmpresaID, SucursalID: a.SucursalID,
				ProveedorID: *c.ProveedorID, CompraID: &c.ID, DocumentoReferencia: docRef,
				Concepto: "Compra " + docRef, FechaEmision: c.FechaEmision, FechaVencimiento: c.FechaVencimiento,
				Moneda: c.Moneda, MontoTotal: c.Total, Estado: domainCXP.EstadoPendiente, UsuarioID: a.UsuarioID,
			}); err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		return domain.Compra{}, false, err
	}
	r, err := s.d.Inventario.Compra(ctx, a.EmpresaID, c.ID)
	return r, false, err
}

func (s *Servicio) RegistrarCompra(ctx context.Context, id shared.ID) (domain.Compra, error) {
	return s.operarCompra(ctx, id, func(ctx context.Context, a shared.Actor) error {
		return s.d.Inventario.RegistrarCompra(ctx, id, a.UsuarioID)
	})
}

func (s *Servicio) AnularCompra(ctx context.Context, id shared.ID, motivo string) (domain.Compra, error) {
	return s.operarCompra(ctx, id, func(ctx context.Context, a shared.Actor) error {
		return s.d.Inventario.AnularCompra(ctx, id, a.UsuarioID, motivo)
	})
}

func (s *Servicio) operarCompra(ctx context.Context, id shared.ID, fn func(context.Context, shared.Actor) error) (domain.Compra, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Compra{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		c, err := s.d.Inventario.Compra(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		if err := enSucursal(a, c.SucursalID); err != nil {
			return err
		}
		return fn(ctx, a)
	})
	if err != nil {
		return domain.Compra{}, err
	}
	return s.d.Inventario.Compra(ctx, a.EmpresaID, id)
}

func (s *Servicio) Compra(ctx context.Context, id shared.ID) (domain.Compra, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Compra{}, err
	}
	c, err := s.d.Inventario.Compra(ctx, a.EmpresaID, id)
	if err != nil {
		return domain.Compra{}, err
	}
	return c, enSucursal(a, c.SucursalID)
}

func (s *Servicio) Compras(ctx context.Context, f domain.FiltroDocumentos) (application.Pagina[domain.Compra], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.Compra]{}, err
	}
	f.EmpresaID, f.SucursalID = a.EmpresaID, a.SucursalID
	items, sig, err := s.d.Inventario.Compras(ctx, f)
	return application.Pagina[domain.Compra]{Items: items, Siguiente: sig}, err
}

func campo(c, m string) shared.ErrorCampo { return shared.ErrorCampo{Campo: c, Mensaje: m} }

func referencia(err error, c string) error {
	if shared.Como(err).Tipo == shared.TipoNoEncontrado {
		return shared.Validacion("Referencia inexistente", campo(c, "no pertenece a la empresa"))
	}
	return err
}

// ---------------------------------------------------------------- Producciones

type ProduccionCmd struct {
	ID          shared.ID
	VarianteID  shared.ID
	Cantidad    shared.Decimal
	Observacion string
}

// RegistrarProduccion prepara postres por lote en la sucursal activa: consume
// los insumos de la receta (FEFO, costo promedio) y suma las unidades con su
// costo real. Idempotente por id (un reintento devuelve la producción existente).
func (s *Servicio) RegistrarProduccion(ctx context.Context, cmd ProduccionCmd) (domain.Produccion, bool, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Produccion{}, false, err
	}
	if previa, err := s.d.Inventario.Produccion(ctx, a.EmpresaID, cmd.ID); err == nil {
		if err := enSucursal(a, previa.SucursalID); err != nil {
			return domain.Produccion{}, false, err
		}
		return conCostos(a, previa), true, nil
	} else if shared.Como(err).Tipo != shared.TipoNoEncontrado {
		return domain.Produccion{}, false, err
	}
	if !cmd.Cantidad.IsPositive() {
		return domain.Produccion{}, false, shared.Validacion("Cantidad inválida",
			shared.ErrorCampo{Campo: "cantidad", Mensaje: "debe ser mayor que cero"})
	}
	p := domain.Produccion{ID: cmd.ID, EmpresaID: a.EmpresaID, SucursalID: a.SucursalID, VarianteID: cmd.VarianteID,
		Cantidad: cmd.Cantidad, Observacion: cmd.Observacion}
	if err := s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		return s.d.Inventario.RegistrarProduccion(ctx, p, a.UsuarioID)
	}); err != nil {
		if shared.Como(err).Codigo == shared.CodigoDuplicado {
			if previa, errEx := s.d.Inventario.Produccion(ctx, a.EmpresaID, cmd.ID); errEx == nil {
				if errSuc := enSucursal(a, previa.SucursalID); errSuc != nil {
					return domain.Produccion{}, false, errSuc
				}
				return conCostos(a, previa), true, nil
			}
		}
		return domain.Produccion{}, false, err
	}
	p, err = s.d.Inventario.Produccion(ctx, a.EmpresaID, cmd.ID)
	return conCostos(a, p), false, err
}

func (s *Servicio) Producciones(ctx context.Context, f domain.FiltroDocumentos) (application.Pagina[domain.Produccion], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.Produccion]{}, err
	}
	f.EmpresaID, f.SucursalID = a.EmpresaID, a.SucursalID
	items, sig, err := s.d.Inventario.Producciones(ctx, f)
	for i := range items {
		items[i] = conCostos(a, items[i])
	}
	return application.Pagina[domain.Produccion]{Items: items, Siguiente: sig}, err
}

func conCostos(a shared.Actor, p domain.Produccion) domain.Produccion {
	p.ConCostos = a.Tiene(permisoVerCostos)
	return p
}
