// Package catalogo modela categorías, marcas, atributos, SKUs físicos,
// proveedores y productos con sus variantes vendibles.
package catalogo

import (
	"context"
	"regexp"
	"strings"
	"time"

	"github.com/shopspring/decimal"

	"culturafit/backend/internal/domain/shared"
)

type TipoProducto string

const (
	TipoBien     TipoProducto = "BIEN"
	TipoServicio TipoProducto = "SERVICIO"
	TipoCombo    TipoProducto = "COMBO"
)

// ---------------------------------------------------------------- Maestros

type Categoria struct {
	ID             shared.ID
	EmpresaID      shared.ID
	Nombre         string
	Descripcion    string
	Color          string
	Icono          string
	Favorito       bool
	Orden          int
	Activo         bool
	TotalProductos int
}

type Marca struct {
	ID          shared.ID
	EmpresaID   shared.ID
	Nombre      string
	Descripcion string
	LogoURL     string
	Activo      bool
}

type AtributoValor struct {
	ID    shared.ID
	Valor string
	Color string
	Orden int
}

type Atributo struct {
	ID        shared.ID
	EmpresaID shared.ID
	Nombre    string
	Orden     int
	Activo    bool
	Valores   []AtributoValor
}

// Sku es la unidad física de inventario: el stock y el Kardex viven aquí.
type Sku struct {
	ID                  shared.ID
	EmpresaID           shared.ID
	Codigo              string
	Nombre              string
	UnidadBase          string
	EsCompartido        bool
	ControlaLotes       bool
	Activo              bool
	VariantesVinculadas int
}

type Proveedor struct {
	ID              shared.ID
	EmpresaID       shared.ID
	TipoDocumento   string
	NumeroDocumento string
	RazonSocial     string
	NombreComercial string
	Contacto        string
	Email           string
	Telefono        string
	Direccion       string
	Ubigeo          string
	Activo          bool
}

var noPermitidoSku = regexp.MustCompile(`[^A-Z0-9._-]+`)

// NormalizarCodigoSku convierte un texto libre al formato de código SKU
// (mayúsculas, sin espacios ni tildes): "Whey Choc 5lb" -> "WHEY-CHOC-5LB".
func NormalizarCodigoSku(s string) string {
	s = strings.ToUpper(strings.TrimSpace(s))
	s = strings.NewReplacer("Á", "A", "É", "E", "Í", "I", "Ó", "O", "Ú", "U", "Ñ", "N", "Ü", "U").Replace(s)
	s = noPermitidoSku.ReplaceAllString(s, "-")
	s = strings.Trim(s, "-._")
	if len(s) > 40 {
		s = strings.TrimRight(s[:40], "-._")
	}
	return s
}

// ---------------------------------------------------------------- Productos

type ValorAsignado struct {
	AtributoID shared.ID
	Atributo   string
	ValorID    shared.ID
	Valor      string
}

type ComponenteCombo struct {
	VarianteID  shared.ID
	Descripcion string
	Cantidad    shared.Decimal
}

type PrecioSucursal struct {
	SucursalID shared.ID
	Precio     shared.Decimal
}

type StockResumen struct {
	Disponible shared.Decimal
	Estado     string
}

type Variante struct {
	ID               shared.ID
	ProductoID       shared.ID
	SkuID            *shared.ID
	FactorSku        shared.Decimal
	Codigo           string
	Nombre           string
	PrecioVenta      shared.Decimal
	PrecioMinimo     *shared.Decimal
	CostoReferencial shared.Decimal
	CodigosBarra     []string
	Atributos        []ValorAsignado
	Componentes      []ComponenteCombo
	PreciosSucursal  []PrecioSucursal
	EsPrincipal      bool
	Activo           bool

	// Solo lectura, para la sucursal activa
	PrecioEnSucursal *shared.Decimal
	Stock            *StockResumen
}

type Imagen struct {
	ID         shared.ID
	ProductoID shared.ID
	VarianteID *shared.ID
	Origen     string
	URL        string
	R2Key      string
	Orden      int
}

type Producto struct {
	ID              shared.ID
	EmpresaID       shared.ID
	Tipo            TipoProducto
	Nombre          string
	NombreCorto     string
	Descripcion     string
	CategoriaID     *shared.ID
	CategoriaNombre string
	MarcaID         *shared.ID
	MarcaNombre     string
	UnidadMedida    string
	AfectacionIGV   string
	AplicaICBPER    bool
	TieneVariantes  bool
	Activo          bool
	Variantes       []Variante
	Imagenes        []Imagen
	CreatedAt       time.Time
	UpdatedAt       time.Time
}

