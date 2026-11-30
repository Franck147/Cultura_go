// Package clientes implementa los casos de uso del CRM: listado con métricas,
// alta idempotente (por id y por documento), edición y consulta DNI.
package clientes

import (
	"context"
	"time"

	"culturafit/backend/internal/application"
	domain "culturafit/backend/internal/domain/clientes"
	"culturafit/backend/internal/domain/shared"
)

type Dependencias struct {
	Tx       application.TxManager
	Clientes domain.Repositorio
	// Consultor es el proveedor DNI; nil mientras no se contrate uno
	// (la consulta responde con la caché o 503 SERVICIO_EXTERNO).
	Consultor domain.Consultor
	Reloj     application.Reloj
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

func esNoEncontrado(err error) bool {
	return err != nil && shared.Como(err).Tipo == shared.TipoNoEncontrado
}

func (s *Servicio) Listar(ctx context.Context, f domain.Filtro) (application.Pagina[domain.Cliente], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.Cliente]{}, err
	}
	f.EmpresaID = a.EmpresaID
	items, sig, err := s.d.Clientes.Listar(ctx, f)
	return application.Pagina[domain.Cliente]{Items: items, Siguiente: sig}, err
}

func (s *Servicio) Obtener(ctx context.Context, id shared.ID) (domain.Cliente, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Cliente{}, err
	}
	return s.d.Clientes.PorID(ctx, a.EmpresaID, id)
}

func (s *Servicio) Kpis(ctx context.Context) (domain.Kpis, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Kpis{}, err
	}
	return s.d.Clientes.Kpis(ctx, a.EmpresaID, shared.FechaNegocio(s.d.Reloj.Ahora()))
}

// ClienteCmd: campos opcionales (nil = sin cambio al editar).
type ClienteCmd struct {
	ID                *shared.ID
	TipoDocumento     *string
	NumeroDocumento   *string
	NombreRazonSocial *string
	NombreComercial   *string
	Direccion         *string
	Ubigeo            *string
	Telefono          *string
	Email             *string
	FechaNacimiento   *time.Time
	FuenteDatos       *string
	LimiteCredito     *shared.Decimal
	Notas             *string
	Activo            *bool
}

func aplicar(c *domain.Cliente, cmd ClienteCmd) {
	asignar := func(dst *string, src *string) {
		if src != nil {
			*dst = *src
		}
	}
	asignar(&c.TipoDocumento, cmd.TipoDocumento)
	asignar(&c.NumeroDocumento, cmd.NumeroDocumento)
	asignar(&c.NombreRazonSocial, cmd.NombreRazonSocial)
	asignar(&c.NombreComercial, cmd.NombreComercial)
	asignar(&c.Direccion, cmd.Direccion)
	asignar(&c.Ubigeo, cmd.Ubigeo)
	asignar(&c.Telefono, cmd.Telefono)
	asignar(&c.Email, cmd.Email)
	asignar(&c.FuenteDatos, cmd.FuenteDatos)
	asignar(&c.Notas, cmd.Notas)
	if cmd.FechaNacimiento != nil {
		c.FechaNacimiento = cmd.FechaNacimiento
	}
	if cmd.LimiteCredito != nil {
		c.LimiteCredito = *cmd.LimiteCredito
	}
	if cmd.Activo != nil {
		c.Activo = *cmd.Activo
	}
}

