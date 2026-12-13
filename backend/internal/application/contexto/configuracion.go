package contexto

import (
	"context"
	"encoding/json"
	"regexp"
	"strings"
	"time"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/clientes"
	"culturafit/backend/internal/domain/shared"
)

type Cifrador interface {
	Cifrar(plano []byte) ([]byte, error)
	Descifrar(cifrado []byte) ([]byte, error)
}

type Integracion struct {
	Proveedor     string
	Activo        bool
	Configurado   bool
	Configuracion map[string]any
	UpdatedAt     *time.Time
}

type DispositivoDetalle struct {
	ID           shared.ID
	SucursalID   shared.ID
	Sucursal     string
	CajaID       *shared.ID
	Caja         string
	Nombre       string
	Plataforma   string
	Identificador string
	VersionApp   string
	UltimoSyncEn *time.Time
	Activo       bool
}

type Impresora struct {
	ID                  shared.ID
	SucursalID          shared.ID
	DispositivoID       *shared.ID
	Nombre              string
	TipoConexion        string
	Direccion           string
	AnchoPapelMM        int
	CaracteresPorLinea  *int
	EsPredeterminada    bool
	Opciones            map[string]any
	Activo              bool
}

type Suscripcion struct {
	Estado               string
	Inicio               time.Time
	Fin                  *time.Time
	RenovacionAutomatica bool
	Precio               shared.Decimal
	Observaciones        string
	PlanID               shared.ID
	PlanCodigo           string
	PlanNombre           string
	PlanPrecioMensual    shared.Decimal
	MaxSucursales        *int
	MaxUsuarios          *int
	MaxProductos         *int
	UsoSucursales        int
	UsoUsuarios          int
	UsoProductos         int
}

type Ubigeo struct {
	Codigo       string
	Departamento string
	Provincia    string
	Distrito     string
}

type ActualizarEmpresaCmd struct {
	RUC             *string
	RazonSocial     *string
	NombreComercial *string
	Rubro           *string
	Descripcion     *string
	LogoURL         *string
	Whatsapp        *string
	Email           *string
	SitioWeb        *string
	DireccionFiscal *string
	Ubigeo          *string
}

type ActualizarConfiguracionCmd struct {
	ModoOperacion         *string
	RequiereCajaAbierta   *bool
	PermitirStockNegativo *bool
	UsarNombreCorto       *bool
	UsarVariantes         *bool
	DiasAlertaVencimiento *int
	TicketNotaPie         *string
	TicketMostrarTerminos *bool
	TicketTerminos        *string
}

type CuentaCobroCmd struct {
	Tipo              string
	Entidad           string
	Titular           string
	NumeroCuenta      string
	CCI               string
	Telefono          string
	QRURL             string
	MostrarEnTickets  bool
	Orden             int
	Activo            bool
}

type CuentaCobroActualizarCmd struct {
	Tipo             *string
	Entidad          *string
	Titular          *string
	NumeroCuenta     *string
	CCI              *string
	Telefono         *string
	QRURL            *string
	MostrarEnTickets *bool
	Orden            *int
	Activo           *bool
}

type SucursalCrearCmd struct {
	Codigo      string
	Nombre      string
	Direccion   string
	Ubigeo      string
	Telefono    string
	Email       string
	EsPrincipal bool
}

type SucursalActualizarCmd struct {
	Codigo      *string
	Nombre      *string
	Direccion   *string
	Ubigeo      *string
	Telefono    *string
	Email       *string
	EsPrincipal *bool
	Activo      *bool
}

type SucursalMetodoItem struct {
	MetodoPagoID shared.ID
	Habilitado   bool
}

type MetodoPagoCrearCmd struct {
	Codigo             string
	Nombre             string
	Tipo               string
	RequiereReferencia bool
	PermiteVuelto      bool
	CuentaCobroID      *shared.ID
	ComisionPorcentaje shared.Decimal
	Orden              int
	Activo             bool
}

