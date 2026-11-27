package almacenamiento

import (
	"errors"
	"os"
	"path"
	"path/filepath"
	"strings"
)

type Local struct {
	Dir     string
	BaseURL string
}

func NuevoLocal(dir, baseURL string) *Local {
	return &Local{
		Dir:     filepath.Clean(dir),
		BaseURL: strings.TrimRight(baseURL, "/"),
	}
}

func (l *Local) Guardar(key string, datos []byte) (string, error) {
	limpia := path.Clean("/" + strings.TrimPrefix(key, "/"))[1:]
	if limpia == "" || strings.Contains(limpia, "..") {
		return "", errors.New("ruta de archivo inválida")
	}
	destino := filepath.Join(l.Dir, filepath.FromSlash(limpia))
	if err := os.MkdirAll(filepath.Dir(destino), 0o755); err != nil {
		return "", err
	}
	if err := os.WriteFile(destino, datos, 0o644); err != nil {
		return "", err
	}
	ruta := "/uploads/" + limpia
	if l.BaseURL != "" {
		return l.BaseURL + ruta, nil
	}
	return ruta, nil
}

func (l *Local) Eliminar(key string) error {
	limpia := path.Clean("/" + strings.TrimPrefix(key, "/"))[1:]
	if limpia == "" || strings.Contains(limpia, "..") {
		return nil
	}
	err := os.Remove(filepath.Join(l.Dir, filepath.FromSlash(limpia)))
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	return err
}
