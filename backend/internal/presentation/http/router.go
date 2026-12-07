// Package httpapi arma el servidor REST: cadena de middlewares, rutas por
// módulo y respuesta 501 para operaciones del contrato aún no implementadas.
package httpapi

import (
	"fmt"
	"log/slog"

	"github.com/gin-gonic/gin"

	authapp "culturafit/backend/internal/application/auth"
	cajaapp "culturafit/backend/internal/application/caja"
	"culturafit/backend/internal/application/catalogo"
	clientesapp "culturafit/backend/internal/application/clientes"
	"culturafit/backend/internal/application/contexto"
	cotizacionesapp "culturafit/backend/internal/application/cotizaciones"
	cxpapp "culturafit/backend/internal/application/cxp"
	dashboardapp "culturafit/backend/internal/application/dashboard"
	"culturafit/backend/internal/application/inventario"
	"culturafit/backend/internal/application/rbac"
	reportesapp "culturafit/backend/internal/application/reportes"
	syncapp "culturafit/backend/internal/application/sincronizacion"
	ventasapp "culturafit/backend/internal/application/ventas"
	"culturafit/backend/internal/presentation/http/handlers"
	"culturafit/backend/internal/presentation/http/middleware"
	"culturafit/backend/internal/presentation/http/openapi"
)

const Prefijo = "/api/v1"

type Dependencias struct {
	Logger       *slog.Logger
	Version      string
	Produccion   bool
	CORSOrigenes []string
	// ProxiesConfiables: proxies cuyo X-Forwarded-For se acepta (rate limit y auditoría por IP real).
	ProxiesConfiables []string
	UploadsDir        string
	BD                handlers.Verificador

	// Autenticador valida tokens y arma el Actor. Si es nil (pruebas de la
	// cadena HTTP) no se aplica seguridad.
	Autenticador middleware.Autenticador

	// Casos de uso por módulo. Un módulo nil no registra rutas: sus
	// operaciones responden 501 según el contrato.
	Auth         *authapp.Servicio
	RBAC         *rbac.Servicio
	Contexto     *contexto.Servicio
	Catalogo     *catalogo.Servicio
	Inventario   *inventario.Servicio
	Ventas       *ventasapp.Servicio
	Caja         *cajaapp.Servicio
	Clientes     *clientesapp.Servicio
	Dashboard    *dashboardapp.Servicio
	Reportes     *reportesapp.Servicio
	Cotizaciones *cotizacionesapp.Servicio
	CXP          *cxpapp.Servicio
	Sync         *syncapp.Servicio
}

