// Comando crear-admin: da de alta administradores (rol ADMINISTRADOR, todas
// las sucursales) y, la primera vez en producción, la empresa con su sucursal
// principal, caja y serie de tickets.
//
// La contraseña inicial se toma de ADMIN_PASSWORD; si no se define, se genera
// una aleatoria y se muestra una sola vez. Cada administrador la cambia luego
// en «Mi perfil».
//
//	# Primera vez (base vacía): crea la empresa y su propietario
//	crear-admin -nueva-empresa -ruc 20XXXXXXXXX -razon-social "CULTURA FIT S.A.C." \
//	    -nombre-comercial "Cultura Fit" -sucursal "Tienda principal" \
//	    -email dueno@correo.com -nombres "Nombre"
//
//	# Más administradores en la empresa existente
//	crear-admin -email adler@correo.com -nombres Adler
package main

import (
	"context"
	"crypto/rand"
	"errors"
	"flag"
	"fmt"
	"math/big"
	"os"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"

	"culturafit/backend/internal/infrastructure/postgres"
	"culturafit/backend/internal/infrastructure/security"
)

type opciones struct {
	email, nombres, apellidos, cargo, empresaRUC string
	nuevaEmpresa                                 bool
	ruc, razonSocial, nombreComercial, sucursal  string
}

func main() {
	var o opciones
	flag.StringVar(&o.email, "email", "", "correo del administrador (será su usuario de acceso)")
	flag.StringVar(&o.nombres, "nombres", "", "nombres del administrador")
	flag.StringVar(&o.apellidos, "apellidos", "", "apellidos (opcional)")
	flag.StringVar(&o.cargo, "cargo", "Administrador", "cargo que se muestra en el perfil")
	flag.StringVar(&o.empresaRUC, "empresa-ruc", "", "RUC de la empresa si hay más de una")
	flag.BoolVar(&o.nuevaEmpresa, "nueva-empresa", false, "crear la empresa (primera instalación)")
	flag.StringVar(&o.ruc, "ruc", "", "RUC de la nueva empresa")
	flag.StringVar(&o.razonSocial, "razon-social", "", "razón social de la nueva empresa")
	flag.StringVar(&o.nombreComercial, "nombre-comercial", "", "nombre comercial de la nueva empresa")
	flag.StringVar(&o.sucursal, "sucursal", "Tienda principal", "nombre de la sucursal principal de la nueva empresa")
	flag.Parse()

	if err := run(o); err != nil {
		fmt.Fprintln(os.Stderr, "error:", err)
		os.Exit(1)
	}
}

