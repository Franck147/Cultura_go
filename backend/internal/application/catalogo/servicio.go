// Package catalogo implementa los casos de uso de categorías, marcas,
// atributos, SKUs, proveedores y productos (con variantes, combos, códigos de
// barra, precios por sucursal e inventario inicial).
package catalogo

import (
	"context"
	"fmt"
	"strings"
	"time"

	"github.com/shopspring/decimal"

	"culturafit/backend/internal/application"
	"culturafit/backend/internal/application/contexto"
	"culturafit/backend/internal/domain/auth"
	domain "culturafit/backend/internal/domain/catalogo"
	"culturafit/backend/internal/domain/inventario"
	"culturafit/backend/internal/domain/shared"
)

const PermisoVerCostos = "productos.ver_costos"

type Dependencias struct {
	Tx         application.TxManager
	Catalogo   domain.Repositorio
	Productos  domain.ProductoRepositorio
	Inventario inventario.Repositorio
	Contexto   contexto.Consultas
	Almacen    application.AlmacenImagenes
	// Empleados limita el inventario inicial a las sucursales asignadas al
	// usuario (opcional: sin él solo se exige que sean de la empresa).
	Empleados auth.EmpleadoRepositorio
}

type Servicio struct{ d Dependencias }

func NuevoServicio(d Dependencias) *Servicio { return &Servicio{d: d} }

func actor(ctx context.Context) (shared.Actor, error) {
	a, ok := application.ActorDesde(ctx)
	if !ok || !a.Autenticado() {
		return a, shared.NoAutenticado(shared.CodigoNoAutenticado, "Se requiere autenticación")
	}
	return a, nil
}

func sucursalDe(a shared.Actor) *shared.ID {
	if a.SucursalID == (shared.ID{}) {
		return nil
	}
	s := a.SucursalID
	return &s
}

// VistaPrecios indica si el actor puede ver costos y márgenes.
func (s *Servicio) VistaPrecios(ctx context.Context) (verCostos bool, err error) {
	a, err := actor(ctx)
	if err != nil {
		return false, err
	}
	return a.Tiene(PermisoVerCostos), nil
}

// ---------------------------------------------------------------- Categorías y marcas

type CambiosCategoria struct {
	Nombre, Descripcion, Color, Icono *string
	Favorito, Activo                  *bool
	Orden                             *int
}

// mayusculas: categorías y marcas se guardan en mayúsculas para que el catálogo
// no tenga duplicados como "Optimum" y "OPTIMUM".
func mayusculas(p *string) *string {
	if p == nil {
		return nil
	}
	v := strings.ToUpper(strings.TrimSpace(*p))
	return &v
}

func aplicarCategoria(c *domain.Categoria, k CambiosCategoria) {
	asignar(&c.Nombre, mayusculas(k.Nombre))
	asignar(&c.Descripcion, k.Descripcion)
	asignar(&c.Color, k.Color)
	asignar(&c.Icono, k.Icono)
	asignar(&c.Favorito, k.Favorito)
	asignar(&c.Activo, k.Activo)
	asignar(&c.Orden, k.Orden)
}

func (s *Servicio) Categorias(ctx context.Context, activo *bool) ([]domain.Categoria, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	return s.d.Catalogo.Categorias(ctx, a.EmpresaID, activo)
}

func (s *Servicio) CrearCategoria(ctx context.Context, k CambiosCategoria) (domain.Categoria, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Categoria{}, err
	}
	if k.Nombre == nil {
		return domain.Categoria{}, requerido("nombre")
	}
	c := domain.Categoria{ID: shared.NuevoID(), EmpresaID: a.EmpresaID, Activo: true}
	aplicarCategoria(&c, k)
	if err := s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error { return s.d.Catalogo.GuardarCategoria(ctx, c, true) }); err != nil {
		return c, err
	}
	return s.d.Catalogo.CategoriaPorID(ctx, a.EmpresaID, c.ID)
}

func (s *Servicio) ActualizarCategoria(ctx context.Context, id shared.ID, k CambiosCategoria) (domain.Categoria, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Categoria{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		c, err := s.d.Catalogo.CategoriaPorID(ctx, a.EmpresaID, id)
		if err != nil {
			return err
		}
		aplicarCategoria(&c, k)
		return s.d.Catalogo.GuardarCategoria(ctx, c, false)
	})
	if err != nil {
		return domain.Categoria{}, err
	}
	return s.d.Catalogo.CategoriaPorID(ctx, a.EmpresaID, id)
}

func (s *Servicio) EliminarCategoria(ctx context.Context, id shared.ID) error {
	a, err := actor(ctx)
	if err != nil {
		return err
	}
	return s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error { return s.d.Catalogo.EliminarCategoria(ctx, a.EmpresaID, id) })
}

type CambiosMarca struct {
	Nombre, Descripcion, LogoURL *string
	Activo                       *bool
}

func (s *Servicio) Marcas(ctx context.Context, activo *bool) ([]domain.Marca, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	return s.d.Catalogo.Marcas(ctx, a.EmpresaID, activo)
}

