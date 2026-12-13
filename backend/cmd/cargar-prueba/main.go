// Comando cargar-prueba: carga datos de prueba de punta a punta usando los
// mismos casos de uso que la API (sin pasar por HTTP):
//
//   - categorías, marcas y ~22 productos con inventario inicial distinto por sucursal;
//   - un cajero (rol CAJERO) por sucursal activa;
//   - por cada cajero: abre jornada/turno de caja y registra 30–40 ventas libres
//     (sin DNI) en efectivo, Yape o tarjeta.
//
// Las contraseñas de los cajeros se generan al azar y se guardan solo en el
// archivo indicado con -claves (permiso 0600); no se imprimen.
//
//	DATABASE_URL=... cargar-prueba -claves /ruta/cajeros.txt
package main

import (
	"context"
	"crypto/rand"
	"errors"
	"flag"
	"fmt"
	"math/big"
	mrand "math/rand/v2"
	"os"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/shopspring/decimal"

	"culturafit/backend/internal/application"
	cajaapp "culturafit/backend/internal/application/caja"
	catalogoapp "culturafit/backend/internal/application/catalogo"
	"culturafit/backend/internal/application/contexto"
	"culturafit/backend/internal/application/rbac"
	ventasapp "culturafit/backend/internal/application/ventas"
	domcaja "culturafit/backend/internal/domain/caja"
	domcat "culturafit/backend/internal/domain/catalogo"
	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/infrastructure/postgres"
	"culturafit/backend/internal/infrastructure/security"
)

type sucursal struct {
	ID             shared.ID
	Codigo, Nombre string
}

type item struct {
	VarianteID shared.ID
	Nombre     string
	Precio     decimal.Decimal
	Stock      map[shared.ID]int
}

type producto struct {
	nombre, categoria, marca, codigo string
	precio, costo                    float64
}

var productos = []producto{
	{"Gold Standard Whey 2 lb Chocolate", "Proteínas", "Optimum Nutrition", "PRB-ON-GSW-2CH", 189, 130},
	{"Gold Standard Whey 5 lb Vainilla", "Proteínas", "Optimum Nutrition", "PRB-ON-GSW-5VA", 379, 270},
	{"Nitro Tech Whey 4 lb Cookies", "Proteínas", "MuscleTech", "PRB-MT-NIT-4CK", 299, 210},
	{"ISO 100 Hydrolyzed 1.4 lb Fresa", "Proteínas", "Dymatize", "PRB-DY-ISO-14F", 219, 155},
	{"Syntha-6 5 lb Chocolate Peanut", "Proteínas", "BSN", "PRB-BSN-SY6-5CP", 329, 235},
	{"Creatina Monohidratada 300 g", "Creatinas", "Optimum Nutrition", "PRB-ON-CRE-300", 119, 78},
	{"Platinum Creatine 400 g", "Creatinas", "MuscleTech", "PRB-MT-CRE-400", 99, 65},
	{"Creatina Micronizada 500 g", "Creatinas", "Cultura Fit Nutrition", "PRB-CF-CRE-500", 89, 52},
	{"C4 Original Pre-entreno 30 serv.", "Pre-entrenos", "Cellucor", "PRB-CE-C4-30", 139, 92},
	{"Gold Standard Pre-Workout 30 serv.", "Pre-entrenos", "Optimum Nutrition", "PRB-ON-PRE-30", 149, 98},
	{"BCAA 5000 Polvo 345 g", "Aminoácidos", "Optimum Nutrition", "PRB-ON-BCAA-345", 129, 85},
	{"Amino Energy 30 serv. Uva", "Aminoácidos", "Optimum Nutrition", "PRB-ON-AME-30U", 119, 79},
	{"Glutamina 300 g", "Aminoácidos", "Dymatize", "PRB-DY-GLU-300", 95, 60},
	{"Serious Mass 6 lb Chocolate", "Ganadores de masa", "Optimum Nutrition", "PRB-ON-SMA-6CH", 249, 175},
	{"Super Mass Gainer 6 lb Vainilla", "Ganadores de masa", "Dymatize", "PRB-DY-SMG-6VA", 239, 168},
	{"Hydroxycut Hardcore 100 caps", "Quemadores", "MuscleTech", "PRB-MT-HYD-100", 129, 84},
	{"L-Carnitina 1000 mg 60 tabs", "Quemadores", "Cultura Fit Nutrition", "PRB-CF-LCA-60", 69, 40},
	{"Opti-Men Multivitamínico 90 tabs", "Vitaminas y salud", "Optimum Nutrition", "PRB-ON-OPM-90", 109, 70},
	{"Omega 3 1000 mg 100 softgels", "Vitaminas y salud", "Cultura Fit Nutrition", "PRB-CF-OM3-100", 59, 33},
	{"Shaker Cultura Fit 600 ml", "Accesorios", "Cultura Fit Nutrition", "PRB-CF-SHK-600", 25, 9},
	{"Guantes de entrenamiento talla M", "Accesorios", "Cultura Fit Nutrition", "PRB-CF-GUA-M", 45, 22},
	{"Barra proteica Quest Cookies", "Snacks proteicos", "Quest Nutrition", "PRB-QU-BAR-CK", 12, 6.5},
	{"Galleta proteica Lenny & Larry", "Snacks proteicos", "Lenny & Larry's", "PRB-LL-GAL-CH", 10, 5.5},
}

