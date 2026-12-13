"use client";

import { useMemo, useState } from "react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { Building2, ChevronDown, ChevronRight, Loader2 } from "lucide-react";
import { api, ErrorApi, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { avisar } from "@/lib/avisos";
import { cantidad, soles } from "@/lib/formato";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { uuidv7 } from "@/lib/uuid";
import { aCantidad, Campo, campo, Modal } from "@/components/formulario";
import { Boton, Cargando, ImagenSegura, Insignia, MensajeError, Vacio } from "@/components/ui";
import { InsigniaStock } from "@/app/(panel)/inventario/insignias";

type ModoEdicion = "agregar" | "fijar";
type AjusteDetalleCrear = components["schemas"]["AjusteCrear"]["detalles"][number];

const INVALIDAR_STOCK = [
  "stock",
  "stock-global",
  "productos",
  "productos-kpis",
  "postres",
  "reposicion",
  "lotes-por-vencer",
  "ajustes",
  "dashboard",
  "pos-productos",
  "reporte-productos-sucursales",
];

function parsearNumero(raw: string): number | null {
  const limpio = raw.trim().replace(",", ".");
  if (!limpio) return null;
  if (!/^[+-]?\d+(\.\d+)?$/.test(limpio)) return Number.NaN;
  const n = Number(limpio);
  return Number.isFinite(n) ? n : Number.NaN;
}

function redondear3(n: number) {
  return Math.round(n * 1000) / 1000;
}

function claveCelda(varianteId: string, sucursalId: string) {
  return `${varianteId}:${sucursalId}`;
}

export function ModalStockSucursales({
  productoId,
  nombreInicial,
  onCerrar,
}: {
  productoId: string;
  nombreInicial?: string;
  onCerrar: () => void;
}) {
  const qc = useQueryClient();
  const { id: sucursalActivaId, cabecera, sesion } = useSucursal();
  const puedeAjustar = tienePermiso(sesion, "inventario.ajustar");
  // Se ven todas las sedes, pero solo se editan las asignadas al usuario
  const propias = new Set((sesion?.perfil.sucursales ?? []).map((x) => x.id));

  const [modo, setModo] = useState<ModoEdicion>("agregar");
  const [cantidades, setCantidades] = useState<Record<string, string>>({});
  const [minimos, setMinimos] = useState<Record<string, string>>({});
  const [motivo, setMotivo] = useState("");
  const [mostrarLote, setMostrarLote] = useState(false);
  const [loteCodigo, setLoteCodigo] = useState("");
  const [loteVence, setLoteVence] = useState("");
  const [enviando, setEnviando] = useState(false);
  const [errorForm, setErrorForm] = useState<string | null>(null);

  const q = useQuery({
    queryKey: ["producto-stock-sucursales", productoId],
    // Sin sucursal activa el backend devuelve todas las sucursales asignadas al usuario
    queryFn: () =>
      ok(api.GET("/productos/{id}/stock-sucursales", { params: { path: { id: productoId } }, headers: { "X-Sin-Sucursal": "1" } })),
  });

  const prodQuery = useQuery({
    queryKey: ["producto-detalle-stock", productoId, sucursalActivaId],
    enabled: !!sucursalActivaId,
    queryFn: () =>
      ok(api.GET("/productos/{id}", { params: { header: cabecera, path: { id: productoId } } })),
  });

  const data = q.data;
  const prod = prodQuery.data;

  const { factores, primariaPorSku } = useMemo(() => {
    const mapFactores = new Map<string, number>();
    for (const pv of prod?.variantes ?? []) {
      const f = Number(pv.factor_sku);
      mapFactores.set(pv.id, Number.isFinite(f) && f > 0 ? f : 1);
    }

    const mapPrimaria = new Map<string, { varianteId: string; nombre: string }>();
    for (const v of data?.variantes ?? []) {
      if (!v.sku_id) continue;
      const factor = mapFactores.get(v.variante_id) ?? 1;
      const actual = mapPrimaria.get(v.sku_id);
      const nombre = v.variante || "Estándar";
      if (!actual || factor === 1) {
        if (!actual || (mapFactores.get(actual.varianteId) ?? 1) !== 1) {
          mapPrimaria.set(v.sku_id, { varianteId: v.variante_id, nombre });
        }
      }
    }

    return { factores: mapFactores, primariaPorSku: mapPrimaria };
  }, [prod, data]);

  const varianteEditable = (v: NonNullable<typeof data>["variantes"][number]) => {
    if (!puedeAjustar || !v.sku_id) return false;
    return primariaPorSku.get(v.sku_id)?.varianteId === v.variante_id;
  };

  const hayVarianteEditable = (data?.variantes ?? []).some((v) => varianteEditable(v));

  // Resumen en vivo de cambios válidos pendientes para habilitar el botón y mostrar contador
  const resumenCambios = useMemo(() => {
    if (!data || !puedeAjustar) return { totalSucursales: 0, hayCambios: false };
    const sucursalesTocadas = new Set<string>();

    for (const v of data.variantes) {
      if (!v.sku_id || primariaPorSku.get(v.sku_id)?.varianteId !== v.variante_id) continue;
      for (const suc of v.por_sucursal) {
        const key = claveCelda(v.variante_id, suc.sucursal_id);
        const rawCant = cantidades[key];
        if (rawCant !== undefined && rawCant.trim() !== "") {
          const n = parsearNumero(rawCant);
          if (n !== null && !Number.isNaN(n)) {
            const actual = Number(suc.disponible);
            const diff = modo === "agregar" ? n : n - actual;
            if (Math.abs(diff) > 1e-6) sucursalesTocadas.add(suc.sucursal_id);
          }
        }
        const rawMin = minimos[key];
        if (rawMin !== undefined) {
          const m = parsearNumero(rawMin);
          const actualMin = Number(suc.stock_minimo);
          if (m !== null && !Number.isNaN(m) && Math.abs(m - actualMin) > 1e-6) {
            sucursalesTocadas.add(suc.sucursal_id);
          }
        }
      }
    }

    return { totalSucursales: sucursalesTocadas.size, hayCambios: sucursalesTocadas.size > 0 };
  }, [data, puedeAjustar, primariaPorSku, cantidades, minimos, modo]);

  async function handleGuardar(e: React.FormEvent) {
    e.preventDefault();
    if (!data || !puedeAjustar || enviando) return;
    setErrorForm(null);

    type AjusteSucursal = {
      sucursalId: string;
      sucursalNombre: string;
      detalles: AjusteDetalleCrear[];
      clavesStock: string[];
    };
    type MinimoSucursal = {
      sucursalId: string;
      sucursalNombre: string;
      skuId: string;
      stockMinimo: string;
      clave: string;
    };

    const ajustesPorSucursal = new Map<string, AjusteSucursal>();
    const minimosACambiar: MinimoSucursal[] = [];
    const nombresSucursal = new Map<string, string>();

    const loteTrim = loteCodigo.trim();
    const loteObj = loteTrim ? { codigo: loteTrim, fecha_vencimiento: loteVence || undefined } : undefined;

    for (const v of data.variantes) {
      if (!v.sku_id || primariaPorSku.get(v.sku_id)?.varianteId !== v.variante_id) continue;
      const factor = factores.get(v.variante_id) ?? 1;
      const etiquetaVar = v.variante || "Estándar";

      for (const suc of v.por_sucursal) {
        nombresSucursal.set(suc.sucursal_id, suc.sucursal);
        const key = claveCelda(v.variante_id, suc.sucursal_id);

        const rawCant = cantidades[key];
        if (rawCant !== undefined && rawCant.trim() !== "") {
          const val = parsearNumero(rawCant);
          if (val === null || Number.isNaN(val)) {
            setErrorForm(`Cantidad inválida para ${etiquetaVar} en ${suc.sucursal}.`);
            return;
          }
          const actual = Number(suc.disponible);
          if (modo === "fijar" && val < 0) {
            setErrorForm(`El stock final en ${suc.sucursal} no puede ser negativo.`);
            return;
          }
          const diff = modo === "agregar" ? val : val - actual;
          if (Math.abs(diff) > 1e-6) {
            const actualGrupo = ajustesPorSucursal.get(suc.sucursal_id) ?? {
              sucursalId: suc.sucursal_id,
              sucursalNombre: suc.sucursal,
              detalles: [],
              clavesStock: [],
            };
            if (modo === "agregar") {
              const diffBase = redondear3(diff * factor);
              if (diffBase !== 0) {
                actualGrupo.detalles.push({
                  sku_id: v.sku_id,
                  diferencia: aCantidad(String(diffBase)),
                  lote: diffBase > 0 ? loteObj : undefined,
                });
                actualGrupo.clavesStock.push(key);
              }
            } else {
              const fisicaBase = redondear3(val * factor);
              actualGrupo.detalles.push({
                sku_id: v.sku_id,
                cantidad_fisica: aCantidad(String(fisicaBase)),
                lote: loteObj,
              });
              actualGrupo.clavesStock.push(key);
            }
            if (actualGrupo.detalles.length > 0) {
              ajustesPorSucursal.set(suc.sucursal_id, actualGrupo);
            }
          }
        }

        const rawMin = minimos[key];
        if (rawMin !== undefined) {
          const valMin = rawMin.trim() === "" ? 0 : parsearNumero(rawMin);
          if (valMin === null || Number.isNaN(valMin) || valMin < 0) {
            setErrorForm(`El stock mínimo en ${suc.sucursal} debe ser un número mayor o igual a 0.`);
            return;
          }
          const actualMin = Number(suc.stock_minimo);
          if (Math.abs(valMin - actualMin) > 1e-6) {
            const minBase = redondear3(valMin * factor);
            minimosACambiar.push({
              sucursalId: suc.sucursal_id,
              sucursalNombre: suc.sucursal,
              skuId: v.sku_id,
              stockMinimo: aCantidad(String(minBase)),
              clave: key,
            });
          }
        }
      }
    }

    if (ajustesPorSucursal.size === 0 && minimosACambiar.length === 0) {
      setErrorForm("Ingresa al menos un cambio de stock o stock mínimo.");
      return;
    }

    const sucursalesOrdenadas = Array.from(
      new Set([...ajustesPorSucursal.keys(), ...minimosACambiar.map((m) => m.sucursalId)]),
    );

    setEnviando(true);
    const clavesStockGuardadas: string[] = [];
    const clavesMinGuardadas: string[] = [];
    const sucursalesOk: string[] = [];

    try {
      for (const sid of sucursalesOrdenadas) {
        const ajuste = ajustesPorSucursal.get(sid);
        if (ajuste && ajuste.detalles.length > 0) {
          await ok(
            api.POST("/inventario/ajustes", {
              params: { header: { "X-Sucursal-Id": sid } },
              body: {
                id: uuidv7(),
                tipo: modo === "agregar" ? "AJUSTE" : "CONTEO_FISICO",
                motivo:
                  motivo.trim() ||
                  (modo === "agregar" ? "Actualización de stock por sucursal" : "Conteo de stock por sucursal"),
                aplicar: true,
                detalles: ajuste.detalles,
              },
            }),
          );
          clavesStockGuardadas.push(...ajuste.clavesStock);
        }

        const minsDeSede = minimosACambiar.filter((m) => m.sucursalId === sid);
        for (const m of minsDeSede) {
          await ok(
            api.PATCH("/inventario/stock/{sku_id}", {
              params: { path: { sku_id: m.skuId }, header: { "X-Sucursal-Id": sid } },
              body: { stock_minimo: m.stockMinimo },
            }),
          );
          clavesMinGuardadas.push(m.clave);
        }

        sucursalesOk.push(nombresSucursal.get(sid) ?? sid);
      }

      await Promise.all([
        qc.invalidateQueries({ queryKey: ["producto-stock-sucursales", productoId] }),
        ...INVALIDAR_STOCK.map((k) => qc.invalidateQueries({ queryKey: [k] })),
      ]);

      avisar(
        sucursalesOk.length === 1
          ? `Stock actualizado en ${sucursalesOk[0]}`
          : `Stock actualizado en ${sucursalesOk.length} sucursales`,
      );
      onCerrar();
    } catch (err) {
      if (
        err instanceof ErrorApi &&
        (err.message.toLowerCase().includes("lote") ||
          err.campos.some((c) => c.campo.toLowerCase().includes("lote")))
      ) {
        setMostrarLote(true);
      }
      const msg = err instanceof Error ? err.message : "No se pudo actualizar el stock";
      const sedeFallida = nombresSucursal.get(sucursalesOrdenadas[sucursalesOk.length] ?? "");
      setErrorForm(sedeFallida ? `Error en ${sedeFallida}: ${msg}` : msg);

      if (clavesStockGuardadas.length > 0 || clavesMinGuardadas.length > 0) {
        setCantidades((prev) => {
          const next = { ...prev };
          for (const k of clavesStockGuardadas) delete next[k];
          return next;
        });
        setMinimos((prev) => {
          const next = { ...prev };
          for (const k of clavesMinGuardadas) delete next[k];
          return next;
        });
        await Promise.all([
          qc.invalidateQueries({ queryKey: ["producto-stock-sucursales", productoId] }),
          ...INVALIDAR_STOCK.map((k) => qc.invalidateQueries({ queryKey: [k] })),
        ]);
      }
    } finally {
      setEnviando(false);
    }
  }

  return (
    <Modal
      titulo={data?.producto ?? nombreInicial ?? "Stock por sucursal"}
      descripcion={
        puedeAjustar
          ? "Consulta y actualiza el stock en cada una de tus sucursales"
          : "Disponibilidad consolidada en todas tus sucursales"
      }
      onCerrar={onCerrar}
      ancho="max-w-3xl"
    >
      {q.isPending ? (
        <Cargando />
      ) : q.error ? (
        <MensajeError error={q.error} />
      ) : !data ? null : (
        <form onSubmit={handleGuardar} className="space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-borde bg-superficie-alt/50 p-3">
            <div className="flex min-w-0 items-center gap-3">
              <ImagenSegura url={data.imagen_url} alt={data.producto} className="size-12 shrink-0 rounded-lg" />
              <div className="min-w-0">
                <p className="truncate font-semibold text-tinta">{data.producto}</p>
                <p className="text-xs text-tenue">
                  {data.variantes.length} variante(s) configurada(s)
                  {prod?.unidad_medida ? ` · Unidad: ${prod.unidad_medida}` : ""}
                </p>
              </div>
            </div>

            {puedeAjustar && hayVarianteEditable && (
              <div className="inline-flex rounded-lg border border-borde bg-superficie p-1 text-xs font-medium">
                <button
                  type="button"
                  onClick={() => {
                    setModo("agregar");
                    setCantidades({});
                    setErrorForm(null);
                  }}
                  className={`rounded-md px-2.5 py-1.5 transition-colors ${
                    modo === "agregar" ? "bg-marca text-white shadow-sm" : "text-tenue hover:text-tinta"
                  }`}
                >
                  Agregar / quitar (+/-)
                </button>
                <button
                  type="button"
                  onClick={() => {
                    setModo("fijar");
                    setCantidades({});
                    setErrorForm(null);
                  }}
                  className={`rounded-md px-2.5 py-1.5 transition-colors ${
                    modo === "fijar" ? "bg-marca text-white shadow-sm" : "text-tenue hover:text-tinta"
                  }`}
                >
                  Fijar stock exacto
                </button>
              </div>
            )}
          </div>

          {puedeAjustar && hayVarianteEditable && (
            <p className="text-xs text-tenue">
              {modo === "agregar"
                ? "Escribe cuántas unidades sumar (ej. 10) o restar (ej. -2) en cada sucursal."
                : "Escribe el stock final que debe quedar en cada sucursal (conteo físico)."}
            </p>
          )}

          {data.variantes.length === 0 ? (
            <Vacio texto="Este producto no tiene variantes configuradas." />
          ) : (
            <div className="space-y-4">
              {data.variantes.map((v) => {
                const editable = varianteEditable(v);
                const factor = factores.get(v.variante_id) ?? 1;
                const primaria = v.sku_id ? primariaPorSku.get(v.sku_id) : undefined;
                const comparteSku = !!(v.sku_id && primaria && primaria.varianteId !== v.variante_id);

                let totalProyectado = Number(v.total_disponible);
                let hayCambioVariante = false;
                if (editable) {
                  totalProyectado = v.por_sucursal.reduce((acc, suc) => {
                    const key = claveCelda(v.variante_id, suc.sucursal_id);
                    const actual = Number(suc.disponible);
                    const raw = cantidades[key];
                    if (raw === undefined || raw.trim() === "") return acc + actual;
                    const n = parsearNumero(raw);
                    if (n === null || Number.isNaN(n)) return acc + actual;
                    const nuevo = modo === "agregar" ? actual + n : n;
                    if (Math.abs(nuevo - actual) > 1e-6) hayCambioVariante = true;
                    return acc + nuevo;
                  }, 0);
                }

                return (
                  <div key={v.variante_id} className="rounded-xl border border-borde bg-superficie p-4">
                    <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
                      <div>
                        <p className="font-semibold text-tinta">{v.variante ?? "Estándar"}</p>
                        <p className="font-mono text-xs text-tenue">
                          SKU: {v.sku ?? "—"}
                          {factor !== 1 && ` · 1 und. = ${cantidad(String(factor))} und. base`}
                        </p>
                      </div>
                      <Insignia
                        tono={v.estado_global === "OK" ? "verde" : v.estado_global === "BAJO" ? "ambar" : "rojo"}
                      >
                        Total: {cantidad(v.total_disponible)}
                        {hayCambioVariante ? ` → ${cantidad(String(redondear3(totalProyectado)))}` : ""}
                      </Insignia>
                    </div>

                    {!v.sku_id && (
                      <p className="mb-3 rounded-lg border border-borde bg-superficie-alt/50 px-3 py-2 text-xs text-tenue">
                        {prod?.tipo === "COMBO"
                          ? "Los combos calculan su stock automáticamente a partir de sus componentes."
                          : "Este producto no maneja stock directo."}
                      </p>
                    )}

                    {comparteSku && (
                      <p className="mb-3 rounded-lg border border-borde bg-superficie-alt/50 px-3 py-2 text-xs text-tenue">
                        Comparte SKU ({v.sku}) con {primaria.nombre}. Actualiza su stock en esa presentación.
                      </p>
                    )}

                    <div className="space-y-2">
                      {v.por_sucursal.map((suc) => {
                        const key = claveCelda(v.variante_id, suc.sucursal_id);
                        const actual = Number(suc.disponible);
                        const rawCant = cantidades[key];
                        const parsedCant = rawCant !== undefined && rawCant.trim() !== "" ? parsearNumero(rawCant) : null;
                        const cantInvalida =
                          (parsedCant !== null && Number.isNaN(parsedCant)) ||
                          (modo === "fijar" && parsedCant !== null && parsedCant < 0);
                        const nuevoStock =
                          parsedCant !== null && !Number.isNaN(parsedCant)
                            ? modo === "agregar"
                              ? redondear3(actual + parsedCant)
                              : redondear3(parsedCant)
                            : null;
                        const diff = nuevoStock !== null ? redondear3(nuevoStock - actual) : 0;

                        const rawMin = minimos[key];
                        const parsedMin = rawMin !== undefined && rawMin.trim() !== "" ? parsearNumero(rawMin) : null;
                        const minInvalido = parsedMin !== null && (Number.isNaN(parsedMin) || parsedMin < 0);

                        return (
                          <div
                            key={suc.sucursal_id}
                            className="flex flex-col gap-2.5 rounded-lg border border-borde bg-superficie-alt/40 px-3 py-2.5 text-sm sm:flex-row sm:items-center sm:justify-between"
                          >
                            <div className="flex min-w-0 items-start gap-2.5">
                              <Building2 className="mt-0.5 size-4 shrink-0 text-marca" aria-hidden />
                              <div className="min-w-0">
                                <div className="flex flex-wrap items-center gap-1.5">
                                  <p className="font-medium text-tinta">{suc.sucursal}</p>
                                  {suc.sucursal_id === sucursalActivaId && (
                                    <span className="rounded bg-marca-suave px-1.5 py-0.5 text-[10px] font-medium text-marca">
                                      actual
                                    </span>
                                  )}
                                </div>
                                <div className="mt-0.5 flex flex-wrap items-center gap-x-2 gap-y-1 text-xs text-tenue">
                                  <span>
                                    Stock: <strong className="tabular-nums text-tinta">{cantidad(suc.disponible)}</strong>
                                  </span>
                                  <InsigniaStock estado={suc.estado_stock} />
                                  {!(editable && propias.has(suc.sucursal_id)) && <span>· Mín: {cantidad(suc.stock_minimo)}</span>}
                                  {suc.ubicacion && <span>· Ubic.: {suc.ubicacion}</span>}
                                  {suc.costo_promedio != null && <span>· Costo prom.: {soles(suc.costo_promedio)}</span>}
                                </div>
                              </div>
                            </div>

                            {editable && propias.has(suc.sucursal_id) && (
                              <div className="flex flex-wrap items-end gap-2 sm:shrink-0">
                                <label className="space-y-1 text-[11px] text-tenue">
                                  <span className="block">{modo === "agregar" ? "Agregar / quitar" : "Nuevo stock"}</span>
                                  <div className="flex items-center gap-1.5">
                                    <input
                                      inputMode="decimal"
                                      aria-label={`${modo === "agregar" ? "Agregar o quitar stock" : "Nuevo stock"} en ${suc.sucursal}`}
                                      placeholder={modo === "agregar" ? "+0" : "0"}
                                      value={modo === "agregar" ? (rawCant ?? "") : (rawCant ?? suc.disponible)}
                                      onChange={(ev) => {
                                        setErrorForm(null);
                                        setCantidades((prev) => ({ ...prev, [key]: ev.target.value }));
                                      }}
                                      className={`${campo} w-24 py-1.5 text-right tabular-nums ${
                                        cantInvalida ? "border-red-500 focus:border-red-500" : ""
                                      }`}
                                    />
                                    {nuevoStock !== null && !cantInvalida && Math.abs(diff) > 1e-6 && (
                                      <span
                                        className={`min-w-12 text-right text-xs font-semibold tabular-nums ${
                                          nuevoStock < 0
                                            ? "text-red-600 dark:text-red-400"
                                            : diff > 0
                                              ? "text-emerald-600 dark:text-emerald-400"
                                              : "text-amber-600 dark:text-amber-400"
                                        }`}
                                      >
                                        {modo === "agregar"
                                          ? `→ ${cantidad(String(nuevoStock))}`
                                          : `${diff > 0 ? "+" : ""}${cantidad(String(diff))}`}
                                      </span>
                                    )}
                                  </div>
                                </label>

                                <label className="space-y-1 text-[11px] text-tenue">
                                  <span className="block">Mín.</span>
                                  <input
                                    inputMode="decimal"
                                    aria-label={`Stock mínimo en ${suc.sucursal}`}
                                    placeholder="0"
                                    value={rawMin ?? suc.stock_minimo}
                                    onChange={(ev) => {
                                      setErrorForm(null);
                                      setMinimos((prev) => ({ ...prev, [key]: ev.target.value }));
                                    }}
                                    className={`${campo} w-20 py-1.5 text-right tabular-nums ${
                                      minInvalido ? "border-red-500 focus:border-red-500" : ""
                                    }`}
                                  />
                                </label>
                              </div>
                            )}
                          </div>
                        );
                      })}
                    </div>
                  </div>
                );
              })}
            </div>
          )}

          {puedeAjustar && hayVarianteEditable && (
            <div className="space-y-3 rounded-xl border border-borde bg-superficie-alt/30 p-3.5">
              <Campo etiqueta="Motivo (opcional)">
                <input
                  maxLength={300}
                  value={motivo}
                  onChange={(e) => setMotivo(e.target.value)}
                  placeholder="Ej.: Reposición, conteo físico, inventario inicial..."
                  className={campo}
                />
              </Campo>

              <div>
                <button
                  type="button"
                  onClick={() => setMostrarLote((prev) => !prev)}
                  className="inline-flex items-center gap-1 text-xs font-medium text-tenue hover:text-tinta"
                >
                  {mostrarLote ? <ChevronDown className="size-3.5" /> : <ChevronRight className="size-3.5" />}
                  ¿Registrar lote y vencimiento?
                </button>

                {mostrarLote && (
                  <div className="mt-2.5 grid gap-3 sm:grid-cols-2">
                    <Campo etiqueta="Código de lote" ayuda="Obligatorio solo para productos que controlan lotes.">
                      <input
                        maxLength={40}
                        value={loteCodigo}
                        onChange={(e) => setLoteCodigo(e.target.value)}
                        placeholder="Ej.: L-2026-01"
                        className={campo}
                      />
                    </Campo>
                    <Campo etiqueta="Vencimiento">
                      <input
                        type="date"
                        value={loteVence}
                        onChange={(e) => setLoteVence(e.target.value)}
                        disabled={!loteCodigo.trim()}
                        className={campo}
                      />
                    </Campo>
                  </div>
                )}
              </div>
            </div>
          )}

          {errorForm && <MensajeError error={new Error(errorForm)} />}

          <div className="flex justify-end gap-2 pt-2">
            <Boton type="button" variante="secundario" onClick={onCerrar} disabled={enviando}>
              Cerrar
            </Boton>
            {puedeAjustar && hayVarianteEditable && (
              <Boton type="submit" disabled={enviando || !resumenCambios.hayCambios}>
                {enviando && <Loader2 className="size-4 animate-spin" aria-hidden />}
                {resumenCambios.totalSucursales > 1
                  ? `Guardar en ${resumenCambios.totalSucursales} sucursales`
                  : "Guardar cambios"}
              </Boton>
            )}
          </div>
        </form>
      )}
    </Modal>
  );
}
