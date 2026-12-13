"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Trash2 } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { uuidv7 } from "@/lib/uuid";
import { cantidad, hoyLima, soles } from "@/lib/formato";
import { BuscadorProducto, type StockVariante } from "@/components/buscador-producto";
import { Campo, FormularioAccion, Modal, aCantidad, campo } from "@/components/formulario";

const INVALIDAR = [
  "dashboard",
  "stock",
  "stock-global",
  "producto-stock-sucursales",
  "reporte-productos-sucursales",
  "productos",
  "productos-kpis",
  "postres",
  "pos-productos",
  "reposicion",
  "lotes-por-vencer",
  "ajustes",
  "transferencias",
  "compras",
];

type TipoAjuste = components["schemas"]["TipoAjuste"];
type Transferencia = components["schemas"]["Transferencia"];
type Compra = components["schemas"]["Compra"];

const TIPOS_AJUSTE: { valor: TipoAjuste; texto: string; ayuda: string }[] = [
  { valor: "CONTEO_FISICO", texto: "Conteo físico", ayuda: "Escribe lo que contaste; el sistema calcula la diferencia" },
  { valor: "MERMA", texto: "Merma / daño", ayuda: "Unidades que salen del stock" },
  { valor: "VENCIMIENTO", texto: "Vencimiento", ayuda: "Unidades vencidas que se retiran" },
  { valor: "CONSUMO_INTERNO", texto: "Consumo interno", ayuda: "Muestras, degustaciones, uso de la tienda" },
  { valor: "AJUSTE", texto: "Ajuste manual", ayuda: "Positivo entra, negativo sale" },
];

function Quitar({ onClick }: { onClick: () => void }) {
  return <button type="button" onClick={onClick} className="rounded p-1 text-tenue hover:bg-fondo hover:text-red-700 dark:hover:text-red-400" aria-label="Quitar línea"><Trash2 className="size-4" /></button>;
}

function etiqueta(v: StockVariante) {
  return `${v.producto}${v.variante ? ` · ${v.variante}` : ""}`;
}

// ---------------------------------------------------------------- Ajustes

type LineaAjuste = { v: StockVariante; valor: string; lote: string; vence: string };