func main() {
	claves := flag.String("claves", "cajeros-prueba.txt", "archivo (0600) donde se guardan las contraseñas generadas")
	dominio := flag.String("dominio", "culturafit.pe", "dominio de correo de los cajeros")
	minVentas := flag.Int("min", 30, "ventas mínimas por cajero")
	maxVentas := flag.Int("max", 40, "ventas máximas por cajero")
	flag.Parse()
	if err := run(*claves, *dominio, *minVentas, *maxVentas); err != nil {
		fmt.Fprintln(os.Stderr, "error:", err)
		os.Exit(1)
	}
}

func run(archivoClaves, dominio string, minV, maxV int) error {
	url := os.Getenv("DATABASE_URL")
	if url == "" {
		return errors.New("DATABASE_URL es obligatoria")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Minute)
	defer cancel()
	pool, err := postgres.NuevoPool(ctx, url, 4, "culturafit-cargar-prueba")
	if err != nil {
		return err
	}
	defer pool.Close()

	tx := postgres.NuevoTxManager(pool)
	empleados := postgres.NuevoEmpleadoRepo(pool)
	consultas := postgres.NuevoContextoRepo(pool)
	catalogoRepo := postgres.NuevoCatalogoRepo(pool)
	inventarioRepo := postgres.NuevoInventarioRepo(pool)
	cajaRepo := postgres.NuevoCajaRepo(pool)
	hasher := security.NuevoBcrypt(12)

	catalogo := catalogoapp.NuevoServicio(catalogoapp.Dependencias{Tx: tx, Catalogo: catalogoRepo,
		Productos: postgres.NuevoProductoRepo(pool), Inventario: inventarioRepo, Contexto: consultas, Empleados: empleados})
	permisos := rbac.NuevoServicio(rbac.Dependencias{Tx: tx, Roles: postgres.NuevoRolRepo(pool), Empleados: empleados,
		Usuarios: postgres.NuevoUsuarioRepo(pool), Sesiones: postgres.NuevoSesionRepo(pool),
		Invitaciones: postgres.NuevoInvitacionRepo(pool), Contexto: consultas, Hasher: hasher, Produccion: true})
	ctxSvc := contexto.NuevoServicio(tx, consultas, empleados)
	ctxSvc.ConfigurarExtras(consultas, nil, nil)
	caja := cajaapp.NuevoServicio(cajaapp.Dependencias{Tx: tx, Caja: cajaRepo, Contexto: consultas})
	ventas := ventasapp.NuevoServicio(ventasapp.Dependencias{Tx: tx, Ventas: postgres.NuevoVentasRepo(pool),
		Caja: caja, CajaRepo: cajaRepo, Contexto: consultas, Empleados: empleados})

	// ---------------------------------------------------------- Contexto
	admin, err := actorAdmin(ctx, pool)
	if err != nil {
		return err
	}
	sucs, err := sucursales(ctx, pool, admin.EmpresaID)
	if err != nil {
		return err
	}
	if len(sucs) == 0 {
		return errors.New("la empresa no tiene sucursales activas")
	}
	admin.SucursalID = sucs[0].ID
	ctxAdmin := application.ConActor(ctx, admin)
	fmt.Printf("Empresa %s · %d sucursales · administrador %s\n", admin.EmpresaID, len(sucs), admin.UsuarioID)

	// ---------------------------------------------------------- Catálogo
	items, err := cargarCatalogo(ctxAdmin, catalogo, pool, admin, sucs)
	if err != nil {
		return fmt.Errorf("catálogo: %w", err)
	}

	// ---------------------------------------------------------- Cajeros
	rolCajero, err := idPorConsulta(ctx, pool, `SELECT id FROM roles WHERE empresa_id = $1 AND codigo = 'CAJERO'`, admin.EmpresaID)
	if err != nil {
		return fmt.Errorf("rol CAJERO: %w", err)
	}
	f, err := os.OpenFile(archivoClaves, os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0o600)
	if err != nil {
		return err
	}
	defer f.Close()

	metodos, err := metodosPago(ctx, pool)
	if err != nil {
		return err
	}

	totalVentas := 0
	for i, s := range sucs {
		email := fmt.Sprintf("cajero.%s@%s", strings.ToLower(s.Codigo), dominio)
		usuarioID, empleadoID, nuevo, err := asegurarCajero(ctxAdmin, permisos, pool, admin.EmpresaID, rolCajero, s, email, i+1, f)
		if err != nil {
			return fmt.Errorf("cajero de %s: %w", s.Nombre, err)
		}
		estado := "ya existía"
		if nuevo {
			estado = "creado (contraseña en " + archivoClaves + ")"
		}
		fmt.Printf("\n[%s] %s · cajero %s %s\n", s.Codigo, s.Nombre, email, estado)

		permisosCajero, err := permisosDeRol(ctx, pool, rolCajero)
		if err != nil {
			return err
		}
		cajero := shared.Actor{UsuarioID: usuarioID, EmpresaID: admin.EmpresaID, EmpleadoID: empleadoID,
			SucursalID: s.ID, IP: "127.0.0.1", Permisos: permisosCajero}
		ctxCajero := application.ConActor(ctx, cajero)

		turno, err := abrirCaja(ctx, ctxCajero, application.ConActor(ctx, conSucursal(admin, s.ID)), caja, ctxSvc, cajaRepo, pool, s)
		if err != nil {
			return fmt.Errorf("abrir caja en %s: %w", s.Nombre, err)
		}
		n := minV + mrand.IntN(maxV-minV+1)
		hechas, err := registrarVentas(ctxCajero, ventas, turno, s, items, metodos, n)
		totalVentas += hechas
		if err != nil {
			return fmt.Errorf("ventas en %s (%d registradas): %w", s.Nombre, hechas, err)
		}
	}
	fmt.Printf("\nListo: %d productos, %d cajeros, %d ventas.\n", len(items), len(sucs), totalVentas)
	return nil
}