type MetodoPagoActualizarCmd struct {
	Nombre             *string
	Tipo               *string
	RequiereReferencia *bool
	PermiteVuelto      *bool
	CuentaCobroID      *shared.ID
	ComisionPorcentaje *shared.Decimal
	Orden              *int
	Activo             *bool
}

type SerieCrearCmd struct {
	Serie             string
	CajaID            *shared.ID
	CorrelativoActual int
	Activo            bool
}

type SerieActualizarCmd struct {
	CajaID            *shared.ID
	CorrelativoActual *int
	Activo            *bool
}

type DispositivoActualizarCmd struct {
	Nombre *string
	CajaID *shared.ID
	Activo *bool
}

type ImpresoraCrearCmd struct {
	DispositivoID      *shared.ID
	Nombre             string
	TipoConexion       string
	Direccion          string
	AnchoPapelMM       int
	CaracteresPorLinea *int
	EsPredeterminada   bool
	Opciones           map[string]any
	Activo             bool
}

type ImpresoraActualizarCmd struct {
	DispositivoID      *shared.ID
	Nombre             *string
	TipoConexion       *string
	Direccion          *string
	AnchoPapelMM       *int
	CaracteresPorLinea *int
	EsPredeterminada   *bool
	Opciones           map[string]any
	Activo             *bool
}

type ConfiguracionRepo interface {
	ActualizarEmpresa(ctx context.Context, empresaID shared.ID, cmd ActualizarEmpresaCmd) error
	ActualizarLogoEmpresa(ctx context.Context, empresaID shared.ID, logoURL string) error
	ActualizarConfiguracion(ctx context.Context, empresaID shared.ID, cmd ActualizarConfiguracionCmd) (Configuracion, error)
	ListarIntegraciones(ctx context.Context, empresaID shared.ID) ([]Integracion, error)
	GuardarIntegracion(ctx context.Context, empresaID shared.ID, proveedor string, activo bool, cfgJSON, credCifradas []byte) (Integracion, error)
	CredencialesIntegracion(ctx context.Context, empresaID shared.ID, proveedor string) (activo bool, cfgJSON, credCifradas []byte, err error)

	ListarCuentasCobro(ctx context.Context, empresaID shared.ID) ([]CuentaCobro, error)
	CrearCuentaCobro(ctx context.Context, empresaID shared.ID, cmd CuentaCobroCmd) (CuentaCobro, error)
	ActualizarCuentaCobro(ctx context.Context, empresaID, id shared.ID, cmd CuentaCobroActualizarCmd) (CuentaCobro, error)
	EliminarCuentaCobro(ctx context.Context, empresaID, id shared.ID) error

	TodasSucursales(ctx context.Context, empresaID shared.ID) ([]Sucursal, error)
	SucursalPorID(ctx context.Context, empresaID, id shared.ID) (Sucursal, error)
	CrearSucursal(ctx context.Context, empresaID, empleadoID shared.ID, todasSucursales bool, cmd SucursalCrearCmd) (Sucursal, error)
	ActualizarSucursal(ctx context.Context, empresaID, id shared.ID, cmd SucursalActualizarCmd) (Sucursal, error)
	MetodosPagoSucursal(ctx context.Context, empresaID, sucursalID shared.ID) ([]MetodoPago, error)
	ActualizarMetodosPagoSucursal(ctx context.Context, empresaID, sucursalID shared.ID, items []SucursalMetodoItem) ([]MetodoPago, error)

	CrearMetodoPago(ctx context.Context, empresaID shared.ID, cmd MetodoPagoCrearCmd) (MetodoPago, error)
	ActualizarMetodoPago(ctx context.Context, empresaID, id shared.ID, cmd MetodoPagoActualizarCmd) (MetodoPago, error)

	CrearSerie(ctx context.Context, empresaID, sucursalID shared.ID, cmd SerieCrearCmd) (Serie, error)
	ActualizarSerie(ctx context.Context, empresaID, sucursalID, id shared.ID, cmd SerieActualizarCmd) (Serie, error)

	ListarDispositivos(ctx context.Context, empresaID shared.ID, sucursales []shared.ID) ([]DispositivoDetalle, error)
	ActualizarDispositivo(ctx context.Context, empresaID, id shared.ID, cmd DispositivoActualizarCmd) (DispositivoDetalle, error)

	ListarImpresoras(ctx context.Context, empresaID, sucursalID shared.ID, dispositivoID *shared.ID) ([]Impresora, error)
	CrearImpresora(ctx context.Context, empresaID, sucursalID shared.ID, cmd ImpresoraCrearCmd) (Impresora, error)
	ActualizarImpresora(ctx context.Context, empresaID, sucursalID, id shared.ID, cmd ImpresoraActualizarCmd) (Impresora, error)
	EliminarImpresora(ctx context.Context, empresaID, sucursalID, id shared.ID) error

	Suscripcion(ctx context.Context, empresaID shared.ID) (Suscripcion, error)
	ActualizarSuscripcion(ctx context.Context, empresaID shared.ID, cmd SuscripcionActualizarCmd) (Suscripcion, error)
	Ubigeos(ctx context.Context, q string, limite int) ([]Ubigeo, error)
}

