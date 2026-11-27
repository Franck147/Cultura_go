"use client";

import { useState } from "react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { ImagePlus, Link2, Plus, Trash2 } from "lucide-react";
import { api, ok, subirArchivo } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad } from "@/lib/formato";
import { avisar } from "@/lib/avisos";
import { BuscadorProducto } from "@/components/buscador-producto";
import { Campo, FormularioAccion, Modal, aCantidad, aDinero, campo } from "@/components/formulario";
import { Boton, ImagenSegura } from "@/components/ui";

type Producto = components["schemas"]["Producto"];
type ProductoCrear = components["schemas"]["ProductoCrear"];
type VarianteInput = components["schemas"]["VarianteInput"];
type Imagen = components["schemas"]["Imagen"];

const INVALIDAR = ["dashboard", "productos", "productos-kpis", "stock", "reposicion", "lotes-por-vencer", "pos-productos"];
const UNIDADES = ["UND", "KG", "G", "LB", "L", "ML", "SRV", "PAQ"];

function useMaestros() {
  const categorias = useQuery({ queryKey: ["categorias"], queryFn: () => ok(api.GET("/categorias", { params: { query: { activo: true } } })) });
  const marcas = useQuery({ queryKey: ["marcas"], queryFn: () => ok(api.GET("/marcas", { params: { query: { activo: true } } })) });
  const atributos = useQuery({ queryKey: ["atributos"], queryFn: () => ok(api.GET("/atributos")) });
  const skus = useQuery({ queryKey: ["skus"], queryFn: () => ok(api.GET("/skus", { params: { query: { limit: 100 } } })) });
  return {
    categorias: categorias.data?.data ?? [],
    marcas: marcas.data?.data ?? [],
    atributos: atributos.data?.data ?? [],
    skus: skus.data?.data ?? [],
  };
}

function SelectorMaestro({ etiqueta, valor, onCambio, opciones }: { etiqueta: string; valor: string; onCambio: (v: string) => void; opciones: { id: string; nombre: string }[] }) {
  return (
    <Campo etiqueta={etiqueta}>
      <select value={valor} onChange={(e) => onCambio(e.target.value)} className={campo}>
        <option value="">— Sin {etiqueta.toLowerCase()} —</option>
        {opciones.map((o) => <option key={o.id} value={o.id}>{o.nombre}</option>)}
      </select>
    </Campo>
  );
}