func conSucursal(a shared.Actor, id shared.ID) shared.Actor { a.SucursalID = id; return a }

// actorAdmin toma al propietario (o el primer administrador) de la única empresa activa.
func actorAdmin(ctx context.Context, pool *pgxpool.Pool) (shared.Actor, error) {
	var a shared.Actor
	err := pool.QueryRow(ctx, `
		SELECT e.empresa_id, e.usuario_id, e.id
		  FROM empleados e JOIN roles r ON r.id = e.rol_id JOIN empresas em ON em.id = e.empresa_id
		 WHERE em.activo AND r.codigo = 'ADMINISTRADOR' AND e.activo
		 ORDER BY e.es_propietario DESC, e.created_at LIMIT 1`).Scan(&a.EmpresaID, &a.UsuarioID, &a.EmpleadoID)
	if err != nil {
		return a, fmt.Errorf("buscar administrador: %w", err)
	}
	a.IP = "127.0.0.1"
	err = pool.QueryRow(ctx, `SELECT coalesce(array_agg(codigo ORDER BY codigo), '{}') FROM permisos`).Scan(&a.Permisos)
	return a, err
}

func sucursales(ctx context.Context, pool *pgxpool.Pool, empresa shared.ID) ([]sucursal, error) {
	rows, err := pool.Query(ctx, `SELECT id, codigo, nombre FROM sucursales
		WHERE empresa_id = $1 AND activo AND deleted_at IS NULL ORDER BY codigo`, empresa)
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, func(r pgx.CollectableRow) (sucursal, error) {
		var s sucursal
		return s, r.Scan(&s.ID, &s.Codigo, &s.Nombre)
	})
}