func NuevoRouter(d Dependencias) (*gin.Engine, error) {
	if d.Produccion {
		gin.SetMode(gin.ReleaseMode)
	}
	doc, err := openapi.GetSwagger()
	if err != nil {
		return nil, err
	}
	contrato, err := middleware.NuevoContrato(doc, Prefijo)
	if err != nil {
		return nil, err
	}

	r := gin.New()
	r.HandleMethodNotAllowed = false
	r.RedirectTrailingSlash = false
	// Detrás de Traefik/Nginx y del BFF, la IP del cliente llega en X-Forwarded-For;
	// sin proxies confiables todo el tráfico parecería venir del proxy.
	if err := r.SetTrustedProxies(d.ProxiesConfiables); err != nil {
		return nil, fmt.Errorf("PROXIES_CONFIABLES inválido: %w", err)
	}

	r.Use(
		middleware.RequestID(),
		middleware.Recuperacion(d.Logger),
		middleware.Registro(d.Logger),
		middleware.CORS(d.CORSOrigenes),
		contrato.Validar(),
	)
	if d.Autenticador != nil {
		r.Use(middleware.Seguridad(d.Autenticador))
	}
	r.NoRoute(contrato.NoRoute())

	api := r.Group(Prefijo)

	if d.UploadsDir != "" {
		uploads := r.Group("/uploads", func(c *gin.Context) {
			c.Header("Cache-Control", "public, max-age=86400")
			c.Header("X-Content-Type-Options", "nosniff")
			c.Next()
		})
		uploads.Static("", d.UploadsDir)
	}

	sistema := handlers.Sistema{BD: d.BD, Version: d.Version}
	api.GET("/health", sistema.Health)

	if d.Auth != nil {
		h := handlers.Auth{Svc: d.Auth}
		api.POST("/auth/login", h.Login)
		api.POST("/auth/recuperar-clave", h.RecuperarClave)
		api.POST("/auth/restablecer-clave", h.RestablecerClave)
		api.POST("/auth/aceptar-invitacion", h.AceptarInvitacion)
		api.POST("/auth/refresh", h.Refresh)
		api.POST("/auth/logout", h.Logout)
		api.GET("/auth/me", h.Perfil)
		api.PATCH("/auth/me", h.MisDatos)
		api.PATCH("/auth/me/preferencias", h.Preferencias)
		api.POST("/auth/password", h.Password)
		api.POST("/auth/contexto", h.Contexto)
		api.POST("/auth/pin", h.Pin)
	}

	if d.RBAC != nil {
		h := handlers.RBAC{Svc: d.RBAC}
		api.GET("/permisos", h.Permisos)
		api.GET("/roles", h.Roles)
		api.POST("/roles", h.CrearRol)
		api.PATCH("/roles/:id", h.ActualizarRol)
		api.GET("/empleados", h.Empleados)
		api.POST("/empleados", h.CrearEmpleado)
		api.PATCH("/empleados/:id", h.ActualizarEmpleado)
		api.GET("/empleados/invitaciones", h.ListarInvitaciones)
		api.POST("/empleados/invitar", h.InvitarEmpleado)
		api.DELETE("/empleados/invitaciones/:id", h.RevocarInvitacion)
	}

	if d.Contexto != nil {
		h := handlers.Contexto{Svc: d.Contexto}
		api.GET("/empresa", h.Empresa)
		api.PATCH("/empresa", h.ActualizarEmpresa)
		api.POST("/empresa/logo", h.SubirLogoEmpresa)
		api.PATCH("/empresa/configuracion", h.ActualizarConfiguracion)
		api.GET("/empresa/integraciones", h.ListarIntegraciones)
		api.PUT("/empresa/integraciones/:proveedor", h.GuardarIntegracion)
		api.GET("/cuentas-cobro", h.ListarCuentasCobro)
		api.POST("/cuentas-cobro", h.CrearCuentaCobro)
		api.PATCH("/cuentas-cobro/:id", h.ActualizarCuentaCobro)
		api.DELETE("/cuentas-cobro/:id", h.EliminarCuentaCobro)
		api.GET("/sucursales", h.Sucursales)
		api.POST("/sucursales", h.CrearSucursal)
		api.PATCH("/sucursales/:id", h.ActualizarSucursal)
		api.GET("/sucursales/:id/metodos-pago", h.MetodosPagoSucursal)
		api.PUT("/sucursales/:id/metodos-pago", h.ActualizarMetodosPagoSucursal)
		api.GET("/metodos-pago", h.MetodosPago)
		api.POST("/metodos-pago", h.CrearMetodoPago)
		api.PATCH("/metodos-pago/:id", h.ActualizarMetodoPago)
		api.GET("/series", h.Series)
		api.POST("/series", h.CrearSerie)
		api.PATCH("/series/:id", h.ActualizarSerie)
		api.GET("/dispositivos", h.ListarDispositivos)
		api.POST("/dispositivos", h.RegistrarDispositivo)
		api.PATCH("/dispositivos/:id", h.ActualizarDispositivo)
		api.GET("/impresoras", h.ListarImpresoras)
		api.POST("/impresoras", h.CrearImpresora)
		api.PATCH("/impresoras/:id", h.ActualizarImpresora)
		api.DELETE("/impresoras/:id", h.EliminarImpresora)
		api.GET("/suscripcion", h.Suscripcion)
		api.PATCH("/suscripcion", h.ActualizarSuscripcion)
		api.GET("/ubigeos", h.Ubigeos)
	}

	if d.Catalogo != nil {
		h := handlers.Catalogo{Svc: d.Catalogo}
		api.GET("/categorias", h.Categorias)
		api.POST("/categorias", h.CrearCategoria)
		api.PATCH("/categorias/:id", h.ActualizarCategoria)
		api.DELETE("/categorias/:id", h.EliminarCategoria)
		api.GET("/marcas", h.Marcas)
		api.POST("/marcas", h.CrearMarca)
		api.PATCH("/marcas/:id", h.ActualizarMarca)
		api.DELETE("/marcas/:id", h.EliminarMarca)
		api.GET("/atributos", h.Atributos)
		api.POST("/atributos", h.CrearAtributo)
		api.PATCH("/atributos/:id", h.ActualizarAtributo)
		api.DELETE("/atributos/:id", h.EliminarAtributo)
		api.GET("/skus", h.Skus)
		api.POST("/skus", h.CrearSku)
		api.PATCH("/skus/:id", h.ActualizarSku)
		api.GET("/proveedores", h.Proveedores)
		api.POST("/proveedores", h.CrearProveedor)
		api.PATCH("/proveedores/:id", h.ActualizarProveedor)

		p := handlers.Productos{Svc: d.Catalogo}
		api.GET("/productos", p.Listar)
		api.POST("/productos", p.Crear)
		api.GET("/productos/kpis", p.Kpis)
		api.GET("/productos/:id", p.Obtener)
		api.PATCH("/productos/:id", p.Actualizar)
		api.DELETE("/productos/:id", p.Eliminar)
		api.POST("/productos/:id/imagenes", p.AgregarImagen)
		api.DELETE("/productos/:id/imagenes/:imagen_id", p.EliminarImagen)
		api.GET("/variantes/codigo/:codigo", p.Escanear)
	}

	if d.Inventario != nil {
		h := handlers.Inventario{Svc: d.Inventario}
		api.GET("/inventario/stock", h.Stock)
		api.GET("/inventario/stock-global", h.StockGlobal)
		api.GET("/productos/:id/stock-sucursales", h.StockProductoSucursales)
		api.PATCH("/inventario/stock/:sku_id", h.ConfigurarStock)
		api.GET("/inventario/kardex", h.Kardex)
		api.GET("/inventario/lotes-por-vencer", h.LotesPorVencer)
		api.GET("/inventario/reposicion", h.Reposicion)
		api.GET("/inventario/ajustes", h.Ajustes)
		api.POST("/inventario/ajustes", h.CrearAjuste)
		api.GET("/inventario/ajustes/:id", h.Ajuste)
		api.POST("/inventario/ajustes/:id/aplicar", h.AplicarAjuste)
		api.GET("/inventario/transferencias", h.Transferencias)
		api.POST("/inventario/transferencias", h.CrearTransferencia)
		api.GET("/inventario/transferencias/:id", h.Transferencia)
		api.POST("/inventario/transferencias/:id/despachar", h.DespacharTransferencia)
		api.POST("/inventario/transferencias/:id/recibir", h.RecibirTransferencia)
		api.GET("/producciones", h.Producciones)
		api.POST("/producciones", h.RegistrarProduccion)

		k := handlers.Compras{Svc: d.Inventario}
		api.GET("/compras", k.Listar)
		api.POST("/compras", k.Crear)
		api.GET("/compras/:id", k.Obtener)
		api.POST("/compras/:id/registrar", k.Registrar)
		api.POST("/compras/:id/anular", k.Anular)
	}

	if d.Ventas != nil {
		h := handlers.Ventas{Svc: d.Ventas}
		api.GET("/ventas", h.Listar)
		api.POST("/ventas", h.Crear)
		api.GET("/ventas/resumen", h.Resumen)
		api.GET("/ventas/:id", h.Obtener)
		api.POST("/ventas/:id/pagos", h.Abonar)
		api.POST("/ventas/:id/anular", h.Anular)
		api.POST("/ventas/:id/devoluciones", h.Devolver)
		api.GET("/clientes/:id/compras", h.ComprasCliente)
	}

	if d.Cotizaciones != nil {
		h := handlers.Cotizaciones{Svc: d.Cotizaciones}
		api.GET("/cotizaciones", h.Listar)
		api.POST("/cotizaciones", h.Crear)
		api.GET("/cotizaciones/:id", h.Obtener)
		api.PATCH("/cotizaciones/:id", h.Actualizar)
		api.POST("/cotizaciones/:id/convertir-venta", h.ConvertirAVenta)
	}

	if d.CXP != nil {
		h := handlers.CXP{Svc: d.CXP}
		api.GET("/cuentas-por-pagar", h.Listar)
		api.POST("/cuentas-por-pagar", h.Crear)
		api.GET("/cuentas-por-pagar/:id", h.Obtener)
		api.POST("/cuentas-por-pagar/:id/pagos", h.RegistrarPago)
		api.POST("/cuentas-por-pagar/:id/anular", h.Anular)
	}

	if d.Caja != nil {
		h := handlers.Caja{Svc: d.Caja}
		api.GET("/cajas", h.Cajas)
		api.POST("/cajas", h.CrearCaja)
		api.GET("/cajas/kpis", h.Kpis)
		api.PATCH("/cajas/:id", h.ActualizarCaja)
		api.GET("/jornadas", h.Jornadas)
		api.POST("/jornadas", h.AbrirJornada)
		api.GET("/jornadas/actual", h.JornadaActual)
		api.POST("/jornadas/:id/cerrar", h.CerrarJornada)
		api.GET("/turnos", h.Turnos)
		api.POST("/turnos", h.AbrirTurno)
		api.GET("/turnos/:id", h.Turno)
		api.GET("/turnos/:id/resumen", h.ResumenTurno)
		api.POST("/turnos/:id/cerrar", h.CerrarTurno)
		api.GET("/movimientos-caja", h.Movimientos)
		api.POST("/movimientos-caja", h.CrearMovimiento)
		api.POST("/movimientos-caja/:id/anular", h.AnularMovimiento)
		api.GET("/conceptos-caja", h.Conceptos)
	}

	if d.Clientes != nil {
		h := handlers.Clientes{Svc: d.Clientes}
		api.GET("/clientes", h.Listar)
		api.POST("/clientes", h.Crear)
		api.GET("/clientes/kpis", h.Kpis)
		api.GET("/clientes/:id", h.Obtener)
		api.PATCH("/clientes/:id", h.Actualizar)
		api.DELETE("/clientes/:id", h.Eliminar)
		api.GET("/consultas/dni/:numero", h.ConsultarDni)
	}

	if d.Dashboard != nil {
		api.GET("/dashboard", handlers.Dashboard{Svc: d.Dashboard}.Obtener)
	}

	if d.Reportes != nil {
		h := handlers.Reportes{Svc: d.Reportes}
		api.GET("/reportes/ventas-diarias", h.VentasDiarias)
		api.GET("/reportes/ventas-por-producto", h.VentasPorProducto)
		api.GET("/reportes/ventas-por-metodo", h.VentasPorMetodo)
		api.GET("/reportes/ventas-por-empleado", h.VentasPorEmpleado)
		api.GET("/reportes/ventas-por-cliente", h.VentasPorCliente)
		api.GET("/reportes/jornadas", h.Jornadas)
		api.GET("/reportes/turnos-arqueos", h.TurnosArqueos)
		api.GET("/reportes/inventario-valorizado", h.InventarioValorizado)
		api.GET("/reportes/bajo-stock", h.BajoStock)
		api.GET("/reportes/lotes-por-vencer", h.LotesPorVencer)
		api.GET("/reportes/compras", h.Compras)
		api.GET("/reportes/resumen-financiero", h.ResumenFinanciero)
		api.GET("/reportes/bitacora-movimientos", h.BitacoraMovimientos)
		api.GET("/reportes/movimientos-inventario", h.MovimientosInventario)
		api.GET("/reportes/movimientos-caja", h.MovimientosCaja)
		api.GET("/reportes/devoluciones", h.Devoluciones)
		api.GET("/reportes/ajustes-transferencias", h.AjustesTransferencias)
		api.GET("/reportes/producciones", h.Producciones)
		api.GET("/reportes/cuentas-por-pagar", h.CuentasPorPagar)
	}

	if d.Sync != nil {
		h := handlers.Sync{Svc: d.Sync}
		api.GET("/sync/estado", h.Estado)
		api.GET("/sync/pull", h.Pull)
		api.POST("/sync/push", h.Push)
	}

	return r, nil
}
