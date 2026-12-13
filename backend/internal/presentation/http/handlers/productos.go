package handlers

import (
	"io"
	"net/http"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"

	app "culturafit/backend/internal/application/catalogo"
	domain "culturafit/backend/internal/domain/catalogo"
	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

type Productos struct {
	Svc *app.Servicio
}

type vistaPrecios struct {
	verCostos bool
}

func (h Productos) vista(c *gin.Context) (vistaPrecios, bool) {
	ver, err := h.Svc.VistaPrecios(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return vistaPrecios{}, false
	}
	return vistaPrecios{ver}, true
}

func (h Productos) Listar(c *gin.Context) {
	f := domain.FiltroProductos{
		Texto: c.Query("q"), CategoriaID: queryID(c, "categoria_id"), MarcaID: queryID(c, "marca_id"),
		EstadoStock: queryTexto(c, "estado_stock"), Activo: queryBool(c, "activo"),
		Procedencia: queryTexto(c, "procedencia"), Limite: queryEntero(c, "limit", 50), Cursor: c.Query("cursor"),
	}
	if t := queryTexto(c, "tipo"); t != nil {
		tipo := domain.TipoProducto(*t)
		f.Tipo = &tipo
	}
	if l := queryTexto(c, "linea"); l != nil {
		linea := domain.Linea(*l)
		f.Linea = &linea
	}
	if v := queryBool(c, "vendibles"); v != nil {
		f.Vendibles = *v
	}
	v, ok := h.vista(c)
	if !ok {
		return
	}
	p, err := h.Svc.Buscar(c.Request.Context(), f)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaProductos{
		Data:       mapear(p.Items, func(x domain.Producto) openapi.Producto { return aProducto(x, v) }),
		NextCursor: siguiente(p.Siguiente),
	})
}

func (h Productos) Obtener(c *gin.Context) {
	id, ok := paramID(c, "id")
	if !ok {
		return
	}
	h.responder(c, http.StatusOK, func() (domain.Producto, error) { return h.Svc.Obtener(c.Request.Context(), id) })
}

func (h Productos) Crear(c *gin.Context) {
	var req openapi.ProductoCrear
	if !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := app.ProductoCmd{
		Tipo: (*domain.TipoProducto)(req.Tipo), Linea: (*domain.Linea)(req.Linea), Nombre: &req.Nombre, NombreCorto: req.NombreCorto,
		Descripcion: req.Descripcion, Preparacion: req.Preparacion, Rendimiento: k.decP("rendimiento", req.Rendimiento),
		CategoriaID: req.CategoriaId, MarcaID: req.MarcaId, UnidadMedida: req.UnidadMedida, Procedencia: (*string)(req.Procedencia),
		Variantes: mapear(req.Variantes, func(v openapi.VarianteInput) app.VarianteCmd { return aVarianteCmd(k, v) }),
	}
	if req.Imagenes != nil {
		for _, i := range *req.Imagenes {
			cmd.Imagenes = append(cmd.Imagenes, app.ImagenCmd{URL: i.Url, Orden: i.Orden, VarianteID: i.VarianteId})
		}
	}
	if k.fallo(c) {
		return
	}
	h.responder(c, http.StatusCreated, func() (domain.Producto, error) { return h.Svc.CrearProducto(c.Request.Context(), cmd) })
}