func idPorConsulta(ctx context.Context, pool *pgxpool.Pool, sql string, args ...any) (shared.ID, error) {
	var id shared.ID
	err := pool.QueryRow(ctx, sql, args...).Scan(&id)
	return id, err
}

func permisosDeRol(ctx context.Context, pool *pgxpool.Pool, rol shared.ID) ([]string, error) {
	var p []string
	err := pool.QueryRow(ctx, `SELECT coalesce(array_agg(p.codigo ORDER BY p.codigo), '{}')
		FROM rol_permisos rp JOIN permisos p ON p.id = rp.permiso_id WHERE rp.rol_id = $1`, rol).Scan(&p)
	return p, err
}

type metodo struct {
	ID     shared.ID
	Codigo string
}

func metodosPago(ctx context.Context, pool *pgxpool.Pool) (map[string]shared.ID, error) {
	rows, err := pool.Query(ctx, `SELECT id, codigo FROM metodos_pago WHERE codigo IN ('EFECTIVO','YAPE','TARJETA')`)
	if err != nil {
		return nil, err
	}
	ms, err := pgx.CollectRows(rows, func(r pgx.CollectableRow) (metodo, error) {
		var m metodo
		return m, r.Scan(&m.ID, &m.Codigo)
	})
	if err != nil {
		return nil, err
	}
	res := map[string]shared.ID{}
	for _, m := range ms {
		res[m.Codigo] = m.ID
	}
	if _, ok := res["EFECTIVO"]; !ok {
		return nil, errors.New("no existe el método de pago EFECTIVO")
	}
	return res, nil
}

// ---------------------------------------------------------------- Catálogo