func (s *Servicio) GuardarMarca(ctx context.Context, id *shared.ID, k CambiosMarca) (domain.Marca, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Marca{}, err
	}
	m := domain.Marca{ID: shared.NuevoID(), EmpresaID: a.EmpresaID, Activo: true}
	if id == nil && k.Nombre == nil {
		return m, requerido("nombre")
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if id != nil {
			var err error
			if m, err = s.d.Catalogo.MarcaPorID(ctx, a.EmpresaID, *id); err != nil {
				return err
			}
		}
		asignar(&m.Nombre, mayusculas(k.Nombre))
		asignar(&m.Descripcion, k.Descripcion)
		asignar(&m.LogoURL, k.LogoURL)
		asignar(&m.Activo, k.Activo)
		return s.d.Catalogo.GuardarMarca(ctx, m, id == nil)
	})
	if err != nil {
		return domain.Marca{}, err
	}
	return s.d.Catalogo.MarcaPorID(ctx, a.EmpresaID, m.ID)
}

func (s *Servicio) EliminarMarca(ctx context.Context, id shared.ID) error {
	a, err := actor(ctx)
	if err != nil {
		return err
	}
	return s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error { return s.d.Catalogo.EliminarMarca(ctx, a.EmpresaID, id) })
}

// ---------------------------------------------------------------- Atributos

type ValorCmd struct {
	ID    *shared.ID
	Valor string
	Color *string
	Orden *int
}

type CambiosAtributo struct {
	Nombre          *string
	Orden           *int
	Activo          *bool
	Valores         []ValorCmd
	ValoresEliminar []shared.ID
}

func (s *Servicio) Atributos(ctx context.Context) ([]domain.Atributo, error) {
	a, err := actor(ctx)
	if err != nil {
		return nil, err
	}
	return s.d.Catalogo.Atributos(ctx, a.EmpresaID)
}

func (s *Servicio) GuardarAtributo(ctx context.Context, id *shared.ID, k CambiosAtributo) (domain.Atributo, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Atributo{}, err
	}
	at := domain.Atributo{ID: shared.NuevoID(), EmpresaID: a.EmpresaID, Activo: true}
	if id == nil && k.Nombre == nil {
		return at, requerido("nombre")
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if id != nil {
			var err error
			if at, err = s.d.Catalogo.AtributoPorID(ctx, a.EmpresaID, *id); err != nil {
				return err
			}
		}
		asignar(&at.Nombre, k.Nombre)
		asignar(&at.Orden, k.Orden)
		asignar(&at.Activo, k.Activo)
		var valores []domain.AtributoValor
		for i, v := range k.Valores {
			x := domain.AtributoValor{ID: shared.NuevoID(), Valor: v.Valor, Orden: i + 1}
			if v.ID != nil {
				x.ID = *v.ID
			}
			asignar(&x.Color, v.Color)
			asignar(&x.Orden, v.Orden)
			valores = append(valores, x)
		}
		at.Valores = valores
		return s.d.Catalogo.GuardarAtributo(ctx, at, id == nil, k.ValoresEliminar)
	})
	if err != nil {
		return domain.Atributo{}, err
	}
	return s.d.Catalogo.AtributoPorID(ctx, a.EmpresaID, at.ID)
}

func (s *Servicio) EliminarAtributo(ctx context.Context, id shared.ID) error {
	a, err := actor(ctx)
	if err != nil {
		return err
	}
	return s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error { return s.d.Catalogo.EliminarAtributo(ctx, a.EmpresaID, id) })
}

// ---------------------------------------------------------------- SKUs

type CambiosSku struct {
	Codigo, Nombre, UnidadBase          *string
	EsCompartido, ControlaLotes, Activo *bool
}

func (s *Servicio) Skus(ctx context.Context, texto string, compartidos *bool, limite int, cursor string) (application.Pagina[domain.Sku], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.Sku]{}, err
	}
	items, sig, err := s.d.Catalogo.Skus(ctx, a.EmpresaID, texto, compartidos, limite, cursor)
	return application.Pagina[domain.Sku]{Items: items, Siguiente: sig}, err
}

func (s *Servicio) GuardarSku(ctx context.Context, id *shared.ID, k CambiosSku) (domain.Sku, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Sku{}, err
	}
	sku := domain.Sku{ID: shared.NuevoID(), EmpresaID: a.EmpresaID, UnidadBase: "UND", EsCompartido: true, Activo: true}
	if id == nil && (k.Codigo == nil || k.Nombre == nil) {
		return sku, requerido("codigo y nombre")
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if id != nil {
			var err error
			if sku, err = s.d.Catalogo.SkuPorID(ctx, a.EmpresaID, *id); err != nil {
				return err
			}
		}
		if k.Codigo != nil {
			sku.Codigo = domain.NormalizarCodigoSku(*k.Codigo)
		}
		asignar(&sku.Nombre, k.Nombre)
		asignar(&sku.UnidadBase, k.UnidadBase)
		asignar(&sku.EsCompartido, k.EsCompartido)
		asignar(&sku.ControlaLotes, k.ControlaLotes)
		asignar(&sku.Activo, k.Activo)
		return s.d.Catalogo.GuardarSku(ctx, sku, id == nil)
	})
	if err != nil {
		return domain.Sku{}, err
	}
	return s.d.Catalogo.SkuPorID(ctx, a.EmpresaID, sku.ID)
}