func (h Productos) Actualizar(c *gin.Context) {
	id, ok := paramID(c, "id")
	var req openapi.ProductoActualizar
	if !ok || !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := app.ProductoCmd{
		Nombre: req.Nombre, NombreCorto: req.NombreCorto, Descripcion: req.Descripcion, CategoriaID: req.CategoriaId,
		MarcaID: req.MarcaId, Activo: req.Activo, Linea: (*domain.Linea)(req.Linea), Preparacion: req.Preparacion,
		QuitarCategoria: req.QuitarCategoria != nil && *req.QuitarCategoria, QuitarMarca: req.QuitarMarca != nil && *req.QuitarMarca,
		Rendimiento: k.decP("rendimiento", req.Rendimiento),
		Procedencia: (*string)(req.Procedencia), QuitarProcedencia: req.QuitarProcedencia != nil && *req.QuitarProcedencia,
	}
	if req.Variantes != nil {
		cmd.Variantes = mapear(*req.Variantes, func(v openapi.VarianteInput) app.VarianteCmd { return aVarianteCmd(k, v) })
	}
	if req.VariantesEliminar != nil {
		cmd.VariantesEliminar = *req.VariantesEliminar
	}
	if k.fallo(c) {
		return
	}
	h.responder(c, http.StatusOK, func() (domain.Producto, error) { return h.Svc.ActualizarProducto(c.Request.Context(), id, cmd) })
}

func (h Productos) Eliminar(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		sinContenido(c, h.Svc.EliminarProducto(c.Request.Context(), id))
	}
}

func (h Productos) Kpis(c *gin.Context) {
	k, err := h.Svc.Kpis(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.ProductosKpis{Total: k.Total, Activos: k.Activos, Inactivos: k.Inactivos,
		SinStock: k.SinStock, StockBajo: k.StockBajo})
}

func (h Productos) Escanear(c *gin.Context) {
	v, ok := h.vista(c)
	if !ok {
		return
	}
	p, variante, err := h.Svc.Escanear(c.Request.Context(), c.Param("codigo"))
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	resumen := openapi.ProductoResumen{Id: p.ID, Nombre: p.Nombre, NombreCorto: opcional(p.NombreCorto),
		Tipo: openapi.TipoProducto(p.Tipo), UnidadMedida: p.UnidadMedida}
	if len(p.Imagenes) > 0 {
		resumen.ImagenUrl = &p.Imagenes[0].URL
	}
	c.JSON(http.StatusOK, openapi.VarianteEscaneada{Producto: resumen, Variante: aVariante(variante, v)})
}

func (h Productos) AgregarImagen(c *gin.Context) {
	id, ok := paramID(c, "id")
	if !ok {
		return
	}
	if strings.HasPrefix(strings.ToLower(c.ContentType()), "multipart/") {
		fh, err := c.FormFile("archivo")
		if err != nil {
			respuesta.Error(c, shared.Validacion("Debe adjuntar el archivo de imagen", shared.ErrorCampo{Campo: "archivo", Mensaje: "requerido"}))
			return
		}
		if fh.Size > 5<<20 {
			respuesta.Error(c, shared.ArchivoMuyGrande("La imagen supera el límite de 5 MB"))
			return
		}
		f, err := fh.Open()
		if err != nil {
			respuesta.Error(c, err)
			return
		}
		defer f.Close()
		datos, err := io.ReadAll(io.LimitReader(f, 5<<20+1))
		if err != nil {
			respuesta.Error(c, err)
			return
		}
		if len(datos) > 5<<20 {
			respuesta.Error(c, shared.ArchivoMuyGrande("La imagen supera el límite de 5 MB"))
			return
		}
		var orden *int
		if v := strings.TrimSpace(c.PostForm("orden")); v != "" {
			n, err := strconv.Atoi(v)
			if err != nil || n < 1 || n > 5 {
				respuesta.Error(c, shared.Validacion("Orden inválido", shared.ErrorCampo{Campo: "orden", Mensaje: "debe estar entre 1 y 5"}))
				return
			}
			orden = &n
		}
		var varianteID *shared.ID
		if v := strings.TrimSpace(c.PostForm("variante_id")); v != "" {
			vid, err := uuid.Parse(v)
			if err != nil {
				respuesta.Error(c, shared.Validacion("variante_id inválido", shared.ErrorCampo{Campo: "variante_id", Mensaje: "debe ser UUID"}))
				return
			}
			varianteID = &vid
		}
		img, err := h.Svc.SubirImagen(c.Request.Context(), id, datos, orden, varianteID)
		responder(c, http.StatusCreated, img, err, aImagen)
		return
	}
	var req openapi.ImagenUrlInput
	if !leer(c, &req) {
		return
	}
	img, err := h.Svc.AgregarImagenURL(c.Request.Context(), id, app.ImagenCmd{URL: req.Url, Orden: req.Orden, VarianteID: req.VarianteId})
	responder(c, http.StatusCreated, img, err, aImagen)
}

