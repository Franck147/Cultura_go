package security

import (
	"golang.org/x/crypto/bcrypt"

	"culturafit/backend/internal/domain/auth"
)

// Bcrypt es compatible con los hashes $2a$ que genera pgcrypto en los seeds.
type Bcrypt struct {
	costo int
}

var _ auth.HasherPassword = Bcrypt{}

func NuevoBcrypt(costo int) Bcrypt {
	if costo < bcrypt.MinCost {
		costo = bcrypt.DefaultCost
	}
	return Bcrypt{costo: costo}
}

func (b Bcrypt) Hash(plano string) (string, error) {
	h, err := bcrypt.GenerateFromPassword([]byte(plano), b.costo)
	return string(h), err
}

func (Bcrypt) Verificar(hash, plano string) bool {
	if hash == "" {
		// Igualar el tiempo de respuesta cuando el usuario no existe (evita enumerar correos).
		_ = bcrypt.CompareHashAndPassword(hashSenuelo, []byte(plano))
		return false
	}
	return bcrypt.CompareHashAndPassword([]byte(hash), []byte(plano)) == nil
}

var hashSenuelo, _ = bcrypt.GenerateFromPassword([]byte("culturafit-senuelo"), bcrypt.DefaultCost)
