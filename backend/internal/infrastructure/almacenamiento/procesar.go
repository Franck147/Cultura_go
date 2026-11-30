package almacenamiento

import (
	"bytes"
	"image"
	_ "image/gif"
	_ "image/jpeg"
	_ "image/png"

	"github.com/HugoSmits86/nativewebp"
	"golang.org/x/image/draw"
	_ "golang.org/x/image/webp"

	"culturafit/backend/internal/domain/shared"
)

const (
	MaxTamanoBytes = 5 << 20
	MaxLadoPx      = 500
	MaxOrigenLado  = 10000
	MaxOrigenPix   = 40_000_000
)

type ResultadoWebp struct {
	Bytes []byte
	Ancho int
	Alto  int
}

func ProcesarAWebp(datos []byte) (ResultadoWebp, error) {
	if len(datos) == 0 {
		return ResultadoWebp{}, shared.Validacion("La imagen está vacía", shared.ErrorCampo{Campo: "archivo", Mensaje: "requerido"})
	}
	if len(datos) > MaxTamanoBytes {
		return ResultadoWebp{}, shared.ArchivoMuyGrande("La imagen supera el límite de 5 MB")
	}

	cfg, _, err := image.DecodeConfig(bytes.NewReader(datos))
	if err != nil {
		return ResultadoWebp{}, shared.Validacion("Formato de imagen no válido (use JPG, PNG, GIF o WebP)",
			shared.ErrorCampo{Campo: "archivo", Mensaje: "formato no soportado"})
	}
	if cfg.Width <= 0 || cfg.Height <= 0 || cfg.Width > MaxOrigenLado || cfg.Height > MaxOrigenLado || int64(cfg.Width)*int64(cfg.Height) > MaxOrigenPix {
		return ResultadoWebp{}, shared.Validacion("Dimensiones de imagen inválidas o demasiado grandes",
			shared.ErrorCampo{Campo: "archivo", Mensaje: "dimensiones inválidas"})
	}

	img, _, err := image.Decode(bytes.NewReader(datos))
	if err != nil {
		return ResultadoWebp{}, shared.Validacion("Formato de imagen no válido (use JPG, PNG, GIF o WebP)",
			shared.ErrorCampo{Campo: "archivo", Mensaje: "formato no soportado"})
	}

	b := img.Bounds()
	ancho, alto := b.Dx(), b.Dy()
	if ancho <= 0 || alto <= 0 {
		return ResultadoWebp{}, shared.Validacion("Dimensiones de imagen inválidas",
			shared.ErrorCampo{Campo: "archivo", Mensaje: "dimensiones inválidas"})
	}

	destino := img
	if ancho > MaxLadoPx || alto > MaxLadoPx {
		if ancho >= alto {
			alto = max(1, alto*MaxLadoPx/ancho)
			ancho = MaxLadoPx
		} else {
			ancho = max(1, ancho*MaxLadoPx/alto)
			alto = MaxLadoPx
		}
		escalada := image.NewNRGBA(image.Rect(0, 0, ancho, alto))
		draw.CatmullRom.Scale(escalada, escalada.Bounds(), img, b, draw.Over, nil)
		destino = escalada
	}

	var out bytes.Buffer
	if err := nativewebp.Encode(&out, destino, nil); err != nil {
		return ResultadoWebp{}, err
	}
	return ResultadoWebp{Bytes: out.Bytes(), Ancho: ancho, Alto: alto}, nil
}
