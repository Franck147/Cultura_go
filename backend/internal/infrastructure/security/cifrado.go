package security

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"crypto/sha256"
	"errors"
	"io"
)

type Cifrador struct {
	clave [32]byte
}

func NuevoCifrador(secreto []byte) *Cifrador {
	return &Cifrador{clave: sha256.Sum256(secreto)}
}

func (c *Cifrador) Cifrar(plano []byte) ([]byte, error) {
	bloque, err := aes.NewCipher(c.clave[:])
	if err != nil {
		return nil, err
	}
	gcm, err := cipher.NewGCM(bloque)
	if err != nil {
		return nil, err
	}
	nonce := make([]byte, gcm.NonceSize())
	if _, err := io.ReadFull(rand.Reader, nonce); err != nil {
		return nil, err
	}
	return gcm.Seal(nonce, nonce, plano, nil), nil
}

func (c *Cifrador) Descifrar(cifrado []byte) ([]byte, error) {
	bloque, err := aes.NewCipher(c.clave[:])
	if err != nil {
		return nil, err
	}
	gcm, err := cipher.NewGCM(bloque)
	if err != nil {
		return nil, err
	}
	n := gcm.NonceSize()
	if len(cifrado) < n {
		return nil, errors.New("texto cifrado inválido")
	}
	return gcm.Open(nil, cifrado[:n], cifrado[n:], nil)
}