func (h Productos) EliminarImagen(c *gin.Context) {
	id, ok := paramID(c, "id")
	img, ok2 := paramID(c, "imagen_id")
	if ok && ok2 {
		sinContenido(c, h.Svc.EliminarImagen(c.Request.Context(), id, img))
	}
}

func (h Productos) responder(c *gin.Context, status int, fn func() (domain.Producto, error)) {
	v, ok := h.vista(c)
	if !ok {
		return
	}
	p, err := fn()
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(status, aProducto(p, v))
}

// ---------------------------------------------------------------- Mapeo

func aVarianteCmd(k *conv, v openapi.VarianteInput) app.VarianteCmd {
	cmd := app.VarianteCmd{
		ID: v.Id, Codigo: v.Codigo, Nombre: v.Nombre, ValorIDs: v.AtributoValorIds,
		PrecioVenta:      k.dec("precio_venta", v.PrecioVenta),
		PrecioMinimo:     k.decP("precio_minimo", v.PrecioMinimo),
		CostoReferencial: k.decP("costo_referencial", v.CostoReferencial),
		CodigosBarra:     v.CodigosBarra, SkuID: v.SkuId, FactorSku: k.decP("factor_sku", v.FactorSku),
		ControlaLotes: v.ControlaLotes, EsPrincipal: v.EsPrincipal, Activo: v.Activo,
	}
	if v.Componentes != nil {
		cs := make([]app.ComponenteCmd, len(*v.Componentes))
		for i, c := range *v.Componentes {
			cs[i] = app.ComponenteCmd{VarianteID: c.VarianteId, Cantidad: k.dec("componentes.cantidad", c.Cantidad)}
		}
		cmd.Componentes = &cs
	}
	if v.Receta != nil {
		rs := make([]app.ComponenteCmd, len(*v.Receta))
		for i, c := range *v.Receta {
			rs[i] = app.ComponenteCmd{VarianteID: c.VarianteId, Cantidad: k.dec("receta.cantidad", c.Cantidad)}
		}
		cmd.Receta = &rs
	}
	if v.PreciosSucursal != nil {
		ps := make([]domain.PrecioSucursal, len(*v.PreciosSucursal))
		for i, p := range *v.PreciosSucursal {
			ps[i] = domain.PrecioSucursal{SucursalID: p.SucursalId, Precio: k.dec("precios_sucursal.precio_venta", p.PrecioVenta)}
		}
		cmd.PreciosSucursal = &ps
	}
	if v.QuitarPreciosSucursal != nil {
		cmd.QuitarPreciosSucursal = *v.QuitarPreciosSucursal
	}
	if v.InventarioInicial != nil {
		for _, ini := range *v.InventarioInicial {
			x := app.InventarioInicial{SucursalID: ini.SucursalId, Cantidad: k.dec("inventario_inicial.cantidad", ini.Cantidad),
				CostoUnitario: k.decP("inventario_inicial.costo_unitario", ini.CostoUnitario),
				StockMinimo:   k.decP("inventario_inicial.stock_minimo", ini.StockMinimo)}
			if ini.Lote != nil {
				x.LoteCodigo, x.Vencimiento, x.Fabricacion = ini.Lote.Codigo, fechaP(ini.Lote.FechaVencimiento), fechaP(ini.Lote.FechaFabricacion)
			}
			cmd.InventarioInicial = append(cmd.InventarioInicial, x)
		}
	}
	return cmd
}

