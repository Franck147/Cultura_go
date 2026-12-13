"use client";

import { useState } from "react";
import Link from "next/link";
import { FileText, PackagePlus, ShoppingCart, SlidersHorizontal, Truck } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad, fecha, fechaHora, soles } from "@/lib/formato";
import { PaginaAnimada, PestanasAnimadas } from "@/components/animacion";
import { Boton, EsqueletoTabla, Encabezado, Insignia, MensajeError, Tarjeta, Vacio, estiloCampo, estiloTabla, type Tono } from "@/components/ui";
import { PestanaStock } from "./stock";
import { AnularCompra, IngresarStock, NuevaCompra, NuevaTransferencia, NuevoAjuste, OperarTransferencia } from "./documentos";

type Pestana = "stock" | "ajustes" | "transferencias" | "compras";
type Transferencia = components["schemas"]["Transferencia"];
type Compra = components["schemas"]["Compra"];
type Dialogo =
  | { tipo: "ajuste" } | { tipo: "ingreso" } | { tipo: "transferencia" } | { tipo: "compra" }
  | { tipo: "operar"; transferencia: Transferencia; operacion: "despachar" | "recibir" }
  | { tipo: "anular-compra"; compra: Compra };

const TONO_TRANSFERENCIA: Record<string, Tono> = { BORRADOR: "gris", EN_TRANSITO: "azul", RECIBIDA: "verde", RECIBIDA_PARCIAL: "ambar", ANULADA: "rojo" };
const TIPO_AJUSTE_TEXTO: Record<string, string> = {
  STOCK_INICIAL: "Stock inicial", CONTEO_FISICO: "Conteo físico", AJUSTE: "Ajuste", MERMA: "Merma", VENCIMIENTO: "Vencimiento", CONSUMO_INTERNO: "Consumo interno",
};