func cargarCatalogo(ctx context.Context, svc *catalogoapp.Servicio, pool *pgxpool.Pool, admin shared.Actor, sucs []sucursal) ([]item, error) {
	cats := map[string]shared.ID{}
	existentes, err := svc.Categorias(ctx, nil)
	if err != nil {
		return nil, err
	}
	for _, c := range existentes {
		cats[strings.ToLower(c.Nombre)] = c.ID
	}
	marcas := map[string]shared.ID{}
	ms, err := svc.Marcas(ctx, nil)
	if err != nil {
		return nil, err
	}
	for _, m := range ms {
		marcas[strings.ToLower(m.Nombre)] = m.ID
	}

	var items []item
	creados := 0
	for i, p := range productos {
		catID, ok := cats[strings.ToLower(p.categoria)]
		if !ok {
			nombre := p.categoria
			c, err := svc.CrearCategoria(ctx, catalogoapp.CambiosCategoria{Nombre: &nombre})
			if err != nil {
				return nil, fmt.Errorf("categoría %s: %w", p.categoria, err)
			}
			catID = c.ID
			cats[strings.ToLower(p.categoria)] = catID
		}
		marcaID, ok := marcas[strings.ToLower(p.marca)]
		if !ok {
			nombre := p.marca
			m, err := svc.GuardarMarca(ctx, nil, catalogoapp.CambiosMarca{Nombre: &nombre})
			if err != nil {
				return nil, fmt.Errorf("marca %s: %w", p.marca, err)
			}
			marcaID = m.ID
			marcas[strings.ToLower(p.marca)] = marcaID
		}

		// Reejecución: si el código ya existe se reutiliza la variante.
		var varID shared.ID
		err := pool.QueryRow(ctx, `SELECT pv.id FROM producto_variantes pv JOIN productos pr ON pr.id = pv.producto_id
			WHERE pr.empresa_id = $1 AND pv.codigo = $2 AND pr.deleted_at IS NULL LIMIT 1`, admin.EmpresaID, p.codigo).Scan(&varID)
		precio := decimal.NewFromFloat(p.precio)
		if err == nil {
			items = append(items, item{VarianteID: varID, Nombre: p.nombre, Precio: precio, Stock: stockActual(ctx, pool, varID, sucs)})
			continue
		}
		if !errors.Is(err, pgx.ErrNoRows) {
			return nil, err
		}

		costo := decimal.NewFromFloat(p.costo)
		minimo := decimal.NewFromInt(5)
		var inicial []catalogoapp.InventarioInicial
		stock := map[shared.ID]int{}
		for j, s := range sucs {
			// Stock distinto por sucursal; algunos productos quedan bajos en una sede.
			cant := 20 + mrand.IntN(60)
			if (i+j)%7 == 0 {
				cant = 3 + mrand.IntN(4)
			}
			stock[s.ID] = cant
			inicial = append(inicial, catalogoapp.InventarioInicial{SucursalID: s.ID,
				Cantidad: decimal.NewFromInt(int64(cant)), CostoUnitario: &costo, StockMinimo: &minimo})
		}
		nombre, codigo := p.nombre, p.codigo
		pr, err := svc.CrearProducto(ctx, catalogoapp.ProductoCmd{
			Nombre: &nombre, CategoriaID: &catID, MarcaID: &marcaID,
			Variantes: []catalogoapp.VarianteCmd{{Codigo: &codigo, PrecioVenta: precio, CostoReferencial: &costo,
				InventarioInicial: inicial}},
		})
		if err != nil {
			return nil, fmt.Errorf("producto %s: %w", p.nombre, err)
		}
		creados++
		items = append(items, item{VarianteID: varianteDe(pr), Nombre: p.nombre, Precio: precio, Stock: stock})
	}
	fmt.Printf("Catálogo: %d productos nuevos, %d ya existían.\n", creados, len(productos)-creados)
	return items, nil
}

func varianteDe(p domcat.Producto) shared.ID { return p.Variantes[0].ID }

func stockActual(ctx context.Context, pool *pgxpool.Pool, varID shared.ID, sucs []sucursal) map[shared.ID]int {
	res := map[shared.ID]int{}
	for _, s := range sucs {
		var n decimal.Decimal
		_ = pool.QueryRow(ctx, `SELECT coalesce(sum(st.cantidad), 0) FROM stock st
			JOIN producto_variantes pv ON pv.sku_id = st.sku_id WHERE pv.id = $1 AND st.sucursal_id = $2`, varID, s.ID).Scan(&n)
		res[s.ID] = int(n.IntPart())
	}
	return res
}

// ---------------------------------------------------------------- Cajeros