// ---------------------------------------------------------------- Proveedores

type CambiosProveedor struct {
	TipoDocumento, NumeroDocumento, RazonSocial, NombreComercial *string
	Contacto, Email, Telefono, Direccion, Ubigeo                 *string
	Activo                                                       *bool
}

func (s *Servicio) Proveedores(ctx context.Context, texto string, activo *bool, limite int, cursor string) (application.Pagina[domain.Proveedor], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.Proveedor]{}, err
	}
	items, sig, err := s.d.Catalogo.Proveedores(ctx, a.EmpresaID, texto, activo, limite, cursor)
	return application.Pagina[domain.Proveedor]{Items: items, Siguiente: sig}, err
}

func (s *Servicio) GuardarProveedor(ctx context.Context, id *shared.ID, k CambiosProveedor) (domain.Proveedor, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Proveedor{}, err
	}
	p := domain.Proveedor{ID: shared.NuevoID(), EmpresaID: a.EmpresaID, TipoDocumento: "6", Activo: true}
	if id == nil && k.RazonSocial == nil {
		return p, requerido("razon_social")
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if id != nil {
			var err error
			if p, err = s.d.Catalogo.ProveedorPorID(ctx, a.EmpresaID, *id); err != nil {
				return err
			}
		}
		for dst, src := range map[*string]*string{&p.TipoDocumento: k.TipoDocumento, &p.NumeroDocumento: k.NumeroDocumento,
			&p.RazonSocial: k.RazonSocial, &p.NombreComercial: k.NombreComercial, &p.Contacto: k.Contacto, &p.Email: k.Email,
			&p.Telefono: k.Telefono, &p.Direccion: k.Direccion, &p.Ubigeo: k.Ubigeo} {
			asignar(dst, src)
		}
		asignar(&p.Activo, k.Activo)
		return s.d.Catalogo.GuardarProveedor(ctx, p, id == nil)
	})
	if err != nil {
		return domain.Proveedor{}, err
	}
	return s.d.Catalogo.ProveedorPorID(ctx, a.EmpresaID, p.ID)
}

// ---------------------------------------------------------------- Productos

type InventarioInicial struct {
	SucursalID    shared.ID
	Cantidad      shared.Decimal
	CostoUnitario *shared.Decimal
	StockMinimo   *shared.Decimal
	LoteCodigo    string
	Vencimiento   *time.Time
	Fabricacion   *time.Time
}

type ComponenteCmd struct {
	VarianteID shared.ID
	Cantidad   shared.Decimal
}

type VarianteCmd struct {
	ID               *shared.ID
	Codigo, Nombre   *string
	ValorIDs         *[]shared.ID
	PrecioVenta      shared.Decimal
	PrecioMinimo     *shared.Decimal
	CostoReferencial *shared.Decimal
	CodigosBarra     *[]string
	SkuID            *shared.ID
	FactorSku        *shared.Decimal
	ControlaLotes    *bool
	Componentes      *[]ComponenteCmd
	Receta           *[]ComponenteCmd
	PreciosSucursal  *[]domain.PrecioSucursal
	// QuitarPreciosSucursal: sucursales que vuelven al precio general.
	QuitarPreciosSucursal []shared.ID
	InventarioInicial     []InventarioInicial
	EsPrincipal           *bool
	Activo                *bool
}

type ImagenCmd struct {
	URL        string
	Orden      *int
	VarianteID *shared.ID
}

type ProductoCmd struct {
	Tipo                             *domain.TipoProducto
	Linea                            *domain.Linea
	Nombre, NombreCorto, Descripcion *string
	Preparacion                      *string
	Rendimiento                      *shared.Decimal
	CategoriaID, MarcaID             *shared.ID
	QuitarCategoria, QuitarMarca     bool
	Procedencia                      *string
	QuitarProcedencia                bool
	UnidadMedida                     *string
	Activo                           *bool
	Variantes                        []VarianteCmd
	VariantesEliminar                []shared.ID
	Imagenes                         []ImagenCmd
}

func (s *Servicio) Buscar(ctx context.Context, f domain.FiltroProductos) (application.Pagina[domain.Producto], error) {
	a, err := actor(ctx)
	if err != nil {
		return application.Pagina[domain.Producto]{}, err
	}
	f.EmpresaID, f.SucursalID = a.EmpresaID, sucursalDe(a)
	items, sig, err := s.d.Productos.Buscar(ctx, f)
	return application.Pagina[domain.Producto]{Items: items, Siguiente: sig}, err
}

