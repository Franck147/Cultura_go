"use client";

import { useState } from "react";
import { Pencil, Plus, Search, Truck } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { PaginaAnimada } from "@/components/animacion";
import { Campo, FormularioAccion, Modal, campo } from "@/components/formulario";
import { Boton, EsqueletoTabla, Encabezado, Insignia, MensajeError, PaginacionCargarMas, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";

type Proveedor = components["schemas"]["Proveedor"];
type TipoDoc = components["schemas"]["TipoDocumentoIdentidad"];

export default function PaginaProveedores() {
  const { sesion } = useSucursal();
  const puede = tienePermiso(sesion, "proveedores.gestionar");
  const [texto, setTexto] = useState("");
  const [busqueda, setBusqueda] = useState("");
  const [dialogo, setDialogo] = useState<{ item?: Proveedor } | null>(null);

  const lista = usePaginado(["proveedores", busqueda], (cursor) =>
    ok(api.GET("/proveedores", { params: { query: { q: busqueda || undefined, limit: 25, cursor } } })),
    puede,
  );

  if (!puede) {
    return <PaginaAnimada><Encabezado titulo="Proveedores" /><Vacio texto="Tu rol no tiene permiso para gestionar proveedores" /></PaginaAnimada>;
  }

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Proveedores"
        descripcion="Directorio de distribuidores y laboratorios para el registro de compras"
        acciones={<Boton onClick={() => setDialogo({})}><Plus className="size-4" /> Nuevo proveedor</Boton>}
      />

      <Tarjeta>
        <form className="mb-5 flex flex-wrap items-end gap-3" onSubmit={(e) => { e.preventDefault(); setBusqueda(texto.trim()); }}>
          <label className="min-w-56 flex-1 space-y-1 text-xs text-tenue">Buscar
            <div className="relative">
              <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-tenue" aria-hidden />
              <input value={texto} onChange={(e) => setTexto(e.target.value)} placeholder="Razón social, nombre comercial o RUC" className={`${estiloCampo} block w-full pl-9`} />
            </div>
          </label>
          <Boton type="submit">Buscar</Boton>
        </form>

        {lista.isPending ? <EsqueletoTabla /> : lista.error ? <MensajeError error={lista.error} /> : lista.filas.length === 0 ? (
          busqueda ? (
            <Vacio
              texto="No hay proveedores con esa búsqueda"
              accion={<Boton variante="secundario" onClick={() => { setTexto(""); setBusqueda(""); }}>Limpiar búsqueda</Boton>}
            />
          ) : (
            <Vacio
              icono={Truck}
              titulo="Agrega tu primer proveedor"
              texto="Registra a tus distribuidores para cargar compras al inventario y controlar lo que les debes."
              accion={<Boton onClick={() => setDialogo({})}><Plus className="size-4" /> Nuevo proveedor</Boton>}
            />
          )
        ) : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead>
                <tr>
                  <th className={estiloTabla.th}>Razón social</th>
                  <th className={estiloTabla.th}>Documento</th>
                  <th className={estiloTabla.th}>Contacto</th>
                  <th className={estiloTabla.th}>Teléfono / Correo</th>
                  <th className={estiloTabla.th}>Estado</th>
                  <th className={estiloTabla.th}><span className="sr-only">Editar</span></th>
                </tr>
              </thead>
              <tbody>
                {lista.filas.map((p) => (
                  <tr key={p.id} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}>
                      <p className="font-medium text-tinta">{p.razon_social}</p>
                      {p.nombre_comercial && <p className="text-xs text-tenue">{p.nombre_comercial}</p>}
                    </td>
                    <td className={`${estiloTabla.td} font-mono text-xs`}>{p.numero_documento ?? "—"}</td>
                    <td className={estiloTabla.td}>{p.contacto ?? "—"}</td>
                    <td className={estiloTabla.td}>
                      <span>{p.telefono ?? "—"}</span>
                      {p.email && <p className="text-xs text-tenue">{p.email}</p>}
                    </td>
                    <td className={estiloTabla.td}><Insignia tono={p.activo ? "verde" : "gris"}>{p.activo ? "Activo" : "Inactivo"}</Insignia></td>
                    <td className={`${estiloTabla.td} text-right`}>
                      <button type="button" onClick={() => setDialogo({ item: p })} className="rounded p-1.5 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label={`Editar ${p.razon_social}`}>
                        <Pencil className="size-4" />
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
            <PaginacionCargarMas visible={lista.hasNextPage} cargando={lista.isFetchingNextPage} onClick={() => lista.fetchNextPage()} />
          </div>
        )}
      </Tarjeta>

      {dialogo && <FormProveedor key={dialogo.item?.id ?? "nuevo"} proveedor={dialogo.item} onCerrar={() => setDialogo(null)} />}
    </PaginaAnimada>
  );
}

function FormProveedor({ proveedor, onCerrar }: { proveedor?: Proveedor; onCerrar: () => void }) {
  const [f, setF] = useState({
    tipo: (proveedor?.tipo_documento ?? "6") as TipoDoc,
    numero: proveedor?.numero_documento ?? "",
    razon: proveedor?.razon_social ?? "",
    comercial: proveedor?.nombre_comercial ?? "",
    contacto: proveedor?.contacto ?? "",
    email: proveedor?.email ?? "",
    telefono: proveedor?.telefono ?? "",
    direccion: proveedor?.direccion ?? "",
    activo: proveedor?.activo ?? true,
  });

  const set = (k: keyof typeof f) => (e: React.ChangeEvent<HTMLInputElement | HTMLSelectElement>) =>
    setF({ ...f, [k]: e.target.type === "checkbox" ? (e.target as HTMLInputElement).checked : e.target.value });

  const accion = useAccion(
    () => {
      const body = {
        tipo_documento: f.tipo,
        numero_documento: f.numero.trim() || undefined,
        razon_social: f.razon.trim(),
        nombre_comercial: f.comercial.trim() || undefined,
        contacto: f.contacto.trim() || undefined,
        email: f.email.trim() || undefined,
        telefono: f.telefono.trim() || undefined,
        direccion: f.direccion.trim() || undefined,
      };
      return proveedor
        ? ok(api.PATCH("/proveedores/{id}", { params: { path: { id: proveedor.id } }, body: { ...body, activo: f.activo } }))
        : ok(api.POST("/proveedores", { body }));
    },
    { invalidar: ["proveedores"], exito: proveedor ? "Proveedor actualizado" : "Proveedor creado", alTerminar: onCerrar },
  );

  return (
    <Modal titulo={proveedor ? "Editar proveedor" : "Nuevo proveedor"} onCerrar={onCerrar} ancho="max-w-2xl">
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar">
        <div className="grid gap-4 sm:grid-cols-3">
          <Campo etiqueta="Tipo doc.">
            <select value={f.tipo} onChange={set("tipo")} className={campo}>
              <option value="6">RUC</option>
              <option value="1">DNI</option>
              <option value="0">Sin documento</option>
            </select>
          </Campo>
          <Campo etiqueta="Número" className="sm:col-span-2"><input maxLength={15} value={f.numero} onChange={set("numero")} className={`${campo} font-mono`} /></Campo>
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Razón social"><input required minLength={2} maxLength={200} value={f.razon} onChange={set("razon")} className={campo} /></Campo>
          <Campo etiqueta="Nombre comercial (opcional)"><input maxLength={200} value={f.comercial} onChange={set("comercial")} className={campo} /></Campo>
          <Campo etiqueta="Contacto"><input maxLength={100} value={f.contacto} onChange={set("contacto")} className={campo} /></Campo>
          <Campo etiqueta="Teléfono"><input maxLength={20} value={f.telefono} onChange={set("telefono")} className={campo} /></Campo>
          <Campo etiqueta="Correo"><input type="email" value={f.email} onChange={set("email")} className={campo} /></Campo>
          <Campo etiqueta="Dirección"><input maxLength={300} value={f.direccion} onChange={set("direccion")} className={campo} /></Campo>
        </div>
        {proveedor && (
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={f.activo} onChange={set("activo")} className="size-4 accent-marca" /> Activo
          </label>
        )}
      </FormularioAccion>
    </Modal>
  );
}