type SuscripcionActualizarCmd struct {
	PlanCodigo           *string
	Estado               *string
	Fin                  *time.Time
	RenovacionAutomatica *bool
	Observaciones        *string
}

var (
	reSerie    = regexp.MustCompile(`^[A-Z0-9]{1,4}$`)
	reCCI      = regexp.MustCompile(`^[0-9]{20}$`)
	reUbigeo   = regexp.MustCompile(`^[0-9]{6}$`)
)

func (s *Servicio) ConfigurarExtras(cfg ConfiguracionRepo, almacen application.AlmacenImagenes, cifrador Cifrador) *Servicio {
	s.cfg = cfg
	s.almacen = almacen
	s.cifrador = cifrador
	return s
}

func (s *Servicio) ActualizarEmpresa(ctx context.Context, cmd ActualizarEmpresaCmd) (Empresa, error) {
	a, err := actor(ctx)
	if err != nil {
		return Empresa{}, err
	}
	if cmd.RUC != nil && strings.TrimSpace(*cmd.RUC) != "" && !clientes.DocumentoValido(clientes.RUC, strings.TrimSpace(*cmd.RUC)) {
		return Empresa{}, shared.Validacion("RUC inválido", shared.ErrorCampo{Campo: "ruc", Mensaje: "el RUC debe tener 11 dígitos válidos"})
	}
	if cmd.Ubigeo != nil && strings.TrimSpace(*cmd.Ubigeo) != "" && !reUbigeo.MatchString(strings.TrimSpace(*cmd.Ubigeo)) {
		return Empresa{}, shared.Validacion("Ubigeo inválido", shared.ErrorCampo{Campo: "ubigeo", Mensaje: "debe tener 6 dígitos"})
	}
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		return s.cfg.ActualizarEmpresa(ctx, a.EmpresaID, cmd)
	})
	if err != nil {
		return Empresa{}, err
	}
	return s.consultas.Empresa(ctx, a.EmpresaID)
}

func (s *Servicio) SubirLogo(ctx context.Context, datos []byte) (Empresa, error) {
	a, err := actor(ctx)
	if err != nil {
		return Empresa{}, err
	}
	if s.almacen == nil {
		return Empresa{}, shared.NoImplementado("El almacenamiento de imágenes no está configurado")
	}
	subida, err := s.almacen.Guardar(ctx, "empresas/"+a.EmpresaID.String(), datos)
	if err != nil {
		return Empresa{}, err
	}
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		return s.cfg.ActualizarLogoEmpresa(ctx, a.EmpresaID, subida.URL)
	})
	if err != nil {
		_ = s.almacen.Eliminar(ctx, subida.Origen, subida.Key)
		return Empresa{}, err
	}
	return s.consultas.Empresa(ctx, a.EmpresaID)
}