func (s *Servicio) Obtener(ctx context.Context, id shared.ID) (domain.Producto, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Producto{}, err
	}
	return s.d.Productos.PorID(ctx, a.EmpresaID, id, sucursalDe(a))
}

func (s *Servicio) Kpis(ctx context.Context) (domain.Kpis, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Kpis{}, err
	}
	return s.d.Productos.Kpis(ctx, a.EmpresaID, a.SucursalID)
}

// Escanear resuelve un código de barras o código interno a su variante.
func (s *Servicio) Escanear(ctx context.Context, codigo string) (domain.Producto, domain.Variante, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Producto{}, domain.Variante{}, err
	}
	pid, vid, err := s.d.Productos.IDPorCodigo(ctx, a.EmpresaID, codigo)
	if err != nil {
		return domain.Producto{}, domain.Variante{}, err
	}
	p, err := s.d.Productos.PorID(ctx, a.EmpresaID, pid, sucursalDe(a))
	if err != nil {
		return p, domain.Variante{}, err
	}
	i, _ := p.Variante(vid)
	return p, p.Variantes[i], nil
}

func (s *Servicio) CrearProducto(ctx context.Context, cmd ProductoCmd) (domain.Producto, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Producto{}, err
	}
	p := domain.Producto{ID: shared.NuevoID(), EmpresaID: a.EmpresaID, Activo: true}
	aplicarCabecera(&p, cmd)
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		if err := s.validarReferencias(ctx, p); err != nil {
			return err
		}
		permitidas, err := s.sucursalesPermitidas(ctx, a)
		if err != nil {
			return err
		}
		lotes := map[shared.ID]bool{}
		for _, vc := range cmd.Variantes {
			v := domain.Variante{ID: shared.NuevoID(), Activo: true, FactorSku: decimal.NewFromInt(1)}
			if vc.ID != nil {
				v.ID = *vc.ID
			}
			v, err := s.construirVariante(ctx, p, v, vc, true, permitidas)
			if err != nil {
				return err
			}
			lotes[v.ID] = vc.ControlaLotes != nil && *vc.ControlaLotes
			p.Variantes = append(p.Variantes, v)
		}
		if err := p.Normalizar(); err != nil {
			return err
		}
		if err := s.crearSkusPropios(ctx, &p, lotes); err != nil {
			return err
		}
		if err := s.d.Productos.Guardar(ctx, p, true, nil); err != nil {
			return err
		}
		for i, img := range cmd.Imagenes {
			orden := i + 1
			if img.Orden != nil {
				orden = *img.Orden
			}
			if err := s.d.Productos.AgregarImagen(ctx, a.EmpresaID, domain.Imagen{ID: shared.NuevoID(), ProductoID: p.ID,
				VarianteID: img.VarianteID, Origen: "URL_EXTERNA", URL: img.URL, Orden: orden}); err != nil {
				return err
			}
		}
		return s.cargarInventarioInicial(ctx, a, p, cmd.Variantes)
	})
	if err != nil {
		return domain.Producto{}, err
	}
	return s.d.Productos.PorID(ctx, a.EmpresaID, p.ID, sucursalDe(a))
}

func (s *Servicio) ActualizarProducto(ctx context.Context, id shared.ID, cmd ProductoCmd) (domain.Producto, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Producto{}, err
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		p, err := s.d.Productos.PorID(ctx, a.EmpresaID, id, nil)
		if err != nil {
			return err
		}
		if cmd.Tipo != nil && *cmd.Tipo != p.Tipo {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "No se puede cambiar el tipo de un producto existente")
		}
		aplicarCabecera(&p, cmd)
		if err := s.validarReferencias(ctx, p); err != nil {
			return err
		}
		permitidas, err := s.sucursalesPermitidas(ctx, a)
		if err != nil {
			return err
		}

		vigentes := p.Variantes[:0]
		for _, v := range p.Variantes {
			eliminar := false
			for _, e := range cmd.VariantesEliminar {
				eliminar = eliminar || e == v.ID
			}
			if !eliminar {
				vigentes = append(vigentes, v)
			}
		}
		p.Variantes = vigentes

		lotes := map[shared.ID]bool{}
		var nuevas []VarianteCmd
		for _, vc := range cmd.Variantes {
			if vc.ID != nil {
				if i, ok := p.Variante(*vc.ID); ok {
					if len(vc.InventarioInicial) > 0 {
						return shared.ReglaNegocio(shared.CodigoReglaNegocio,
							"El inventario de una variante existente se modifica con ajustes de inventario")
					}
					v, err := s.construirVariante(ctx, p, p.Variantes[i], vc, false, permitidas)
					if err != nil {
						return err
					}
					p.Variantes[i] = v
					continue
				}
			}
			v := domain.Variante{ID: shared.NuevoID(), Activo: true, FactorSku: decimal.NewFromInt(1)}
			if vc.ID != nil {
				v.ID = *vc.ID
			}
			v, err := s.construirVariante(ctx, p, v, vc, true, permitidas)
			if err != nil {
				return err
			}
			lotes[v.ID] = vc.ControlaLotes != nil && *vc.ControlaLotes
			p.Variantes = append(p.Variantes, v)
			vc.ID = &v.ID
			nuevas = append(nuevas, vc)
		}
		if cmd.VariantesEliminar != nil || cmd.Variantes != nil {
			principal := 0
			for _, v := range p.Variantes {
				if v.EsPrincipal {
					principal++
				}
			}
			if principal == 0 && len(p.Variantes) > 0 {
				p.Variantes[0].EsPrincipal = true
			}
		}
		if err := p.Normalizar(); err != nil {
			return err
		}
		if err := s.crearSkusPropios(ctx, &p, lotes); err != nil {
			return err
		}
		if err := s.d.Productos.Guardar(ctx, p, false, cmd.VariantesEliminar); err != nil {
			return err
		}
		return s.cargarInventarioInicial(ctx, a, p, nuevas)
	})
	if err != nil {
		return domain.Producto{}, err
	}
	return s.d.Productos.PorID(ctx, a.EmpresaID, id, sucursalDe(a))
}

