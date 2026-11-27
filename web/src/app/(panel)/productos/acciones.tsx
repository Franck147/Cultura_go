"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad } from "@/lib/formato";
import { Campo, FormularioAccion, Modal, aCantidad, aDinero, campo } from "@/components/formulario";

type Producto = components["schemas"]["Producto"];
type ProductoCrear = components["schemas"]["ProductoCrear"];
type Afectacion = components["schemas"]["AfectacionIgv"];

const INVALIDAR = ["dashboard", "productos", "productos-kpis", "stock", "reposicion", "lotes-por-vencer"];

function useMaestros() {
  const categorias = useQuery({ queryKey: ["categorias"], queryFn: () => ok(api.GET("/categorias", { params: { query: { activo: true } } })) });
  const marcas = useQuery({ queryKey: ["marcas"], queryFn: () => ok(api.GET("/marcas", { params: { query: { activo: true } } })) });
  return { categorias: categorias.data?.data ?? [], marcas: marcas.data?.data ?? [] };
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
    nombre: "", tipo: "BIEN" as "BIEN" | "SERVICIO", categoria: "", marca: "", afectacion: "10" as Afectacion,
    codigo: "", barras: "", precio: "", costo: "", lotes: false,
    stock: "", costoStock: "", lote: "", vence: "",
  });
  const set = (k: keyof typeof f) => (e: React.ChangeEvent<HTMLInputElement | HTMLSelectElement>) =>
    setF({ ...f, [k]: e.target.type === "checkbox" ? (e.target as HTMLInputElement).checked : e.target.value });

  const accion = useAccion(() => {
    const variante: ProductoCrear["variantes"][number] = {
      precio_venta: aDinero(f.precio),
      codigo: f.codigo || undefined,
      costo_referencial: f.costo ? f.costo.replace(",", ".") : undefined,
      codigos_barra: f.barras ? [f.barras] : undefined,
      es_principal: true,
    };
    if (f.tipo === "BIEN") {
      variante.controla_lotes = f.lotes;
      if (Number(f.stock) > 0) {
        variante.inventario_inicial = [{
          sucursal_id: sucursalId, cantidad: aCantidad(f.stock),
          costo_unitario: (f.costoStock || f.costo || "0").replace(",", "."),
          lote: f.lotes && f.lote ? { codigo: f.lote, fecha_vencimiento: f.vence || undefined } : undefined,
        }];
      }
    }
    return ok(api.POST("/productos", {
      body: {
        nombre: f.nombre, tipo: f.tipo, afectacion_igv: f.afectacion, unidad_medida: f.tipo === "SERVICIO" ? "ZZ" : "NIU",
        categoria_id: f.categoria || undefined, marca_id: f.marca || undefined, variantes: [variante],
      },
    }));
  }, { invalidar: INVALIDAR, exito: (p) => `Producto «${p.nombre}» creado`, alTerminar: onCerrar });

  return (
    <Modal titulo="Nuevo producto" descripcion="Una presentación; las variantes (sabores, tamaños) se agregan al editarlo desde el POS o la API" onCerrar={onCerrar} ancho="max-w-2xl">
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Crear producto">
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Nombre" className="sm:col-span-2"><input required minLength={2} maxLength={150} value={f.nombre} onChange={set("nombre")} className={campo} placeholder="Ej.: Whey Protein Isolate 2 lb" /></Campo>
          <Campo etiqueta="Tipo">
            <select value={f.tipo} onChange={set("tipo")} className={campo}><option value="BIEN">Producto (con stock)</option><option value="SERVICIO">Servicio (sin stock)</option></select>
          </Campo>
          <Campo etiqueta="IGV">
            <select value={f.afectacion} onChange={set("afectacion")} className={campo}><option value="10">Gravado (18 %)</option><option value="20">Exonerado</option><option value="30">Inafecto</option></select>
          </Campo>
          <SelectorMaestro etiqueta="Categoría" valor={f.categoria} onCambio={(v) => setF({ ...f, categoria: v })} opciones={categorias} />
          <SelectorMaestro etiqueta="Marca" valor={f.marca} onCambio={(v) => setF({ ...f, marca: v })} opciones={marcas} />
        </div>

        <fieldset className="grid gap-4 rounded-lg border border-borde p-4 sm:grid-cols-2">
          <legend className="px-1 text-sm font-medium">Precio y códigos</legend>
          <Campo etiqueta="Precio de venta (S/, con IGV)"><input required inputMode="decimal" value={f.precio} onChange={set("precio")} className={campo} placeholder="0.00" /></Campo>
          <Campo etiqueta="Costo (S/, sin IGV)" ayuda="Para el margen"><input inputMode="decimal" value={f.costo} onChange={set("costo")} className={campo} /></Campo>
          <Campo etiqueta="Código interno"><input maxLength={40} value={f.codigo} onChange={set("codigo")} className={campo} placeholder="Opcional" /></Campo>
          <Campo etiqueta="Código de barras"><input maxLength={64} value={f.barras} onChange={set("barras")} className={campo} placeholder="Opcional" /></Campo>
        </fieldset>

        {f.tipo === "BIEN" && (
          <fieldset className="grid gap-4 rounded-lg border border-borde p-4 sm:grid-cols-2">
            <legend className="px-1 text-sm font-medium">Inventario inicial en esta sucursal</legend>
            <label className="flex items-center gap-2 text-sm sm:col-span-2">
              <input type="checkbox" checked={f.lotes} onChange={set("lotes")} className="size-4 accent-marca" /> Controla lotes y vencimiento (suplementos)
            </label>
            <Campo etiqueta="Cantidad"><input inputMode="decimal" value={f.stock} onChange={set("stock")} className={campo} placeholder="0" /></Campo>
            <Campo etiqueta="Costo unitario (S/)" ayuda="Si se omite, el costo de arriba"><input inputMode="decimal" value={f.costoStock} onChange={set("costoStock")} className={campo} /></Campo>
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

export function EditarProducto({ producto, onCerrar }: { producto: Producto; onCerrar: () => void }) {
  const { sesion } = useSucursal();
  const { categorias, marcas } = useMaestros();
  const verCostos = tienePermiso(sesion, "productos.ver_costos");
  const puedeEliminar = tienePermiso(sesion, "productos.eliminar");
  const [nombre, setNombre] = useState(producto.nombre);
  const [categoria, setCategoria] = useState(producto.categoria?.id ?? "");
  const [marca, setMarca] = useState(producto.marca?.id ?? "");
  const [activo, setActivo] = useState(producto.activo);
  const [precios, setPrecios] = useState<Record<string, { precio: string; costo: string; activo: boolean }>>(
    Object.fromEntries(producto.variantes.map((v) => [v.id, { precio: v.precio_venta, costo: v.costo_referencial ?? "", activo: v.activo }])),
  );
  const [confirmarEliminar, setConfirmarEliminar] = useState(false);

  const guardar = useAccion(() => ok(api.PATCH("/productos/{id}", {
    params: { path: { id: producto.id } },
    body: {
      nombre, activo, categoria_id: categoria || undefined, marca_id: marca || undefined,
      variantes: producto.variantes.map((v) => ({
        id: v.id, precio_venta: aDinero(precios[v.id].precio), activo: precios[v.id].activo,
        costo_referencial: verCostos && precios[v.id].costo ? precios[v.id].costo.replace(",", ".") : undefined,
      })),
    },
  })), { invalidar: INVALIDAR, exito: "Producto actualizado", alTerminar: onCerrar });

  const eliminar = useAccion(() => ok(api.DELETE("/productos/{id}", { params: { path: { id: producto.id } } })),
    { invalidar: INVALIDAR, exito: `Producto «${producto.nombre}» eliminado`, alTerminar: onCerrar });

  if (confirmarEliminar) {
    return (
      <Modal titulo={`Eliminar «${producto.nombre}»`} descripcion="Desaparece del catálogo y del POS. El Kardex y las ventas pasadas se conservan." onCerrar={onCerrar}>
        <FormularioAccion onEnviar={() => eliminar.mutate(undefined)} onCancelar={() => setConfirmarEliminar(false)} enviando={eliminar.isPending}
          error={eliminar.error} textoEnviar="Eliminar" peligro>
          <p className="text-sm">Si solo quieres dejar de venderlo por un tiempo, desactívalo en lugar de eliminarlo.</p>
        </FormularioAccion>
      </Modal>
    );
  }

  return (
    <Modal titulo="Editar producto" descripcion={producto.tipo === "COMBO" ? "Combo" : producto.tipo === "SERVICIO" ? "Servicio" : "Producto"} onCerrar={onCerrar} ancho="max-w-2xl">
      <FormularioAccion onEnviar={() => guardar.mutate(undefined)} onCancelar={onCerrar} enviando={guardar.isPending} error={guardar.error} textoEnviar="Guardar cambios">
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Nombre" className="sm:col-span-2"><input required minLength={2} maxLength={150} value={nombre} onChange={(e) => setNombre(e.target.value)} className={campo} /></Campo>
          <SelectorMaestro etiqueta="Categoría" valor={categoria} onCambio={setCategoria} opciones={categorias} />
          <SelectorMaestro etiqueta="Marca" valor={marca} onCambio={setMarca} opciones={marcas} />
        </div>
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={activo} onChange={(e) => setActivo(e.target.checked)} className="size-4 accent-marca" /> Activo (visible en el POS)
        </label>

        <div className="overflow-x-auto rounded-lg border border-borde">
          <table className="w-full text-sm">
            <thead className="bg-fondo text-left text-xs text-tenue">
              <tr><th className="px-3 py-2 font-medium">Variante</th><th className="px-3 py-2 font-medium">Stock</th><th className="px-3 py-2 font-medium">Precio S/</th>{verCostos && <th className="px-3 py-2 font-medium">Costo S/</th>}<th className="px-3 py-2 font-medium">Activa</th></tr>
            </thead>
            <tbody>
              {producto.variantes.map((v) => (
                <tr key={v.id} className="border-t border-borde">
                  <td className="px-3 py-2"><p>{v.nombre ?? "Principal"}</p><p className="font-mono text-xs text-tenue">{v.codigo ?? ""}</p></td>
                  <td className="px-3 py-2 tabular-nums">{v.stock ? cantidad(v.stock.disponible) : "—"}</td>
                  <td className="px-3 py-2"><input aria-label={`Precio de ${v.nombre ?? "la variante"}`} required inputMode="decimal" value={precios[v.id].precio}
                    onChange={(e) => setPrecios({ ...precios, [v.id]: { ...precios[v.id], precio: e.target.value } })} className={`${campo} w-28`} /></td>
                  {verCostos && <td className="px-3 py-2"><input aria-label={`Costo de ${v.nombre ?? "la variante"}`} inputMode="decimal" value={precios[v.id].costo}
                    onChange={(e) => setPrecios({ ...precios, [v.id]: { ...precios[v.id], costo: e.target.value } })} className={`${campo} w-28`} /></td>}
                  <td className="px-3 py-2"><input type="checkbox" aria-label="Variante activa" checked={precios[v.id].activo}
                    onChange={(e) => setPrecios({ ...precios, [v.id]: { ...precios[v.id], activo: e.target.checked } })} className="size-4 accent-marca" /></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <p className="text-xs text-tenue">El stock se corrige con un ajuste de inventario (pantalla Inventario), no aquí.</p>
        {puedeEliminar && (
          <button type="button" onClick={() => setConfirmarEliminar(true)} className="text-xs font-medium text-red-700 hover:underline">Eliminar producto…</button>
        )}
      </FormularioAccion>
    </Modal>
  );
}