func (s *Servicio) ActualizarConfiguracion(ctx context.Context, cmd ActualizarConfiguracionCmd) (Configuracion, error) {
	a, err := actor(ctx)
	if err != nil {
		return Configuracion{}, err
	}
	var out Configuracion
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		out, e = s.cfg.ActualizarConfiguracion(ctx, a.EmpresaID, cmd)
		return e
	})
	return out, err
}

func (s *Servicio) ListarIntegraciones(ctx context.Context) ([]Integracion, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	return s.cfg.ListarIntegraciones(ctx, a.EmpresaID)
}

func (s *Servicio) GuardarIntegracion(ctx context.Context, proveedor string, activo bool, configMap map[string]any, credMap map[string]string) (Integracion, error) {
	a, err := actor(ctx)
	if err != nil {
		return Integracion{}, err
	}
	if configMap == nil {
		configMap = map[string]any{}
	}
	cfgJSON, err := json.Marshal(configMap)
	if err != nil {
		return Integracion{}, shared.Validacion("Configuración inválida")
	}
	var credCifradas []byte
	if len(credMap) > 0 {
		if s.cifrador == nil {
			return Integracion{}, shared.NoImplementado("No hay clave de cifrado para credenciales")
		}
		rawCred, err := json.Marshal(credMap)
		if err != nil {
			return Integracion{}, err
		}
		credCifradas, err = s.cifrador.Cifrar(rawCred)
		if err != nil {
			return Integracion{}, err
		}
	}
	var out Integracion
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		out, e = s.cfg.GuardarIntegracion(ctx, a.EmpresaID, proveedor, activo, cfgJSON, credCifradas)
		return e
	})
	return out, err
}

func (s *Servicio) CredencialesProveedor(ctx context.Context, empresaID shared.ID, proveedor string) (configMap map[string]any, credMap map[string]string, ok bool, err error) {
	if s.cfg == nil {
		return nil, nil, false, nil
	}
	activo, cfgJSON, credCifradas, err := s.cfg.CredencialesIntegracion(ctx, empresaID, proveedor)
	if err != nil {
		if shared.Como(err).Tipo == shared.TipoNoEncontrado {
			return nil, nil, false, nil
		}
		return nil, nil, false, err
	}
	if !activo {
		return nil, nil, false, nil
	}
	configMap = map[string]any{}
	if len(cfgJSON) > 0 {
		_ = json.Unmarshal(cfgJSON, &configMap)
	}
	credMap = map[string]string{}
	if len(credCifradas) > 0 && s.cifrador != nil {
		plano, err := s.cifrador.Descifrar(credCifradas)
		if err != nil {
			return nil, nil, false, err
		}
		_ = json.Unmarshal(plano, &credMap)
	}
	return configMap, credMap, true, nil
}

func (s *Servicio) ListarCuentasCobro(ctx context.Context) ([]CuentaCobro, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	return s.cfg.ListarCuentasCobro(ctx, a.EmpresaID)
}