func (p Producto) Variante(id shared.ID) (int, bool) {
	for i, v := range p.Variantes {
		if v.ID == id {
			return i, true
		}
	}
	return -1, false
}

// Normalizar aplica valores por defecto y valida las reglas del producto
// completo (todas sus variantes vigentes).
func (p *Producto) Normalizar() error {
	if p.Tipo == "" {
		p.Tipo = TipoBien
	}
	if p.UnidadMedida == "" {
		p.UnidadMedida = "NIU"
		if p.Tipo == TipoServicio {
			p.UnidadMedida = "ZZ"
		}
	}
	if p.AfectacionIGV == "" {
		p.AfectacionIGV = "10"
	}
	if len(p.Variantes) == 0 {
		return shared.Validacion("El producto necesita al menos una variante", campo("variantes", "vacío"))
	}

	var errs []shared.ErrorCampo
	codigos, barras := map[string]bool{}, map[string]bool{}
	principales, conAtributos := 0, false
	for i := range p.Variantes {
		v := &p.Variantes[i]
		pref := "variantes[" + itoa(i) + "]."
		if v.FactorSku.IsZero() {
			v.FactorSku = decimal.NewFromInt(1)
		}
		if !v.FactorSku.IsPositive() {
			errs = append(errs, campo(pref+"factor_sku", "debe ser mayor que cero"))
		}
		if v.PrecioVenta.IsNegative() {
			errs = append(errs, campo(pref+"precio_venta", "no puede ser negativo"))
		}
		if v.PrecioMinimo != nil && v.PrecioMinimo.GreaterThan(v.PrecioVenta) {
			errs = append(errs, campo(pref+"precio_minimo", "no puede superar al precio de venta"))
		}
		switch p.Tipo {
		case TipoServicio, TipoCombo:
			if v.SkuID != nil {
				errs = append(errs, campo(pref+"sku_id", "un "+strings.ToLower(string(p.Tipo))+" no controla stock propio"))
			}
		}
		if p.Tipo == TipoCombo && len(v.Componentes) == 0 {
			errs = append(errs, campo(pref+"componentes", "un combo necesita componentes"))
		}
		if p.Tipo != TipoCombo && len(v.Componentes) > 0 {
			errs = append(errs, campo(pref+"componentes", "solo los combos tienen componentes"))
		}
		for _, c := range v.Componentes {
			if c.VarianteID == v.ID {
				errs = append(errs, campo(pref+"componentes", "un combo no puede contenerse a sí mismo"))
			}
			if !c.Cantidad.IsPositive() {
				errs = append(errs, campo(pref+"componentes", "cantidad debe ser mayor que cero"))
			}
		}
		if v.Codigo != "" {
			k := strings.ToUpper(v.Codigo)
			if codigos[k] {
				errs = append(errs, campo(pref+"codigo", "repetido en el producto"))
			}
			codigos[k] = true
		}
		for _, b := range v.CodigosBarra {
			if barras[b] {
				errs = append(errs, campo(pref+"codigos_barra", "código "+b+" repetido en el producto"))
			}
			barras[b] = true
		}
		atributos := map[shared.ID]bool{}
		for _, a := range v.Atributos {
			if atributos[a.AtributoID] {
				errs = append(errs, campo(pref+"atributo_valor_ids", "dos valores del mismo atributo ("+a.Atributo+")"))
			}
			atributos[a.AtributoID] = true
		}
		conAtributos = conAtributos || len(v.Atributos) > 0
		if v.EsPrincipal {
			principales++
		}
	}
	if principales > 1 {
		errs = append(errs, campo("variantes", "solo una variante puede ser la principal"))
	}
	if len(errs) > 0 {
		return shared.Validacion("El producto no es válido", errs...)
	}
	if principales == 0 {
		p.Variantes[0].EsPrincipal = true
	}
	p.TieneVariantes = len(p.Variantes) > 1 || conAtributos
	return nil
}