export function NuevoProducto({ onCerrar }: { onCerrar: () => void }) {
  const { id: sucursalId } = useSucursal();
  const { categorias, marcas } = useMaestros();
  const [f, setF] = useState({
    nombre: "", nombreCorto: "", descripcion: "", tipo: "BIEN" as "BIEN" | "SERVICIO" | "COMBO",
    unidad: "UND", categoria: "", marca: "",
    codigo: "", barras: "", precio: "", costo: "", lotes: false,
    stock: "", costoStock: "", lote: "", vence: "",
  });
  const [componentes, setComponentes] = useState<{ varianteId: string; nombre: string; cantidad: string }[]>([]);

  const set = (k: keyof typeof f) => (e: React.ChangeEvent<HTMLInputElement | HTMLSelectElement | HTMLTextAreaElement>) =>
    setF({ ...f, [k]: e.target.type === "checkbox" ? (e.target as HTMLInputElement).checked : e.target.value });

  const accion = useAccion(() => {
    const variante: ProductoCrear["variantes"][number] = {
      precio_venta: aDinero(f.precio),
      codigo: f.codigo.trim() || undefined,
      costo_referencial: f.costo ? f.costo.replace(",", ".") : undefined,
      codigos_barra: f.barras.trim() ? [f.barras.trim()] : undefined,
      es_principal: true,
    };
    if (f.tipo === "BIEN") {
      variante.controla_lotes = f.lotes;
      if (Number(f.stock) > 0) {
        variante.inventario_inicial = [{
          sucursal_id: sucursalId,
          cantidad: aCantidad(f.stock),
          costo_unitario: (f.costoStock || f.costo || "0").replace(",", "."),
          lote: f.lotes && f.lote ? { codigo: f.lote, fecha_vencimiento: f.vence || undefined } : undefined,
        }];
      }
    }
    if (f.tipo === "COMBO") {
      variante.componentes = componentes.map((c) => ({ variante_id: c.varianteId, cantidad: aCantidad(c.cantidad || "1") }));
    }
    return ok(api.POST("/productos", {
      body: {
        nombre: f.nombre.trim(),
        nombre_corto: f.nombreCorto.trim() || undefined,
        descripcion: f.descripcion.trim() || undefined,
        tipo: f.tipo,
        unidad_medida: f.tipo === "SERVICIO" ? "SRV" : f.unidad,
        categoria_id: f.categoria || undefined,
        marca_id: f.marca || undefined,
        variantes: [variante],
      },
    }));
  }, { invalidar: INVALIDAR, exito: (p) => `Producto «${p.nombre}» creado`, alTerminar: onCerrar });

  return (
    <Modal titulo="Nuevo producto" descripcion="Las imágenes y variantes adicionales se gestionan al abrir el detalle del producto" onCerrar={onCerrar} ancho="max-w-2xl">
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Crear producto">
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Nombre" className="sm:col-span-2"><input required minLength={2} maxLength={150} value={f.nombre} onChange={set("nombre")} className={campo} placeholder="Ej.: Whey Protein Isolate 2 lb" /></Campo>
          <Campo etiqueta="Nombre corto (ticket POS)"><input maxLength={40} value={f.nombreCorto} onChange={set("nombreCorto")} className={campo} placeholder="Ej.: Whey Iso 2lb" /></Campo>
          <Campo etiqueta="Tipo">
            <select value={f.tipo} onChange={set("tipo")} className={campo}>
              <option value="BIEN">Producto (con stock)</option>
              <option value="COMBO">Combo / pack (descuenta componentes)</option>
              <option value="SERVICIO">Servicio (sin stock)</option>
            </select>
          </Campo>
          <SelectorMaestro etiqueta="Categoría" valor={f.categoria} onCambio={(v) => setF({ ...f, categoria: v })} opciones={categorias} />
          <SelectorMaestro etiqueta="Marca" valor={f.marca} onCambio={(v) => setF({ ...f, marca: v })} opciones={marcas} />
          {f.tipo !== "SERVICIO" && (
            <Campo etiqueta="Unidad de medida">
              <select value={f.unidad} onChange={set("unidad")} className={campo}>
                {UNIDADES.map((u) => <option key={u} value={u}>{u}</option>)}
              </select>
            </Campo>
          )}
          <Campo etiqueta="Descripción (opcional)" className="sm:col-span-2">
            <textarea rows={2} maxLength={2000} value={f.descripcion} onChange={set("descripcion")} className={campo} />
          </Campo>
        </div>

        <fieldset className="grid gap-4 rounded-lg border border-borde p-4 sm:grid-cols-2">
          <legend className="px-1 text-sm font-medium">Precio y códigos</legend>
          <Campo etiqueta="Precio de venta (S/)"><input required inputMode="decimal" value={f.precio} onChange={set("precio")} className={campo} placeholder="0.00" /></Campo>
          <Campo etiqueta="Costo referencial (S/)" ayuda="Para margen y utilidad"><input inputMode="decimal" value={f.costo} onChange={set("costo")} className={campo} /></Campo>
          <Campo etiqueta="Código interno"><input maxLength={40} value={f.codigo} onChange={set("codigo")} className={campo} placeholder="Opcional" /></Campo>
          <Campo etiqueta="Código de barras"><input maxLength={64} value={f.barras} onChange={set("barras")} className={campo} placeholder="Opcional" /></Campo>
        </fieldset>

        {f.tipo === "COMBO" && (
          <fieldset className="space-y-3 rounded-lg border border-borde p-4">
            <legend className="px-1 text-sm font-medium">Componentes del combo</legend>
            <BuscadorProducto
              soloConSku
              placeholder="Buscar producto componente…"
              onElegir={(v) => {
                if (componentes.some((c) => c.varianteId === v.variante_id)) return;
                setComponentes([...componentes, { varianteId: v.variante_id, nombre: `${v.producto}${v.variante ? ` · ${v.variante}` : ""}`, cantidad: "1" }]);
              }}
            />
            {componentes.length === 0 ? (
              <p className="text-xs text-tenue">Agrega al menos un componente que se descontará del inventario al vender este combo.</p>
            ) : (
              <ul className="divide-y divide-borde rounded-lg border border-borde">
                {componentes.map((c, idx) => (
                  <li key={c.varianteId} className="flex items-center justify-between gap-2 px-3 py-2 text-sm">
                    <span className="truncate">{c.nombre}</span>
                    <div className="flex items-center gap-2">
                      <input
                        inputMode="decimal"
                        value={c.cantidad}
                        onChange={(e) => setComponentes(componentes.map((x, i) => (i === idx ? { ...x, cantidad: e.target.value } : x)))}
                        className={`${campo} w-20 py-1 text-right`}
                      />
                      <button type="button" onClick={() => setComponentes(componentes.filter((_, i) => i !== idx))} className="text-red-600">
                        <Trash2 className="size-4" />
                      </button>
                    </div>
                  </li>
                ))}
              </ul>
            )}
          </fieldset>
        )}

        {f.tipo === "BIEN" && (
          <fieldset className="grid gap-4 rounded-lg border border-borde p-4 sm:grid-cols-2">
            <legend className="px-1 text-sm font-medium">Inventario inicial en esta sucursal</legend>
            <label className="flex items-center gap-2 text-sm sm:col-span-2">
              <input type="checkbox" checked={f.lotes} onChange={set("lotes")} className="size-4 accent-marca" /> Controla lotes y vencimiento (suplementos)
            </label>
            <Campo etiqueta="Cantidad"><input inputMode="decimal" value={f.stock} onChange={set("stock")} className={campo} placeholder="0" /></Campo>
            <Campo etiqueta="Costo unitario (S/)" ayuda="Si se omite, usa el costo referencial"><input inputMode="decimal" value={f.costoStock} onChange={set("costoStock")} className={campo} /></Campo>
            {f.lotes && (
              <>
                <Campo etiqueta="Código de lote"><input required={Number(f.stock) > 0} maxLength={40} value={f.lote} onChange={set("lote")} className={campo} /></Campo>
                <Campo etiqueta="Vencimiento"><input type="date" value={f.vence} onChange={set("vence")} className={campo} /></Campo>
              </>
            )}
          </fieldset>
        )}
      </FormularioAccion>
    </Modal>
  );
}