func (s *Servicio) CrearCuentaCobro(ctx context.Context, cmd CuentaCobroCmd) (CuentaCobro, error) {
	a, err := actor(ctx)
	if err != nil {
		return CuentaCobro{}, err
	}
	if cmd.Tipo == "BANCARIA" && strings.TrimSpace(cmd.NumeroCuenta) == "" && strings.TrimSpace(cmd.CCI) == "" {
		return CuentaCobro{}, shared.Validacion("Cuenta bancaria incompleta",
			shared.ErrorCampo{Campo: "numero_cuenta", Mensaje: "indica el número de cuenta o CCI"})
	}
	if cmd.Tipo == "BANCARIA" && cmd.CCI != "" && !reCCI.MatchString(cmd.CCI) {
		return CuentaCobro{}, shared.Validacion("CCI inválido",
			shared.ErrorCampo{Campo: "cci", Mensaje: "debe tener 20 dígitos"})
	}
	if cmd.Tipo == "BILLETERA" && strings.TrimSpace(cmd.Telefono) == "" {
		return CuentaCobro{}, shared.Validacion("Billetera incompleta",
			shared.ErrorCampo{Campo: "telefono", Mensaje: "el teléfono es obligatorio para billetera"})
	}
	var out CuentaCobro
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		out, e = s.cfg.CrearCuentaCobro(ctx, a.EmpresaID, cmd)
		return e
	})
	return out, err
}

func (s *Servicio) ActualizarCuentaCobro(ctx context.Context, id shared.ID, cmd CuentaCobroActualizarCmd) (CuentaCobro, error) {
	a, err := actor(ctx)
	if err != nil {
		return CuentaCobro{}, err
	}
	var out CuentaCobro
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		out, e = s.cfg.ActualizarCuentaCobro(ctx, a.EmpresaID, id, cmd)
		return e
	})
	return out, err
}

func (s *Servicio) EliminarCuentaCobro(ctx context.Context, id shared.ID) error {
	a, err := actor(ctx)
	if err != nil {
		return err
	}
	return s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		return s.cfg.EliminarCuentaCobro(ctx, a.EmpresaID, id)
	})
}

func (s *Servicio) SucursalesLista(ctx context.Context, todas bool) ([]Sucursal, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	// Quien transfiere stock necesita ver todas las sedes como destino
	if todas && (a.Tiene("sucursales.gestionar") || a.Tiene("inventario.transferir")) {
		return s.cfg.TodasSucursales(ctx, a.EmpresaID)
	}
	e, err := s.empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, a.EmpresaID)
	if err != nil {
		return nil, err
	}
	return s.consultas.Sucursales(ctx, a.EmpresaID, e.Sucursales)
}

func (s *Servicio) CrearSucursal(ctx context.Context, cmd SucursalCrearCmd) (Sucursal, error) {
	a, err := actor(ctx)
	if err != nil {
		return Sucursal{}, err
	}
	emp, err := s.empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, a.EmpresaID)
	if err != nil {
		return Sucursal{}, err
	}
	var out Sucursal
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		out, e = s.cfg.CrearSucursal(ctx, a.EmpresaID, emp.ID, emp.TodasSucursales, cmd)
		return e
	})
	return out, err
}

func (s *Servicio) ActualizarSucursal(ctx context.Context, id shared.ID, cmd SucursalActualizarCmd) (Sucursal, error) {
	a, err := actor(ctx)
	if err != nil {
		return Sucursal{}, err
	}
	emp, err := s.empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, a.EmpresaID)
	if err != nil {
		return Sucursal{}, err
	}
	if !emp.Habilitado() || (!emp.TodasSucursales && !emp.PuedeOperar(id)) {
		return Sucursal{}, shared.SinPermiso(shared.CodigoSucursalNoPermitida, "No tienes acceso a esa sucursal")
	}
	var out Sucursal
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		actual, err := s.cfg.SucursalPorID(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		if actual.EsPrincipal && cmd.Activo != nil && !*cmd.Activo {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "No se puede desactivar la sucursal principal")
		}
		if actual.EsPrincipal && cmd.EsPrincipal != nil && !*cmd.EsPrincipal {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "Marca otra sucursal como principal antes de quitarla")
		}
		out, err = s.cfg.ActualizarSucursal(ctx, a.EmpresaID, id, cmd)
		return err
	})
	return out, err
}