func (s *Servicio) EliminarProducto(ctx context.Context, id shared.ID) error {
	a, err := actor(ctx)
	if err != nil {
		return err
	}
	return s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error { return s.d.Productos.Eliminar(ctx, a.EmpresaID, id) })
}

// AgregarImagenURL registra una imagen por URL externa (máximo 5 por producto).
func (s *Servicio) AgregarImagenURL(ctx context.Context, productoID shared.ID, img ImagenCmd) (domain.Imagen, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Imagen{}, err
	}
	var res domain.Imagen
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		p, err := s.d.Productos.PorID(ctx, a.EmpresaID, productoID, nil)
		if err != nil {
			return err
		}
		ocupados := map[int]bool{}
		for _, i := range p.Imagenes {
			ocupados[i.Orden] = true
		}
		orden := 0
		if img.Orden != nil {
			orden = *img.Orden
		} else {
			for o := 1; o <= 5 && orden == 0; o++ {
				if !ocupados[o] {
					orden = o
				}
			}
		}
		if orden == 0 {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "El producto ya tiene 5 imágenes")
		}
		if img.VarianteID != nil {
			if _, ok := p.Variante(*img.VarianteID); !ok {
				return shared.Validacion("La variante no pertenece al producto", campo("variante_id", "no pertenece"))
			}
		}
		res = domain.Imagen{ID: shared.NuevoID(), ProductoID: productoID, VarianteID: img.VarianteID,
			Origen: "URL_EXTERNA", URL: img.URL, Orden: orden}
		return s.d.Productos.AgregarImagen(ctx, a.EmpresaID, res)
	})
	return res, err
}

func (s *Servicio) SubirImagen(ctx context.Context, productoID shared.ID, datos []byte, orden *int, varianteID *shared.ID) (domain.Imagen, error) {
	a, err := actor(ctx)
	if err != nil {
		return domain.Imagen{}, err
	}
	if s.d.Almacen == nil {
		return domain.Imagen{}, shared.NoImplementado("El almacenamiento de imágenes no está configurado")
	}
	p, err := s.d.Productos.PorID(ctx, a.EmpresaID, productoID, nil)
	if err != nil {
		return domain.Imagen{}, err
	}
	ocupados := map[int]bool{}
	for _, i := range p.Imagenes {
		ocupados[i.Orden] = true
	}
	ord := 0
	if orden != nil {
		ord = *orden
	} else {
		for o := 1; o <= 5 && ord == 0; o++ {
			if !ocupados[o] {
				ord = o
			}
		}
	}
	if ord == 0 {
		return domain.Imagen{}, shared.ReglaNegocio(shared.CodigoReglaNegocio, "El producto ya tiene 5 imágenes")
	}
	if varianteID != nil {
		if _, ok := p.Variante(*varianteID); !ok {
			return domain.Imagen{}, shared.Validacion("La variante no pertenece al producto", campo("variante_id", "no pertenece"))
		}
	}
	subida, err := s.d.Almacen.Guardar(ctx, "productos/"+a.EmpresaID.String(), datos)
	if err != nil {
		return domain.Imagen{}, err
	}
	res := domain.Imagen{
		ID: shared.NuevoID(), ProductoID: productoID, VarianteID: varianteID,
		Origen: subida.Origen, URL: subida.URL, R2Key: subida.Key,
		MimeType: subida.MimeType, Ancho: subida.Ancho, Alto: subida.Alto, PesoBytes: subida.PesoBytes,
		Orden: ord,
	}
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		return s.d.Productos.AgregarImagen(ctx, a.EmpresaID, res)
	})
	if err != nil {
		_ = s.d.Almacen.Eliminar(ctx, subida.Origen, subida.Key)
		return domain.Imagen{}, err
	}
	return res, nil
}

