// Package security implementa tokens JWT, hash de contraseñas/PIN y el
// limitador de intentos fallidos.
package security

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"github.com/google/uuid"

	"culturafit/backend/internal/domain/auth"
	"culturafit/backend/internal/domain/shared"
)

const (
	emisor    = "culturafit"
	audiencia = "culturafit-api"
)

// Tokens emite access tokens JWT HS256 de vida corta y refresh tokens opacos
// (32 bytes aleatorios). Del refresh solo se guarda un HMAC-SHA256 en la base.
type Tokens struct {
	secreto []byte
	ttl     time.Duration
	ahora   func() time.Time
}

var _ auth.EmisorTokens = (*Tokens)(nil)

func NuevoTokens(secreto []byte, ttl time.Duration) *Tokens {
	return &Tokens{secreto: secreto, ttl: ttl, ahora: time.Now}
}

type claimsJWT struct {
	jwt.RegisteredClaims
	Empresa     string `json:"emp"`
	Empleado    string `json:"epl"`
	Sesion      string `json:"sid"`
	Dispositivo string `json:"dsp,omitempty"`
}

func (t *Tokens) EmitirAcceso(c auth.Claims) (string, error) {
	ahora := t.ahora()
	cl := claimsJWT{
		RegisteredClaims: jwt.RegisteredClaims{
			Issuer:    emisor,
			Audience:  jwt.ClaimStrings{audiencia},
			Subject:   c.UsuarioID.String(),
			IssuedAt:  jwt.NewNumericDate(ahora),
			ExpiresAt: jwt.NewNumericDate(ahora.Add(t.ttl)),
			ID:        shared.NuevoID().String(),
		},
		Empresa:  c.EmpresaID.String(),
		Empleado: c.EmpleadoID.String(),
		Sesion:   c.SesionID.String(),
	}
	if c.DispositivoID != nil {
		cl.Dispositivo = c.DispositivoID.String()
	}
	return jwt.NewWithClaims(jwt.SigningMethodHS256, cl).SignedString(t.secreto)
}

func (t *Tokens) VerificarAcceso(token string) (auth.Claims, error) {
	var cl claimsJWT
	_, err := jwt.ParseWithClaims(token, &cl,
		func(*jwt.Token) (any, error) { return t.secreto, nil },
		jwt.WithValidMethods([]string{jwt.SigningMethodHS256.Alg()}),
		jwt.WithIssuer(emisor),
		jwt.WithAudience(audiencia),
		jwt.WithExpirationRequired(),
		jwt.WithLeeway(30*time.Second),
		jwt.WithTimeFunc(t.ahora),
	)
	if errors.Is(err, jwt.ErrTokenExpired) {
		return auth.Claims{}, shared.NoAutenticado(shared.CodigoTokenExpirado, "El token expiró; renuévelo con /auth/refresh")
	}
	if err != nil {
		return auth.Claims{}, shared.NoAutenticado(shared.CodigoNoAutenticado, "Token inválido")
	}

	var c auth.Claims
	var errs []error
	c.UsuarioID, err = uuid.Parse(cl.Subject)
	errs = append(errs, err)
	c.EmpresaID, err = uuid.Parse(cl.Empresa)
	errs = append(errs, err)
	c.EmpleadoID, err = uuid.Parse(cl.Empleado)
	errs = append(errs, err)
	c.SesionID, err = uuid.Parse(cl.Sesion)
	errs = append(errs, err)
	if cl.Dispositivo != "" {
		d, err := uuid.Parse(cl.Dispositivo)
		errs = append(errs, err)
		c.DispositivoID = &d
	}
	if errors.Join(errs...) != nil {
		return auth.Claims{}, shared.NoAutenticado(shared.CodigoNoAutenticado, "Token inválido")
	}
	c.ExpiraEn = cl.ExpiresAt.Time
	return c, nil
}

func (t *Tokens) NuevoRefresh() (string, string, error) {
	b := make([]byte, 32)
	if _, err := rand.Read(b); err != nil {
		return "", "", err
	}
	token := base64.RawURLEncoding.EncodeToString(b)
	return token, t.HashRefresh(token), nil
}

func (t *Tokens) HashRefresh(token string) string {
	m := hmac.New(sha256.New, t.secreto)
	m.Write([]byte(token))
	return hex.EncodeToString(m.Sum(nil))
}

// SecretoAleatorio sirve para desarrollo cuando no se define JWT_SECRET
// (los tokens dejan de valer al reiniciar).
func SecretoAleatorio() []byte {
	b := make([]byte, 32)
	_, _ = rand.Read(b)
	return b
}
