package handlers

import (
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"

	app "culturafit/backend/internal/application/inventario"
	domain "culturafit/backend/internal/domain/inventario"
	"culturafit/backend/internal/domain/shared"
	"culturafit/backend/internal/presentation/http/openapi"
	"culturafit/backend/internal/presentation/http/respuesta"
)

type Inventario struct {
	Svc *app.Servicio
}

// ---------------------------------------------------------------- Stock y consultas

func (h Inventario) Stock(c *gin.Context) {
	f := domain.FiltroStock{Texto: c.Query("q"), CategoriaID: queryID(c, "categoria_id"),
		Limite: queryEntero(c, "limit", 50), Cursor: c.Query("cursor")}
	if e := queryTexto(c, "estado_stock"); e != nil {
		estado := domain.EstadoStock(*e)
		f.Estado = &estado
	}
	p, verCostos, err := h.Svc.Stock(c.Request.Context(), f)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaStock{NextCursor: siguiente(p.Siguiente),
		Data: mapear(p.Items, func(s domain.StockVariante) openapi.StockVariante {
			r := openapi.StockVariante{VarianteId: s.VarianteID, ProductoId: s.ProductoID, Producto: s.Producto,
				Variante: opcional(s.Variante), SkuId: s.SkuID, Sku: opcional(s.Sku), Disponible: cantidad(s.Disponible),
				CantidadBase: decimalTxt(s.CantidadBase), StockMinimo: cantidad(s.StockMinimo), EstadoStock: openapi.EstadoStock(s.Estado)}
			if verCostos {
				r.CostoPromedio = decimalP(s.CostoPromedio)
			}
			return r
		})})
}

func mapStockPorSucursal(xs []domain.StockSucursal, verCostos bool) []openapi.StockPorSucursalItem {
	out := make([]openapi.StockPorSucursalItem, len(xs))
	for i, s := range xs {
		item := openapi.StockPorSucursalItem{
			SucursalId:  s.SucursalID,
			Sucursal:    s.Sucursal,
			Disponible:  decimalTxt(s.Disponible),
			StockMinimo: cantidad(s.StockMinimo),
			EstadoStock: openapi.EstadoStock(s.Estado),
			Ubicacion:   opcional(s.Ubicacion),
			PrecioVenta: dineroP(s.PrecioVenta),
		}
		if verCostos {
			item.CostoPromedio = decimalP(s.CostoPromedio)
		}
		out[i] = item
	}
	return out
}

func (h Inventario) StockGlobal(c *gin.Context) {
	f := domain.FiltroStockGlobal{
		Texto:       c.Query("q"),
		CategoriaID: queryID(c, "categoria_id"),
		MarcaID:     queryID(c, "marca_id"),
		Limite:      queryEntero(c, "limit", 50),
		Cursor:      c.Query("cursor"),
	}
	if e := queryTexto(c, "estado_stock"); e != nil {
		estado := domain.EstadoStock(*e)
		f.Estado = &estado
	}
	if b := queryBool(c, "solo_con_stock"); b != nil {
		f.SoloConStock = *b
	}
	p, verCostos, err := h.Svc.StockGlobal(c.Request.Context(), f)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaStockGlobal{
		NextCursor: siguiente(p.Siguiente),
		Data: mapear(p.Items, func(it domain.StockGlobalItem) openapi.StockGlobalItem {
			r := openapi.StockGlobalItem{
				VarianteId:       it.VarianteID,
				ProductoId:       it.ProductoID,
				SkuId:            it.SkuID,
				Sku:              opcional(it.Sku),
				Producto:         it.Producto,
				Variante:         opcional(it.Variante),
				Categoria:        opcional(it.Categoria),
				Marca:            opcional(it.Marca),
				Codigo:           opcional(it.Codigo),
				CodigosBarra:     &it.CodigosBarra,
				Linea:            &it.Linea,
				Tipo:             &it.Tipo,
				PrecioVenta:      dineroP(&it.PrecioVenta),
				ImagenUrl:        opcional(it.ImagenURL),
				UnidadMedida:     it.UnidadMedida,
				TotalDisponible:  decimalTxt(it.TotalDisponible),
				StockMinimoTotal: cantidad(it.StockMinimoTotal),
				EstadoGlobal:     openapi.EstadoStock(it.EstadoGlobal),
				PorSucursal:      mapStockPorSucursal(it.PorSucursal, verCostos),
			}
			if verCostos {
				r.ValorTotal = dineroP(it.ValorTotal)
			}
			return r
		}),
	})
}

