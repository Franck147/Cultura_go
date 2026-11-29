"use client";

import { useState } from "react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { Eye, FileText, MessageCircle, Plus, Printer, Search, ShoppingBag, Trash2 } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { usePaginado, useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { avisar } from "@/lib/avisos";
import { fecha, fechaHora, hoyLima, soles } from "@/lib/formato";
import { BuscadorProducto, type StockVariante } from "@/components/buscador-producto";
import { Campo, FormularioAccion, Modal, aCantidad, aDinero, campo } from "@/components/formulario";
import { Boton, Cargando, EsqueletoTabla, Encabezado, Insignia, MensajeError, PaginacionCargarMas, Tarjeta, Vacio, estiloCampo, estiloTabla } from "@/components/ui";
import { PaginaAnimada } from "@/components/animacion";

type CotizacionResumen = components["schemas"]["CotizacionResumen"];
type Cotizacion = components["schemas"]["Cotizacion"];
type EstadoCot = components["schemas"]["EstadoCotizacion"];
type Empresa = components["schemas"]["Empresa"];

type LineaInput = { variante_id?: string; descripcion: string; cantidad: string; precio: string; descuento: string };

function tonoEstado(e: EstadoCot): "verde" | "azul" | "ambar" | "rojo" | "gris" {
  switch (e) {
    case "CONVERTIDA":
    case "ACEPTADA":
      return "verde";
    case "ENVIADA":
      return "azul";
    case "VENCIDA":
      return "ambar";
    case "RECHAZADA":
    case "ANULADA":
      return "rojo";
    default:
      return "gris";
  }
}