// Crear es idempotente: si el id ya existe, o si ya hay un cliente con ese
// documento en la empresa, devuelve el registro vigente (existente = true) y
// el POS remapea sus ventas al id del servidor.
func (s *Servicio) Crear(ctx context.Context, cmd ClienteCmd) (domain.Cliente, bool, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Cliente{}, false, err
	}
	if cmd.ID != nil {
		if previo, err := s.d.Clientes.PorID(ctx, a.EmpresaID, *cmd.ID); err == nil {
			return previo, true, nil
		} else if !esNoEncontrado(err) {
			return domain.Cliente{}, false, err
		}
	}
	c := domain.Cliente{ID: shared.NuevoID(), EmpresaID: a.EmpresaID, Activo: true}
	if cmd.ID != nil {
		c.ID = *cmd.ID
	}
	if a.SucursalID != (shared.ID{}) {
		suc := a.SucursalID
		c.SucursalRegistroID = &suc
	}
	aplicar(&c, cmd)
	if err := c.Normalizar(); err != nil {
		return c, false, err
	}
	if c.NumeroDocumento != "" {
		if previo, err := s.d.Clientes.PorDocumento(ctx, a.EmpresaID, c.TipoDocumento, c.NumeroDocumento); err == nil {
			return previo, true, nil
		} else if !esNoEncontrado(err) {
			return domain.Cliente{}, false, err
		}
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error { return s.d.Clientes.Crear(ctx, c) })
	if err != nil && shared.Como(err).Codigo == shared.CodigoDuplicado {
		// carrera: otro POS registró el mismo id o documento a la vez
		if previo, e := s.d.Clientes.PorID(ctx, a.EmpresaID, c.ID); e == nil {
			return previo, true, nil
		}
		if previo, e := s.d.Clientes.PorDocumento(ctx, a.EmpresaID, c.TipoDocumento, c.NumeroDocumento); e == nil {
			return previo, true, nil
		}
	}
	if err != nil {
		return domain.Cliente{}, false, err
	}
	c, err = s.d.Clientes.PorID(ctx, a.EmpresaID, c.ID)
	return c, false, err
}

func (s *Servicio) Actualizar(ctx context.Context, id shared.ID, cmd ClienteCmd) (domain.Cliente, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Cliente{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		c, err := s.d.Clientes.PorID(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		aplicar(&c, cmd)
		if err := c.Normalizar(); err != nil {
			return err
		}
		return s.d.Clientes.Actualizar(ctx, c)
	})
	if err != nil {
		return domain.Cliente{}, err
	}
	return s.d.Clientes.PorID(ctx, a.EmpresaID, id)
}

// Eliminar borra el cliente (lógico). No se permite si tiene ventas al crédito
// pendientes de cobro: primero hay que cobrar o anular esa deuda.
func (s *Servicio) Eliminar(ctx context.Context, id shared.ID) error {
	a, err := actor(ctx)
	if err != nil {
		return err
	}
	return s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		c, err := s.d.Clientes.PorID(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		if c.Metricas.Deuda.IsPositive() {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio,
				"El cliente tiene una deuda pendiente de S/ "+c.Metricas.Deuda.StringFixed(2)+": cóbrala antes de eliminarlo")
		}
		return s.d.Clientes.Eliminar(ctx, a.EmpresaID, id)
	})
}

// ConsultarDni: primero la caché (consultas_documentos, compartida por
// todas las empresas); si venció o no existe, el proveedor externo. Sin
// proveedor configurado se usa la caché aunque esté vencida o se responde 503.
func (s *Servicio) ConsultarDni(ctx context.Context, numero string) (domain.ConsultaDocumento, error) {
	if _, err := actor(ctx); err != nil {
		return domain.ConsultaDocumento{}, err
	}
	if !domain.DocumentoValido(domain.DNI, numero) {
		return domain.ConsultaDocumento{}, shared.Validacion("Número de DNI inválido",
			shared.ErrorCampo{Campo: "path.numero", Mensaje: "el DNI debe tener 8 dígitos"})
	}
	cache, err := s.d.Clientes.ConsultaEnCache(ctx, "DNI", numero)
	hayCache := err == nil
	if err != nil && !esNoEncontrado(err) {
		return domain.ConsultaDocumento{}, err
	}
	if hayCache && s.d.Reloj.Ahora().Sub(cache.ConsultadoEn) < domain.VigenciaCache("DNI") {
		return cache, nil
	}
	if s.d.Consultor == nil {
		if hayCache {
			return cache, nil
		}
		return domain.ConsultaDocumento{}, shared.ServicioExterno(
			"La consulta de DNI no está configurada: falta el proveedor RENIEC")
	}
	r, crudo, err := s.d.Consultor.Consultar(ctx, "DNI", numero)
	if err != nil {
		if hayCache && shared.Como(err).Tipo == shared.TipoServicioExterno {
			return cache, nil
		}
		return domain.ConsultaDocumento{}, err
	}
	r.Tipo, r.Numero, r.Fuente, r.ConsultadoEn = "DNI", numero, "RENIEC", s.d.Reloj.Ahora()
	if err := s.d.Clientes.GuardarConsulta(ctx, r, crudo); err != nil {
		return domain.ConsultaDocumento{}, err
	}
	return r, nil
}
