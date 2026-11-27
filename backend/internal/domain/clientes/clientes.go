// Package clientes modela el CRM: clientes con sus métricas de compra y la
// consulta de documentos (DNI en RENIEC, RUC en SUNAT) con caché.
package clientes

import (
	"context"
	"regexp"
	"strings"
	"time"

	"culturafit/backend/internal/domain/shared"
)

// Catálogo 06 SUNAT.
const (
	SinDocumento = "0"
	DNI          = "1"
	CarnetExtr   = "4"
	RUC          = "6"
	Pasaporte    = "7"
	CedulaDiplom = "A"
)

type Metricas struct {
	Compras       int
	TotalComprado shared.Decimal
	UltimaCompra  *time.Time
	Deuda         shared.Decimal
	EsRecurrente  bool
}

type Cliente struct {
	ID                  shared.ID
	EmpresaID           shared.ID
	TipoDocumento       string
	NumeroDocumento     string
	NombreRazonSocial   string
	NombreComercial     string
	Direccion           string
	Ubigeo              string
	Telefono            string
	Email               string
	FechaNacimiento     *time.Time
	EstadoContribuyente string
	CondicionDomicilio  string
	FuenteDatos         string
	LimiteCredito       shared.Decimal
	SucursalRegistroID  *shared.ID
	Notas               string
	Activo              bool
	CreatedAt           time.Time
	Metricas            Metricas
}

var (
	soloDigitos = regexp.MustCompile(`^[0-9]+$`)
	alfanum     = regexp.MustCompile(`^[A-Za-z0-9]+$`)
	correo      = regexp.MustCompile(`^[^@\s]+@[^@\s]+\.[^@\s]+$`)
)

// RucValido verifica el dígito de control del RUC (módulo 11 de SUNAT).
func RucValido(ruc string) bool {
	if len(ruc) != 11 || !soloDigitos.MatchString(ruc) {
		return false
	}
	switch ruc[:2] {
	case "10", "15", "16", "17", "20":
	default:
		return false
	}
	pesos := []int{5, 4, 3, 2, 7, 6, 5, 4, 3, 2}
	suma := 0
	for i, p := range pesos {
		suma += int(ruc[i]-'0') * p
	}
	dv := 11 - suma%11
	switch dv {
	case 10:
		dv = 0
	case 11:
		dv = 1
	}
	return int(ruc[10]-'0') == dv
}

// DocumentoValido replica fn_documento_valido de la base para responder 400
// con el campo exacto en lugar de un CHECK genérico.
func DocumentoValido(tipo, numero string) bool {
	switch tipo {
	case DNI:
		return len(numero) == 8 && soloDigitos.MatchString(numero)
	case RUC:
		return RucValido(numero)
	case CarnetExtr:
		return len(numero) >= 8 && len(numero) <= 12 && alfanum.MatchString(numero)
	case Pasaporte:
		return len(numero) >= 6 && len(numero) <= 12 && alfanum.MatchString(numero)
	case CedulaDiplom:
		return len(numero) >= 6 && len(numero) <= 15 && alfanum.MatchString(numero)
	case SinDocumento:
		return true
	}
	return false
}

func campo(c, m string) shared.ErrorCampo { return shared.ErrorCampo{Campo: c, Mensaje: m} }

// Normalizar limpia espacios y mayúsculas y valida el cliente.
func (c *Cliente) Normalizar() error {
	c.NombreRazonSocial = strings.Join(strings.Fields(c.NombreRazonSocial), " ")
	c.NombreComercial = strings.TrimSpace(c.NombreComercial)
	c.NumeroDocumento = strings.ToUpper(strings.TrimSpace(c.NumeroDocumento))
	c.Direccion = strings.TrimSpace(c.Direccion)
	c.Telefono = strings.TrimSpace(c.Telefono)
	c.Email = strings.ToLower(strings.TrimSpace(c.Email))
	c.Notas = strings.TrimSpace(c.Notas)
	if c.TipoDocumento == "" {
		c.TipoDocumento = DNI
		if c.NumeroDocumento == "" {
			c.TipoDocumento = SinDocumento
		}
	}
	if c.FuenteDatos == "" {
		c.FuenteDatos = "MANUAL"
	}
	if len([]rune(c.NombreRazonSocial)) < 2 {
		return shared.Validacion("El nombre o razón social es obligatorio", campo("nombre_razon_social", "mínimo 2 caracteres"))
	}
	if c.NumeroDocumento == "" && c.TipoDocumento != SinDocumento {
		return shared.Validacion("Falta el número de documento", campo("numero_documento", "obligatorio para el tipo "+c.TipoDocumento))
	}
	if c.NumeroDocumento != "" && !DocumentoValido(c.TipoDocumento, c.NumeroDocumento) {
		mensaje := "formato inválido"
		switch c.TipoDocumento {
		case DNI:
			mensaje = "el DNI tiene 8 dígitos"
		case RUC:
			mensaje = "RUC inválido (11 dígitos con dígito verificador)"
		}
		return shared.Validacion("Número de documento inválido", campo("numero_documento", mensaje))
	}
	if c.Email != "" && !correo.MatchString(c.Email) {
		return shared.Validacion("Correo inválido", campo("email", "formato inválido"))
	}
	if c.LimiteCredito.IsNegative() {
		return shared.Validacion("Límite de crédito inválido", campo("limite_credito", "no puede ser negativo"))
	}
	return nil
}

type Kpis struct {
	Total       int
	NuevosMes   int
	ConDeuda    int
	Recurrentes int
}

type Filtro struct {
	EmpresaID shared.ID
	Texto     string
	ConDeuda  bool
	Activo    *bool
	Limite    int
	Cursor    string
}

// ConsultaDocumento es la respuesta de RENIEC (DNI) o SUNAT (RUC).
type ConsultaDocumento struct {
	Tipo                string // DNI o RUC
	Numero              string
	NombreRazonSocial   string
	Nombres             string
	ApellidoPaterno     string
	ApellidoMaterno     string
	Direccion           string
	Ubigeo              string
	EstadoContribuyente string
	CondicionDomicilio  string
	Fuente              string // RENIEC o SUNAT
	Proveedor           string
	DesdeCache          bool
	ConsultadoEn        time.Time
}

// VigenciaCache: los datos de una persona casi no cambian; el estado y la
// condición de un RUC sí (se revisan cada semana).
func VigenciaCache(tipo string) time.Duration {
	if tipo == "RUC" {
		return 7 * 24 * time.Hour
	}
	return 180 * 24 * time.Hour
}

type Repositorio interface {
	Listar(ctx context.Context, f Filtro) ([]Cliente, string, error)
	PorID(ctx context.Context, empresaID, id shared.ID) (Cliente, error)
	PorDocumento(ctx context.Context, empresaID shared.ID, tipo, numero string) (Cliente, error)
	Crear(ctx context.Context, c Cliente) error
	Actualizar(ctx context.Context, c Cliente) error
	Kpis(ctx context.Context, empresaID shared.ID, hoy time.Time) (Kpis, error)

	ConsultaEnCache(ctx context.Context, tipo, numero string) (ConsultaDocumento, error)
	GuardarConsulta(ctx context.Context, c ConsultaDocumento, respuesta []byte) error
}

// Consultor es el proveedor externo de consultas DNI/RUC (apis.net.pe,
// apiperu.dev, decolecta…). Devuelve shared.ErrNoEncontrado si el documento no
// existe y un error de servicio externo si el proveedor falla.
type Consultor interface {
	Consultar(ctx context.Context, tipo, numero string) (ConsultaDocumento, []byte, error)
}
