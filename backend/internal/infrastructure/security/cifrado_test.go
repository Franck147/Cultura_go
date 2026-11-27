package security

import (
	"bytes"
	"testing"
)

func TestCifradorIdaYVuelta(t *testing.T) {
	c := NuevoCifrador([]byte("clave-de-prueba-para-integraciones"))
	original := []byte(`{"token":"secreto-123"}`)
	enc, err := c.Cifrar(original)
	if err != nil {
		t.Fatal(err)
	}
	if bytes.Equal(enc, original) {
		t.Fatal("el resultado no debe estar en claro")
	}
	dec, err := c.Descifrar(enc)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(dec, original) {
		t.Fatalf("obtenido %q, esperado %q", dec, original)
	}

	otro := NuevoCifrador([]byte("otra-clave"))
	if _, err := otro.Descifrar(enc); err == nil {
		t.Fatal("descifrar con otra clave debe fallar")
	}
}