export default function PaginaInventario() {
  const { sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const [pestana, setPestana] = useState<Pestana>("stock");
  const [dialogo, setDialogo] = useState<Dialogo | null>(null);
  const cerrar = () => setDialogo(null);
  const pestanas: { id: Pestana; etiqueta: string }[] = [
    { id: "stock", etiqueta: "Stock" },
    // El cajero ingresa stock y recibe transferencias (solo suma); retirar es de almacén y administración.
    ...(puede("inventario.ajustar") || puede("inventario.ingresar") ? [{ id: "ajustes" as const, etiqueta: "Ajustes" }] : []),
    ...(puede("inventario.transferir") || puede("inventario.recibir") ? [{ id: "transferencias" as const, etiqueta: "Transferencias" }] : []),
    ...(puede("compras.ver") ? [{ id: "compras" as const, etiqueta: "Compras" }] : []),
  ];

  return (
    <PaginaAnimada>
      <Encabezado titulo="Inventario" descripcion="Stock por variante en la sucursal activa (el saldo real sale del Kardex)" acciones={<>
        {puede("inventario.ingresar") && <Boton onClick={() => setDialogo({ tipo: "ingreso" })}><PackagePlus className="size-4" /> Ingresar stock</Boton>}
        {puede("inventario.ajustar") && <Boton variante="secundario" onClick={() => setDialogo({ tipo: "ajuste" })}><SlidersHorizontal className="size-4" /> Ajuste</Boton>}
        {puede("inventario.transferir") && <Boton variante="secundario" onClick={() => setDialogo({ tipo: "transferencia" })}><Truck className="size-4" /> Transferir</Boton>}
        {puede("compras.crear") && <Boton onClick={() => setDialogo({ tipo: "compra" })}><ShoppingCart className="size-4" /> Registrar compra</Boton>}
        <Link href="/reportes/productos-sucursales" className="inline-flex items-center gap-2 rounded-lg border border-borde bg-superficie px-4 py-2 text-sm font-medium text-tinta hover:bg-superficie-alt">
          <FileText className="size-4" /> Stock por sucursal (PDF / Excel)
        </Link>
      </>} />

      <PestanasAnimadas pestanas={pestanas} activa={pestana} onCambiar={setPestana} idGrupo="inventario" />

      {pestana === "stock" && <PestanaStock />}
      {pestana === "ajustes" && <PestanaAjustes />}
      {pestana === "transferencias" && <PestanaTransferencias onOperar={(transferencia, operacion) => setDialogo({ tipo: "operar", transferencia, operacion })} />}
      {pestana === "compras" && <PestanaCompras onAnular={(compra) => setDialogo({ tipo: "anular-compra", compra })} />}

      {dialogo?.tipo === "ajuste" && <NuevoAjuste onCerrar={cerrar} />}
      {dialogo?.tipo === "ingreso" && <IngresarStock onCerrar={cerrar} />}
      {dialogo?.tipo === "transferencia" && <NuevaTransferencia onCerrar={cerrar} />}
      {dialogo?.tipo === "compra" && <NuevaCompra onCerrar={cerrar} />}
      {dialogo?.tipo === "operar" && <OperarTransferencia transferencia={dialogo.transferencia} operacion={dialogo.operacion} onCerrar={cerrar} />}
      {dialogo?.tipo === "anular-compra" && <AnularCompra compra={dialogo.compra} onCerrar={cerrar} />}
    </PaginaAnimada>
  );
}

function CargarMas({ visible, onClick }: { visible: boolean; onClick: () => void }) {
  return visible ? <div className="flex justify-center p-4"><Boton variante="secundario" onClick={onClick}>Cargar más</Boton></div> : null;
}

function PestanaAjustes() {
  const { id, cabecera } = useSucursal();
  const lista = usePaginado(["ajustes", id], (cursor) => ok(api.GET("/inventario/ajustes", { params: { header: cabecera, query: { limit: 20, cursor } } })));
  return (
    <Tarjeta titulo="Ajustes de inventario">
      {lista.isPending ? <EsqueletoTabla /> : lista.error ? <MensajeError error={lista.error} /> : lista.filas.length === 0 ? <Vacio texto="Sin ajustes" /> : (
        <div className={estiloTabla.contenedor}>
          <table className={estiloTabla.tabla}>
            <thead><tr><th className={estiloTabla.th}>N.º</th><th className={estiloTabla.th}>Fecha</th><th className={estiloTabla.th}>Tipo</th><th className={estiloTabla.th}>Detalle</th><th className={estiloTabla.th}>Usuario</th><th className={estiloTabla.th}>Estado</th></tr></thead>
            <tbody>
              {lista.filas.map((a) => (
                <tr key={a.id} className={estiloTabla.fila}>
                  <td className={`${estiloTabla.td} font-mono text-xs`}>AJ-{a.numero}</td>
                  <td className={estiloTabla.td}>{fechaHora(a.created_at)}</td>
                  <td className={estiloTabla.td}>{TIPO_AJUSTE_TEXTO[a.tipo] ?? a.tipo}{a.motivo && <p className="text-xs text-tenue">{a.motivo}</p>}</td>
                  <td className={estiloTabla.td}>
                    <ul className="text-xs">{a.detalles.slice(0, 3).map((d) => <li key={d.id}><span className="font-mono">{d.sku}</span> {Number(d.diferencia) > 0 ? "+" : ""}{cantidad(d.diferencia)}{d.lote ? ` · ${d.lote}` : ""}</li>)}</ul>
                    {a.detalles.length > 3 && <p className="text-xs text-tenue">y {a.detalles.length - 3} más</p>}
                  </td>
                  <td className={estiloTabla.td}>{a.usuario}</td>
                  <td className={estiloTabla.td}><Insignia tono={a.estado === "APLICADO" ? "verde" : a.estado === "ANULADO" ? "rojo" : "gris"}>{a.estado.toLowerCase()}</Insignia></td>
                </tr>
              ))}
            </tbody>
          </table>
          <CargarMas visible={lista.hasNextPage} onClick={() => lista.fetchNextPage()} />
        </div>
      )}
    </Tarjeta>
  );
}

function PestanaTransferencias({ onOperar }: { onOperar: (t: Transferencia, op: "despachar" | "recibir") => void }) {
  const { id, cabecera, sesion } = useSucursal();
  const [direccion, setDireccion] = useState<"TODAS" | "ENVIADAS" | "RECIBIDAS">("TODAS");
  const lista = usePaginado(["transferencias", id, direccion], (cursor) =>
    ok(api.GET("/inventario/transferencias", { params: { header: cabecera, query: { direccion, limit: 20, cursor } } })));
  return (
    <Tarjeta titulo="Transferencias entre sucursales" acciones={
      <select aria-label="Dirección" value={direccion} onChange={(e) => setDireccion(e.target.value as typeof direccion)} className={estiloCampo}>
        <option value="TODAS">Todas</option><option value="ENVIADAS">Enviadas</option><option value="RECIBIDAS">Por recibir / recibidas</option>
      </select>
    }>
      {lista.isPending ? <EsqueletoTabla /> : lista.error ? <MensajeError error={lista.error} /> : lista.filas.length === 0 ? <Vacio texto="Sin transferencias" /> : (
        <div className={estiloTabla.contenedor}>
          <table className={estiloTabla.tabla}>
            <thead><tr><th className={estiloTabla.th}>N.º</th><th className={estiloTabla.th}>Ruta</th><th className={estiloTabla.th}>Productos</th><th className={estiloTabla.th}>Fechas</th><th className={estiloTabla.th}>Estado</th><th className={estiloTabla.th}><span className="sr-only">Acciones</span></th></tr></thead>
            <tbody>
              {lista.filas.map((t) => (
                <tr key={t.id} className={estiloTabla.fila}>
                  <td className={`${estiloTabla.td} font-mono text-xs`}>TR-{t.numero}</td>
                  <td className={estiloTabla.td}>{t.sucursal_origen.nombre} → {t.sucursal_destino.nombre}</td>
                  <td className={estiloTabla.td}><ul className="text-xs">{t.detalles.slice(0, 3).map((d) => <li key={d.id}>{d.nombre} · {cantidad(d.cantidad_enviada)}{d.cantidad_recibida ? ` (llegó ${cantidad(d.cantidad_recibida)})` : ""}</li>)}</ul></td>
                  <td className={`${estiloTabla.td} text-xs`}>Creada {fechaHora(t.created_at)}{t.enviado_en && <p>Enviada {fechaHora(t.enviado_en)}</p>}{t.recibido_en && <p>Recibida {fechaHora(t.recibido_en)}</p>}</td>
                  <td className={estiloTabla.td}><Insignia tono={TONO_TRANSFERENCIA[t.estado]}>{t.estado.replace("_", " ").toLowerCase()}</Insignia></td>
                  <td className={estiloTabla.td}>
                    {t.estado === "BORRADOR" && t.sucursal_origen.id === id && tienePermiso(sesion, "inventario.transferir") && <Boton variante="secundario" onClick={() => onOperar(t, "despachar")}>Despachar</Boton>}
                    {t.estado === "EN_TRANSITO" && t.sucursal_destino.id === id && tienePermiso(sesion, "inventario.recibir") && <Boton onClick={() => onOperar(t, "recibir")}>Recibir</Boton>}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          <CargarMas visible={lista.hasNextPage} onClick={() => lista.fetchNextPage()} />
        </div>
      )}
    </Tarjeta>
  );
}

function PestanaCompras({ onAnular }: { onAnular: (c: Compra) => void }) {
  const { id, cabecera, sesion } = useSucursal();
  const lista = usePaginado(["compras", id], (cursor) => ok(api.GET("/compras", { params: { header: cabecera, query: { limit: 20, cursor } } })));
  return (
    <Tarjeta titulo="Compras">
      {lista.isPending ? <EsqueletoTabla /> : lista.error ? <MensajeError error={lista.error} /> : lista.filas.length === 0 ? <Vacio texto="Sin compras registradas" /> : (
        <div className={estiloTabla.contenedor}>
          <table className={estiloTabla.tabla}>
            <thead><tr><th className={estiloTabla.th}>Documento</th><th className={estiloTabla.th}>Proveedor</th><th className={estiloTabla.th}>Emisión</th><th className={estiloTabla.th}>Productos</th><th className={`${estiloTabla.th} text-right`}>Total</th><th className={estiloTabla.th}>Estado</th><th className={estiloTabla.th}><span className="sr-only">Acciones</span></th></tr></thead>
            <tbody>
              {lista.filas.map((c) => (
                <tr key={c.id} className={estiloTabla.fila}>
                  <td className={estiloTabla.td}>{c.tipo_documento.replace("_", " ").toLowerCase()}{(c.serie || c.numero) && <p className="font-mono text-xs text-tenue">{[c.serie, c.numero].filter(Boolean).join("-")}</p>}</td>
                  <td className={estiloTabla.td}>{c.proveedor?.nombre ?? "—"}</td>
                  <td className={estiloTabla.td}>{fecha(c.fecha_emision)}</td>
                  <td className={estiloTabla.td}><ul className="text-xs">{c.detalles.slice(0, 3).map((d) => <li key={d.id}>{d.descripcion} · {cantidad(d.cantidad)}</li>)}</ul></td>
                  <td className={`${estiloTabla.td} text-right tabular-nums font-medium`}>{soles(c.total)}</td>
                  <td className={estiloTabla.td}><Insignia tono={c.estado === "REGISTRADA" ? "verde" : c.estado === "ANULADA" ? "rojo" : "gris"}>{c.estado.toLowerCase()}</Insignia></td>
                  <td className={estiloTabla.td}>{c.estado === "REGISTRADA" && tienePermiso(sesion, "compras.anular") && <button className="text-xs font-medium text-red-700 dark:text-red-400 hover:underline" onClick={() => onAnular(c)}>Anular</button>}</td>
                </tr>
              ))}
            </tbody>
          </table>
          <CargarMas visible={lista.hasNextPage} onClick={() => lista.fetchNextPage()} />
        </div>
      )}
    </Tarjeta>
  );
}
