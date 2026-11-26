package handlers

import (
	"net/http"

	"github.com/gin-gonic/gin"

	app "culturafit/backend/internal/application/catalogo"
	domain "culturafit/backend/internal/domain/catalogo"
	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

// Catalogo atiende categorías, marcas, atributos, SKUs y proveedores.
type Catalogo struct {
	Svc *app.Servicio
}

// ---------------------------------------------------------------- Categorías

func (h Catalogo) Categorias(c *gin.Context) {
	cs, err := h.Svc.Categorias(c.Request.Context(), queryBool(c, "activo"))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(cs, aCategoria)})
}

func (h Catalogo) CrearCategoria(c *gin.Context) {
	var req openapi.CategoriaInput
	if !leer(c, &req) {
		return
	}
	r, err := h.Svc.CrearCategoria(c.Request.Context(), aCambiosCategoria(req))
	responder(c, http.StatusCreated, r, err, aCategoria)
}

func (h Catalogo) ActualizarCategoria(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.CategoriaInput
	if !ok || !leer(c, &req) {
		return
	}
	r, err := h.Svc.ActualizarCategoria(c.Request.Context(), id, aCambiosCategoria(req))
	responder(c, http.StatusOK, r, err, aCategoria)
}

func (h Catalogo) EliminarCategoria(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		sinContenido(c, h.Svc.EliminarCategoria(c.Request.Context(), id))
	}
}

func aCambiosCategoria(r openapi.CategoriaInput) app.CambiosCategoria {
	return app.CambiosCategoria{Nombre: r.Nombre, Descripcion: r.Descripcion, Color: r.Color, Icono: r.Icono,
		Favorito: r.Favorito, Activo: r.Activo, Orden: r.Orden}
}

func aCategoria(x domain.Categoria) openapi.Categoria {
	return openapi.Categoria{Id: x.ID, Nombre: x.Nombre, Descripcion: opcional(x.Descripcion), Color: opcional(x.Color),
		Icono: opcional(x.Icono), Favorito: x.Favorito, Orden: x.Orden, Activo: x.Activo, TotalProductos: entero(x.TotalProductos)}
}

// ---------------------------------------------------------------- Marcas

func (h Catalogo) Marcas(c *gin.Context) {
	ms, err := h.Svc.Marcas(c.Request.Context(), queryBool(c, "activo"))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(ms, aMarca)})
}

func (h Catalogo) CrearMarca(c *gin.Context) { h.guardarMarca(c, nil, http.StatusCreated) }

func (h Catalogo) ActualizarMarca(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		h.guardarMarca(c, &id, http.StatusOK)
	}
}

func (h Catalogo) guardarMarca(c *gin.Context, id *shared.ID, status int) {
	var req openapi.MarcaInput
	if !leer(c, &req) {
		return
	}
	r, err := h.Svc.GuardarMarca(c.Request.Context(), id, app.CambiosMarca{Nombre: req.Nombre, Descripcion: req.Descripcion,
		LogoURL: req.LogoUrl, Activo: req.Activo})
	responder(c, status, r, err, aMarca)
}

func (h Catalogo) EliminarMarca(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		sinContenido(c, h.Svc.EliminarMarca(c.Request.Context(), id))
	}
}

func aMarca(m domain.Marca) openapi.Marca {
	return openapi.Marca{Id: m.ID, Nombre: m.Nombre, Descripcion: opcional(m.Descripcion), LogoUrl: opcional(m.LogoURL), Activo: m.Activo}
}

// ---------------------------------------------------------------- Atributos

func (h Catalogo) Atributos(c *gin.Context) {
	as, err := h.Svc.Atributos(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(as, aAtributo)})
}

func (h Catalogo) CrearAtributo(c *gin.Context) { h.guardarAtributo(c, nil, http.StatusCreated) }

func (h Catalogo) ActualizarAtributo(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		h.guardarAtributo(c, &id, http.StatusOK)
	}
}

func (h Catalogo) guardarAtributo(c *gin.Context, id *shared.ID, status int) {
	var req openapi.AtributoInput
	if !leer(c, &req) {
		return
	}
	k := app.CambiosAtributo{Nombre: req.Nombre, Orden: req.Orden, Activo: req.Activo}
	if req.Valores != nil {
		for _, v := range *req.Valores {
			k.Valores = append(k.Valores, app.ValorCmd{ID: v.Id, Valor: v.Valor, Color: v.Color, Orden: v.Orden})
		}
	}
	if req.ValoresEliminar != nil {
		k.ValoresEliminar = *req.ValoresEliminar
	}
	r, err := h.Svc.GuardarAtributo(c.Request.Context(), id, k)
	responder(c, status, r, err, aAtributo)
}