func asegurarCajero(ctx context.Context, svc *rbac.Servicio, pool *pgxpool.Pool, empresa, rol shared.ID,
	s sucursal, email string, n int, claves *os.File) (usuarioID, empleadoID shared.ID, nuevo bool, err error) {
	err = pool.QueryRow(ctx, `SELECT e.usuario_id, e.id FROM empleados e JOIN usuarios u ON u.id = e.usuario_id
		WHERE e.empresa_id = $1 AND u.email = $2::text::citext`, empresa, email).Scan(&usuarioID, &empleadoID)
	if err == nil {
		return usuarioID, empleadoID, false, nil
	}
	if !errors.Is(err, pgx.ErrNoRows) {
		return
	}
	password, err := aleatoria(14)
	if err != nil {
		return
	}
	suc := s.ID
	e, err := svc.CrearEmpleado(ctx, rbac.CrearEmpleado{Email: email, Nombres: "Cajero", Apellidos: s.Nombre,
		Password: password, RolID: rol, Cargo: "Cajero", Sucursales: []shared.ID{s.ID}, SucursalPredeterminadaID: &suc})
	if err != nil {
		return
	}
	if _, err = fmt.Fprintf(claves, "%s\t%s\t%s\n", s.Nombre, email, password); err != nil {
		return
	}
	return e.UsuarioID, e.ID, true, nil
}

func aleatoria(n int) (string, error) {
	const abc = "abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	b := make([]byte, n)
	for i := range b {
		k, err := rand.Int(rand.Reader, big.NewInt(int64(len(abc))))
		if err != nil {
			return "", err
		}
		b[i] = abc[k.Int64()]
	}
	return string(b) + "#7", nil
}

// ---------------------------------------------------------------- Caja