func run(o opciones) error {
	o.email = strings.ToLower(strings.TrimSpace(o.email))
	o.nombres = strings.TrimSpace(o.nombres)
	if !strings.Contains(o.email, "@") || o.nombres == "" {
		return errors.New("indica -email y -nombres")
	}
	if o.nuevaEmpresa && (o.ruc == "" || o.razonSocial == "" || o.nombreComercial == "") {
		return errors.New("con -nueva-empresa indica -ruc, -razon-social y -nombre-comercial")
	}
	url := os.Getenv("DATABASE_URL")
	if url == "" {
		return errors.New("DATABASE_URL es obligatoria")
	}

	password, generada := os.Getenv("ADMIN_PASSWORD"), false
	if password == "" {
		var err error
		if password, err = aleatoria(14); err != nil {
			return err
		}
		generada = true
	} else if len(password) < 8 {
		return errors.New("ADMIN_PASSWORD debe tener al menos 8 caracteres")
	}

	ctx, cancel := context.WithTimeout(context.Background(), time.Minute)
	defer cancel()
	pool, err := postgres.NuevoPool(ctx, url, 2, "culturafit-crear-admin")
	if err != nil {
		return err
	}
	defer pool.Close()

	hash, err := security.NuevoBcrypt(12).Hash(password)
	if err != nil {
		return err
	}

	var usuarioNuevo bool
	var empresa string
	err = pgx.BeginFunc(ctx, pool, func(tx pgx.Tx) error {
		var usuarioID string
		err := tx.QueryRow(ctx, `SELECT id::text FROM usuarios WHERE email = $1::text::citext AND deleted_at IS NULL`, o.email).Scan(&usuarioID)
		switch {
		case errors.Is(err, pgx.ErrNoRows):
			usuarioNuevo = true
			if err := tx.QueryRow(ctx,
				`INSERT INTO usuarios (email, password_hash, nombres, apellidos, email_verificado_en)
				 VALUES ($1::text::citext, $2, $3, nullif($4, ''), now()) RETURNING id::text`,
				o.email, hash, o.nombres, strings.TrimSpace(o.apellidos)).Scan(&usuarioID); err != nil {
				return fmt.Errorf("crear usuario: %w", err)
			}
		case err != nil:
			return err
		}
		// La auditoría registra a este usuario como autor.
		if _, err := tx.Exec(ctx, `SELECT set_config('app.usuario_id', $1, true)`, usuarioID); err != nil {
			return err
		}

		var empresaID, sucursalID string
		if o.nuevaEmpresa {
			if empresaID, sucursalID, err = crearEmpresa(ctx, tx, o); err != nil {
				return err
			}
		} else if empresaID, sucursalID, err = buscarEmpresa(ctx, tx, o.empresaRUC); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `SELECT set_config('app.empresa_id', $1, true)`, empresaID); err != nil {
			return err
		}
		if err := tx.QueryRow(ctx, `SELECT nombre_comercial FROM empresas WHERE id = $1`, empresaID).Scan(&empresa); err != nil {
			return err
		}

		var existe bool
		if err := tx.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM empleados WHERE empresa_id = $1 AND usuario_id = $2)`,
			empresaID, usuarioID).Scan(&existe); err != nil {
			return err
		}
		if existe {
			return fmt.Errorf("%s ya es empleado de %s: cámbiale el rol desde Configuración → Equipo", o.email, empresa)
		}
		_, err = tx.Exec(ctx,
			`INSERT INTO empleados (empresa_id, usuario_id, rol_id, cargo, es_propietario, todas_sucursales, sucursal_predeterminada_id)
			 SELECT $1, $2, r.id, $3, $4, true, $5 FROM roles r WHERE r.empresa_id = $1 AND r.codigo = 'ADMINISTRADOR'`,
			empresaID, usuarioID, o.cargo, o.nuevaEmpresa, sucursalID)
		if err != nil {
			return fmt.Errorf("crear empleado: %w", err)
		}
		return nil
	})
	if err != nil {
		return err
	}

	fmt.Printf("Administrador %s listo en %s.\n", o.email, empresa)
	switch {
	case !usuarioNuevo:
		fmt.Println("El correo ya tenía cuenta: ingresa con su contraseña de siempre.")
	case generada:
		fmt.Printf("Contraseña inicial: %s\nEntrégala por un canal privado y pide cambiarla en «Mi perfil».\n", password)
	default:
		fmt.Println("Contraseña inicial: la de ADMIN_PASSWORD. Pide cambiarla en «Mi perfil».")
	}
	return nil
}

// buscarEmpresa elige la empresa por RUC o, si no se indica, la única activa.
func buscarEmpresa(ctx context.Context, tx pgx.Tx, ruc string) (empresaID, sucursalID string, err error) {
	rows, err := tx.Query(ctx,
		`SELECT e.id::text, coalesce(e.ruc, ''), e.nombre_comercial,
		        coalesce((SELECT s.id::text FROM sucursales s WHERE s.empresa_id = e.id AND s.activo AND s.deleted_at IS NULL
		                   ORDER BY s.es_principal DESC, s.codigo LIMIT 1), '')
		   FROM empresas e WHERE e.activo AND ($1 = '' OR e.ruc = $1) ORDER BY e.created_at`, ruc)
	if err != nil {
		return "", "", err
	}
	type fila struct{ id, ruc, nombre, sucursal string }
	var filas []fila
	for rows.Next() {
		var f fila
		if err := rows.Scan(&f.id, &f.ruc, &f.nombre, &f.sucursal); err != nil {
			return "", "", err
		}
		filas = append(filas, f)
	}
	if err := rows.Err(); err != nil {
		return "", "", err
	}
	switch len(filas) {
	case 0:
		if ruc != "" {
			return "", "", fmt.Errorf("no hay empresa activa con RUC %s", ruc)
		}
		return "", "", errors.New("no hay ninguna empresa: usa -nueva-empresa la primera vez")
	case 1:
		if filas[0].sucursal == "" {
			return "", "", fmt.Errorf("%s no tiene sucursales activas", filas[0].nombre)
		}
		return filas[0].id, filas[0].sucursal, nil
	}
	var lista []string
	for _, f := range filas {
		lista = append(lista, fmt.Sprintf("%s (%s)", f.nombre, f.ruc))
	}
	return "", "", fmt.Errorf("hay varias empresas, indica -empresa-ruc: %s", strings.Join(lista, ", "))
}

// crearEmpresa da de alta la empresa (el trigger provisiona roles, métodos de
// pago y configuración), su suscripción y la sucursal principal con caja y serie.
func crearEmpresa(ctx context.Context, tx pgx.Tx, o opciones) (empresaID, sucursalID string, err error) {
	err = tx.QueryRow(ctx,
		`INSERT INTO empresas (ruc, razon_social, nombre_comercial) VALUES ($1, $2, $3) RETURNING id::text`,
		strings.TrimSpace(o.ruc), strings.TrimSpace(o.razonSocial), strings.TrimSpace(o.nombreComercial)).Scan(&empresaID)
	if err != nil {
		return "", "", fmt.Errorf("crear empresa (¿RUC válido o ya registrado?): %w", err)
	}
	if _, err := tx.Exec(ctx, `SELECT set_config('app.empresa_id', $1, true)`, empresaID); err != nil {
		return "", "", err
	}
	if _, err := tx.Exec(ctx,
		`INSERT INTO suscripciones (empresa_id, plan_id, estado, inicio)
		 SELECT $1, id, 'ACTIVA', current_date FROM planes WHERE codigo = 'EMPRESARIAL'`, empresaID); err != nil {
		return "", "", fmt.Errorf("crear suscripción: %w", err)
	}
	if err := tx.QueryRow(ctx,
		`INSERT INTO sucursales (empresa_id, codigo, nombre, es_principal) VALUES ($1, 'S01', $2, true) RETURNING id::text`,
		empresaID, strings.TrimSpace(o.sucursal)).Scan(&sucursalID); err != nil {
		return "", "", fmt.Errorf("crear sucursal: %w", err)
	}
	var cajaID string
	if err := tx.QueryRow(ctx,
		`INSERT INTO cajas (empresa_id, sucursal_id, codigo, nombre) VALUES ($1, $2, 'C1', 'Caja 1') RETURNING id::text`,
		empresaID, sucursalID).Scan(&cajaID); err != nil {
		return "", "", fmt.Errorf("crear caja: %w", err)
	}
	if _, err := tx.Exec(ctx, `INSERT INTO series (empresa_id, sucursal_id, caja_id, serie) VALUES ($1, $2, $3, 'T001')`,
		empresaID, sucursalID, cajaID); err != nil {
		return "", "", fmt.Errorf("crear serie: %w", err)
	}
	return empresaID, sucursalID, nil
}

// aleatoria genera una contraseña sin caracteres ambiguos (0/O, 1/l/I).
func aleatoria(n int) (string, error) {
	const letras = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789#$%*+"
	b := make([]byte, n)
	for i := range b {
		k, err := rand.Int(rand.Reader, big.NewInt(int64(len(letras))))
		if err != nil {
			return "", err
		}
		b[i] = letras[k.Int64()]
	}
	return string(b), nil
}