func (h Inventario) StockProductoSucursales(c *gin.Context) {
	id, ok := paramID(c, "id")
	if !ok {
		return
	}
	res, verCostos, err := h.Svc.StockProductoSucursales(c.Request.Context(), id)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.StockProductoSucursales{
		ProductoId: res.ProductoID,
		Producto:   res.Producto,
		ImagenUrl:  opcional(res.ImagenURL),
		Variantes: mapear(res.Variantes, func(v domain.StockVarianteSucursales) openapi.StockVarianteSucursales {
			return openapi.StockVarianteSucursales{
				VarianteId:      v.VarianteID,
				Variante:        opcional(v.Variante),
				SkuId:           v.SkuID,
				Sku:             opcional(v.Sku),
				TotalDisponible: decimalTxt(v.TotalDisponible),
				EstadoGlobal:    openapi.EstadoStock(v.EstadoGlobal),
				PorSucursal:     mapStockPorSucursal(v.PorSucursal, verCostos),
			}
		}),
	})
}

func (h Inventario) ConfigurarStock(c *gin.Context) {
	sku, ok := paramID(c, "sku_id")
	var req openapi.StockConfig
	if !ok || !leer(c, &req) {
		return
	}
	k := &conv{}
	minimo, maximo := k.decP("stock_minimo", req.StockMinimo), k.decP("stock_maximo", req.StockMaximo)
	if k.fallo(c) {
		return
	}
	r, err := h.Svc.ConfigurarStock(c.Request.Context(), sku, minimo, maximo, req.Ubicacion)
	responder(c, http.StatusOK, r, err, func(x domain.StockConfig) openapi.StockConfig {
		return openapi.StockConfig{StockMinimo: cantidadP(&x.StockMinimo), StockMaximo: cantidadP(x.StockMaximo), Ubicacion: opcional(x.Ubicacion)}
	})
}

func (h Inventario) Kardex(c *gin.Context) {
	sku := queryID(c, "sku_id")
	if sku == nil {
		respuesta.Error(c, shared.Validacion("sku_id es obligatorio", shared.ErrorCampo{Campo: "query.sku_id", Mensaje: "obligatorio"}))
		return
	}
	p, err := h.Svc.Kardex(c.Request.Context(), domain.FiltroKardex{SkuID: *sku, Desde: queryFecha(c, "desde"),
		Hasta: queryFecha(c, "hasta"), Limite: queryEntero(c, "limit", 50), Cursor: c.Query("cursor")})
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaKardex{NextCursor: siguiente(p.Siguiente),
		Data: mapear(p.Items, func(m domain.MovimientoKardex) openapi.MovimientoKardex {
			r := openapi.MovimientoKardex{Id: m.ID, Secuencia: itoa64(m.Secuencia), Fecha: m.Fecha,
				Tipo: openapi.MovimientoKardexTipo(m.Tipo), Lote: opcional(m.Lote), FechaVencimiento: fechaOutP(m.FechaVencimiento),
				Entrada: cantidadP(m.Entrada), Salida: cantidadP(m.Salida), CostoUnitario: decimalP(m.CostoUnitario),
				CostoTotal: decimalP(m.CostoTotal), SaldoCantidad: decimalTxt(m.SaldoCantidad),
				SaldoCostoPromedio: decimalP(m.SaldoCostoPromedio), SaldoValorizado: decimalP(m.SaldoValorizado),
				Documento: opcional(m.Documento), Usuario: opcional(m.Usuario), Observacion: opcional(m.Observacion)}
			if m.DocumentoTipo != "" {
				t := openapi.MovimientoKardexDocumentoTipo(m.DocumentoTipo)
				r.DocumentoTipo = &t
			}
			return r
		})})
}

func (h Inventario) LotesPorVencer(c *gin.Context) {
	var dias *int
	if _, ok := c.GetQuery("dias"); ok {
		n := queryEntero(c, "dias", 0)
		dias = &n
	}
	ls, err := h.Svc.LotesPorVencer(c.Request.Context(), dias)
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(ls, func(l domain.LotePorVencer) openapi.LotePorVencer {
		return openapi.LotePorVencer{LoteId: l.LoteID, Lote: l.Lote, FechaVencimiento: fechaOut(l.FechaVencimiento),
			DiasRestantes: l.DiasRestantes, SkuId: l.SkuID, Sku: l.Sku, Nombre: l.Nombre, Cantidad: decimalTxt(l.Cantidad),
			Estado: openapi.LotePorVencerEstado(l.Estado)}
	})})
}

func (h Inventario) Reposicion(c *gin.Context) {
	rs, err := h.Svc.Reposicion(c.Request.Context())
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": mapear(rs, aReposicion)})
}

