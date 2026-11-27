// Package arranque es la raíz de composición: conecta repositorios,
// servicios de seguridad, casos de uso y el router HTTP. Lo usan cmd/api y
// las pruebas de integración, así ambos ejecutan exactamente el mismo grafo.
package arranque

import (
	"log/slog"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5/pgxpool"

	authapp "culturafit/backend/internal/application/auth"
	cajaapp "culturafit/backend/internal/application/caja"
	catalogoapp "culturafit/backend/internal/application/catalogo"
	clientesapp "culturafit/backend/internal/application/clientes"
	"culturafit/backend/internal/application/contexto"
	dashboardapp "culturafit/backend/internal/application/dashboard"
	inventarioapp "culturafit/backend/internal/application/inventario"
	"culturafit/backend/internal/application/rbac"
	syncapp "culturafit/backend/internal/application/sincronizacion"
	ventasapp "culturafit/backend/internal/application/ventas"
	"culturafit/backend/internal/infrastructure/config"
	"culturafit/backend/internal/infrastructure/postgres"
	"culturafit/backend/internal/infrastructure/security"
	httpapi "culturafit/backend/internal/presentation/http"
	"culturafit/backend/internal/presentation/http/handlers"
)

type Opciones struct {
	Config      config.Config
	Pool        *pgxpool.Pool
	Logger      *slog.Logger
	SecretoJWT  []byte
	CostoBcrypt int
}

func Construir(o Opciones) (*gin.Engine, error) {
	if o.CostoBcrypt == 0 {
		o.CostoBcrypt = 12
	}
	p := o.Pool
	tx := postgres.NuevoTxManager(p)
	usuarios := postgres.NuevoUsuarioRepo(p)
	empleados := postgres.NuevoEmpleadoRepo(p)
	sesiones := postgres.NuevoSesionRepo(p)
	roles := postgres.NuevoRolRepo(p)
	consultas := postgres.NuevoContextoRepo(p)
	hasher := security.NuevoBcrypt(o.CostoBcrypt)

	auth := authapp.NuevoServicio(authapp.Dependencias{
		Tx: tx, Usuarios: usuarios, Empleados: empleados, Sesiones: sesiones, Roles: roles, Contexto: consultas,
		Hasher:      hasher,
		Tokens:      security.NuevoTokens(o.SecretoJWT, o.Config.AccessTTL),
		Limitador:   security.NuevoLimitador(5, 15*time.Minute),
		LimitadorIP: security.NuevoLimitador(50, 15*time.Minute),
		AccesoTTL:   o.Config.AccessTTL,
		RefreshTTL:  o.Config.RefreshTTL,
	})
	permisos := rbac.NuevoServicio(rbac.Dependencias{
		Tx: tx, Roles: roles, Empleados: empleados, Usuarios: usuarios, Sesiones: sesiones,
		Contexto: consultas, Hasher: hasher,
	})

	catalogoRepo := postgres.NuevoCatalogoRepo(p)
	productos := postgres.NuevoProductoRepo(p)
	inventarioRepo := postgres.NuevoInventarioRepo(p)
	cajaRepo := postgres.NuevoCajaRepo(p)
	caja := cajaapp.NuevoServicio(cajaapp.Dependencias{Tx: tx, Caja: cajaRepo, Contexto: consultas})
	clientes := clientesapp.NuevoServicio(clientesapp.Dependencias{Tx: tx, Clientes: postgres.NuevoClientesRepo(p)})
	ventas := ventasapp.NuevoServicio(ventasapp.Dependencias{
		Tx: tx, Ventas: postgres.NuevoVentasRepo(p), Caja: caja, CajaRepo: cajaRepo, Contexto: consultas})

	return httpapi.NuevoRouter(httpapi.Dependencias{
		Caja:     caja,
		Clientes: clientes,
		Ventas:   ventas,
		Sync: syncapp.NuevoServicio(syncapp.Dependencias{Tx: tx, Sync: postgres.NuevoSyncRepo(p),
			Aplicadores: handlers.AplicadoresSync(ventas, caja, clientes), Logger: o.Logger}),
		Dashboard: dashboardapp.NuevoServicio(dashboardapp.Dependencias{
			Dashboard: postgres.NuevoDashboardRepo(p), Caja: cajaRepo, Inventario: inventarioRepo}),
		Catalogo: catalogoapp.NuevoServicio(catalogoapp.Dependencias{
			Tx: tx, Catalogo: catalogoRepo, Productos: productos, Inventario: inventarioRepo, Contexto: consultas}),
		Inventario: inventarioapp.NuevoServicio(inventarioapp.Dependencias{
			Tx: tx, Inventario: inventarioRepo, Catalogo: catalogoRepo, Productos: productos, Contexto: consultas}),
		Logger:       o.Logger,
		Version:      o.Config.Version,
		Produccion:   o.Config.Produccion(),
		CORSOrigenes: o.Config.CORSOrigenes,
		BD:           p,
		Autenticador: auth,
		Auth:         auth,
		RBAC:         permisos,
		Contexto:     contexto.NuevoServicio(tx, consultas, empleados),
	})
}
