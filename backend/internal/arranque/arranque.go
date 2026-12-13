// Package arranque es la raíz de composición: conecta repositorios,
// servicios de seguridad, casos de uso y el router HTTP. Lo usan cmd/api y
// las pruebas de integración, así ambos ejecutan exactamente el mismo grafo.
package arranque

import (
	"context"
	"log/slog"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5/pgxpool"

	authapp "culturafit/backend/internal/application/auth"
	cajaapp "culturafit/backend/internal/application/caja"
	catalogoapp "culturafit/backend/internal/application/catalogo"
	clientesapp "culturafit/backend/internal/application/clientes"
	"culturafit/backend/internal/application/contexto"
	cotizacionesapp "culturafit/backend/internal/application/cotizaciones"
	cxpapp "culturafit/backend/internal/application/cxp"
	dashboardapp "culturafit/backend/internal/application/dashboard"
	inventarioapp "culturafit/backend/internal/application/inventario"
	"culturafit/backend/internal/application/rbac"
	reportesapp "culturafit/backend/internal/application/reportes"
	syncapp "culturafit/backend/internal/application/sincronizacion"
	ventasapp "culturafit/backend/internal/application/ventas"
	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/infrastructure/almacenamiento"
	"culturafit/backend/internal/infrastructure/config"
	"culturafit/backend/internal/infrastructure/consultadoc"
	"culturafit/backend/internal/infrastructure/correo"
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

	claveInt := o.Config.IntegracionesKey
	if claveInt == "" {
		claveInt = string(o.SecretoJWT)
	}
	cifrador := security.NuevoCifrador([]byte(claveInt))

	contextoSvc := contexto.NuevoServicio(tx, consultas, empleados)
	almacen := almacenamiento.NuevoAlmacen(
		o.Config.UploadsDir,
		o.Config.UploadsBaseURL,
		almacenamiento.CredencialesR2{
			Endpoint:        o.Config.R2Endpoint,
			Bucket:          o.Config.R2Bucket,
			AccessKeyID:     o.Config.R2AccessKeyID,
			SecretAccessKey: o.Config.R2SecretAccessKey,
			PublicURL:       o.Config.R2PublicURL,
		},
		func(ctx context.Context, empresaID shared.ID) (almacenamiento.CredencialesR2, bool, error) {
			cfgMap, credMap, ok, err := contextoSvc.CredencialesProveedor(ctx, empresaID, "CLOUDFLARE_R2")
			if err != nil || !ok {
				return almacenamiento.CredencialesR2{}, ok, err
			}
			c := almacenamiento.CredencialesR2{
				Endpoint:        strAny(cfgMap["endpoint"]),
				Bucket:          strAny(cfgMap["bucket"]),
				PublicURL:       strAny(cfgMap["public_url"]),
				AccessKeyID:     credMap["access_key_id"],
				SecretAccessKey: credMap["secret_access_key"],
			}
			return c, c.Valido(), nil
		},
	)
	contextoSvc.ConfigurarExtras(consultas, almacen, cifrador)

	consultorDNI := consultadoc.NuevoConsultorDocumentos(
		o.Config.DniAPIURL,
		o.Config.DniAPIToken,
		o.Config.DniAPIProveedor,
		func(ctx context.Context, empresaID shared.ID) (string, string, string, bool, error) {
			cfgMap, credMap, ok, err := contextoSvc.CredencialesProveedor(ctx, empresaID, "CONSULTA_DNI")
			if err != nil || !ok {
				return "", "", "", ok, err
			}
			return credMap["token"], strAny(cfgMap["url"]), strAny(cfgMap["proveedor"]), credMap["token"] != "", nil
		},
	)

	emisorCorreo := correo.NuevoSMTP(o.Config.SMTPHost, o.Config.SMTPPort, o.Config.SMTPUser, o.Config.SMTPPass, o.Config.SMTPFrom, o.Logger)
	recuperaciones := postgres.NuevoRecuperacionRepo(p)
	invitaciones := postgres.NuevoInvitacionRepo(p)
	cxpRepo := postgres.NuevoCXPRepo(p)
	cotRepo := postgres.NuevoCotizacionesRepo(p)

	auth := authapp.NuevoServicio(authapp.Dependencias{
		Tx: tx, Usuarios: usuarios, Empleados: empleados, Sesiones: sesiones, Roles: roles,
		Recuperacion: recuperaciones, Invitaciones: invitaciones, Contexto: consultas, Correo: emisorCorreo,
		Hasher:       hasher,
		Tokens:       security.NuevoTokens(o.SecretoJWT, o.Config.AccessTTL),
		Limitador:    postgres.NuevoLimitadorBD(p, 5, 15*time.Minute),
		LimitadorIP:  postgres.NuevoLimitadorBD(p, 50, 15*time.Minute),
		AccesoTTL:    o.Config.AccessTTL,
		RefreshTTL:   o.Config.RefreshTTL,
		AppPublicURL: o.Config.AppPublicURL,
		Produccion:   o.Config.Produccion(),
	})
	permisos := rbac.NuevoServicio(rbac.Dependencias{
		Tx: tx, Roles: roles, Empleados: empleados, Usuarios: usuarios, Sesiones: sesiones,
		Invitaciones: invitaciones, Contexto: consultas, Correo: emisorCorreo, Hasher: hasher,
		AppPublicURL: o.Config.AppPublicURL, Produccion: o.Config.Produccion(),
	})

	catalogoRepo := postgres.NuevoCatalogoRepo(p)
	productos := postgres.NuevoProductoRepo(p)
	inventarioRepo := postgres.NuevoInventarioRepo(p)
	cajaRepo := postgres.NuevoCajaRepo(p)
	caja := cajaapp.NuevoServicio(cajaapp.Dependencias{Tx: tx, Caja: cajaRepo, Contexto: consultas})
	clientes := clientesapp.NuevoServicio(clientesapp.Dependencias{
		Tx: tx, Clientes: postgres.NuevoClientesRepo(p), Consultor: consultorDNI})
	ventasRepo := postgres.NuevoVentasRepo(p)
	ventas := ventasapp.NuevoServicio(ventasapp.Dependencias{
		Tx: tx, Ventas: ventasRepo, Caja: caja, CajaRepo: cajaRepo, Contexto: consultas, Empleados: empleados, SecretoTicket: o.SecretoJWT})
	cotizaciones := cotizacionesapp.NuevoServicio(cotizacionesapp.Dependencias{
		Tx: tx, Cotizaciones: cotRepo, VentasRepo: ventasRepo, VentasSvc: ventas, Contexto: consultas})
	cxp := cxpapp.NuevoServicio(cxpapp.Dependencias{
		Tx: tx, CXP: cxpRepo, Catalogo: catalogoRepo, Caja: caja})

	return httpapi.NuevoRouter(httpapi.Dependencias{
		Caja:         caja,
		Clientes:     clientes,
		Ventas:       ventas,
		Cotizaciones: cotizaciones,
		CXP:          cxp,
		Sync: syncapp.NuevoServicio(syncapp.Dependencias{Tx: tx, Sync: postgres.NuevoSyncRepo(p), Empleados: empleados,
			Aplicadores: handlers.AplicadoresSync(ventas, caja, clientes), Logger: o.Logger}),
		Dashboard: dashboardapp.NuevoServicio(dashboardapp.Dependencias{
			Dashboard: postgres.NuevoDashboardRepo(p), Caja: cajaRepo, Inventario: inventarioRepo, Empleados: empleados}),
		Reportes: reportesapp.NuevoServicio(reportesapp.Dependencias{
			Reportes: postgres.NuevoReportesRepo(p), Empleados: empleados}),
		Catalogo: catalogoapp.NuevoServicio(catalogoapp.Dependencias{
			Tx: tx, Catalogo: catalogoRepo, Productos: productos, Inventario: inventarioRepo, Contexto: consultas, Almacen: almacen, Empleados: empleados}),
		Inventario: inventarioapp.NuevoServicio(inventarioapp.Dependencias{
			Tx: tx, Inventario: inventarioRepo, Catalogo: catalogoRepo, Productos: productos, Contexto: consultas, CXP: cxpRepo, Empleados: empleados}),
		Logger:            o.Logger,
		Version:           o.Config.Version,
		Produccion:        o.Config.Produccion(),
		CORSOrigenes:      o.Config.CORSOrigenes,
		ProxiesConfiables: o.Config.ProxiesConfiables,
		UploadsDir:        o.Config.UploadsDir,
		BD:                p,
		Autenticador:      auth,
		Auth:              auth,
		RBAC:              permisos,
		Contexto:          contextoSvc,
	})
}

func strAny(v any) string {
	s, _ := v.(string)
	return strings.TrimSpace(s)
}
