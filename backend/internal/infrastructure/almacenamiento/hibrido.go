package almacenamiento

import (
	"context"
	"net/http"
	"path"
	"strings"
	"time"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/domain/shared"
)

type CredencialesEmpresaFunc func(ctx context.Context, empresaID shared.ID) (CredencialesR2, bool, error)

type Almacen struct {
	Local               *Local
	R2                  *ClienteR2
	DefectoR2           CredencialesR2
	CredencialesEmpresa CredencialesEmpresaFunc
}

var _ application.AlmacenImagenes = (*Almacen)(nil)

func NuevoAlmacen(uploadsDir, uploadsBaseURL string, defectoR2 CredencialesR2, emp CredencialesEmpresaFunc) *Almacen {
	var local *Local
	if strings.TrimSpace(uploadsDir) != "" {
		local = NuevoLocal(uploadsDir, uploadsBaseURL)
	}
	return &Almacen{
		Local:               local,
		R2:                  &ClienteR2{HTTP: &http.Client{Timeout: 15 * time.Second}},
		DefectoR2:           defectoR2,
		CredencialesEmpresa: emp,
	}
}

func (a *Almacen) credenciales(ctx context.Context) (CredencialesR2, error) {
	if a.CredencialesEmpresa != nil {
		if actor, ok := application.ActorDesde(ctx); ok && actor.EmpresaID != (shared.ID{}) {
			cfg, ok, err := a.CredencialesEmpresa(ctx, actor.EmpresaID)
			if err != nil {
				return CredencialesR2{}, err
			}
			if ok && cfg.Valido() {
				return cfg, nil
			}
		}
	}
	return a.DefectoR2, nil
}

func (a *Almacen) Guardar(ctx context.Context, carpeta string, datos []byte) (application.ImagenGuardada, error) {
	webp, err := ProcesarAWebp(datos)
	if err != nil {
		return application.ImagenGuardada{}, err
	}
	key := path.Join(strings.Trim(carpeta, "/"), shared.NuevoID().String()+".webp")

	cfg, err := a.credenciales(ctx)
	if err != nil {
		return application.ImagenGuardada{}, err
	}
	if cfg.Valido() && a.R2 != nil {
		u, err := a.R2.Guardar(ctx, cfg, key, webp.Bytes)
		if err != nil {
			return application.ImagenGuardada{}, shared.ServicioExterno("No se pudo subir la imagen a R2")
		}
		return application.ImagenGuardada{
			Origen: "R2", URL: u, Key: key, MimeType: "image/webp",
			Ancho: webp.Ancho, Alto: webp.Alto, PesoBytes: len(webp.Bytes),
		}, nil
	}
	if a.Local == nil {
		return application.ImagenGuardada{}, shared.NoImplementado("No hay almacenamiento de imágenes configurado")
	}
	u, err := a.Local.Guardar(key, webp.Bytes)
	if err != nil {
		return application.ImagenGuardada{}, err
	}
	return application.ImagenGuardada{
		Origen: "LOCAL", URL: u, Key: key, MimeType: "image/webp",
		Ancho: webp.Ancho, Alto: webp.Alto, PesoBytes: len(webp.Bytes),
	}, nil
}

func (a *Almacen) Eliminar(ctx context.Context, origen, key string) error {
	if key == "" {
		return nil
	}
	switch origen {
	case "LOCAL":
		if a.Local != nil {
			return a.Local.Eliminar(key)
		}
	case "R2":
		cfg, err := a.credenciales(ctx)
		if err == nil && cfg.Valido() && a.R2 != nil {
			return a.R2.Eliminar(ctx, cfg, key)
		}
	}
	return nil
}