func (s *Servicio) EliminarImagen(ctx context.Context, productoID, imagenID shared.ID) error {
	a, err := actor(ctx)
	if err != nil {
		return err
	}
	var borrada domain.Imagen
	err = s.d.Tx.EnTransaccion(ctx, func(ctx context.Context) error {
		var e error
		borrada, e = s.d.Productos.EliminarImagen(ctx, a.EmpresaID, productoID, imagenID)
		return e
	})
	if err == nil && s.d.Almacen != nil && borrada.R2Key != "" {
		_ = s.d.Almacen.Eliminar(ctx, borrada.Origen, borrada.R2Key)
	}
	return err
}

// ---------------------------------------------------------------- Reglas internas

func aplicarCabecera(p *domain.Producto, c ProductoCmd) {
	if c.Tipo != nil {
		p.Tipo = *c.Tipo
	}
	asignar(&p.Nombre, c.Nombre)
	asignar(&p.NombreCorto, c.NombreCorto)
	asignar(&p.Descripcion, c.Descripcion)
	asignar(&p.Preparacion, c.Preparacion)
	asignar(&p.Rendimiento, c.Rendimiento)
	asignar(&p.Linea, c.Linea)
	asignar(&p.UnidadMedida, c.UnidadMedida)
	asignar(&p.Activo, c.Activo)
	if c.CategoriaID != nil {
		p.CategoriaID = c.CategoriaID
	}
	if c.MarcaID != nil {
		p.MarcaID = c.MarcaID
	}
	if c.QuitarCategoria {
		p.CategoriaID = nil
	}
	if c.QuitarMarca {
		p.MarcaID = nil
	}
	asignar(&p.Procedencia, c.Procedencia)
	if c.QuitarProcedencia {
		p.Procedencia = ""
	}
}

func (s *Servicio) validarReferencias(ctx context.Context, p domain.Producto) error {
	if p.CategoriaID != nil {
		if _, err := s.d.Catalogo.CategoriaPorID(ctx, p.EmpresaID, *p.CategoriaID); err != nil {
			return referencia(err, "categoria_id")
		}
	}
	if p.MarcaID != nil {
		if _, err := s.d.Catalogo.MarcaPorID(ctx, p.EmpresaID, *p.MarcaID); err != nil {
			return referencia(err, "marca_id")
		}
	}
	return nil
}