type VarianteForm = {
  id?: string;
  codigo: string;
  nombre: string;
  precio: string;
  precioSucursal: string;
  costo: string;
  barras: string;
  skuId: string;
  factorSku: string;
  valorIds: string[];
  activo: boolean;
  stockTexto?: string;
};

export function EditarProducto({ producto, onCerrar }: { producto: Producto; onCerrar: () => void }) {
  const qc = useQueryClient();
  const { id: sucursalId, sesion } = useSucursal();
  const { categorias, marcas, atributos, skus } = useMaestros();
  const verCostos = tienePermiso(sesion, "productos.ver_costos");
  const puedeEliminar = tienePermiso(sesion, "productos.eliminar");

  const [tab, setTab] = useState<"datos" | "imagenes">("datos");
  const [nombre, setNombre] = useState(producto.nombre);
  const [nombreCorto, setNombreCorto] = useState(producto.nombre_corto ?? "");
  const [descripcion, setDescripcion] = useState(producto.descripcion ?? "");
  const [categoria, setCategoria] = useState(producto.categoria?.id ?? "");
  const [marca, setMarca] = useState(producto.marca?.id ?? "");
  const [activo, setActivo] = useState(producto.activo);
  const [variantes, setVariantes] = useState<VarianteForm[]>(() =>
    producto.variantes.map((v) => ({
      id: v.id,
      codigo: v.codigo ?? "",
      nombre: v.nombre ?? "",
      precio: v.precio_venta,
      precioSucursal: v.precio_sucursal ?? "",
      costo: v.costo_referencial ?? "",
      barras: v.codigos_barra.join(", "),
      skuId: v.sku_id ?? "",
      factorSku: v.factor_sku || "1",
      valorIds: v.atributos.map((a) => a.valor_id),
      activo: v.activo,
      stockTexto: v.stock ? cantidad(v.stock.disponible) : undefined,
    })),
  );
  const [variantesEliminar, setVariantesEliminar] = useState<string[]>([]);
  const [imagenes, setImagenes] = useState<Imagen[]>(producto.imagenes);
  const [urlImg, setUrlImg] = useState("");
  const [subiendo, setSubiendo] = useState(false);
  const [confirmarEliminar, setConfirmarEliminar] = useState(false);

  const guardar = useAccion(
    () =>
      ok(
        api.PATCH("/productos/{id}", {
          params: { path: { id: producto.id } },
          body: {
            nombre: nombre.trim(),
            nombre_corto: nombreCorto.trim() || undefined,
            descripcion: descripcion.trim() || undefined,
            activo,
            categoria_id: categoria || undefined,
            marca_id: marca || undefined,
            variantes_eliminar: variantesEliminar.length > 0 ? variantesEliminar : undefined,
            variantes: variantes.map((v): VarianteInput => ({
              id: v.id,
              codigo: v.codigo.trim() || undefined,
              nombre: v.nombre.trim() || undefined,
              precio_venta: aDinero(v.precio),
              costo_referencial: verCostos && v.costo ? v.costo.replace(",", ".") : undefined,
              codigos_barra: v.barras
                .split(",")
                .map((x) => x.trim())
                .filter(Boolean),
              sku_id: v.skuId || undefined,
              factor_sku: v.factorSku && v.factorSku !== "1" ? v.factorSku.replace(",", ".") : undefined,
              atributo_valor_ids: v.valorIds.length > 0 ? v.valorIds : undefined,
              precios_sucursal: v.precioSucursal.trim() && sucursalId
                ? [{ sucursal_id: sucursalId, precio_venta: aDinero(v.precioSucursal) }]
                : undefined,
              activo: v.activo,
            })),
          },
        }),
      ),
    { invalidar: INVALIDAR, exito: "Producto actualizado", alTerminar: onCerrar },
  );

  const eliminar = useAccion(
    () => ok(api.DELETE("/productos/{id}", { params: { path: { id: producto.id } } })),
    { invalidar: INVALIDAR, exito: `Producto «${producto.nombre}» eliminado`, alTerminar: onCerrar },
  );

  async function subirImagenArchivo(archivo: File) {
    setSubiendo(true);
    try {
      const fd = new FormData();
      fd.append("archivo", archivo);
      fd.append("orden", String(Math.min(5, imagenes.length + 1)));
      const nueva = await subirArchivo<Imagen>(`/productos/${producto.id}/imagenes`, fd);
      setImagenes((prev) => [...prev, nueva]);
      await qc.invalidateQueries({ queryKey: ["productos"] });
      avisar("Imagen optimizada a WebP y guardada");
    } catch (e) {
      avisar(e instanceof Error ? e.message : "No se pudo subir la imagen", "error");
    } finally {
      setSubiendo(false);
    }
  }

  async function agregarImagenUrl() {
    if (!urlImg.trim()) return;
    setSubiendo(true);
    try {
      const nueva = await ok(
        api.POST("/productos/{id}/imagenes", {
          params: { path: { id: producto.id } },
          body: { url: urlImg.trim(), orden: Math.min(5, imagenes.length + 1) },
        }),
      );
      setImagenes((prev) => [...prev, nueva]);
      setUrlImg("");
      await qc.invalidateQueries({ queryKey: ["productos"] });
      avisar("Imagen vinculada");
    } catch (e) {
      avisar(e instanceof Error ? e.message : "No se pudo guardar la URL", "error");
    } finally {
      setSubiendo(false);
    }
  }

  async function quitarImagen(imgId: string) {
    try {
      await ok(api.DELETE("/productos/{id}/imagenes/{imagen_id}", { params: { path: { id: producto.id, imagen_id: imgId } } }));
      setImagenes((prev) => prev.filter((x) => x.id !== imgId));
      await qc.invalidateQueries({ queryKey: ["productos"] });
      avisar("Imagen eliminada");
    } catch (e) {
      avisar(e instanceof Error ? e.message : "No se pudo eliminar", "error");
    }
  }

  if (confirmarEliminar) {
    return (
      <Modal titulo={`Eliminar «${producto.nombre}»`} descripcion="Desaparece del catálogo y del POS. El Kardex y las ventas pasadas se conservan." onCerrar={onCerrar}>
        <FormularioAccion onEnviar={() => eliminar.mutate(undefined)} onCancelar={() => setConfirmarEliminar(false)} enviando={eliminar.isPending} error={eliminar.error} textoEnviar="Eliminar" peligro>
          <p className="text-sm">Si solo quieres dejar de venderlo temporalmente, desactívalo en lugar de eliminarlo.</p>
        </FormularioAccion>
      </Modal>
    );
  }

  return (
    <Modal titulo="Editar producto" descripcion={`${producto.tipo} · ${producto.unidad_medida}`} onCerrar={onCerrar} ancho="max-w-3xl">
      <div className="mb-4 flex gap-2 border-b border-borde pb-2">
        <button type="button" onClick={() => setTab("datos")} className={`rounded-lg px-3 py-1.5 text-sm font-medium ${tab === "datos" ? "bg-marca-suave text-marca" : "text-tenue hover:text-tinta"}`}>
          Datos y variantes ({variantes.length})
        </button>
        <button type="button" onClick={() => setTab("imagenes")} className={`rounded-lg px-3 py-1.5 text-sm font-medium ${tab === "imagenes" ? "bg-marca-suave text-marca" : "text-tenue hover:text-tinta"}`}>
          Imágenes ({imagenes.length}/5)
        </button>
      </div>

      {tab === "imagenes" ? (
        <div className="space-y-4">
          <div className="flex flex-wrap items-center gap-3">
            <label className="inline-flex cursor-pointer items-center gap-2 rounded-lg bg-marca px-3.5 py-2 text-sm font-medium text-white hover:bg-marca-oscuro">
              <ImagePlus className="size-4" /> Subir archivo (WebP ≤500px)
              <input
                type="file"
                accept="image/png,image/jpeg,image/webp"
                disabled={subiendo || imagenes.length >= 5}
                onChange={(e) => {
                  const file = e.target.files?.[0];
                  if (file) void subirImagenArchivo(file);
                  e.target.value = "";
                }}
                className="hidden"
              />
            </label>
            <div className="flex min-w-60 flex-1 gap-2">
              <input
                value={urlImg}
                onChange={(e) => setUrlImg(e.target.value)}
                placeholder="O pegar URL externa https://…"
                className={`${campo} flex-1`}
              />
              <Boton type="button" variante="secundario" disabled={subiendo || !urlImg.trim() || imagenes.length >= 5} onClick={agregarImagenUrl}>
                <Link2 className="size-4" /> Vincular URL
              </Boton>
            </div>
          </div>

          {imagenes.length === 0 ? (
            <p className="rounded-xl border border-dashed border-borde py-8 text-center text-sm text-tenue">
              Este producto aún no tiene imágenes (máximo 5).
            </p>
          ) : (
            <div className="grid grid-cols-2 gap-3 sm:grid-cols-3">
              {imagenes.map((img) => (
                <div key={img.id} className="group relative rounded-xl border border-borde bg-superficie-alt p-2">
                  <ImagenSegura url={img.url} alt={producto.nombre} className="h-32 w-full rounded-lg" />
                  <div className="mt-2 flex items-center justify-between gap-2 text-xs">
                    <span className="truncate font-mono text-tenue">{img.origen}</span>
                    <button type="button" onClick={() => quitarImagen(img.id)} className="rounded p-1 text-red-600 hover:bg-red-50 dark:hover:bg-red-950/40" aria-label="Eliminar imagen">
                      <Trash2 className="size-3.5" />
                    </button>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      ) : (
        <FormularioAccion onEnviar={() => guardar.mutate(undefined)} onCancelar={onCerrar} enviando={guardar.isPending} error={guardar.error} textoEnviar="Guardar cambios">
          <div className="grid gap-4 sm:grid-cols-2">
            <Campo etiqueta="Nombre" className="sm:col-span-2"><input required minLength={2} maxLength={150} value={nombre} onChange={(e) => setNombre(e.target.value)} className={campo} /></Campo>
            <Campo etiqueta="Nombre corto (ticket POS)"><input maxLength={40} value={nombreCorto} onChange={(e) => setNombreCorto(e.target.value)} className={campo} /></Campo>
            <div className="flex items-end pb-2">
              <label className="flex items-center gap-2 text-sm">
                <input type="checkbox" checked={activo} onChange={(e) => setActivo(e.target.checked)} className="size-4 accent-marca" /> Activo en POS
              </label>
            </div>
            <SelectorMaestro etiqueta="Categoría" valor={categoria} onCambio={setCategoria} opciones={categorias} />
            <SelectorMaestro etiqueta="Marca" valor={marca} onCambio={setMarca} opciones={marcas} />
            <Campo etiqueta="Descripción" className="sm:col-span-2">
              <textarea rows={2} maxLength={2000} value={descripcion} onChange={(e) => setDescripcion(e.target.value)} className={campo} />
            </Campo>
          </div>

          <div className="space-y-3">
            <div className="flex items-center justify-between">
              <h3 className="text-sm font-semibold text-tinta">Variantes y presentaciones</h3>
              {producto.tipo !== "COMBO" && (
                <button
                  type="button"
                  onClick={() =>
                    setVariantes([...variantes, { codigo: "", nombre: "", precio: "0.00", precioSucursal: "", costo: "", barras: "", skuId: "", factorSku: "1", valorIds: [], activo: true }])
                  }
                  className="inline-flex items-center gap-1 text-xs font-medium text-marca hover:underline"
                >
                  <Plus className="size-3.5" /> Agregar variante
                </button>
              )}
            </div>

            {variantes.map((v, idx) => (
              <div key={v.id ?? `nueva-${idx}`} className="space-y-3 rounded-xl border border-borde bg-superficie-alt/40 p-3 text-sm">
                <div className="flex items-center justify-between gap-2">
                  <span className="text-xs font-semibold text-tenue">
                    {v.id ? `Variante #${idx + 1}` : "Nueva variante"}
                    {v.stockTexto !== undefined && ` · Stock actual: ${v.stockTexto}`}
                  </span>
                  <div className="flex items-center gap-3">
                    <label className="flex items-center gap-1.5 text-xs">
                      <input type="checkbox" checked={v.activo} onChange={(e) => setVariantes(variantes.map((x, i) => (i === idx ? { ...x, activo: e.target.checked } : x)))} className="size-3.5 accent-marca" />
                      Activa
                    </label>
                    {variantes.length > 1 && (
                      <button
                        type="button"
                        onClick={() => {
                          if (v.id) setVariantesEliminar([...variantesEliminar, v.id]);
                          setVariantes(variantes.filter((_, i) => i !== idx));
                        }}
                        className="text-xs text-red-600 hover:underline"
                      >
                        Eliminar
                      </button>
                    )}
                  </div>
                </div>

                <div className="grid gap-3 sm:grid-cols-4">
                  <Campo etiqueta="Presentación"><input value={v.nombre} onChange={(e) => setVariantes(variantes.map((x, i) => (i === idx ? { ...x, nombre: e.target.value } : x)))} placeholder="Ej. Chocolate 5lb" className={campo} /></Campo>
                  <Campo etiqueta="Código"><input value={v.codigo} onChange={(e) => setVariantes(variantes.map((x, i) => (i === idx ? { ...x, codigo: e.target.value } : x)))} className={`${campo} font-mono`} /></Campo>
                  <Campo etiqueta="Precio base S/"><input required inputMode="decimal" value={v.precio} onChange={(e) => setVariantes(variantes.map((x, i) => (i === idx ? { ...x, precio: e.target.value } : x)))} className={campo} /></Campo>
                  <Campo etiqueta="Precio en esta sede"><input inputMode="decimal" value={v.precioSucursal} onChange={(e) => setVariantes(variantes.map((x, i) => (i === idx ? { ...x, precioSucursal: e.target.value } : x)))} placeholder="Igual al base" className={campo} /></Campo>
                </div>

                <div className="grid gap-3 sm:grid-cols-3">
                  {verCostos && (
                    <Campo etiqueta="Costo ref. S/"><input inputMode="decimal" value={v.costo} onChange={(e) => setVariantes(variantes.map((x, i) => (i === idx ? { ...x, costo: e.target.value } : x)))} className={campo} /></Campo>
                  )}
                  <Campo etiqueta="Códigos de barra (coma)"><input value={v.barras} onChange={(e) => setVariantes(variantes.map((x, i) => (i === idx ? { ...x, barras: e.target.value } : x)))} placeholder="7750..." className={`${campo} font-mono`} /></Campo>
                  {producto.tipo !== "SERVICIO" && producto.tipo !== "COMBO" && (
                    <Campo etiqueta="SKU inventario">
                      <select value={v.skuId} onChange={(e) => setVariantes(variantes.map((x, i) => (i === idx ? { ...x, skuId: e.target.value } : x)))} className={campo}>
                        <option value="">Automático</option>
                        {skus.map((s) => <option key={s.id} value={s.id}>{s.codigo} · {s.nombre}</option>)}
                      </select>
                    </Campo>
                  )}
                </div>

                {atributos.length > 0 && (
                  <div className="grid gap-2 sm:grid-cols-3">
                    {atributos.map((atr) => {
                      const actual = v.valorIds.find((vid) => atr.valores.some((av) => av.id === vid)) ?? "";
                      return (
                        <Campo key={atr.id} etiqueta={atr.nombre}>
                          <select
                            value={actual}
                            onChange={(e) => {
                              const sinAtr = v.valorIds.filter((vid) => !atr.valores.some((av) => av.id === vid));
                              const nuevos = e.target.value ? [...sinAtr, e.target.value] : sinAtr;
                              setVariantes(variantes.map((x, i) => (i === idx ? { ...x, valorIds: nuevos } : x)));
                            }}
                            className={`${campo} py-1.5 text-xs`}
                          >
                            <option value="">—</option>
                            {atr.valores.map((av) => <option key={av.id} value={av.id}>{av.valor}</option>)}
                          </select>
                        </Campo>
                      );
                    })}
                  </div>
                )}
              </div>
            ))}
          </div>

          {puedeEliminar && (
            <button type="button" onClick={() => setConfirmarEliminar(true)} className="text-xs font-medium text-red-600 hover:underline dark:text-red-400">
              Eliminar producto…
            </button>
          )}
        </FormularioAccion>
      )}
    </Modal>
  );
}