func aReposicion(r domain.Reposicion) openapi.Reposicion {
	return openapi.Reposicion{SkuId: r.SkuID, Sku: r.Sku, Nombre: r.Nombre, UnidadBase: opcional(r.UnidadBase),
		Cantidad: decimalTxt(r.Cantidad), StockMinimo: cantidad(r.StockMinimo), StockMaximo: cantidadP(r.StockMaximo),
		CantidadSugerida: decimalTxt(r.CantidadSugerida)}
}

// ---------------------------------------------------------------- Ajustes

func (h Inventario) Ajustes(c *gin.Context) {
	p, err := h.Svc.Ajustes(c.Request.Context(), domain.FiltroDocumentos{Desde: queryFecha(c, "desde"), Hasta: queryFecha(c, "hasta"),
		Limite: queryEntero(c, "limit", 50), Cursor: c.Query("cursor")})
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaAjustes{Data: mapear(p.Items, aAjuste), NextCursor: siguiente(p.Siguiente)})
}

func (h Inventario) CrearAjuste(c *gin.Context) {
	var req openapi.AjusteCrear
	if !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := app.AjusteCmd{ID: req.Id, Tipo: domain.TipoAjuste(req.Tipo), Motivo: texto(req.Motivo), Aplicar: req.Aplicar == nil || *req.Aplicar}
	for _, d := range req.Detalles {
		dc := app.DetalleAjusteCmd{SkuID: d.SkuId, LoteID: d.LoteId, CantidadFisica: k.decP("detalles.cantidad_fisica", d.CantidadFisica),
			Diferencia: k.decP("detalles.diferencia", d.Diferencia), CostoUnitario: k.decP("detalles.costo_unitario", d.CostoUnitario),
			Observacion: texto(d.Observacion)}
		if d.Lote != nil {
			dc.Lote = &app.LoteCmd{Codigo: d.Lote.Codigo, Vencimiento: fechaP(d.Lote.FechaVencimiento), Fabricacion: fechaP(d.Lote.FechaFabricacion)}
		}
		cmd.Detalles = append(cmd.Detalles, dc)
	}
	if k.fallo(c) {
		return
	}
	a, existente, err := h.Svc.CrearAjuste(c.Request.Context(), cmd)
	responder(c, estadoCreacion(existente), a, err, aAjuste)
}

func (h Inventario) Ajuste(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		a, err := h.Svc.Ajuste(c.Request.Context(), id)
		responder(c, http.StatusOK, a, err, aAjuste)
	}
}

func (h Inventario) AplicarAjuste(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		a, err := h.Svc.AplicarAjuste(c.Request.Context(), id)
		responder(c, http.StatusOK, a, err, aAjuste)
	}
}

func aAjuste(a domain.Ajuste) openapi.Ajuste {
	return openapi.Ajuste{Id: a.ID, Numero: int(a.Numero), Tipo: openapi.TipoAjuste(a.Tipo), Estado: openapi.AjusteEstado(a.Estado),
		Motivo: opcional(a.Motivo), SucursalId: a.SucursalID, Usuario: opcional(a.Usuario), AplicadoEn: a.AplicadoEn,
		CreatedAt: a.CreatedAt, Detalles: mapear(a.Detalles, func(d domain.DetalleAjuste) openapi.AjusteDetalle {
			return openapi.AjusteDetalle{Id: d.ID, SkuId: d.SkuID, Sku: d.Sku, Lote: opcional(d.Lote),
				CantidadSistema: decimalP(d.CantidadSistema), CantidadFisica: decimalP(d.CantidadFisica),
				Diferencia: decimalTxt(d.Diferencia), CostoUnitario: decimalP(d.CostoUnitario), Observacion: opcional(d.Observacion)}
		})}
}

// ---------------------------------------------------------------- Transferencias

func (h Inventario) Transferencias(c *gin.Context) {
	p, err := h.Svc.Transferencias(c.Request.Context(), domain.FiltroDocumentos{Direccion: c.Query("direccion"),
		Estado: c.Query("estado"), Limite: queryEntero(c, "limit", 50), Cursor: c.Query("cursor")})
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaTransferencias{Data: mapear(p.Items, aTransferencia), NextCursor: siguiente(p.Siguiente)})
}

func (h Inventario) CrearTransferencia(c *gin.Context) {
	var req openapi.TransferenciaCrear
	if !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := app.TransferenciaCmd{ID: req.Id, SucursalDestinoID: req.SucursalDestinoId, Observaciones: texto(req.Observaciones),
		Despachar: req.Despachar != nil && *req.Despachar}
	for _, d := range req.Detalles {
		cmd.Detalles = append(cmd.Detalles, app.DetalleTransferenciaCmd{SkuID: d.SkuId, LoteID: d.LoteId,
			Cantidad: k.dec("detalles.cantidad", d.Cantidad)})
	}
	if k.fallo(c) {
		return
	}
	t, existente, err := h.Svc.CrearTransferencia(c.Request.Context(), cmd)
	responder(c, estadoCreacion(existente), t, err, aTransferencia)
}