// construirVariante aplica el comando sobre la variante base y resuelve
// referencias (SKU, valores de atributo, componentes, sucursales).
func (s *Servicio) construirVariante(ctx context.Context, p domain.Producto, v domain.Variante, vc VarianteCmd, nueva bool, permitidas map[shared.ID]bool) (domain.Variante, error) {
	v.ProductoID = p.ID
	v.PrecioVenta = vc.PrecioVenta
	asignar(&v.Codigo, vc.Codigo)
	asignar(&v.Nombre, vc.Nombre)
	asignar(&v.CostoReferencial, vc.CostoReferencial)
	asignar(&v.EsPrincipal, vc.EsPrincipal)
	asignar(&v.Activo, vc.Activo)
	if vc.PrecioMinimo != nil {
		v.PrecioMinimo = vc.PrecioMinimo
	}
	if vc.CodigosBarra != nil {
		v.CodigosBarra = *vc.CodigosBarra
	}

	nuevoFactor := v.FactorSku
	if vc.FactorSku != nil {
		nuevoFactor = *vc.FactorSku
	}
	cambiaSku := vc.SkuID != nil && (v.SkuID == nil || *vc.SkuID != *v.SkuID)
	if !nueva && (cambiaSku || !nuevoFactor.Equal(v.FactorSku)) {
		hay, err := s.d.Productos.TieneMovimientos(ctx, v.ID)
		if err != nil {
			return v, err
		}
		if hay {
			return v, shared.ReglaNegocio(shared.CodigoReglaNegocio,
				"La variante ya tiene movimientos: no se puede cambiar su SKU ni su factor")
		}
	}
	v.FactorSku = nuevoFactor
	if vc.SkuID != nil {
		if _, err := s.d.Catalogo.SkuPorID(ctx, p.EmpresaID, *vc.SkuID); err != nil {
			return v, referencia(err, "sku_id")
		}
		v.SkuID = vc.SkuID
	}

	if vc.ValorIDs != nil {
		valores, err := s.d.Catalogo.ValoresPorID(ctx, p.EmpresaID, *vc.ValorIDs)
		if err != nil {
			return v, err
		}
		if len(valores) != len(*vc.ValorIDs) {
			return v, shared.Validacion("Hay valores de atributo inexistentes", campo("atributo_valor_ids", "no encontrado"))
		}
		v.Atributos = valores
	}
	if vc.Componentes != nil {
		ids := make([]shared.ID, len(*vc.Componentes))
		for i, c := range *vc.Componentes {
			ids[i] = c.VarianteID
		}
		descs, err := s.d.Productos.Descripciones(ctx, p.EmpresaID, ids)
		if err != nil {
			return v, err
		}
		v.Componentes = nil
		for _, c := range *vc.Componentes {
			d, ok := descs[c.VarianteID]
			if !ok {
				return v, shared.Validacion("Componente inexistente", campo("componentes", "variante "+c.VarianteID.String()))
			}
			if d.Tipo == domain.TipoCombo {
				return v, shared.ReglaNegocio(shared.CodigoReglaNegocio, "Un combo no puede contener otro combo")
			}
			v.Componentes = append(v.Componentes, domain.ComponenteCombo{VarianteID: c.VarianteID, Descripcion: d.Descripcion, Cantidad: c.Cantidad})
		}
	}
	if vc.Receta != nil {
		ids := make([]shared.ID, len(*vc.Receta))
		for i, c := range *vc.Receta {
			ids[i] = c.VarianteID
		}
		descs, err := s.d.Productos.Descripciones(ctx, p.EmpresaID, ids)
		if err != nil {
			return v, err
		}
		v.Receta = nil
		for _, c := range *vc.Receta {
			d, ok := descs[c.VarianteID]
			if !ok {
				return v, shared.Validacion("Ingrediente inexistente", campo("receta", "variante "+c.VarianteID.String()))
			}
			if d.Tipo != domain.TipoBien {
				return v, shared.ReglaNegocio(shared.CodigoReglaNegocio, "Un ingrediente debe ser un producto con stock: "+d.Descripcion)
			}
			v.Receta = append(v.Receta, domain.ComponenteCombo{VarianteID: c.VarianteID, Descripcion: d.Descripcion, Cantidad: c.Cantidad})
		}
	}
	if vc.PreciosSucursal != nil || len(vc.QuitarPreciosSucursal) > 0 {
		var nuevos []domain.PrecioSucursal
		if vc.PreciosSucursal != nil {
			nuevos = *vc.PreciosSucursal
		}
		ids := make([]shared.ID, len(nuevos))
		for i, x := range nuevos {
			ids[i] = x.SucursalID
		}
		if len(ids) > 0 {
			ss, err := s.d.Contexto.Sucursales(ctx, p.EmpresaID, ids)
			if err != nil {
				return v, err
			}
			if len(ss) != len(ids) {
				return v, shared.Validacion("Sucursal inexistente en precios", campo("precios_sucursal", "sucursal no encontrada"))
			}
		}
		// Se combinan con los precios ya guardados: editar el precio de una
		// sucursal no borra los de las demás.
		fuera := map[shared.ID]bool{}
		for _, id := range ids {
			if permitidas != nil && !permitidas[id] {
				return v, shared.SinPermiso(shared.CodigoSucursalNoPermitida,
					"No tienes acceso a esa sucursal para configurar precios por sede")
			}
			fuera[id] = true
		}
		for _, id := range vc.QuitarPreciosSucursal {
			if permitidas != nil && !permitidas[id] {
				return v, shared.SinPermiso(shared.CodigoSucursalNoPermitida,
					"No tienes acceso a esa sucursal para quitar precios por sede")
			}
			fuera[id] = true
		}
		combinados := make([]domain.PrecioSucursal, 0, len(v.PreciosSucursal)+len(nuevos))
		for _, x := range v.PreciosSucursal {
			if !fuera[x.SucursalID] {
				combinados = append(combinados, x)
			}
		}
		v.PreciosSucursal = append(combinados, nuevos...)
	}
	return v, nil
}

// crearSkusPropios da a cada variante BIEN sin SKU uno dedicado (no compartido).
func (s *Servicio) crearSkusPropios(ctx context.Context, p *domain.Producto, lotes map[shared.ID]bool) error {
	if p.Tipo != domain.TipoBien {
		return nil
	}
	for i := range p.Variantes {
		v := &p.Variantes[i]
		if v.SkuID != nil {
			continue
		}
		base := v.Codigo
		if base == "" {
			base = p.Nombre + " " + v.Nombre
		}
		codigo := domain.NormalizarCodigoSku(base)
		if len(codigo) > 31 {
			codigo = codigo[:31]
		}
		codigo += "-" + v.ID.String()[len(v.ID.String())-8:]
		codigo = domain.NormalizarCodigoSku(codigo)
		sku := domain.Sku{ID: shared.NuevoID(), EmpresaID: p.EmpresaID, Codigo: codigo,
			Nombre: (p.Nombre + " " + v.Nombre), UnidadBase: p.UnidadMedida, ControlaLotes: lotes[v.ID], Activo: true}
		if err := s.d.Catalogo.GuardarSku(ctx, sku, true); err != nil {
			return err
		}
		v.SkuID = &sku.ID
	}
	return nil
}