function NuevaCotizacionModal({ onCerrar }: { onCerrar: () => void }) {
  const { cabecera, sesion } = useSucursal();
  const puedeClientes = tienePermiso(sesion, "clientes.ver");
  const clientes = useQuery({
    queryKey: ["clientes-cotizacion"],
    enabled: puedeClientes,
    queryFn: () => ok(api.GET("/clientes", { params: { query: { activo: true, limit: 100 } } })),
  });
  const [clienteSelId, setClienteSelId] = useState("");
  const [clienteNombre, setClienteNombre] = useState("");
  const [clienteDoc, setClienteDoc] = useState("");
  const [clienteTel, setClienteTel] = useState("");
  const [vence, setVence] = useState("");
  const [descuentoGlobal, setDescuentoGlobal] = useState("0");
  const [obs, setObs] = useState("");
  const [terminos, setTerminos] = useState("Precios sujetos a disponibilidad de stock.");
  const [lineas, setLineas] = useState<LineaInput[]>([]);

  async function agregarProducto(v: StockVariante) {
    const desc = `${v.producto}${v.variante ? ` · ${v.variante}` : ""}`;
    let precio = "0.00";
    try {
      const p = await ok(api.GET("/productos/{id}", { params: { path: { id: v.producto_id }, header: cabecera } }));
      const varEncontrada = p.variantes.find((x) => x.id === v.variante_id);
      if (varEncontrada) precio = varEncontrada.precio_sucursal ?? varEncontrada.precio_venta;
    } catch {
      // mantiene 0.00 editable si falla la consulta
    }
    setLineas((prev) => [...prev, { variante_id: v.variante_id, descripcion: desc, cantidad: "1", precio, descuento: "0" }]);
  }

  const totalEst = lineas.reduce((s, l) => s + Math.max(0, Number(l.cantidad || 0) * Number(l.precio || 0) - Number(l.descuento || 0)), 0) - Number(descuentoGlobal || 0);

  const crear = useAccion(
    () =>
      ok(
        api.POST("/cotizaciones", {
          params: { header: cabecera },
          body: {
            cliente: clienteNombre.trim()
              ? {
                  tipo_documento: clienteDoc.trim().length === 8 ? "1" : clienteDoc.trim().length === 11 ? "6" : "0",
                  numero_documento: clienteDoc.trim() || "0",
                  nombre: clienteNombre.trim(),
                  guardar: false,
                }
              : undefined,
            cliente_telefono: clienteTel.trim() || undefined,
            fecha_vencimiento: vence || undefined,
            descuento_global: aDinero(descuentoGlobal || "0"),
            observaciones: obs.trim() || undefined,
            terminos: terminos.trim() || undefined,
            lineas: lineas.map((l) => ({
              variante_id: l.variante_id,
              descripcion: l.variante_id ? undefined : l.descripcion,
              cantidad: aCantidad(l.cantidad),
              precio_unitario: aDinero(l.precio),
              descuento: aDinero(l.descuento || "0"),
            })),
          },
        }),
      ),
    { invalidar: ["cotizaciones"], exito: (c) => `Cotización ${c.numero} creada`, alTerminar: onCerrar },
  );

  return (
    <Modal titulo="Nueva cotización" descripcion="Crea un presupuesto compartible por PDF o WhatsApp" onCerrar={onCerrar} ancho="max-w-4xl">
      <FormularioAccion onEnviar={() => crear.mutate(undefined)} onCancelar={onCerrar} enviando={crear.isPending} error={crear.error} textoEnviar="Guardar cotización">
        <div className="grid gap-4 sm:grid-cols-4">
          {puedeClientes && (clientes.data?.data.length ?? 0) > 0 && (
            <Campo etiqueta="Elegir cliente registrado" className="sm:col-span-4">
              <select
                value={clienteSelId}
                onChange={(e) => {
                  const idSel = e.target.value;
                  setClienteSelId(idSel);
                  const c = clientes.data?.data.find((x) => x.id === idSel);
                  if (c) {
                    setClienteNombre(c.nombre_razon_social);
                    setClienteDoc(c.numero_documento ?? "");
                    setClienteTel(c.telefono ?? "");
                  }
                }}
                className={campo}
              >
                <option value="">— Ingreso libre / cliente eventual —</option>
                {clientes.data!.data.map((c) => (
                  <option key={c.id} value={c.id}>
                    {c.nombre_razon_social} ({c.numero_documento})
                  </option>
                ))}
              </select>
            </Campo>
          )}
          <Campo etiqueta="Cliente (opcional)" className="sm:col-span-2">
            <input value={clienteNombre} onChange={(e) => setClienteNombre(e.target.value)} placeholder="Nombre o razón social" className={campo} />
          </Campo>
          <Campo etiqueta="DNI / RUC">
            <input value={clienteDoc} onChange={(e) => setClienteDoc(e.target.value)} maxLength={15} className={campo} />
          </Campo>
          <Campo etiqueta="WhatsApp / Teléfono">
            <input value={clienteTel} onChange={(e) => setClienteTel(e.target.value)} maxLength={20} placeholder="966..." className={campo} />
          </Campo>
          <Campo etiqueta="Válida hasta">
            <input type="date" min={hoyLima()} value={vence} onChange={(e) => setVence(e.target.value)} className={campo} />
          </Campo>
          <Campo etiqueta="Descuento global (S/)">
            <input inputMode="decimal" value={descuentoGlobal} onChange={(e) => setDescuentoGlobal(e.target.value)} className={campo} />
          </Campo>
          <Campo etiqueta="Observaciones" className="sm:col-span-2">
            <input value={obs} onChange={(e) => setObs(e.target.value)} maxLength={500} className={campo} />
          </Campo>
        </div>

        <BuscadorProducto onElegir={agregarProducto} />

        {lineas.length > 0 && (
          <div className="overflow-x-auto rounded-lg border border-borde">
            <table className="w-full text-sm">
              <thead className="bg-fondo text-left text-xs text-tenue">
                <tr>
                  <th className="px-3 py-2 font-medium">Producto</th>
                  <th className="px-3 py-2 font-medium">Cantidad</th>
                  <th className="px-3 py-2 font-medium">Precio</th>
                  <th className="px-3 py-2 font-medium">Desc.</th>
                  <th className="px-3 py-2 text-right font-medium">Total</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {lineas.map((l, i) => {
                  const sub = Math.max(0, Number(l.cantidad || 0) * Number(l.precio || 0) - Number(l.descuento || 0));
                  const upd = (c: Partial<LineaInput>) => setLineas(lineas.map((x, j) => (j === i ? { ...x, ...c } : x)));
                  return (
                    <tr key={`${l.variante_id ?? "lib"}-${i}`} className="border-t border-borde">
                      <td className="px-3 py-2 font-medium">{l.descripcion}</td>
                      <td className="px-3 py-2"><input required inputMode="decimal" value={l.cantidad} onChange={(e) => upd({ cantidad: e.target.value })} className={`${campo} w-20`} /></td>
                      <td className="px-3 py-2"><input required inputMode="decimal" value={l.precio} onChange={(e) => upd({ precio: e.target.value })} className={`${campo} w-24`} /></td>
                      <td className="px-3 py-2"><input inputMode="decimal" value={l.descuento} onChange={(e) => upd({ descuento: e.target.value })} className={`${campo} w-20`} /></td>
                      <td className="px-3 py-2 text-right tabular-nums">{soles(sub)}</td>
                      <td className="px-3 py-2">
                        <button type="button" onClick={() => setLineas(lineas.filter((_, j) => j !== i))} className="rounded p-1 text-tenue hover:text-red-600" aria-label="Quitar">
                          <Trash2 className="size-4" />
                        </button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}

        <Campo etiqueta="Términos y condiciones">
          <textarea rows={2} value={terminos} onChange={(e) => setTerminos(e.target.value)} className={campo} />
        </Campo>

        <div className="flex justify-end text-base font-semibold tabular-nums text-tinta">
          Total estimado: {soles(Math.max(0, totalEst))}
        </div>
      </FormularioAccion>
    </Modal>
  );
}

function DetalleCotizacionModal({ id, onCerrar }: { id: string; onCerrar: () => void }) {
  const { id: sucId, cabecera, sesion } = useSucursal();
  const qc = useQueryClient();
  const puedeConvertir = tienePermiso(sesion, "cotizaciones.convertir");
  const det = useQuery({ queryKey: ["cotizacion", id], queryFn: () => ok(api.GET("/cotizaciones/{id}", { params: { path: { id } } })) });
  const emp = useQuery({ queryKey: ["empresa"], queryFn: () => ok(api.GET("/empresa")) });
  const metodos = useQuery({
    queryKey: ["metodos-sucursal", sucId],
    enabled: puedeConvertir && !!sucId,
    queryFn: () => ok(api.GET("/sucursales/{id}/metodos-pago", { params: { path: { id: sucId } } })),
  });
  const [metodoId, setMetodoId] = useState("");
  const [convertirAbierto, setConvertirAbierto] = useState(false);

  const c: Cotizacion | undefined = det.data;
  const empresa: Empresa | undefined = emp.data;
  const metodoFinal = metodoId || metodos.data?.data.find((m) => m.habilitado)?.id || "";

  const convertir = useAccion(
    () =>
      ok(
        api.POST("/cotizaciones/{id}/convertir-venta", {
          params: { path: { id }, header: cabecera },
          body: {
            pagos: metodoFinal && c ? [{ metodo_pago_id: metodoFinal, monto: c.total }] : [],
          },
        }),
      ),
    {
      invalidar: ["cotizaciones", "ventas", "dashboard", "stock"],
      exito: (v) => `Venta ${v.numero_completo} generada`,
      alTerminar: () => {
        void qc.invalidateQueries({ queryKey: ["cotizacion", id] });
        setConvertirAbierto(false);
      },
    },
  );

  function imprimirHtml(cot: Cotizacion) {
    const cuentas = (empresa?.cuentas_cobro ?? []).filter((cc) => cc.activo);
    const w = window.open("", "_blank", "width=720,height=840");
    if (!w) {
      avisar("Permite ventanas emergentes para imprimir", "error");
      return;
    }
    const filasHtml = cot.lineas
      .map(
        (l) =>
          `<tr><td>${l.descripcion}</td><td style="text-align:right">${l.cantidad}</td><td style="text-align:right">${soles(l.precio_unitario)}</td><td style="text-align:right">${soles(l.total)}</td></tr>`,
      )
      .join("");
    const cuentasHtml =
      cuentas.length > 0
        ? `<h3>Cuentas para pagos y transferencias</h3><ul>${cuentas
            .map((cc) => `<li><strong>${cc.entidad}</strong> (${cc.titular}): ${cc.numero_cuenta || cc.telefono || ""}${cc.cci ? ` · CCI ${cc.cci}` : ""}</li>`)
            .join("")}</ul>`
        : "";
    w.document.write(`<!doctype html><html lang="es"><head><meta charset="utf-8"><title>${cot.numero}</title>
      <style>body{font-family:system-ui,sans-serif;padding:24px;color:#18201a}table{width:100%;border-collapse:collapse;margin:16px 0}th,td{border-bottom:1px solid #ddd;padding:8px 4px;text-align:left;font-size:13px}.tot{font-size:18px;font-weight:700;text-align:right}.barra{display:flex;justify-content:flex-end;gap:8px;margin-bottom:16px}.btn{background:#059669;color:#fff;border:none;border-radius:8px;padding:8px 14px;font-size:13px;font-weight:600;cursor:pointer}@media print{.no-print{display:none!important}}</style>
      </head><body>
      <div class="barra no-print"><button type="button" class="btn" onclick="window.print()">Imprimir / Guardar PDF</button></div>
      <h2>${empresa?.nombre_comercial ?? "Cultura Fit"} · Cotización ${cot.numero}</h2>
      <p>Fecha: ${fechaHora(cot.fecha_emision)}${cot.fecha_vencimiento ? ` · Válida hasta: ${fecha(cot.fecha_vencimiento)}` : ""}<br>
      Cliente: ${cot.cliente?.nombre ?? "Público general"}${cot.cliente?.numero_documento ? ` (${cot.cliente.numero_documento})` : ""}</p>
      <table><thead><tr><th>Descripción</th><th style="text-align:right">Cant.</th><th style="text-align:right">P. Unit.</th><th style="text-align:right">Total</th></tr></thead><tbody>${filasHtml}</tbody></table>
      <p class="tot">Total: ${soles(cot.total)}</p>
      ${cot.terminos ? `<p style="font-size:12px;color:#555">${cot.terminos}</p>` : ""}
      ${cuentasHtml}
      </body></html>`);
    w.document.close();
  }

  function compartirWhatsApp(cot: Cotizacion) {
    const tel = (cot.cliente?.telefono ?? "").replace(/[^0-9]/g, "");
    const pref = tel.length === 9 ? `51${tel}` : tel;
    const detalle = cot.lineas.map((l) => `• ${l.cantidad} x ${l.descripcion}: ${soles(l.total)}`).join("\n");
    const texto = `*${empresa?.nombre_comercial ?? "Cultura Fit"} · Cotización ${cot.numero}*\n${detalle}\n*Total: ${soles(cot.total)}*${cot.fecha_vencimiento ? `\nVálida hasta: ${fecha(cot.fecha_vencimiento)}` : ""}`;
    window.open(`https://wa.me/${pref}?text=${encodeURIComponent(texto)}`, "_blank", "noopener");
  }

  return (
    <Modal titulo={c ? `Cotización ${c.numero}` : "Cotización"} onCerrar={onCerrar} ancho="max-w-3xl">
      {det.isPending ? (
        <Cargando />
      ) : det.error || !c ? (
        <MensajeError error={det.error} />
      ) : (
        <div className="space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-borde bg-fondo p-4 text-sm">
            <div>
              <p className="font-semibold text-tinta">{c.cliente?.nombre ?? "Público general"}</p>
              <p className="text-xs text-tenue">{fechaHora(c.fecha_emision)} · {c.sucursal.nombre}</p>
            </div>
            <div className="flex items-center gap-2">
              <Insignia tono={tonoEstado(c.estado)}>{c.estado}</Insignia>
              <Boton variante="secundario" onClick={() => imprimirHtml(c)}><Printer className="size-4" /> Imprimir</Boton>
              <Boton variante="secundario" onClick={() => compartirWhatsApp(c)}><MessageCircle className="size-4" /> WhatsApp</Boton>
            </div>
          </div>

          <div className="overflow-x-auto rounded-xl border border-borde">
            <table className="w-full text-sm">
              <thead className="bg-fondo text-left text-xs text-tenue">
                <tr>
                  <th className="px-3 py-2 font-medium">Ítem</th>
                  <th className="px-3 py-2 text-right font-medium">Cant.</th>
                  <th className="px-3 py-2 text-right font-medium">Precio</th>
                  <th className="px-3 py-2 text-right font-medium">Total</th>
                </tr>
              </thead>
              <tbody>
                {c.lineas.map((l) => (
                  <tr key={l.id} className="border-t border-borde">
                    <td className="px-3 py-2 font-medium">{l.descripcion}</td>
                    <td className="px-3 py-2 text-right tabular-nums">{l.cantidad}</td>
                    <td className="px-3 py-2 text-right tabular-nums">{soles(l.precio_unitario)}</td>
                    <td className="px-3 py-2 text-right tabular-nums font-medium">{soles(l.total)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>

          <div className="flex flex-wrap items-center justify-between gap-3 border-t border-borde pt-3">
            <p className="text-lg font-semibold tabular-nums text-tinta">Total: {soles(c.total)}</p>
            {puedeConvertir && c.estado !== "CONVERTIDA" && c.estado !== "ANULADA" && c.estado !== "RECHAZADA" && (
              <Boton onClick={() => setConvertirAbierto((v) => !v)}>
                <ShoppingBag className="size-4" /> Convertir a venta
              </Boton>
            )}
          </div>

          {convertirAbierto && (
            <form
              onSubmit={(e) => {
                e.preventDefault();
                convertir.mutate(undefined);
              }}
              className="space-y-3 rounded-xl border border-marca/40 bg-marca-suave/40 p-4"
            >
              <p className="text-sm font-medium text-tinta">Registrar cobro y emitir ticket</p>
              {convertir.error !== null && <MensajeError error={convertir.error} />}
              <Campo etiqueta="Método de pago">
                <select value={metodoFinal} onChange={(e) => setMetodoId(e.target.value)} className={campo}>
                  {(metodos.data?.data ?? []).filter((m) => m.habilitado).map((m) => (
                    <option key={m.id} value={m.id}>{m.nombre}</option>
                  ))}
                </select>
              </Campo>
              <div className="flex justify-end gap-2">
                <Boton type="button" variante="secundario" onClick={() => setConvertirAbierto(false)}>Cancelar</Boton>
                <Boton type="submit" disabled={convertir.isPending}>Confirmar venta ({soles(c.total)})</Boton>
              </div>
            </form>
          )}
        </div>
      )}
    </Modal>
  );
}

export default function PaginaCotizaciones() {
  const { id: sucId, cabecera, sesion } = useSucursal();
  const puedeCrear = tienePermiso(sesion, "cotizaciones.crear");
  const [texto, setTexto] = useState("");
  const [q, setQ] = useState("");
  const [estado, setEstado] = useState<string>("");
  const [nueva, setNueva] = useState(false);
  const [detalleId, setDetalleId] = useState<string | null>(null);

  const lista = usePaginado(
    ["cotizaciones", sucId, q, estado],
    (cursor) =>
      ok(
        api.GET("/cotizaciones", {
          params: {
            header: cabecera,
            query: { q: q || undefined, estado: (estado || undefined) as EstadoCot | undefined, limit: 25, cursor },
          },
        }),
      ),
    !!sucId && tienePermiso(sesion, "cotizaciones.ver"),
  );

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Cotizaciones"
        descripcion="Presupuestos con cuentas de cobro, envío por WhatsApp y conversión directa a venta"
        acciones={puedeCrear ? <Boton onClick={() => setNueva(true)}><Plus className="size-4" /> Nueva cotización</Boton> : undefined}
      />

      <Tarjeta>
        <form className="mb-5 flex flex-wrap items-end gap-3" onSubmit={(e) => { e.preventDefault(); setQ(texto.trim()); }}>
          <label className="min-w-56 flex-1 space-y-1 text-xs text-tenue">
            Buscar
            <div className="relative">
              <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-tenue" />
              <input value={texto} onChange={(e) => setTexto(e.target.value)} placeholder="Número o cliente" className={`${estiloCampo} block w-full pl-9`} />
            </div>
          </label>
          <label className="space-y-1 text-xs text-tenue">
            Estado
            <select value={estado} onChange={(e) => setEstado(e.target.value)} className={`${estiloCampo} block`}>
              <option value="">Todos</option>
              <option value="ENVIADA">Enviada</option>
              <option value="ACEPTADA">Aceptada</option>
              <option value="CONVERTIDA">Convertida</option>
              <option value="BORRADOR">Borrador</option>
              <option value="VENCIDA">Vencida</option>
              <option value="RECHAZADA">Rechazada</option>
              <option value="ANULADA">Anulada</option>
            </select>
          </label>
          <Boton type="submit">Filtrar</Boton>
        </form>

        {lista.isPending ? (
          <EsqueletoTabla />
        ) : lista.error ? (
          <MensajeError error={lista.error} />
        ) : lista.filas.length === 0 ? (
          q || estado ? (
            <Vacio
              texto="No hay cotizaciones con esos filtros"
              accion={<Boton variante="secundario" onClick={() => { setTexto(""); setQ(""); setEstado(""); }}>Limpiar filtros</Boton>}
            />
          ) : (
            <Vacio
              icono={FileText}
              titulo="Crea tu primera cotización"
              texto="Arma un presupuesto, compártelo en PDF o por WhatsApp y conviértelo en venta cuando el cliente acepte."
              accion={puedeCrear && <Boton onClick={() => setNueva(true)}><Plus className="size-4" /> Nueva cotización</Boton>}
            />
          )
        ) : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead>
                <tr>
                  <th className={estiloTabla.th}>Número</th>
                  <th className={estiloTabla.th}>Fecha</th>
                  <th className={estiloTabla.th}>Cliente</th>
                  <th className={estiloTabla.th}>Estado</th>
                  <th className={`${estiloTabla.th} text-right`}>Total</th>
                  <th className={estiloTabla.th}><span className="sr-only">Ver</span></th>
                </tr>
              </thead>
              <tbody>
                {lista.filas.map((c: CotizacionResumen) => (
                  <tr key={c.id} className={estiloTabla.fila}>
                    <td className={`${estiloTabla.td} font-mono font-medium`}>{c.numero}</td>
                    <td className={`${estiloTabla.td} text-tenue`}>{fechaHora(c.fecha_emision)}</td>
                    <td className={estiloTabla.td}>{c.cliente_nombre ?? "Público general"}</td>
                    <td className={estiloTabla.td}><Insignia tono={tonoEstado(c.estado)}>{c.estado}</Insignia></td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-medium`}>{soles(c.total)}</td>
                    <td className={`${estiloTabla.td} text-right`}>
                      <button type="button" onClick={() => setDetalleId(c.id)} className="rounded p-1.5 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label={`Ver ${c.numero}`}>
                        <Eye className="size-4" />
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

      {nueva && <NuevaCotizacionModal onCerrar={() => setNueva(false)} />}
      {detalleId && <DetalleCotizacionModal id={detalleId} onCerrar={() => setDetalleId(null)} />}
    </PaginaAnimada>
  );
}