func (s *Servicio) MetodosPagoSucursal(ctx context.Context, sucursalID shared.ID) ([]MetodoPago, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	emp, err := s.empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, a.EmpresaID)
	if err != nil {
		return nil, err
	}
	if !emp.Habilitado() || (!emp.TodasSucursales && !emp.PuedeOperar(sucursalID)) {
		return nil, shared.SinPermiso(shared.CodigoSucursalNoPermitida, "No tienes acceso a esa sucursal")
	}
	return s.cfg.MetodosPagoSucursal(ctx, a.EmpresaID, sucursalID)
}

func (s *Servicio) ActualizarMetodosPagoSucursal(ctx context.Context, sucursalID shared.ID, items []SucursalMetodoItem) ([]MetodoPago, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	emp, err := s.empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, a.EmpresaID)
	if err != nil {
		return nil, err
	}
	if !emp.Habilitado() || (!emp.TodasSucursales && !emp.PuedeOperar(sucursalID)) {
		return nil, shared.SinPermiso(shared.CodigoSucursalNoPermitida, "No tienes acceso a esa sucursal")
	}
	var out []MetodoPago
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		out, e = s.cfg.ActualizarMetodosPagoSucursal(ctx, a.EmpresaID, sucursalID, items)
		return e
	})
	return out, err
}

func (s *Servicio) CrearMetodoPago(ctx context.Context, cmd MetodoPagoCrearCmd) (MetodoPago, error) {
	a, err := actor(ctx)
	if err != nil {
		return MetodoPago{}, err
	}
	if cmd.PermiteVuelto && cmd.Tipo != "EFECTIVO" {
		return MetodoPago{}, shared.Validacion("Solo el efectivo permite vuelto",
			shared.ErrorCampo{Campo: "permite_vuelto", Mensaje: "incompatible con tipo " + cmd.Tipo})
	}
	var out MetodoPago
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		out, e = s.cfg.CrearMetodoPago(ctx, a.EmpresaID, cmd)
		return e
	})
	return out, err
}

func (s *Servicio) ActualizarMetodoPago(ctx context.Context, id shared.ID, cmd MetodoPagoActualizarCmd) (MetodoPago, error) {
	a, err := actor(ctx)
	if err != nil {
		return MetodoPago{}, err
	}
	var out MetodoPago
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		out, e = s.cfg.ActualizarMetodoPago(ctx, a.EmpresaID, id, cmd)
		return e
	})
	return out, err
}

func (s *Servicio) CrearSerie(ctx context.Context, cmd SerieCrearCmd) (Serie, error) {
	a, err := actor(ctx)
	if err != nil {
		return Serie{}, err
	}
	cmd.Serie = strings.ToUpper(strings.TrimSpace(cmd.Serie))
	if !reSerie.MatchString(cmd.Serie) {
		return Serie{}, shared.Validacion("Formato de serie inválido", shared.ErrorCampo{Campo: "serie", Mensaje: "1 a 4 letras/números en mayúscula"})
	}
	var out Serie
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		out, e = s.cfg.CrearSerie(ctx, a.EmpresaID, a.SucursalID, cmd)
		return e
	})
	return out, err
}

func (s *Servicio) ActualizarSerie(ctx context.Context, id shared.ID, cmd SerieActualizarCmd) (Serie, error) {
	a, err := actor(ctx)
	if err != nil {
		return Serie{}, err
	}
	var out Serie
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		out, e = s.cfg.ActualizarSerie(ctx, a.EmpresaID, a.SucursalID, id, cmd)
		return e
	})
	return out, err
}

func (s *Servicio) ListarDispositivos(ctx context.Context) ([]DispositivoDetalle, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	var sucs []shared.ID
	if a.SucursalID != (shared.ID{}) {
		sucs = []shared.ID{a.SucursalID}
	} else {
		emp, err := s.empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, a.EmpresaID)
		if err != nil {
			return nil, err
		}
		sucs = emp.Sucursales
	}
	return s.cfg.ListarDispositivos(ctx, a.EmpresaID, sucs)
}