// cargarInventarioInicial registra el stock de apertura vía un ajuste
// STOCK_INICIAL por sucursal (Kardex) y fija el stock mínimo.
func (s *Servicio) cargarInventarioInicial(ctx context.Context, a shared.Actor, p domain.Producto, cmds []VarianteCmd) error {
	ajustes := map[shared.ID]*inventario.Ajuste{}
	var orden []shared.ID
	type minimo struct {
		sucursal, sku shared.ID
		valor         shared.Decimal
	}
	var minimos []minimo

	permitidas, err := s.sucursalesPermitidas(ctx, a)
	if err != nil {
		return err
	}
	for i, vc := range cmds {
		if len(vc.InventarioInicial) == 0 {
			continue
		}
		idx := i
		if vc.ID != nil {
			idx, _ = p.Variante(*vc.ID)
		}
		v := p.Variantes[idx]
		if v.SkuID == nil {
			return shared.ReglaNegocio(shared.CodigoReglaNegocio, "Los servicios y combos no tienen inventario propio")
		}
		sku, err := s.d.Catalogo.SkuPorID(ctx, p.EmpresaID, *v.SkuID)
		if err != nil {
			return err
		}
		for _, ini := range vc.InventarioInicial {
			ss, err := s.d.Contexto.Sucursales(ctx, p.EmpresaID, []shared.ID{ini.SucursalID})
			if err != nil {
				return err
			}
			if len(ss) == 0 {
				return shared.Validacion("Sucursal inexistente", campo("inventario_inicial.sucursal_id", "no pertenece a la empresa"))
			}
			if permitidas != nil && !permitidas[ini.SucursalID] {
				return shared.SinPermiso(shared.CodigoSucursalNoPermitida,
					fmt.Sprintf("No tienes acceso a la sucursal «%s» para cargar su stock inicial", ss[0].Nombre))
			}
			if ini.StockMinimo != nil {
				minimos = append(minimos, minimo{ini.SucursalID, sku.ID, ini.StockMinimo.Mul(v.FactorSku)})
			}
			if !ini.Cantidad.IsPositive() {
				continue
			}
			var lote *shared.ID
			if ini.LoteCodigo != "" {
				id, err := s.d.Inventario.AsegurarLote(ctx, p.EmpresaID, sku.ID, ini.LoteCodigo, ini.Vencimiento, ini.Fabricacion)
				if err != nil {
					return err
				}
				lote = &id
			} else if sku.ControlaLotes {
				return shared.Validacion("El SKU controla lotes: indique el lote y su vencimiento",
					campo("inventario_inicial.lote", "obligatorio"))
			}
			var costo *shared.Decimal
			if ini.CostoUnitario != nil {
				c := ini.CostoUnitario.Div(v.FactorSku).Round(6)
				costo = &c
			} else if v.CostoReferencial.IsPositive() {
				c := v.CostoReferencial.Div(v.FactorSku).Round(6)
				costo = &c
			}
			aj, ok := ajustes[ini.SucursalID]
			if !ok {
				aj = &inventario.Ajuste{ID: shared.NuevoID(), EmpresaID: p.EmpresaID, SucursalID: ini.SucursalID,
					Tipo: inventario.AjusteStockInicial, Motivo: fmt.Sprintf("Inventario inicial: %s", p.Nombre), UsuarioID: a.UsuarioID}
				ajustes[ini.SucursalID] = aj
				orden = append(orden, ini.SucursalID)
			}
			aj.Detalles = append(aj.Detalles, inventario.DetalleAjuste{ID: shared.NuevoID(), SkuID: sku.ID, LoteID: lote,
				Diferencia: ini.Cantidad.Mul(v.FactorSku), CostoUnitario: costo})
		}
	}
	for _, suc := range orden {
		aj := ajustes[suc]
		if err := s.d.Inventario.CrearAjuste(ctx, *aj); err != nil {
			return err
		}
		if err := s.d.Inventario.AplicarAjuste(ctx, aj.ID, a.UsuarioID); err != nil {
			return err
		}
	}
	for _, m := range minimos {
		valor := m.valor
		if _, err := s.d.Inventario.ConfigurarStock(ctx, p.EmpresaID, m.sucursal, m.sku, &valor, nil, nil); err != nil {
			return err
		}
	}
	return nil
}

// sucursalesPermitidas devuelve las sucursales asignadas al usuario, o nil
// cuando no hay repositorio de empleados configurado.
func (s *Servicio) sucursalesPermitidas(ctx context.Context, a shared.Actor) (map[shared.ID]bool, error) {
	if s.d.Empleados == nil {
		return nil, nil
	}
	emp, err := s.d.Empleados.PorUsuarioYEmpresa(ctx, a.UsuarioID, a.EmpresaID)
	if err != nil {
		return nil, err
	}
	res := make(map[shared.ID]bool, len(emp.Sucursales))
	for _, id := range emp.Sucursales {
		res[id] = true
	}
	return res, nil
}

// ---------------------------------------------------------------- Utilidades

func asignar[T any](dst *T, src *T) {
	if src != nil {
		*dst = *src
	}
}

func campo(c, m string) shared.ErrorCampo { return shared.ErrorCampo{Campo: c, Mensaje: m} }

func requerido(c string) error {
	return shared.Validacion("Falta un campo obligatorio", campo(c, "obligatorio"))
}

func referencia(err error, c string) error {
	if shared.Como(err).Tipo == shared.TipoNoEncontrado {
		return shared.Validacion("Referencia inexistente", campo(c, "no pertenece a la empresa"))
	}
	return err
}
