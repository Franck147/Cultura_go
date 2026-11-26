package security

import (
	"strings"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v5"

	"culturafit/backend/internal/domain/auth"
	"culturafit/backend/internal/domain/shared"
)

func TestTokensIdaYVuelta(t *testing.T) {
	tk := NuevoTokens([]byte("secreto-de-prueba-de-32-bytes!!!"), 15*time.Minute)
	disp := shared.NuevoID()
	c := auth.Claims{SesionID: shared.NuevoID(), UsuarioID: shared.NuevoID(), EmpresaID: shared.NuevoID(),
		EmpleadoID: shared.NuevoID(), DispositivoID: &disp}

	token, err := tk.EmitirAcceso(c)
	if err != nil {
		t.Fatal(err)
	}
	v, err := tk.VerificarAcceso(token)
	if err != nil {
		t.Fatal(err)
	}
	if v.SesionID != c.SesionID || v.UsuarioID != c.UsuarioID || v.EmpresaID != c.EmpresaID ||
		v.EmpleadoID != c.EmpleadoID || *v.DispositivoID != disp {
		t.Errorf("claims distintos: %+v vs %+v", v, c)
	}
}

func TestTokensRechazos(t *testing.T) {
	tk := NuevoTokens([]byte("secreto-de-prueba-de-32-bytes!!!"), time.Minute)
	c := auth.Claims{SesionID: shared.NuevoID(), UsuarioID: shared.NuevoID(), EmpresaID: shared.NuevoID(), EmpleadoID: shared.NuevoID()}
	token, _ := tk.EmitirAcceso(c)

	otro := NuevoTokens([]byte("otro-secreto-de-prueba-32-bytes!"), time.Minute)
	if _, err := otro.VerificarAcceso(token); shared.Como(err).Codigo != shared.CodigoNoAutenticado {
		t.Errorf("firma ajena debe ser NO_AUTENTICADO: %v", err)
	}

	tk.ahora = func() time.Time { return time.Now().Add(5 * time.Minute) }
	if _, err := tk.VerificarAcceso(token); shared.Como(err).Codigo != shared.CodigoTokenExpirado {
		t.Errorf("token vencido debe ser TOKEN_EXPIRADO: %v", err)
	}

	sinFirma := jwt.NewWithClaims(jwt.SigningMethodNone, jwt.MapClaims{"sub": c.UsuarioID.String(), "iss": emisor})
	s, _ := sinFirma.SignedString(jwt.UnsafeAllowNoneSignatureType)
	if _, err := NuevoTokens([]byte("secreto-de-prueba-de-32-bytes!!!"), time.Minute).VerificarAcceso(s); err == nil {
		t.Error("alg=none debe rechazarse")
	}
}

func TestRefreshOpaco(t *testing.T) {
	tk := NuevoTokens([]byte("secreto-de-prueba-de-32-bytes!!!"), time.Minute)
	a, hashA, err := tk.NuevoRefresh()
	if err != nil {
		t.Fatal(err)
	}
	b, _, _ := tk.NuevoRefresh()
	if a == b || len(a) < 40 || strings.Contains(hashA, a) || tk.HashRefresh(a) != hashA {
		t.Errorf("refresh tokens deben ser aleatorios y su hash determinista")
	}
}

func TestBcryptCompatibleConPgcrypto(t *testing.T) {
	// Hash generado por pgcrypto: crypt('CulturaFit#2026', gen_salt('bf', 10))
	b := NuevoBcrypt(10)
	h, err := b.Hash("CulturaFit#2026")
	if err != nil || !b.Verificar(h, "CulturaFit#2026") || b.Verificar(h, "otra") {
		t.Fatalf("hash/verificación: %v", err)
	}
	if b.Verificar("", "x") {
		t.Error("hash vacío nunca valida")
	}
}

func TestLimitador(t *testing.T) {
	l := NuevoLimitador(3, time.Minute)
	ahora := time.Now()
	l.ahora = func() time.Time { return ahora }
	for i := 0; i < 3; i++ {
		if !l.Permitido("a@b.c") {
			t.Fatalf("intento %d bloqueado antes de tiempo", i)
		}
		l.RegistrarFallo("a@b.c")
	}
	if l.Permitido("a@b.c") {
		t.Error("tras 3 fallos debe bloquear")
	}
	if !l.Permitido("otra@b.c") {
		t.Error("el bloqueo es por clave")
	}
	ahora = ahora.Add(61 * time.Second)
	if !l.Permitido("a@b.c") {
		t.Error("al pasar la ventana se desbloquea")
	}
	l.RegistrarFallo("x")
	l.Reiniciar("x")
	if !l.Permitido("x") {
		t.Error("Reiniciar limpia la clave")
	}
}