// abrirCaja deja una jornada abierta en la sucursal y un turno del cajero en una
// caja libre (reutiliza el turno si ya lo tenía abierto).
func abrirCaja(ctx, ctxCajero, ctxAdmin context.Context, svc *cajaapp.Servicio, ctxSvc *contexto.Servicio, repo domcaja.Repositorio, pool *pgxpool.Pool, s sucursal) (shared.ID, error) {
	a, _ := application.ActorDesde(ctxCajero)
	if _, err := repo.JornadaAbierta(ctx, s.ID); err != nil {
		if shared.Como(err).Tipo != shared.TipoNoEncontrado {
			return shared.ID{}, err
		}
		inicial := decimal.Zero
		if _, _, err := svc.AbrirJornada(ctxAdmin, cajaapp.AbrirJornada{ID: shared.NuevoID(), MontoInicial: &inicial}); err != nil {
			return shared.ID{}, fmt.Errorf("abrir jornada: %w", err)
		}
		fmt.Println("  jornada abierta")
	}

	var propio shared.ID
	err := pool.QueryRow(ctx, `SELECT id FROM turnos_caja WHERE sucursal_id = $1 AND abierto_por = $2 AND estado = 'ABIERTO' LIMIT 1`,
		s.ID, a.UsuarioID).Scan(&propio)
	if err == nil {
		fmt.Println("  reutiliza su turno abierto")
		return propio, nil
	}
	if !errors.Is(err, pgx.ErrNoRows) {
		return shared.ID{}, err
	}
	var cajaID shared.ID
	err = pool.QueryRow(ctx, `SELECT c.id FROM cajas c WHERE c.sucursal_id = $1 AND c.activo
		AND NOT EXISTS (SELECT 1 FROM turnos_caja t WHERE t.caja_id = c.id AND t.estado = 'ABIERTO')
		ORDER BY c.codigo LIMIT 1`, s.ID).Scan(&cajaID)
	if errors.Is(err, pgx.ErrNoRows) {
		// Todas las cajas tienen un turno abierto de otra persona: se crea una caja de prueba.
		cod, nom := "CP", "Caja prueba"
		c, errC := svc.CrearCaja(ctxAdmin, cajaapp.CajaCmd{Codigo: &cod, Nombre: &nom})
		if errC != nil {
			return shared.ID{}, fmt.Errorf("crear caja de prueba: %w", errC)
		}
		cajaID, err = c.ID, nil
		fmt.Println("  caja \"Caja prueba\" creada (las demás tenían turnos abiertos)")
	}
	if err != nil {
		return shared.ID{}, err
	}
	// La caja necesita una serie de tickets propia o general de la sucursal.
	var haySerie bool
	if err := pool.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM series WHERE sucursal_id = $1 AND activo
		AND (caja_id = $2 OR caja_id IS NULL))`, s.ID, cajaID).Scan(&haySerie); err != nil {
		return shared.ID{}, err
	}
	if !haySerie {
		digitos := strings.Map(func(r rune) rune {
			if r >= '0' && r <= '9' {
				return r
			}
			return -1
		}, s.Codigo)
		serie := "TP" + fmt.Sprintf("%02s", digitos)
		if len(serie) > 4 {
			serie = serie[:4]
		}
		cid := cajaID
		if _, err := ctxSvc.CrearSerie(ctxAdmin, contexto.SerieCrearCmd{Serie: serie, CajaID: &cid, Activo: true}); err != nil {
			return shared.ID{}, fmt.Errorf("crear serie %s: %w", serie, err)
		}
		fmt.Printf("  serie de tickets %s creada para la caja\n", serie)
	}
	monto := decimal.NewFromInt(100)
	t, _, err := svc.AbrirTurno(ctxCajero, cajaapp.AbrirTurno{ID: shared.NuevoID(), CajaID: cajaID, MontoInicial: &monto})
	if err != nil {
		return shared.ID{}, fmt.Errorf("abrir turno: %w", err)
	}
	fmt.Println("  turno de caja abierto con S/ 100.00")
	return t.ID, nil
}

// ---------------------------------------------------------------- Ventas

func registrarVentas(ctx context.Context, svc *ventasapp.Servicio, turno shared.ID, s sucursal,
	items []item, metodos map[string]shared.ID, n int) (int, error) {
	hechas := 0
	total := decimal.Zero
	porMetodo := map[string]int{}
	for v := 0; v < n; v++ {
		var lineas []ventasapp.LineaCmd
		suma := decimal.Zero
		usados := map[int]bool{}
		for l := 0; l < 1+mrand.IntN(3); l++ {
			k := mrand.IntN(len(items))
			if usados[k] {
				continue
			}
			it := &items[k]
			cant := 1 + mrand.IntN(2)
			if it.Precio.LessThan(decimal.NewFromInt(30)) {
				cant = 1 + mrand.IntN(4)
			}
			if it.Stock[s.ID] < cant {
				continue
			}
			usados[k] = true
			it.Stock[s.ID] -= cant
			vid := it.VarianteID
			c := decimal.NewFromInt(int64(cant))
			lineas = append(lineas, ventasapp.LineaCmd{VarianteID: &vid, Cantidad: c, PrecioUnitario: it.Precio})
			suma = suma.Add(it.Precio.Mul(c))
		}
		if len(lineas) == 0 {
			continue
		}
		suma = suma.Round(2)

		codigo := "EFECTIVO"
		switch r := mrand.IntN(10); {
		case r >= 8 && metodos["TARJETA"] != (shared.ID{}):
			codigo = "TARJETA"
		case r >= 6 && metodos["YAPE"] != (shared.ID{}):
			codigo = "YAPE"
		}
		pago := ventasapp.PagoCmd{MetodoPagoID: metodos[codigo], Monto: suma}
		switch codigo {
		case "EFECTIVO":
			recibido := suma.Div(decimal.NewFromInt(10)).Ceil().Mul(decimal.NewFromInt(10))
			pago.MontoRecibido = &recibido
		default:
			pago.Referencia = fmt.Sprintf("%06d", mrand.IntN(1000000))
		}
		t := turno
		_, _, err := svc.Registrar(ctx, ventasapp.RegistrarVenta{ID: shared.NuevoID(), TurnoID: &t, Origen: "POS",
			Lineas: lineas, Pagos: []ventasapp.PagoCmd{pago}, TotalEsperado: suma})
		if err != nil {
			return hechas, err
		}
		hechas++
		porMetodo[codigo]++
		total = total.Add(suma)
	}
	fmt.Printf("  %d ventas · S/ %s · efectivo %d, Yape %d, tarjeta %d\n", hechas, total.StringFixed(2),
		porMetodo["EFECTIVO"], porMetodo["YAPE"], porMetodo["TARJETA"])
	return hechas, nil
}
