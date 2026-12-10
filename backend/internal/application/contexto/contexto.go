// Package contexto expone la información de empresa y sucursal que el POS y el
// panel necesitan al iniciar: empresa y ajustes, sucursales permitidas, métodos
// de pago, series y registro de dispositivos.
package contexto

import (
	"context"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/auth"
	"culturafit/backend/internal/domain/shared"
)

// ---------------------------------------------------------------- Modelos de lectura

type Configuracion struct {
	ModoOperacion         string
	RequiereCajaAbierta   bool
	PermitirStockNegativo bool
	UsarNombreCorto       bool
	UsarVariantes         bool
	DiasAlertaVencimiento int
	TicketNotaPie         string
	TicketMostrarTerminos bool
	TicketTerminos        string
}

type CuentaCobro struct {
	ID               shared.ID
	Tipo             string
	Entidad          string
	Titular          string
	NumeroCuenta     string
	CCI              string
	Telefono         string
	QRURL            string
	Moneda           string
	MostrarEnTickets bool
	Orden            int
	Activo           bool
}

type Empresa struct {
	ID              shared.ID
	RUC             string
	RazonSocial     string
	NombreComercial string
	Rubro           string
	Descripcion     string
	LogoURL         string
	Moneda          string
	SimboloMoneda   string
	Whatsapp        string
	Email           string
	SitioWeb        string
	DireccionFiscal string
	Ubigeo          string
	TotalSucursales int
	Configuracion   Configuracion
	CuentasCobro    []CuentaCobro
}

type Sucursal struct {
	ID          shared.ID
	Codigo      string
	Nombre      string
	Direccion   string
	Ubigeo      string
	Telefono    string
	Email       string
	EsPrincipal bool
	Activo      bool
	// Localidad: "Distrito - Provincia - Departamento" del ubigeo (vacía si no tiene)
	Localidad string
}

type MetodoPago struct {
	ID                 shared.ID
	Codigo             string
	Nombre             string
	Tipo               string
	RequiereReferencia bool
	PermiteVuelto      bool
	CuentaCobroID      *shared.ID
	ComisionPorcentaje shared.Decimal
	EsSistema          bool
	Activo             bool
	Habilitado         bool
	Orden              int
}

type Serie struct {
	ID                shared.ID
	Serie             string
	CorrelativoActual int
	CajaID            *shared.ID
	Activo            bool
}

type Dispositivo struct {
	ID            shared.ID
	EmpresaID     shared.ID
	SucursalID    shared.ID
	CajaID        *shared.ID
	Nombre        string
	Plataforma    string
	Identificador string
	VersionApp    string
	RegistradoPor shared.ID
	Series        []Serie
}

// Consultas es el puerto de lectura/registro de contexto (implementado en postgres).
type Consultas interface {
	Empresa(ctx context.Context, empresaID shared.ID) (Empresa, error)
	Sucursales(ctx context.Context, empresaID shared.ID, ids []shared.ID) ([]Sucursal, error)
	MetodosPago(ctx context.Context, empresaID, sucursalID shared.ID) ([]MetodoPago, error)
	Series(ctx context.Context, empresaID, sucursalID shared.ID, cajaID *shared.ID) ([]Serie, error)
	CajasActivas(ctx context.Context, sucursalID shared.ID) ([]shared.ID, error)
	GuardarDispositivo(ctx context.Context, d Dispositivo) (Dispositivo, error)
}

// ---------------------------------------------------------------- Casos de uso

type Servicio struct {
	tx        application.TxManager
	consultas Consultas
	cfg       ConfiguracionRepo
	empleados auth.EmpleadoRepositorio
	almacen   application.AlmacenImagenes
	cifrador  Cifrador
}

func NuevoServicio(tx application.TxManager, c Consultas, e auth.EmpleadoRepositorio) *Servicio {
	return &Servicio{tx: tx, consultas: c, empleados: e}
}

func actor(ctx context.Context) (shared.Actor, error) {
	a, ok := application.ActorDesde(ctx)
	if !ok || !a.Autenticado() {
		return a, shared.NoAutenticado(shared.CodigoNoAutenticado, "Se requiere autenticación")
	}
	return a, nil
}

func (s *Servicio) Empresa(ctx context.Context) (Empresa, error) {
	a, err := actor(ctx)
	if err != nil {
		return Empresa{}, err
	}
	return s.consultas.Empresa(ctx, a.EmpresaID)
}

// Sucursales devuelve solo las sucursales que el empleado puede operar.
func (s *Servicio) Sucursales(ctx context.Context) ([]Sucursal, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	e, err := s.empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, a.EmpresaID)
	if err != nil {
		return nil, err
	}
	return s.consultas.Sucursales(ctx, a.EmpresaID, e.Sucursales)
}

func (s *Servicio) MetodosPago(ctx context.Context) ([]MetodoPago, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	return s.consultas.MetodosPago(ctx, a.EmpresaID, a.SucursalID)
}

func (s *Servicio) Series(ctx context.Context) ([]Serie, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	return s.consultas.Series(ctx, a.EmpresaID, a.SucursalID, nil)
}

// RegistrarDispositivo da de alta (o actualiza) el POS en la sucursal activa.
// Si no se indica caja y la sucursal tiene una sola, se asigna esa: el POS
// necesita una caja para numerar offline con sus propias series.
func (s *Servicio) RegistrarDispositivo(ctx context.Context, d Dispositivo) (Dispositivo, error) {
	a, err := actor(ctx)
	if err != nil {
		return Dispositivo{}, err
	}
	d.EmpresaID, d.SucursalID, d.RegistradoPor = a.EmpresaID, a.SucursalID, a.UsuarioID
	var r Dispositivo
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var err error
		r, err = RegistrarDispositivo(ctx, s.consultas, d)
		return err
	})
	return r, err
}

// RegistrarDispositivo es la regla compartida con el login (que también registra el POS).
func RegistrarDispositivo(ctx context.Context, c Consultas, d Dispositivo) (Dispositivo, error) {
	cajas, err := c.CajasActivas(ctx, d.SucursalID)
	if err != nil {
		return Dispositivo{}, err
	}
	if d.CajaID != nil {
		valida := false
		for _, id := range cajas {
			valida = valida || id == *d.CajaID
		}
		if !valida {
			return Dispositivo{}, shared.ReglaNegocio(shared.CodigoReglaNegocio, "La caja no pertenece a la sucursal o está inactiva")
		}
	} else if len(cajas) > 0 {
		// Sin caja indicada se liga a la primera caja activa (por código), para
		// que cualquier cuenta pueda entrar al POS aunque la sucursal tenga varias.
		d.CajaID = &cajas[0]
	}
	guardado, err := c.GuardarDispositivo(ctx, d)
	if err != nil {
		return Dispositivo{}, err
	}
	if guardado.CajaID != nil {
		guardado.Series, err = c.Series(ctx, d.EmpresaID, d.SucursalID, guardado.CajaID)
	}
	return guardado, err
}
