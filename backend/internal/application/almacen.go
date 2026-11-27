package application

import "context"

type ImagenGuardada struct {
	Origen    string
	URL       string
	Key       string
	MimeType  string
	Ancho     int
	Alto      int
	PesoBytes int
}

type AlmacenImagenes interface {
	Guardar(ctx context.Context, carpeta string, datos []byte) (ImagenGuardada, error)
	Eliminar(ctx context.Context, origen, key string) error
}