func (h Catalogo) EliminarAtributo(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		sinContenido(c, h.Svc.EliminarAtributo(c.Request.Context(), id))
	}
}

func aAtributo(a domain.Atributo) openapi.Atributo {
	return openapi.Atributo{Id: a.ID, Nombre: a.Nombre, Orden: a.Orden, Activo: a.Activo,
		Valores: mapear(a.Valores, func(v domain.AtributoValor) openapi.AtributoValor {
			return openapi.AtributoValor{Id: v.ID, Valor: v.Valor, Color: opcional(v.Color), Orden: v.Orden}
		})}
}

// ---------------------------------------------------------------- SKUs

func (h Catalogo) Skus(c *gin.Context) {
	compartidos := queryBool(c, "compartidos")
	if compartidos == nil {
		t := true
		compartidos = &t
	}
	p, err := h.Svc.Skus(c.Request.Context(), c.Query("q"), compartidos, queryEntero(c, "limit", 50), c.Query("cursor"))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaSkus{Data: mapear(p.Items, aSku), NextCursor: siguiente(p.Siguiente)})
}

func (h Catalogo) CrearSku(c *gin.Context) { h.guardarSku(c, nil, http.StatusCreated) }

func (h Catalogo) ActualizarSku(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		h.guardarSku(c, &id, http.StatusOK)
	}
}

func (h Catalogo) guardarSku(c *gin.Context, id *shared.ID, status int) {
	var req openapi.SkuInput
	if !leer(c, &req) {
		return
	}
	r, err := h.Svc.GuardarSku(c.Request.Context(), id, app.CambiosSku{Codigo: req.Codigo, Nombre: req.Nombre,
		UnidadBase: req.UnidadBase, EsCompartido: req.EsCompartido, ControlaLotes: req.ControlaLotes, Activo: req.Activo})
	responder(c, status, r, err, aSku)
}

func aSku(s domain.Sku) openapi.Sku {
	return openapi.Sku{Id: s.ID, Codigo: s.Codigo, Nombre: s.Nombre, UnidadBase: s.UnidadBase, EsCompartido: s.EsCompartido,
		ControlaLotes: s.ControlaLotes, Activo: s.Activo, VariantesVinculadas: entero(s.VariantesVinculadas)}
}

// ---------------------------------------------------------------- Proveedores

func (h Catalogo) Proveedores(c *gin.Context) {
	p, err := h.Svc.Proveedores(c.Request.Context(), c.Query("q"), queryBool(c, "activo"), queryEntero(c, "limit", 50), c.Query("cursor"))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaProveedores{Data: mapear(p.Items, aProveedor), NextCursor: siguiente(p.Siguiente)})
}

func (h Catalogo) CrearProveedor(c *gin.Context) { h.guardarProveedor(c, nil, http.StatusCreated) }

func (h Catalogo) ActualizarProveedor(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		h.guardarProveedor(c, &id, http.StatusOK)
	}
}

func (h Catalogo) guardarProveedor(c *gin.Context, id *shared.ID, status int) {
	var req openapi.ProveedorInput
	if !leer(c, &req) {
		return
	}
	var tipo, email *string
	if req.TipoDocumento != nil {
		t := string(*req.TipoDocumento)
		tipo = &t
	}
	if req.Email != nil {
		e := string(*req.Email)
		email = &e
	}
	r, err := h.Svc.GuardarProveedor(c.Request.Context(), id, app.CambiosProveedor{TipoDocumento: tipo,
		NumeroDocumento: req.NumeroDocumento, RazonSocial: req.RazonSocial, NombreComercial: req.NombreComercial,
		Contacto: req.Contacto, Email: email, Telefono: req.Telefono, Direccion: req.Direccion, Ubigeo: req.Ubigeo, Activo: req.Activo})
	responder(c, status, r, err, aProveedor)
}

func aProveedor(p domain.Proveedor) openapi.Proveedor {
	return openapi.Proveedor{Id: p.ID, TipoDocumento: openapi.TipoDocumentoIdentidad(p.TipoDocumento),
		NumeroDocumento: opcional(p.NumeroDocumento), RazonSocial: p.RazonSocial, NombreComercial: opcional(p.NombreComercial),
		Contacto: opcional(p.Contacto), Email: opcional(p.Email), Telefono: opcional(p.Telefono),
		Direccion: opcional(p.Direccion), Ubigeo: opcional(p.Ubigeo), Activo: p.Activo}
}

// ---------------------------------------------------------------- Utilidades

func responder[T, R any](c *gin.Context, status int, v T, err error, f func(T) R) {
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(status, f(v))
}

func sinContenido(c *gin.Context, err error) {
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.Status(http.StatusNoContent)
}