func (h Inventario) Transferencia(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		t, err := h.Svc.Transferencia(c.Request.Context(), id)
		responder(c, http.StatusOK, t, err, aTransferencia)
	}
}

func (h Inventario) DespacharTransferencia(c *gin.Context) {
	if id, ok := paramID(c, "id"); ok {
		t, err := h.Svc.DespacharTransferencia(c.Request.Context(), id)
		responder(c, http.StatusOK, t, err, aTransferencia)
	}
}

func (h Inventario) RecibirTransferencia(c *gin.Context) {
	id, ok := paramID(c, "id")
	if !ok {
		return
	}
	var req openapi.TransferenciaRecibir
	if c.Request.ContentLength > 0 && !leer(c, &req) {
		return
	}
	var recibidos map[shared.ID]shared.Decimal
	k := &conv{}
	if req.Recibidos != nil {
		recibidos = map[shared.ID]shared.Decimal{}
		for _, r := range *req.Recibidos {
			recibidos[r.DetalleId] = k.dec("recibidos.cantidad_recibida", r.CantidadRecibida)
		}
	}
	if k.fallo(c) {
		return
	}
	t, err := h.Svc.RecibirTransferencia(c.Request.Context(), id, recibidos)
	responder(c, http.StatusOK, t, err, aTransferencia)
}

func aTransferencia(t domain.Transferencia) openapi.Transferencia {
	return openapi.Transferencia{Id: t.ID, Numero: int(t.Numero),
		SucursalOrigen:  openapi.Referencia{Id: t.SucursalOrigenID, Nombre: t.SucursalOrigen},
		SucursalDestino: openapi.Referencia{Id: t.SucursalDestinoID, Nombre: t.SucursalDestino},
		Estado:          openapi.EstadoTransferencia(t.Estado), CreadoPor: opcional(t.CreadoPor), EnviadoEn: t.EnviadoEn,
		RecibidoEn: t.RecibidoEn, Observaciones: opcional(t.Observaciones), CreatedAt: t.CreatedAt,
		Detalles: mapear(t.Detalles, func(d domain.DetalleTransferencia) openapi.TransferenciaDetalle {
			return openapi.TransferenciaDetalle{Id: d.ID, SkuId: d.SkuID, Sku: d.Sku, Nombre: d.Nombre, Lote: opcional(d.Lote),
				CantidadEnviada: decimalTxt(d.CantidadEnviada), CantidadRecibida: decimalP(d.CantidadRecibida),
				CostoUnitario: decimalP(d.CostoUnitario)}
		})}
}

// ---------------------------------------------------------------- Utilidades

func estadoCreacion(existente bool) int {
	if existente {
		return http.StatusOK
	}
	return http.StatusCreated
}

func itoa64(n int64) string { return strconv.FormatInt(n, 10) }

// ---------------------------------------------------------------- Producciones

func (h Inventario) Producciones(c *gin.Context) {
	p, err := h.Svc.Producciones(c.Request.Context(), domain.FiltroDocumentos{Desde: queryFecha(c, "desde"),
		Hasta: queryFecha(c, "hasta"), Limite: queryEntero(c, "limit", 50), Cursor: c.Query("cursor")})
	if err != nil {
		respuesta.Error(c, err)
		return
	}
	c.JSON(http.StatusOK, openapi.PaginaProducciones{Data: mapear(p.Items, aProduccion), NextCursor: siguiente(p.Siguiente)})
}

func (h Inventario) RegistrarProduccion(c *gin.Context) {
	var req openapi.ProduccionCrear
	if !leer(c, &req) {
		return
	}
	k := &conv{}
	cmd := app.ProduccionCmd{ID: req.Id, VarianteID: req.VarianteId, Cantidad: k.dec("cantidad", req.Cantidad),
		Observacion: texto(req.Observacion)}
	if k.fallo(c) {
		return
	}
	p, existente, err := h.Svc.RegistrarProduccion(c.Request.Context(), cmd)
	responder(c, estadoCreacion(existente), p, err, aProduccion)
}

func aProduccion(p domain.Produccion) openapi.Produccion {
	r := openapi.Produccion{Id: p.ID, VarianteId: p.VarianteID, Producto: p.Producto, Cantidad: cantidad(p.Cantidad),
		Observacion: opcional(p.Observacion), Usuario: p.Usuario, Fecha: p.Fecha}
	if p.ConCostos {
		r.CostoTotal, r.CostoUnitario = decimalP(&p.CostoTotal), decimalP(&p.CostoUnitario)
	}
	return r
}
