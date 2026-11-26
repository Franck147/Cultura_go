package postgres

import (
	"testing"
	"testing/fstest"
)

func TestCargarMigraciones(t *testing.T) {
	lf := fstest.MapFS{
		"001_base.sql": {Data: []byte("SELECT 1;\nSELECT 2;\n")},
		"002_otra.sql": {Data: []byte("SELECT 3;\n")},
		"LEEME.md":     {Data: []byte("ignorado")},
	}
	crlf := fstest.MapFS{
		"001_base.sql": {Data: []byte("SELECT 1;\r\nSELECT 2;\r\n")},
		"002_otra.sql": {Data: []byte("SELECT 3;\r\n")},
	}
	a, err := Cargar(lf)
	if err != nil {
		t.Fatal(err)
	}
	b, err := Cargar(crlf)
	if err != nil {
		t.Fatal(err)
	}
	if len(a) != 2 || a[0].Version != 1 || a[1].Nombre != "002_otra.sql" {
		t.Fatalf("migraciones cargadas: %+v", a)
	}
	if a[0].Checksum != b[0].Checksum {
		t.Error("el checksum no debe depender de CRLF/LF")
	}

	hueco := fstest.MapFS{"001_a.sql": {Data: []byte("x")}, "003_c.sql": {Data: []byte("y")}}
	if _, err := Cargar(hueco); err == nil {
		t.Error("una numeración discontinua debe fallar")
	}
}