export function NuevoAjuste({ onCerrar }: { onCerrar: () => void }) {
  const { id: sucursalActiva, sesion } = useSucursal();
  const sucursales = (sesion?.perfil.sucursales ?? []).filter((s) => s.activo);
  const [sucursalId, setSucursalId] = useState(sucursalActiva || sucursales[0]?.id || "");
  const [tipo, setTipo] = useState<TipoAjuste>("CONTEO_FISICO");
  const [motivo, setMotivo] = useState("");
  const [lineas, setLineas] = useState<LineaAjuste[]>([]);
  const info = TIPOS_AJUSTE.find((t) => t.valor === tipo)!;
  const soloSalida = tipo === "MERMA" || tipo === "VENCIMIENTO" || tipo === "CONSUMO_INTERNO";

  const accion = useAccion(() => ok(api.POST("/inventario/ajustes", {
    params: { header: { "X-Sucursal-Id": sucursalId } },
    body: {
      id: uuidv7(), tipo, motivo: motivo || undefined, aplicar: true,
      detalles: lineas.map((l) => {
        const n = aCantidad(l.valor.replace("-", ""));
        const lote = l.lote ? { codigo: l.lote, fecha_vencimiento: l.vence || undefined } : undefined;
        if (tipo === "CONTEO_FISICO") return { sku_id: l.v.sku_id!, cantidad_fisica: n, lote };
        const negativo = soloSalida || l.valor.trim().startsWith("-");
        return { sku_id: l.v.sku_id!, diferencia: negativo ? `-${n}` : n, lote };
      }),
    },
  })), { invalidar: INVALIDAR, exito: (a) => `Ajuste AJ-${a.numero} aplicado`, alTerminar: onCerrar });

  return (
    <Modal titulo="Ajuste de inventario" descripcion="Las cantidades van en la unidad base del SKU (p. ej. servicios/scoops)" onCerrar={onCerrar} ancho="max-w-3xl">
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Aplicar ajuste">
        <div className="grid gap-4 sm:grid-cols-3">
          {sucursales.length > 0 && (
            <Campo etiqueta="Sucursal">
              <select
                value={sucursalId}
                onChange={(e) => {
                  setSucursalId(e.target.value);
                  setLineas([]);
                }}
                className={campo}
              >
                {sucursales.map((s) => (
                  <option key={s.id} value={s.id}>
                    {s.nombre}{s.id === sucursalActiva ? " (actual)" : ""}
                  </option>
                ))}
              </select>
            </Campo>
          )}
          <Campo etiqueta="Tipo" ayuda={info.ayuda}>
            <select value={tipo} onChange={(e) => setTipo(e.target.value as TipoAjuste)} className={campo}>
              {TIPOS_AJUSTE.map((t) => <option key={t.valor} value={t.valor}>{t.texto}</option>)}
            </select>
          </Campo>
          <Campo etiqueta="Motivo (opcional)" className={sucursales.length > 0 ? "" : "sm:col-span-2"}>
            <input maxLength={300} value={motivo} onChange={(e) => setMotivo(e.target.value)} className={campo} />
          </Campo>
        </div>
        <BuscadorProducto soloConSku sucursalId={sucursalId} onElegir={(v) => !lineas.some((l) => l.v.sku_id === v.sku_id) && setLineas([...lineas, { v, valor: "", lote: "", vence: "" }])} />
        {lineas.length > 0 && (
          <div className="overflow-x-auto rounded-lg border border-borde">
            <table className="w-full text-sm">
              <thead className="bg-fondo text-left text-xs text-tenue"><tr>
                <th className="px-3 py-2 font-medium">SKU</th><th className="px-3 py-2 text-right font-medium">En sistema</th>
                <th className="px-3 py-2 font-medium">{tipo === "CONTEO_FISICO" ? "Contado" : soloSalida ? "Sale" : "Diferencia (±)"}</th>
                <th className="px-3 py-2 font-medium">Lote (si aplica)</th><th className="px-3 py-2 font-medium">Vence</th><th />
              </tr></thead>
              <tbody>
                {lineas.map((l, i) => {
                  const upd = (c: Partial<LineaAjuste>) => setLineas(lineas.map((x, j) => (j === i ? { ...x, ...c } : x)));
                  return (
                    <tr key={l.v.sku_id} className="border-t border-borde">
                      <td className="px-3 py-2"><p className="font-medium">{etiqueta(l.v)}</p><p className="font-mono text-xs text-tenue">{l.v.sku}</p></td>
                      <td className="px-3 py-2 text-right tabular-nums">{cantidad(l.v.cantidad_base)}</td>
                      <td className="px-3 py-2"><input required inputMode="decimal" aria-label="Cantidad" value={l.valor} onChange={(e) => upd({ valor: e.target.value })} className={`${campo} w-24`} /></td>
                      <td className="px-3 py-2"><input maxLength={40} aria-label="Lote" value={l.lote} onChange={(e) => upd({ lote: e.target.value })} className={`${campo} w-28`} /></td>
                      <td className="px-3 py-2"><input type="date" aria-label="Vencimiento del lote" value={l.vence} onChange={(e) => upd({ vence: e.target.value })} className={`${campo} w-36`} disabled={!l.lote} /></td>
                      <td className="px-3 py-2"><Quitar onClick={() => setLineas(lineas.filter((_, j) => j !== i))} /></td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
        <p className="text-xs text-tenue">En un conteo con lote, la diferencia se calcula contra el saldo de ese lote. Las entradas de un SKU con lotes exigen el lote.</p>
      </FormularioAccion>
    </Modal>
  );
}

// ---------------------------------------------------------------- Ingreso de stock

type LineaIngreso = { v: StockVariante; cantidad: string; lote: string; vence: string };

/**
 * Ingreso rápido de mercadería en la sucursal activa: escanear o buscar,
 * poner cuánto llegó y listo. Solo suma stock (lo puede usar el cajero); para
 * retirar o corregir a la baja está el ajuste completo del almacenero.
 */
export function IngresarStock({ onCerrar }: { onCerrar: () => void }) {
  const { id: sucursalId, sesion } = useSucursal();
  const nombreSucursal = sesion?.perfil.sucursales.find((s) => s.id === sucursalId)?.nombre ?? "esta sucursal";
  const [motivo, setMotivo] = useState("Recepción de mercadería");
  const [lineas, setLineas] = useState<LineaIngreso[]>([]);
  const invalida = lineas.some((l) => !(Number(l.cantidad.replace(",", ".")) > 0));

  const accion = useAccion(() => ok(api.POST("/inventario/ajustes", {
    params: { header: { "X-Sucursal-Id": sucursalId } },
    body: {
      id: uuidv7(), tipo: "AJUSTE", motivo: motivo.trim() || "Ingreso de stock", aplicar: true,
      detalles: lineas.map((l) => ({
        sku_id: l.v.sku_id!,
        diferencia: aCantidad(l.cantidad),
        lote: l.lote ? { codigo: l.lote, fecha_vencimiento: l.vence || undefined } : undefined,
      })),
    },
  })), { invalidar: INVALIDAR, exito: (a) => `Stock ingresado (AJ-${a.numero})`, alTerminar: onCerrar });

  function agregar(v: StockVariante) {
    const i = lineas.findIndex((l) => l.v.sku_id === v.sku_id);
    // Escanear dos veces el mismo producto suma una unidad más
    if (i >= 0) setLineas(lineas.map((l, j) => (j === i ? { ...l, cantidad: String((Number(l.cantidad) || 0) + 1) } : l)));
    else setLineas([...lineas, { v, cantidad: "1", lote: "", vence: "" }]);
  }

  return (
    <Modal titulo="Ingresar stock" descripcion={`Mercadería que llegó a ${nombreSucursal}. Solo suma al stock.`} onCerrar={onCerrar} ancho="max-w-2xl">
      <FormularioAccion
        onEnviar={() => accion.mutate(undefined)}
        onCancelar={onCerrar}
        enviando={accion.isPending}
        deshabilitado={lineas.length === 0 || invalida}
        error={accion.error}
        textoEnviar={lineas.length > 0 ? `Ingresar ${lineas.length} producto(s)` : "Ingresar"}
      >
        <BuscadorProducto soloConSku sucursalId={sucursalId} onElegir={agregar} />
        {lineas.length === 0 ? (
          <p className="rounded-lg border border-dashed border-borde px-4 py-6 text-center text-sm text-tenue">Escanea el código de barras o busca el producto que llegó.</p>
        ) : (
          <ul className="divide-y divide-borde rounded-lg border border-borde">
            {lineas.map((l, i) => {
              const upd = (c: Partial<LineaIngreso>) => setLineas(lineas.map((x, j) => (j === i ? { ...x, ...c } : x)));
              return (
                <li key={l.v.sku_id} className="flex flex-wrap items-center gap-3 px-3 py-2.5">
                  <div className="min-w-0 flex-1">
                    <p className="truncate font-medium">{etiqueta(l.v)}</p>
                    <p className="text-xs text-tenue">Hay {cantidad(l.v.cantidad_base)} · llegarían a {cantidad(String(Number(l.v.cantidad_base) + (Number(l.cantidad.replace(",", ".")) || 0)))}</p>
                  </div>
                  <label className="flex items-center gap-1.5 text-xs text-tenue">
                    + <input required autoFocus inputMode="decimal" aria-label="Cantidad que llegó" value={l.cantidad} onChange={(e) => upd({ cantidad: e.target.value.replace("-", "") })} className={`${campo} w-20 text-right font-semibold`} />
                  </label>
                  <input maxLength={40} aria-label="Lote (opcional)" placeholder="Lote (opc.)" value={l.lote} onChange={(e) => upd({ lote: e.target.value })} className={`${campo} w-28`} />
                  {l.lote && <input type="date" aria-label="Vencimiento del lote" value={l.vence} onChange={(e) => upd({ vence: e.target.value })} className={`${campo} w-36`} />}
                  <Quitar onClick={() => setLineas(lineas.filter((_, j) => j !== i))} />
                </li>
              );
            })}
          </ul>
        )}
        <Campo etiqueta="Motivo">
          <input maxLength={300} value={motivo} onChange={(e) => setMotivo(e.target.value)} className={campo} />
        </Campo>
      </FormularioAccion>
    </Modal>
  );
}

// ---------------------------------------------------------------- Transferencias

type LineaTransferencia = { v: StockVariante; cantidad: string };

export function NuevaTransferencia({ onCerrar }: { onCerrar: () => void }) {
  const { id: origen, cabecera, sesion } = useSucursal();
  // Todas las sedes de la empresa: el almacenero asignado a una sola sede también envía a las demás
  const sedes = useQuery({ queryKey: ["sucursales-lista"], queryFn: () => ok(api.GET("/sucursales", { params: { query: { todas: true } } })) });
  const destinos = (sedes.data?.data ?? sesion?.perfil.sucursales ?? []).filter((s) => s.id !== origen && s.activo);
  const [elegido, setDestino] = useState("");
  const destino = destinos.some((s) => s.id === elegido) ? elegido : (destinos[0]?.id ?? "");
  const [obs, setObs] = useState("");
  const [despachar, setDespachar] = useState(true);
  const [lineas, setLineas] = useState<LineaTransferencia[]>([]);

  const accion = useAccion(() => ok(api.POST("/inventario/transferencias", {
    params: { header: cabecera },
    body: {
      id: uuidv7(), sucursal_destino_id: destino, observaciones: obs || undefined, despachar,
      detalles: lineas.map((l) => ({ sku_id: l.v.sku_id!, cantidad: aCantidad(l.cantidad) })),
    },
  })), { invalidar: INVALIDAR, exito: (t) => `Transferencia TR-${t.numero} ${t.estado === "EN_TRANSITO" ? "despachada" : "guardada"}`, alTerminar: onCerrar });

  return (
    <Modal titulo="Nueva transferencia" descripcion="Envía stock a otra sucursal (salida FEFO por lotes)" onCerrar={onCerrar} ancho="max-w-2xl">
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar={despachar ? "Despachar" : "Guardar borrador"}>
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Sucursal de destino">
            <select required value={destino} onChange={(e) => setDestino(e.target.value)} className={campo}>
              {destinos.map((s) => <option key={s.id} value={s.id}>{s.nombre}</option>)}
            </select>
          </Campo>
          <Campo etiqueta="Observaciones (opcional)"><input maxLength={300} value={obs} onChange={(e) => setObs(e.target.value)} className={campo} /></Campo>
        </div>
        <BuscadorProducto soloConSku onElegir={(v) => !lineas.some((l) => l.v.sku_id === v.sku_id) && setLineas([...lineas, { v, cantidad: "" }])} />
        {lineas.length > 0 && (
          <ul className="divide-y divide-borde rounded-lg border border-borde">
            {lineas.map((l, i) => (
              <li key={l.v.sku_id} className="flex items-center justify-between gap-3 px-3 py-2 text-sm">
                <div className="min-w-0"><p className="font-medium">{etiqueta(l.v)}</p><p className="text-xs text-tenue">Disponible {cantidad(l.v.cantidad_base)} (unidad base)</p></div>
                <div className="flex items-center gap-2">
                  <input required inputMode="decimal" aria-label="Cantidad a enviar" placeholder="0" value={l.cantidad}
                    onChange={(e) => setLineas(lineas.map((x, j) => (j === i ? { ...x, cantidad: e.target.value } : x)))} className={`${campo} w-24`} />
                  <Quitar onClick={() => setLineas(lineas.filter((_, j) => j !== i))} />
                </div>
              </li>
            ))}
          </ul>
        )}
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={despachar} onChange={(e) => setDespachar(e.target.checked)} className="size-4 accent-marca" /> Despachar ahora (descuenta el stock de esta sucursal)
        </label>
      </FormularioAccion>
    </Modal>
  );
}

export function OperarTransferencia({ transferencia, operacion, onCerrar }: { transferencia: Transferencia; operacion: "despachar" | "recibir"; onCerrar: () => void }) {
  const { cabecera } = useSucursal();
  const [recibidos, setRecibidos] = useState<Record<string, string>>(
    Object.fromEntries(transferencia.detalles.map((d) => [d.id, d.cantidad_enviada])),
  );
  const accion = useAccion(() => operacion === "despachar"
    ? ok(api.POST("/inventario/transferencias/{id}/despachar", { params: { path: { id: transferencia.id }, header: cabecera } }))
    : ok(api.POST("/inventario/transferencias/{id}/recibir", {
      params: { path: { id: transferencia.id }, header: cabecera },
      body: { recibidos: transferencia.detalles.map((d) => ({ detalle_id: d.id, cantidad_recibida: aCantidad(recibidos[d.id] ?? "0") })) },
    })),
  { invalidar: INVALIDAR, exito: (t) => `TR-${t.numero}: ${t.estado.replace("_", " ").toLowerCase()}`, alTerminar: onCerrar });

  return (
    <Modal titulo={`${operacion === "despachar" ? "Despachar" : "Recibir"} TR-${transferencia.numero}`}
      descripcion={`${transferencia.sucursal_origen.nombre} → ${transferencia.sucursal_destino.nombre}`} onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar={operacion === "despachar" ? "Despachar" : "Confirmar recepción"}>
        <ul className="divide-y divide-borde rounded-lg border border-borde text-sm">
          {transferencia.detalles.map((d) => (
            <li key={d.id} className="flex items-center justify-between gap-3 px-3 py-2">
              <div className="min-w-0"><p className="font-medium">{d.nombre}</p><p className="font-mono text-xs text-tenue">{d.sku}{d.lote ? ` · lote ${d.lote}` : ""}</p></div>
              {operacion === "recibir" ? (
                <label className="flex items-center gap-2 text-xs text-tenue">Llegó
                  <input inputMode="decimal" aria-label={`Cantidad recibida de ${d.nombre}`} value={recibidos[d.id] ?? ""}
                    onChange={(e) => setRecibidos({ ...recibidos, [d.id]: e.target.value })} className={`${campo} w-24`} />
                  <span>de {cantidad(d.cantidad_enviada)}</span>
                </label>
              ) : <span className="tabular-nums">{cantidad(d.cantidad_enviada)}</span>}
            </li>
          ))}
        </ul>
        {operacion === "recibir" && <p className="text-xs text-tenue">Si llegó menos de lo enviado, la transferencia queda como recibida parcialmente.</p>}
      </FormularioAccion>
    </Modal>
  );
}

// ---------------------------------------------------------------- Compras

type TipoDoc = components["schemas"]["CompraCrear"]["tipo_documento"];
type LineaCompra = { v: StockVariante; cantidad: string; costo: string; lote: string; vence: string };

export function NuevaCompra({ onCerrar }: { onCerrar: () => void }) {
  const { cabecera, sesion } = useSucursal();
  const puedeProveedores = tienePermiso(sesion, "proveedores.gestionar");
  const proveedores = useQuery({
    queryKey: ["proveedores"], enabled: puedeProveedores,
    queryFn: () => ok(api.GET("/proveedores", { params: { query: { activo: true, limit: 200 } } })),
  });
  const [proveedor, setProveedor] = useState("");
  const [tipoDoc, setTipoDoc] = useState<TipoDoc>("FACTURA");
  const [condicionPago, setCondicionPago] = useState<"CONTADO" | "CREDITO">("CONTADO");
  const [fechaVencimiento, setFechaVencimiento] = useState("");
  const [serie, setSerie] = useState("");
  const [numero, setNumero] = useState("");
  const [fecha, setFecha] = useState(hoyLima());
  const [lineas, setLineas] = useState<LineaCompra[]>([]);

  const total = lineas.reduce((s, l) => s + Math.round(Number(l.cantidad || 0) * Number(l.costo || 0) * 100) / 100, 0);

  const accion = useAccion(() => ok(api.POST("/compras", {
    params: { header: cabecera },
    body: {
      id: uuidv7(), proveedor_id: proveedor || undefined, tipo_documento: tipoDoc, serie: serie || undefined, numero: numero || undefined,
      fecha_emision: fecha, fecha_vencimiento: condicionPago === "CREDITO" && fechaVencimiento ? fechaVencimiento : undefined,
      registrar: true, moneda: "PEN", condicion_pago: condicionPago, origen: "MANUAL",
      generar_cuenta_por_pagar: condicionPago === "CREDITO" && !!proveedor,
      detalles: lineas.map((l) => ({
        variante_id: l.v.variante_id, cantidad: aCantidad(l.cantidad), costo_unitario: l.costo.replace(",", "."),
        codigo_lote: l.lote || undefined, fecha_vencimiento: l.vence || undefined, actualizar_costo: true,
      })),
    },
  })), { invalidar: [...INVALIDAR, "cxp"], exito: (c) => `Compra registrada por ${soles(c.total)}`, alTerminar: onCerrar });

  return (
    <Modal titulo="Registrar compra" descripcion="Ingresa la mercadería al stock con su costo y lote" onCerrar={onCerrar} ancho="max-w-4xl">
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Registrar compra">
        <div className="grid gap-4 sm:grid-cols-4">
          <Campo etiqueta="Proveedor" className="sm:col-span-2">
            <select value={proveedor} onChange={(e) => setProveedor(e.target.value)} className={campo} disabled={!puedeProveedores}>
              <option value="">— Sin proveedor —</option>
              {(proveedores.data?.data ?? []).map((p) => <option key={p.id} value={p.id}>{p.razon_social}</option>)}
            </select>
          </Campo>
          <Campo etiqueta="Documento">
            <select value={tipoDoc} onChange={(e) => setTipoDoc(e.target.value as TipoDoc)} className={campo}>
              <option value="FACTURA">Factura</option><option value="BOLETA">Boleta</option><option value="NOTA_VENTA">Nota de venta</option>
              <option value="GUIA_REMISION">Guía de remisión</option><option value="SIN_DOCUMENTO">Sin documento</option>
            </select>
          </Campo>
          <Campo etiqueta="Fecha de emisión"><input type="date" required value={fecha} onChange={(e) => setFecha(e.target.value)} className={campo} /></Campo>
          <Campo etiqueta="Serie"><input maxLength={4} value={serie} onChange={(e) => setSerie(e.target.value.toUpperCase())} className={campo} placeholder="F001" /></Campo>
          <Campo etiqueta="Número"><input maxLength={20} value={numero} onChange={(e) => setNumero(e.target.value)} className={campo} /></Campo>
          <Campo etiqueta="Condición de pago">
            <select value={condicionPago} onChange={(e) => setCondicionPago(e.target.value as "CONTADO" | "CREDITO")} className={campo}>
              <option value="CONTADO">Contado</option>
            </select>
          </Campo>
          {condicionPago === "CREDITO" && (
            <Campo etiqueta="Vencimiento"><input type="date" value={fechaVencimiento} onChange={(e) => setFechaVencimiento(e.target.value)} className={campo} /></Campo>
          )}
        </div>
        <BuscadorProducto onElegir={(v) => !lineas.some((l) => l.v.variante_id === v.variante_id) && setLineas([...lineas, { v, cantidad: "", costo: v.costo_promedio ?? "", lote: "", vence: "" }])} />
        {lineas.length > 0 && (
          <div className="overflow-x-auto rounded-lg border border-borde">
            <table className="w-full text-sm">
              <thead className="bg-fondo text-left text-xs text-tenue"><tr>
                <th className="px-3 py-2 font-medium">Producto</th><th className="px-3 py-2 font-medium">Cantidad</th><th className="px-3 py-2 font-medium">Costo unit.</th>
                <th className="px-3 py-2 font-medium">Lote</th><th className="px-3 py-2 font-medium">Vence</th><th className="px-3 py-2 text-right font-medium">Subtotal</th><th />
              </tr></thead>
              <tbody>
                {lineas.map((l, i) => {
                  const upd = (c: Partial<LineaCompra>) => setLineas(lineas.map((x, j) => (j === i ? { ...x, ...c } : x)));
                  return (
                    <tr key={l.v.variante_id} className="border-t border-borde">
                      <td className="px-3 py-2 font-medium">{etiqueta(l.v)}</td>
                      <td className="px-3 py-2"><input required inputMode="decimal" aria-label="Cantidad" value={l.cantidad} onChange={(e) => upd({ cantidad: e.target.value })} className={`${campo} w-20`} /></td>
                      <td className="px-3 py-2"><input required inputMode="decimal" aria-label="Costo unitario" value={l.costo} onChange={(e) => upd({ costo: e.target.value })} className={`${campo} w-24`} /></td>
                      <td className="px-3 py-2"><input maxLength={40} aria-label="Lote" value={l.lote} onChange={(e) => upd({ lote: e.target.value })} className={`${campo} w-24`} /></td>
                      <td className="px-3 py-2"><input type="date" aria-label="Vencimiento" value={l.vence} onChange={(e) => upd({ vence: e.target.value })} className={`${campo} w-36`} /></td>
                      <td className="px-3 py-2 text-right tabular-nums">{soles(Number(l.cantidad || 0) * Number(l.costo || 0))}</td>
                      <td className="px-3 py-2"><Quitar onClick={() => setLineas(lineas.filter((_, j) => j !== i))} /></td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
        <div className="ml-auto w-full max-w-xs space-y-1 text-sm tabular-nums">
          <div className="flex justify-between border-t border-borde pt-1 font-semibold"><span>Total estimado</span><span>{soles(total)}</span></div>
        </div>
        <p className="text-xs text-tenue">Los productos con lotes exigen código de lote. El servidor recalcula los totales.</p>
      </FormularioAccion>
    </Modal>
  );
}

export function AnularCompra({ compra, onCerrar }: { compra: Compra; onCerrar: () => void }) {
  const { cabecera } = useSucursal();
  const [motivo, setMotivo] = useState("");
  const accion = useAccion(() => ok(api.POST("/compras/{id}/anular", { params: { path: { id: compra.id }, header: cabecera }, body: { motivo } })),
    { invalidar: INVALIDAR, exito: "Compra anulada y stock revertido", alTerminar: onCerrar });
  return (
    <Modal titulo="Anular compra" descripcion={`${compra.proveedor?.nombre ?? "Sin proveedor"} · ${soles(compra.total)}. Falla si ese stock ya se vendió.`} onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Anular compra" peligro>
        <Campo etiqueta="Motivo"><input required minLength={3} value={motivo} onChange={(e) => setMotivo(e.target.value)} className={campo} /></Campo>
      </FormularioAccion>
    </Modal>
  );
}

