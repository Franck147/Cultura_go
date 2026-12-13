"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Pencil, Plus, Trash2 } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { Campo, FormularioAccion, Modal, campo } from "@/components/formulario";
import { Boton, EsqueletoTabla, Insignia, MensajeError, Tarjeta, Vacio, estiloTabla } from "@/components/ui";

type Categoria = components["schemas"]["Categoria"];
type Marca = components["schemas"]["Marca"];
type Atributo = components["schemas"]["Atributo"];
type Sku = components["schemas"]["Sku"];

const UNIDADES = ["UND", "KG", "G", "LB", "L", "ML", "SRV", "PAQ"];

export function PestanaCategorias() {
  const [modal, setModal] = useState<{ item?: Categoria } | null>(null);
  const lista = useQuery({ queryKey: ["categorias", "todas"], queryFn: () => ok(api.GET("/categorias")) });
  const filas = lista.data?.data ?? [];

  return (
    <Tarjeta
      titulo="Categorías"
      acciones={<Boton onClick={() => setModal({})}><Plus className="size-4" /> Nueva categoría</Boton>}
    >
      {lista.isPending ? <EsqueletoTabla /> : lista.error ? <MensajeError error={lista.error} /> : filas.length === 0 ? (
        <Vacio texto="Sin categorías registradas" />
      ) : (
        <div className={estiloTabla.contenedor}>
          <table className={estiloTabla.tabla}>
            <thead>
              <tr>
                <th className={estiloTabla.th}>Nombre</th>
                <th className={estiloTabla.th}>Descripción</th>
                <th className={`${estiloTabla.th} text-right`}>Orden</th>
                <th className={`${estiloTabla.th} text-right`}>Productos</th>
                <th className={estiloTabla.th}>Estado</th>
                <th className={estiloTabla.th}><span className="sr-only">Editar</span></th>
              </tr>
            </thead>
            <tbody>
              {filas.map((c) => (
                <tr key={c.id} className={estiloTabla.fila}>
                  <td className={estiloTabla.td}>
                    <div className="flex items-center gap-2">
                      {c.color && <span className="size-3 rounded-full border border-borde" style={{ background: c.color }} />}
                      <span className="font-medium text-tinta">{c.nombre}</span>
                      {c.favorito && <Insignia tono="azul">Favorita</Insignia>}
                    </div>
                  </td>
                  <td className={`${estiloTabla.td} max-w-xs truncate text-tenue`}>{c.descripcion ?? "—"}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums`}>{c.orden}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums`}>{c.total_productos ?? 0}</td>
                  <td className={estiloTabla.td}><Insignia tono={c.activo ? "verde" : "gris"}>{c.activo ? "Activa" : "Inactiva"}</Insignia></td>
                  <td className={`${estiloTabla.td} text-right`}>
                    <button type="button" onClick={() => setModal({ item: c })} className="rounded p-1.5 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label={`Editar ${c.nombre}`}>
                      <Pencil className="size-4" />
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {modal && <FormCategoria categoria={modal.item} onCerrar={() => setModal(null)} />}
    </Tarjeta>
  );
}

function FormCategoria({ categoria, onCerrar }: { categoria?: Categoria; onCerrar: () => void }) {
  const [nombre, setNombre] = useState(categoria?.nombre ?? "");
  const [descripcion, setDescripcion] = useState(categoria?.descripcion ?? "");
  const [color, setColor] = useState(categoria?.color ?? "#0F8A5F");
  const [orden, setOrden] = useState(String(categoria?.orden ?? 0));
  const [favorito, setFavorito] = useState(categoria?.favorito ?? false);
  const [activo, setActivo] = useState(categoria?.activo ?? true);

  const accion = useAccion(
    () =>
      categoria
        ? ok(api.PATCH("/categorias/{id}", {
            params: { path: { id: categoria.id } },
            body: { nombre: nombre.trim(), descripcion: descripcion.trim() || undefined, color: color || undefined, orden: Number(orden) || 0, favorito, activo },
          }))
        : ok(api.POST("/categorias", {
            body: { nombre: nombre.trim(), descripcion: descripcion.trim() || undefined, color: color || undefined, orden: Number(orden) || 0, favorito },
          })),
    { invalidar: ["categorias", "productos"], exito: categoria ? "Categoría actualizada" : "Categoría creada", alTerminar: onCerrar },
  );

  return (
    <Modal titulo={categoria ? "Editar categoría" : "Nueva categoría"} onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar">
        <Campo etiqueta="Nombre"><input required minLength={2} maxLength={60} value={nombre} onChange={(e) => setNombre(e.target.value.toUpperCase())} className={`${campo} uppercase`} /></Campo>
        <Campo etiqueta="Descripción (opcional)"><input maxLength={300} value={descripcion} onChange={(e) => setDescripcion(e.target.value)} className={campo} /></Campo>
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Color"><input type="color" value={color} onChange={(e) => setColor(e.target.value)} className={`${campo} h-10 p-1`} /></Campo>
          <Campo etiqueta="Orden"><input type="number" min={0} value={orden} onChange={(e) => setOrden(e.target.value)} className={campo} /></Campo>
        </div>
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={favorito} onChange={(e) => setFavorito(e.target.checked)} className="size-4 accent-marca" /> Mostrar como favorita en POS
        </label>
        {categoria && (
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={activo} onChange={(e) => setActivo(e.target.checked)} className="size-4 accent-marca" /> Activa
          </label>
        )}
      </FormularioAccion>
    </Modal>
  );
}

export function PestanaMarcas() {
  const [modal, setModal] = useState<{ item?: Marca } | null>(null);
  const lista = useQuery({ queryKey: ["marcas", "todas"], queryFn: () => ok(api.GET("/marcas")) });
  const filas = lista.data?.data ?? [];

  return (
    <Tarjeta
      titulo="Marcas"
      acciones={<Boton onClick={() => setModal({})}><Plus className="size-4" /> Nueva marca</Boton>}
    >
      {lista.isPending ? <EsqueletoTabla /> : lista.error ? <MensajeError error={lista.error} /> : filas.length === 0 ? (
        <Vacio texto="Sin marcas registradas" />
      ) : (
        <div className={estiloTabla.contenedor}>
          <table className={estiloTabla.tabla}>
            <thead>
              <tr>
                <th className={estiloTabla.th}>Marca</th>
                <th className={estiloTabla.th}>Descripción</th>
                <th className={estiloTabla.th}>Estado</th>
                <th className={estiloTabla.th}><span className="sr-only">Editar</span></th>
              </tr>
            </thead>
            <tbody>
              {filas.map((m) => (
                <tr key={m.id} className={estiloTabla.fila}>
                  <td className={`${estiloTabla.td} font-medium text-tinta`}>{m.nombre}</td>
                  <td className={`${estiloTabla.td} max-w-xs truncate text-tenue`}>{m.descripcion ?? "—"}</td>
                  <td className={estiloTabla.td}><Insignia tono={m.activo ? "verde" : "gris"}>{m.activo ? "Activa" : "Inactiva"}</Insignia></td>
                  <td className={`${estiloTabla.td} text-right`}>
                    <button type="button" onClick={() => setModal({ item: m })} className="rounded p-1.5 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label={`Editar ${m.nombre}`}>
                      <Pencil className="size-4" />
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {modal && <FormMarca marca={modal.item} onCerrar={() => setModal(null)} />}
    </Tarjeta>
  );
}

function FormMarca({ marca, onCerrar }: { marca?: Marca; onCerrar: () => void }) {
  const [nombre, setNombre] = useState(marca?.nombre ?? "");
  const [descripcion, setDescripcion] = useState(marca?.descripcion ?? "");
  const [activo, setActivo] = useState(marca?.activo ?? true);

  const accion = useAccion(
    () =>
      marca
        ? ok(api.PATCH("/marcas/{id}", {
            params: { path: { id: marca.id } },
            body: { nombre: nombre.trim(), descripcion: descripcion.trim() || undefined, activo },
          }))
        : ok(api.POST("/marcas", { body: { nombre: nombre.trim(), descripcion: descripcion.trim() || undefined } })),
    { invalidar: ["marcas", "productos"], exito: marca ? "Marca actualizada" : "Marca creada", alTerminar: onCerrar },
  );

  return (
    <Modal titulo={marca ? "Editar marca" : "Nueva marca"} onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar">
        <Campo etiqueta="Nombre"><input required minLength={2} maxLength={60} value={nombre} onChange={(e) => setNombre(e.target.value.toUpperCase())} className={`${campo} uppercase`} /></Campo>
        <Campo etiqueta="Descripción (opcional)"><input maxLength={300} value={descripcion} onChange={(e) => setDescripcion(e.target.value)} className={campo} /></Campo>
        {marca && (
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={activo} onChange={(e) => setActivo(e.target.checked)} className="size-4 accent-marca" /> Activa
          </label>
        )}
      </FormularioAccion>
    </Modal>
  );
}

export function PestanaAtributos() {
  const [modal, setModal] = useState<{ item?: Atributo } | null>(null);
  const lista = useQuery({ queryKey: ["atributos"], queryFn: () => ok(api.GET("/atributos")) });
  const filas = lista.data?.data ?? [];

  return (
    <Tarjeta
      titulo="Atributos de variantes (Sabores, Tamaños, Formatos)"
      acciones={<Boton onClick={() => setModal({})}><Plus className="size-4" /> Nuevo atributo</Boton>}
    >
      {lista.isPending ? <EsqueletoTabla /> : lista.error ? <MensajeError error={lista.error} /> : filas.length === 0 ? (
        <Vacio texto="Sin atributos registrados" />
      ) : (
        <div className={estiloTabla.contenedor}>
          <table className={estiloTabla.tabla}>
            <thead>
              <tr>
                <th className={estiloTabla.th}>Atributo</th>
                <th className={estiloTabla.th}>Valores</th>
                <th className={estiloTabla.th}>Estado</th>
                <th className={estiloTabla.th}><span className="sr-only">Editar</span></th>
              </tr>
            </thead>
            <tbody>
              {filas.map((a) => (
                <tr key={a.id} className={estiloTabla.fila}>
                  <td className={`${estiloTabla.td} font-medium text-tinta`}>{a.nombre}</td>
                  <td className={estiloTabla.td}>
                    <div className="flex flex-wrap gap-1.5">
                      {a.valores.map((v) => <Insignia key={v.id} tono="gris">{v.valor}</Insignia>)}
                    </div>
                  </td>
                  <td className={estiloTabla.td}><Insignia tono={a.activo ? "verde" : "gris"}>{a.activo ? "Activo" : "Inactivo"}</Insignia></td>
                  <td className={`${estiloTabla.td} text-right`}>
                    <button type="button" onClick={() => setModal({ item: a })} className="rounded p-1.5 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label={`Editar ${a.nombre}`}>
                      <Pencil className="size-4" />
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {modal && <FormAtributo atributo={modal.item} onCerrar={() => setModal(null)} />}
    </Tarjeta>
  );
}

function FormAtributo({ atributo, onCerrar }: { atributo?: Atributo; onCerrar: () => void }) {
  const [nombre, setNombre] = useState(atributo?.nombre ?? "");
  const [orden, setOrden] = useState(String(atributo?.orden ?? 0));
  const [activo, setActivo] = useState(atributo?.activo ?? true);
  const [valores, setValores] = useState<{ id?: string; valor: string }[]>(
    atributo?.valores.map((v) => ({ id: v.id, valor: v.valor })) ?? [{ valor: "" }],
  );
  const [eliminar, setEliminar] = useState<string[]>([]);

  const accion = useAccion(
    () => {
      const limpios = valores.filter((v) => v.valor.trim()).map((v, i) => ({ id: v.id, valor: v.valor.trim(), orden: i }));
      return atributo
        ? ok(api.PATCH("/atributos/{id}", {
            params: { path: { id: atributo.id } },
            body: { nombre: nombre.trim(), orden: Number(orden) || 0, activo, valores: limpios, valores_eliminar: eliminar.length > 0 ? eliminar : undefined },
          }))
        : ok(api.POST("/atributos", {
            body: { nombre: nombre.trim(), orden: Number(orden) || 0, valores: limpios },
          }));
    },
    { invalidar: ["atributos", "productos"], exito: atributo ? "Atributo actualizado" : "Atributo creado", alTerminar: onCerrar },
  );

  function quitarValor(idx: number) {
    const v = valores[idx];
    if (v.id) setEliminar([...eliminar, v.id]);
    setValores(valores.filter((_, i) => i !== idx));
  }

  return (
    <Modal titulo={atributo ? "Editar atributo" : "Nuevo atributo"} onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar">
        <div className="grid gap-4 sm:grid-cols-3">
          <Campo etiqueta="Nombre" className="sm:col-span-2"><input required minLength={2} maxLength={40} value={nombre} onChange={(e) => setNombre(e.target.value)} className={campo} placeholder="Ej.: Sabor" /></Campo>
          <Campo etiqueta="Orden"><input type="number" min={0} value={orden} onChange={(e) => setOrden(e.target.value)} className={campo} /></Campo>
        </div>

        <div className="space-y-2">
          <div className="flex items-center justify-between">
            <span className="text-sm font-medium text-tinta">Valores</span>
            <button type="button" onClick={() => setValores([...valores, { valor: "" }])} className="inline-flex items-center gap-1 text-xs font-medium text-marca hover:underline">
              <Plus className="size-3.5" /> Agregar valor
            </button>
          </div>
          {valores.map((v, i) => (
            <div key={v.id ?? `nuevo-${i}`} className="flex gap-2">
              <input
                value={v.valor}
                onChange={(e) => setValores(valores.map((x, idx) => (idx === i ? { ...x, valor: e.target.value } : x)))}
                placeholder={`Valor ${i + 1} (ej. Chocolate)`}
                className={`${campo} flex-1`}
              />
              {valores.length > 1 && (
                <button type="button" onClick={() => quitarValor(i)} className="rounded-lg p-2 text-red-600 hover:bg-red-50 dark:hover:bg-red-950/40" aria-label="Quitar valor">
                  <Trash2 className="size-4" />
                </button>
              )}
            </div>
          ))}
        </div>

        {atributo && (
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={activo} onChange={(e) => setActivo(e.target.checked)} className="size-4 accent-marca" /> Activo
          </label>
        )}
      </FormularioAccion>
    </Modal>
  );
}

export function PestanaSkus() {
  const [modal, setModal] = useState<{ item?: Sku } | null>(null);
  const lista = useQuery({ queryKey: ["skus"], queryFn: () => ok(api.GET("/skus")) });
  const filas = lista.data?.data ?? [];

  return (
    <Tarjeta
      titulo="SKUs de inventario (unidades físicas compartidas)"
      acciones={<Boton onClick={() => setModal({})}><Plus className="size-4" /> Nuevo SKU</Boton>}
    >
      {lista.isPending ? <EsqueletoTabla /> : lista.error ? <MensajeError error={lista.error} /> : filas.length === 0 ? (
        <Vacio texto="Sin SKUs registrados" />
      ) : (
        <div className={estiloTabla.contenedor}>
          <table className={estiloTabla.tabla}>
            <thead>
              <tr>
                <th className={estiloTabla.th}>Código</th>
                <th className={estiloTabla.th}>Nombre</th>
                <th className={estiloTabla.th}>Unidad base</th>
                <th className={estiloTabla.th}>Lotes</th>
                <th className={`${estiloTabla.th} text-right`}>Variantes</th>
                <th className={estiloTabla.th}>Estado</th>
                <th className={estiloTabla.th}><span className="sr-only">Editar</span></th>
              </tr>
            </thead>
            <tbody>
              {filas.map((s) => (
                <tr key={s.id} className={estiloTabla.fila}>
                  <td className={`${estiloTabla.td} font-mono text-xs`}>{s.codigo}</td>
                  <td className={`${estiloTabla.td} font-medium text-tinta`}>{s.nombre}</td>
                  <td className={estiloTabla.td}>{s.unidad_base}</td>
                  <td className={estiloTabla.td}>{s.controla_lotes ? "Sí" : "No"}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums`}>{s.variantes_vinculadas ?? 0}</td>
                  <td className={estiloTabla.td}><Insignia tono={s.activo ? "verde" : "gris"}>{s.activo ? "Activo" : "Inactivo"}</Insignia></td>
                  <td className={`${estiloTabla.td} text-right`}>
                    <button type="button" onClick={() => setModal({ item: s })} className="rounded p-1.5 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label={`Editar ${s.codigo}`}>
                      <Pencil className="size-4" />
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {modal && <FormSku sku={modal.item} onCerrar={() => setModal(null)} />}
    </Tarjeta>
  );
}

function FormSku({ sku, onCerrar }: { sku?: Sku; onCerrar: () => void }) {
  const [codigo, setCodigo] = useState(sku?.codigo ?? "");
  const [nombre, setNombre] = useState(sku?.nombre ?? "");
  const [unidad, setUnidad] = useState(sku?.unidad_base ?? "UND");
  const [compartido, setCompartido] = useState(sku?.es_compartido ?? false);
  const [lotes, setLotes] = useState(sku?.controla_lotes ?? false);
  const [activo, setActivo] = useState(sku?.activo ?? true);

  const accion = useAccion(
    () =>
      sku
        ? ok(api.PATCH("/skus/{id}", {
            params: { path: { id: sku.id } },
            body: { nombre: nombre.trim(), es_compartido: compartido, controla_lotes: lotes, activo },
          }))
        : ok(api.POST("/skus", {
            body: { codigo: codigo.trim().toUpperCase(), nombre: nombre.trim(), unidad_base: unidad, es_compartido: compartido, controla_lotes: lotes },
          })),
    { invalidar: ["skus", "productos", "stock"], exito: sku ? "SKU actualizado" : "SKU creado", alTerminar: onCerrar },
  );

  return (
    <Modal titulo={sku ? `Editar SKU · ${sku.codigo}` : "Nuevo SKU"} onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar">
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Código SKU" ayuda="Letras mayúsculas y números">
            <input required disabled={!!sku} value={codigo} onChange={(e) => setCodigo(e.target.value.toUpperCase())} className={`${campo} font-mono disabled:opacity-60`} placeholder="WHEY-GS-5LB" />
          </Campo>
          <Campo etiqueta="Unidad base">
            <select disabled={!!sku} value={unidad} onChange={(e) => setUnidad(e.target.value)} className={campo}>
              {UNIDADES.map((u) => <option key={u} value={u}>{u}</option>)}
            </select>
          </Campo>
        </div>
        <Campo etiqueta="Nombre del SKU"><input required minLength={2} maxLength={120} value={nombre} onChange={(e) => setNombre(e.target.value)} className={campo} /></Campo>
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={lotes} onChange={(e) => setLotes(e.target.checked)} className="size-4 accent-marca" /> Controla lotes y vencimiento
        </label>
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={compartido} onChange={(e) => setCompartido(e.target.checked)} className="size-4 accent-marca" /> Compartido entre varias presentaciones (ej. venta por scoop y por pote)
        </label>
        {sku && (
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={activo} onChange={(e) => setActivo(e.target.checked)} className="size-4 accent-marca" /> Activo
          </label>
        )}
      </FormularioAccion>
    </Modal>
  );
}
