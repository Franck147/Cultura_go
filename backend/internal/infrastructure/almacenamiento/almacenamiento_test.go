package almacenamiento

import (
	"bytes"
	"context"
	"image"
	"image/color"
	"image/png"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"golang.org/x/image/webp"

	"culturafit/backend/internal/domain/shared"
)

func pngDePrueba(ancho, alto int) []byte {
	img := image.NewRGBA(image.Rect(0, 0, ancho, alto))
	for y := 0; y < alto; y++ {
		for x := 0; x < ancho; x++ {
			img.Set(x, y, color.RGBA{R: 15, G: 138, B: 95, A: 255})
		}
	}
	var b bytes.Buffer
	_ = png.Encode(&b, img)
	return b.Bytes()
}

func TestProcesarAWebp(t *testing.T) {
	grande := pngDePrueba(1000, 600)
	res, err := ProcesarAWebp(grande)
	if err != nil {
		t.Fatal(err)
	}
	if res.Ancho != 500 || res.Alto != 300 || len(res.Bytes) == 0 {
		t.Fatalf("dimensiones o bytes inesperados: %dx%d (%d)", res.Ancho, res.Alto, len(res.Bytes))
	}
	dec, err := webp.Decode(bytes.NewReader(res.Bytes))
	if err != nil {
		t.Fatalf("no es WebP válido: %v", err)
	}
	if dec.Bounds().Dx() != 500 || dec.Bounds().Dy() != 300 {
		t.Fatalf("tamaño decodificado inesperado: %+v", dec.Bounds())
	}

	pequena := pngDePrueba(120, 80)
	res2, err := ProcesarAWebp(pequena)
	if err != nil {
		t.Fatal(err)
	}
	if res2.Ancho != 120 || res2.Alto != 80 {
		t.Fatalf("no debe agrandar imágenes pequeñas: %dx%d", res2.Ancho, res2.Alto)
	}

	demasiado := make([]byte, MaxTamanoBytes+1)
	if _, err := ProcesarAWebp(demasiado); shared.Como(err).Tipo != shared.TipoArchivoGrande {
		t.Fatalf("esperado TipoArchivoGrande, obtuvo %v", err)
	}
}

func TestAlmacenLocalYR2(t *testing.T) {
	dir := t.TempDir()
	alm := NuevoAlmacen(dir, "", CredencialesR2{}, nil)
	img, err := alm.Guardar(context.Background(), "productos/emp1", pngDePrueba(200, 200))
	if err != nil {
		t.Fatal(err)
	}
	if img.Origen != "LOCAL" || !strings.HasPrefix(img.URL, "/uploads/productos/emp1/") || !strings.HasSuffix(img.Key, ".webp") {
		t.Fatalf("imagen local inesperada: %+v", img)
	}
	ruta := filepath.Join(dir, filepath.FromSlash(img.Key))
	if _, err := os.Stat(ruta); err != nil {
		t.Fatalf("archivo no guardado en disco: %v", err)
	}
	if err := alm.Eliminar(context.Background(), img.Origen, img.Key); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(ruta); !os.IsNotExist(err) {
		t.Fatal("el archivo debió eliminarse")
	}

	var metodo string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		metodo = r.Method
		if !strings.Contains(r.Header.Get("Authorization"), "AWS4-HMAC-SHA256") {
			t.Errorf("falta firma SigV4: %q", r.Header.Get("Authorization"))
		}
		w.WriteHeader(http.StatusOK)
	}))
	defer srv.Close()

	almR2 := NuevoAlmacen(dir, "", CredencialesR2{
		Endpoint:        srv.URL,
		Bucket:          "culturafit",
		AccessKeyID:     "ak",
		SecretAccessKey: "sk",
		PublicURL:       "https://cdn.culturafit.pe",
	}, nil)
	subida, err := almR2.Guardar(context.Background(), "empresas/e1", pngDePrueba(100, 100))
	if err != nil {
		t.Fatal(err)
	}
	if metodo != http.MethodPut || subida.Origen != "R2" || !strings.HasPrefix(subida.URL, "https://cdn.culturafit.pe/empresas/e1/") {
		t.Fatalf("subida R2 inesperada: %+v (%s)", subida, metodo)
	}
	if err := almR2.Eliminar(context.Background(), subida.Origen, subida.Key); err != nil {
		t.Fatal(err)
	}
	if metodo != http.MethodDelete {
		t.Fatalf("se esperaba DELETE, obtuvo %s", metodo)
	}
}