func procedenciaP(s string) *openapi.Procedencia {
	if s == "" {
		return nil
	}
	x := openapi.Procedencia(s)
	return &x
}

func aProducto(p domain.Producto, v vistaPrecios) openapi.Producto {
	creado, actualizado := p.CreatedAt, p.UpdatedAt
	return openapi.Producto{
		Id: p.ID, Tipo: openapi.TipoProducto(p.Tipo), Nombre: p.Nombre, NombreCorto: opcional(p.NombreCorto),
		Linea: lineaP(p.Linea), Procedencia: procedenciaP(p.Procedencia), Preparacion: opcional(p.Preparacion), Rendimiento: cantidadP(&p.Rendimiento),
		Descripcion: opcional(p.Descripcion), Categoria: refP(p.CategoriaID, p.CategoriaNombre), Marca: refP(p.MarcaID, p.MarcaNombre),
		UnidadMedida:   p.UnidadMedida,
		TieneVariantes: p.TieneVariantes, Activo: p.Activo, Imagenes: mapear(p.Imagenes, aImagen),
		Variantes: mapear(p.Variantes, func(x domain.Variante) openapi.Variante { return aVariante(x, v) }),
		CreatedAt: &creado, UpdatedAt: &actualizado,
	}
}

func aVariante(x domain.Variante, v vistaPrecios) openapi.Variante {
	precioSucursal := x.PrecioVenta
	if x.PrecioEnSucursal != nil {
		precioSucursal = *x.PrecioEnSucursal
	}
	r := openapi.Variante{
		Id: x.ID, Codigo: opcional(x.Codigo), Nombre: opcional(x.Nombre), SkuId: x.SkuID, FactorSku: decimalTxt(x.FactorSku),
		PrecioVenta: dinero(x.PrecioVenta), PrecioSucursal: dineroP(&precioSucursal), PrecioMinimo: dineroP(x.PrecioMinimo),
		CodigosBarra: lista(x.CodigosBarra), EsPrincipal: x.EsPrincipal, Activo: x.Activo,
		Atributos: mapear(x.Atributos, func(a domain.ValorAsignado) openapi.VarianteAtributo {
			return openapi.VarianteAtributo{AtributoId: a.AtributoID, Atributo: a.Atributo, ValorId: a.ValorID, Valor: a.Valor}
		}),
	}
	if len(x.Componentes) > 0 {
		cs := mapear(x.Componentes, func(c domain.ComponenteCombo) openapi.ComponenteCombo {
			return openapi.ComponenteCombo{VarianteId: c.VarianteID, Descripcion: c.Descripcion, Cantidad: cantidad(c.Cantidad)}
		})
		r.Componentes = &cs
	}
	if len(x.Receta) > 0 {
		rs := mapear(x.Receta, func(c domain.ComponenteCombo) openapi.ComponenteCombo {
			return openapi.ComponenteCombo{VarianteId: c.VarianteID, Descripcion: c.Descripcion, Cantidad: cantidad(c.Cantidad)}
		})
		r.Receta = &rs
	}
	if x.Stock != nil {
		r.Stock = &openapi.StockResumen{Disponible: cantidad(x.Stock.Disponible), Estado: openapi.EstadoStock(x.Stock.Estado)}
	}
	if v.verCostos {
		r.CostoReferencial = decimalP(&x.CostoReferencial)
		if x.CostoReferencial.IsPositive() {
			r.MargenPorcentaje = decimalP(domain.Margen(precioSucursal, x.CostoReferencial))
		}
	}
	return r
}

func lineaP(l domain.Linea) *openapi.LineaProducto {
	if l == "" {
		l = domain.LineaGeneral
	}
	x := openapi.LineaProducto(l)
	return &x
}

func aImagen(i domain.Imagen) openapi.Imagen {
	return openapi.Imagen{Id: i.ID, Url: i.URL, Origen: openapi.ImagenOrigen(i.Origen), Orden: i.Orden, VarianteId: i.VarianteID}
}
