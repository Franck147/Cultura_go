// Comando importar-imagenes-culturafit: convierte el catálogo de imágenes de
// la versión anterior (CULTURAFIT/public/img/productos) a WebP (<=500px) en
// backend/uploads/catalogo/culturafit/ usando almacenamiento.ProcesarAWebp.
package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"log/slog"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"culturafit/backend/internal/infrastructure/almacenamiento"
)

type metaImagen struct {
	Origen string `json:"origen"`
	Webp   string `json:"webp"`
	Ancho  int    `json:"ancho"`
	Alto   int    `json:"alto"`
	Bytes  int    `json:"bytes"`
}

func main() {
	origen := flag.String("origen", `C:\Users\PC\Desktop\ADLER\CULTURAFIT\public\img\productos`, "carpeta origen de imágenes")
	destino := flag.String("destino", "./uploads/catalogo/culturafit", "carpeta destino de imágenes WebP")
	manifiesto := flag.String("manifiesto", "", "ruta opcional para guardar JSON con metadatos (ancho, alto, bytes)")
	flag.Parse()

	if err := run(*origen, *destino, *manifiesto); err != nil {
		slog.Error("importación fallida", "error", err)
		os.Exit(1)
	}
}

func esImagenSoportada(nombre string) bool {
	switch strings.ToLower(filepath.Ext(nombre)) {
	case ".jpg", ".jpeg", ".png", ".webp", ".gif":
		return true
	default:
		return false
	}
}

func run(origen, destino, manifiesto string) error {
	entradas, err := os.ReadDir(origen)
	if err != nil {
		return fmt.Errorf("leyendo origen %s: %w", origen, err)
	}
	if err := os.MkdirAll(destino, 0o755); err != nil {
		return fmt.Errorf("creando destino %s: %w", destino, err)
	}

	sort.Slice(entradas, func(i, j int) bool { return entradas[i].Name() < entradas[j].Name() })

	var convertidas, omitidas, errores int
	metas := make([]metaImagen, 0, len(entradas))

	for _, e := range entradas {
		if e.IsDir() || !esImagenSoportada(e.Name()) {
			omitidas++
			continue
		}
		rutaOrigen := filepath.Join(origen, e.Name())
		datos, err := os.ReadFile(rutaOrigen)
		if err != nil {
			slog.Warn("no se pudo leer imagen", "archivo", e.Name(), "error", err)
			errores++
			continue
		}
		res, err := almacenamiento.ProcesarAWebp(datos)
		if err != nil {
			slog.Warn("no se pudo convertir a WebP", "archivo", e.Name(), "error", err)
			errores++
			continue
		}

		base := strings.TrimSuffix(e.Name(), filepath.Ext(e.Name()))
		nombreWebp := base + ".webp"
		rutaDestino := filepath.Join(destino, nombreWebp)
		if err := os.WriteFile(rutaDestino, res.Bytes, 0o644); err != nil {
			return fmt.Errorf("escribiendo %s: %w", rutaDestino, err)
		}

		convertidas++
		metas = append(metas, metaImagen{
			Origen: e.Name(),
			Webp:   nombreWebp,
			Ancho:  res.Ancho,
			Alto:   res.Alto,
			Bytes:  len(res.Bytes),
		})
	}

	if manifiesto != "" {
		raw, err := json.MarshalIndent(metas, "", "  ")
		if err != nil {
			return err
		}
		if err := os.WriteFile(manifiesto, raw, 0o644); err != nil {
			return fmt.Errorf("escribiendo manifiesto %s: %w", manifiesto, err)
		}
	}

	slog.Info("importación de imágenes finalizada",
		"convertidas", convertidas,
		"omitidas", omitidas,
		"errores", errores,
		"destino", destino,
	)
	return nil
}