func (s *Servicio) ActualizarDispositivo(ctx context.Context, id shared.ID, cmd DispositivoActualizarCmd) (DispositivoDetalle, error) {
	a, err := actor(ctx)
	if err != nil {
		return DispositivoDetalle{}, err
	}
	var out DispositivoDetalle
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		out, e = s.cfg.ActualizarDispositivo(ctx, a.EmpresaID, id, cmd)
		if e != nil {
			return e
		}
		if a.SucursalID != (shared.ID{}) && out.SucursalID != a.SucursalID {
			return shared.SinPermiso(shared.CodigoSucursalNoPermitida, "El dispositivo pertenece a otra sucursal")
		}
		if a.SucursalID == (shared.ID{}) {
			emp, e := s.empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, a.EmpresaID)
			if e != nil {
				return e
			}
			if !emp.PuedeOperar(out.SucursalID) {
				return shared.SinPermiso(shared.CodigoSucursalNoPermitida, "No tiene acceso a la sucursal del dispositivo")
			}
		}
		return nil
	})
	return out, err
}

func (s *Servicio) ListarImpresoras(ctx context.Context, dispositivoID *shared.ID) ([]Impresora, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	return s.cfg.ListarImpresoras(ctx, a.EmpresaID, a.SucursalID, dispositivoID)
}

func (s *Servicio) CrearImpresora(ctx context.Context, cmd ImpresoraCrearCmd) (Impresora, error) {
	a, err := actor(ctx)
	if err != nil {
		return Impresora{}, err
	}
	if cmd.TipoConexion != "SISTEMA" && strings.TrimSpace(cmd.Direccion) == "" {
		return Impresora{}, shared.Validacion("La dirección de la impresora es obligatoria",
			shared.ErrorCampo{Campo: "direccion", Mensaje: "requerida para " + cmd.TipoConexion})
	}
	if cmd.AnchoPapelMM == 0 {
		cmd.AnchoPapelMM = 80
	}
	if cmd.Opciones == nil {
		cmd.Opciones = map[string]any{"cortar_papel": true, "abrir_gaveta": false, "codepage": "CP850"}
	}
	var out Impresora
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		out, e = s.cfg.CrearImpresora(ctx, a.EmpresaID, a.SucursalID, cmd)
		return e
	})
	return out, err
}

func (s *Servicio) ActualizarImpresora(ctx context.Context, id shared.ID, cmd ImpresoraActualizarCmd) (Impresora, error) {
	a, err := actor(ctx)
	if err != nil {
		return Impresora{}, err
	}
	var out Impresora
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		out, e = s.cfg.ActualizarImpresora(ctx, a.EmpresaID, a.SucursalID, id, cmd)
		return e
	})
	return out, err
}

func (s *Servicio) EliminarImpresora(ctx context.Context, id shared.ID) error {
	a, err := actor(ctx)
	if err != nil {
		return err
	}
	return s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		return s.cfg.EliminarImpresora(ctx, a.EmpresaID, a.SucursalID, id)
	})
}

func (s *Servicio) Suscripcion(ctx context.Context) (Suscripcion, error) {
	a, err := actor(ctx)
	if err != nil {
		return Suscripcion{}, err
	}
	return s.cfg.Suscripcion(ctx, a.EmpresaID)
}

func (s *Servicio) ActualizarSuscripcion(ctx context.Context, cmd SuscripcionActualizarCmd) (Suscripcion, error) {
	a, err := actor(ctx)
	if err != nil {
		return Suscripcion{}, err
	}
	var out Suscripcion
	err = s.tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		out, e = s.cfg.ActualizarSuscripcion(ctx, a.EmpresaID, cmd)
		return e
	})
	return out, err
}

func (s *Servicio) Ubigeos(ctx context.Context, q string, limite int) ([]Ubigeo, error) {
	if _, err := actor(ctx); err != nil {
		return nil, err
	}
	return s.cfg.Ubigeos(ctx, q, limite)
}