// Margen sobre el precio sin IGV: (valor de venta − costo) / valor de venta.
func Margen(precioConIGV, costo, igvPorcentaje shared.Decimal, gravado bool) *shared.Decimal {
	valor := precioConIGV
	if gravado {
		valor = precioConIGV.Div(decimal.NewFromInt(1).Add(igvPorcentaje.Div(decimal.NewFromInt(100))))
	}
	if !valor.IsPositive() {
		return nil
	}
	m := valor.Sub(costo).Div(valor).Mul(decimal.NewFromInt(100)).Round(2)
	return &m
}

func campo(c, m string) shared.ErrorCampo { return shared.ErrorCampo{Campo: c, Mensaje: m} }

func itoa(i int) string { return decimal.NewFromInt(int64(i)).String() }

// ---------------------------------------------------------------- Puertos

type FiltroProductos struct {
	EmpresaID   shared.ID
	SucursalID  *shared.ID
	Texto       string
	CategoriaID *shared.ID
	MarcaID     *shared.ID
	Tipo        *TipoProducto
	EstadoStock *string
	Activo      *bool
	Limite      int
	Cursor      string
}

type Kpis struct {
	Total, Activos, Inactivos, SinStock, StockBajo int
}

type Repositorio interface {
	Categorias(ctx context.Context, empresaID shared.ID, activo *bool) ([]Categoria, error)
	CategoriaPorID(ctx context.Context, empresaID, id shared.ID) (Categoria, error)
	GuardarCategoria(ctx context.Context, c Categoria, nueva bool) error
	EliminarCategoria(ctx context.Context, empresaID, id shared.ID) error

	Marcas(ctx context.Context, empresaID shared.ID, activo *bool) ([]Marca, error)
	MarcaPorID(ctx context.Context, empresaID, id shared.ID) (Marca, error)
	GuardarMarca(ctx context.Context, m Marca, nueva bool) error
	EliminarMarca(ctx context.Context, empresaID, id shared.ID) error

	Atributos(ctx context.Context, empresaID shared.ID) ([]Atributo, error)
	AtributoPorID(ctx context.Context, empresaID, id shared.ID) (Atributo, error)
	GuardarAtributo(ctx context.Context, a Atributo, nuevo bool, eliminarValores []shared.ID) error
	EliminarAtributo(ctx context.Context, empresaID, id shared.ID) error
	ValoresPorID(ctx context.Context, empresaID shared.ID, ids []shared.ID) ([]ValorAsignado, error)

	Skus(ctx context.Context, empresaID shared.ID, texto string, compartidos *bool, limite int, cursor string) ([]Sku, string, error)
	SkuPorID(ctx context.Context, empresaID, id shared.ID) (Sku, error)
	GuardarSku(ctx context.Context, s Sku, nuevo bool) error

	Proveedores(ctx context.Context, empresaID shared.ID, texto string, activo *bool, limite int, cursor string) ([]Proveedor, string, error)
	ProveedorPorID(ctx context.Context, empresaID, id shared.ID) (Proveedor, error)
	GuardarProveedor(ctx context.Context, p Proveedor, nuevo bool) error
}

type ProductoRepositorio interface {
	Buscar(ctx context.Context, f FiltroProductos) ([]Producto, string, error)
	PorID(ctx context.Context, empresaID, id shared.ID, sucursalID *shared.ID) (Producto, error)
	IDPorCodigo(ctx context.Context, empresaID shared.ID, codigo string) (productoID, varianteID shared.ID, err error)
	// Guardar inserta o actualiza el producto y sus variantes vigentes (con hijos)
	// y da de baja lógica las variantes indicadas.
	Guardar(ctx context.Context, p Producto, nuevo bool, eliminarVariantes []shared.ID) error
	Eliminar(ctx context.Context, empresaID, id shared.ID) error
	AgregarImagen(ctx context.Context, empresaID shared.ID, img Imagen) error
	EliminarImagen(ctx context.Context, empresaID, productoID, imagenID shared.ID) error
	Kpis(ctx context.Context, empresaID, sucursalID shared.ID) (Kpis, error)
	// Descripciones devuelve "Producto Variante" de variantes vigentes de la empresa.
	Descripciones(ctx context.Context, empresaID shared.ID, ids []shared.ID) (map[shared.ID]DescripcionVariante, error)
	TieneMovimientos(ctx context.Context, varianteID shared.ID) (bool, error)
}

type DescripcionVariante struct {
	Descripcion string
	Tipo        TipoProducto
	SkuID       *shared.ID
	FactorSku   shared.Decimal
}
