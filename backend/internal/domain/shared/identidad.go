package shared

import (
	"slices"

	"github.com/google/uuid"
)

type ID = uuid.UUID

// NuevoID genera un UUIDv7, el mismo formato que usan la base de datos y el POS offline.
func NuevoID() ID { return uuid.Must(uuid.NewV7()) }

// Actor es quién ejecuta una operación y en qué contexto (empresa, sucursal,
// dispositivo). Se fija en cada transacción para la auditoría de la base.
type Actor struct {
	UsuarioID     ID
	EmpresaID     ID
	EmpleadoID    ID
	SucursalID    ID
	DispositivoID ID
	SesionID      ID
	IP            string
	Permisos      []string
}

func (a Actor) Tiene(permiso string) bool { return slices.Contains(a.Permisos, permiso) }

func (a Actor) Autenticado() bool { return a.UsuarioID != uuid.Nil }
