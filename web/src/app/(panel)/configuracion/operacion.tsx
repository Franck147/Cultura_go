"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Pencil, Plus, Printer, Trash2 } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { fechaHora } from "@/lib/formato";
import { Campo, FormularioAccion, Modal, campo } from "@/components/formulario";
import { Boton, Cargando, Insignia, MensajeError, Tarjeta, Vacio, estiloTabla } from "@/components/ui";

type Serie = components["schemas"]["Serie"];
type Dispositivo = components["schemas"]["DispositivoDetalle"];
type Impresora = components["schemas"]["Impresora"];
type ConexionImp = components["schemas"]["TipoConexionImpresora"];

export function SeccionOperacion() {
  const { id: sucursalId, cabecera, sesion } = useSucursal();
  const puedeSeries = tienePermiso(sesion, "series.gestionar");
  const puedeImpresoras = tienePermiso(sesion, "impresoras.configurar");
  // Los dispositivos POS (vincular, bloquear) son solo de administración.
  const puedeDispositivos = tienePermiso(sesion, "sucursales.gestionar");

  const [modalSerie, setModalSerie] = useState<{ item?: Serie } | null>(null);
  const [modalImp, setModalImp] = useState<{ item?: Impresora } | null>(null);

  const series = useQuery({
    queryKey: ["series", sucursalId],
    enabled: puedeSeries && !!sucursalId,
    queryFn: () => ok(api.GET("/series", { params: { header: cabecera } })),
  });
  const cajas = useQuery({
    queryKey: ["cajas", sucursalId],
    enabled: !!sucursalId,
    queryFn: () => ok(api.GET("/cajas", { params: { header: cabecera } })),
  });
  const dispositivos = useQuery({
    queryKey: ["dispositivos", sucursalId],
    enabled: puedeImpresoras && !!sucursalId,
    queryFn: () => ok(api.GET("/dispositivos", { params: { header: cabecera } })),
  });
  const impresoras = useQuery({
    queryKey: ["impresoras", sucursalId],
    enabled: puedeImpresoras && !!sucursalId,
    queryFn: () => ok(api.GET("/impresoras", { params: { header: cabecera } })),
  });

  const toggleDispositivo = useAccion(
    (d: Dispositivo) =>
      ok(api.PATCH("/dispositivos/{id}", { params: { path: { id: d.id } }, body: { activo: !d.activo } })),
    { invalidar: ["dispositivos"], exito: "Estado del dispositivo actualizado" },
  );

  const eliminarImpresora = useAccion(
    (id: string) => ok(api.DELETE("/impresoras/{id}", { params: { path: { id }, header: cabecera } })),
    { invalidar: ["impresoras"], exito: "Impresora eliminada" },
  );

  return (
    <div className="space-y-6">
      {puedeSeries && (
        <Tarjeta
          titulo="Series y correlativos de tickets"
          acciones={<Boton onClick={() => setModalSerie({})}><Plus className="size-4" /> Nueva serie</Boton>}
        >
          {series.isPending ? <Cargando /> : series.error ? <MensajeError error={series.error} /> : (
            <div className={estiloTabla.contenedor}>
              <table className={estiloTabla.tabla}>
                <thead>
                  <tr>
                    <th className={estiloTabla.th}>Serie</th>
                    <th className={estiloTabla.th}>Caja vinculada</th>
                    <th className={`${estiloTabla.th} text-right`}>Correlativo actual</th>
                    <th className={estiloTabla.th}>Estado</th>
                    <th className={estiloTabla.th}><span className="sr-only">Editar</span></th>
                  </tr>
                </thead>
                <tbody>
                  {(series.data?.data ?? []).map((s) => {
                    const caja = cajas.data?.data.find((c) => c.id === s.caja_id);
                    return (
                      <tr key={s.id} className={estiloTabla.fila}>
                        <td className={`${estiloTabla.td} font-mono font-semibold text-tinta`}>{s.serie}</td>
                        <td className={estiloTabla.td}>{caja?.nombre ?? "General"}</td>
                        <td className={`${estiloTabla.td} text-right font-mono tabular-nums`}>{s.correlativo_actual}</td>
                        <td className={estiloTabla.td}><Insignia tono={s.activo ? "verde" : "gris"}>{s.activo ? "Activa" : "Inactiva"}</Insignia></td>
                        <td className={`${estiloTabla.td} text-right`}>
                          <button type="button" onClick={() => setModalSerie({ item: s })} className="rounded p-1.5 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label={`Editar ${s.serie}`}>
                            <Pencil className="size-4" />
                          </button>
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          )}
        </Tarjeta>
      )}

      {puedeImpresoras && (
        <>
          <Tarjeta
            titulo="Impresoras térmicas (58mm / 80mm)"
            acciones={<Boton onClick={() => setModalImp({})}><Plus className="size-4" /> Nueva impresora</Boton>}
          >
            {impresoras.isPending ? <Cargando /> : impresoras.error ? <MensajeError error={impresoras.error} /> : (impresoras.data?.data.length ?? 0) === 0 ? (
              <Vacio texto="Sin impresoras configuradas en esta sucursal" />
            ) : (
              <div className={estiloTabla.contenedor}>
                <table className={estiloTabla.tabla}>
                  <thead>
                    <tr>
                      <th className={estiloTabla.th}>Impresora</th>
                      <th className={estiloTabla.th}>Conexión</th>
                      <th className={estiloTabla.th}>Papel</th>
                      <th className={estiloTabla.th}>Estado</th>
                      <th className={estiloTabla.th}><span className="sr-only">Acciones</span></th>
                    </tr>
                  </thead>
                  <tbody>
                    {impresoras.data!.data.map((imp) => (
                      <tr key={imp.id} className={estiloTabla.fila}>
                        <td className={estiloTabla.td}>
                          <div className="flex items-center gap-2">
                            <Printer className="size-4 text-tenue" />
                            <span className="font-medium text-tinta">{imp.nombre}</span>
                            {imp.es_predeterminada && <Insignia tono="azul">Predeterminada</Insignia>}
                          </div>
                        </td>
                        <td className={estiloTabla.td}><span>{imp.tipo_conexion}</span>{imp.direccion && <span className="block font-mono text-xs text-tenue">{imp.direccion}</span>}</td>
                        <td className={estiloTabla.td}>{imp.ancho_papel_mm} mm</td>
                        <td className={estiloTabla.td}><Insignia tono={imp.activo ? "verde" : "gris"}>{imp.activo ? "Activa" : "Inactiva"}</Insignia></td>
                        <td className={`${estiloTabla.td} text-right`}>
                          <div className="flex justify-end gap-1">
                            <button type="button" onClick={() => setModalImp({ item: imp })} className="rounded p-1.5 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label="Editar impresora">
                              <Pencil className="size-4" />
                            </button>
                            <button type="button" onClick={() => eliminarImpresora.mutate(imp.id)} className="rounded p-1.5 text-red-600 hover:bg-red-50 dark:hover:bg-red-950/40" aria-label="Eliminar impresora">
                              <Trash2 className="size-4" />
                            </button>
                          </div>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </Tarjeta>

          {puedeDispositivos && <Tarjeta titulo="Dispositivos POS registrados">
            {dispositivos.isPending ? <Cargando /> : dispositivos.error ? <MensajeError error={dispositivos.error} /> : (dispositivos.data?.data.length ?? 0) === 0 ? (
              <Vacio texto="Sin dispositivos POS vinculados" />
            ) : (
              <div className={estiloTabla.contenedor}>
                <table className={estiloTabla.tabla}>
                  <thead>
                    <tr>
                      <th className={estiloTabla.th}>Nombre</th>
                      <th className={estiloTabla.th}>Plataforma</th>
                      <th className={estiloTabla.th}>Sucursal / Caja</th>
                      <th className={estiloTabla.th}>Último sync</th>
                      <th className={estiloTabla.th}>Estado</th>
                      <th className={estiloTabla.th}><span className="sr-only">Acción</span></th>
                    </tr>
                  </thead>
                  <tbody>
                    {dispositivos.data!.data.map((d) => (
                      <tr key={d.id} className={estiloTabla.fila}>
                        <td className={estiloTabla.td}><p className="font-medium text-tinta">{d.nombre}</p><p className="font-mono text-xs text-tenue">{d.identificador}</p></td>
                        <td className={estiloTabla.td}>{d.plataforma}{d.version_app ? ` · v${d.version_app}` : ""}</td>
                        <td className={estiloTabla.td}>{d.sucursal}{d.caja ? ` · ${d.caja}` : ""}</td>
                        <td className={estiloTabla.td}>{fechaHora(d.ultimo_sync_en)}</td>
                        <td className={estiloTabla.td}><Insignia tono={d.activo ? "verde" : "gris"}>{d.activo ? "Activo" : "Bloqueado"}</Insignia></td>
                        <td className={`${estiloTabla.td} text-right`}>
                          <button type="button" onClick={() => toggleDispositivo.mutate(d)} className="text-xs font-medium text-marca hover:underline">
                            {d.activo ? "Desactivar" : "Reactivar"}
                          </button>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </Tarjeta>}
        </>
      )}

      {modalSerie && <FormSerie key={modalSerie.item?.id ?? "nueva"} serie={modalSerie.item} cajas={cajas.data?.data ?? []} onCerrar={() => setModalSerie(null)} />}
      {modalImp && <FormImpresora key={modalImp.item?.id ?? "nueva"} imp={modalImp.item} dispositivos={dispositivos.data?.data ?? []} onCerrar={() => setModalImp(null)} />}
    </div>
  );
}

function FormSerie({ serie, cajas, onCerrar }: { serie?: Serie; cajas: components["schemas"]["Caja"][]; onCerrar: () => void }) {
  const { cabecera } = useSucursal();
  const [cod, setCod] = useState(serie?.serie ?? "");
  const [cajaId, setCajaId] = useState(serie?.caja_id ?? "");
  const [correlativo, setCorrelativo] = useState(String(serie?.correlativo_actual ?? 0));
  const [activo, setActivo] = useState(serie?.activo ?? true);

  const accion = useAccion(
    () =>
      serie
        ? ok(api.PATCH("/series/{id}", { params: { path: { id: serie.id }, header: cabecera }, body: { caja_id: cajaId || undefined, correlativo_actual: Number(correlativo) || 0, activo } }))
        : ok(api.POST("/series", { params: { header: cabecera }, body: { serie: cod.trim().toUpperCase(), caja_id: cajaId || undefined, correlativo_actual: Number(correlativo) || 0, activo: true } })),
    { invalidar: ["series"], exito: "Serie guardada", alTerminar: onCerrar },
  );

  return (
    <Modal titulo={serie ? `Serie ${serie.serie}` : "Nueva serie"} onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar">
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Serie (máx. 4 chars)"><input required disabled={!!serie} maxLength={4} value={cod} onChange={(e) => setCod(e.target.value.toUpperCase())} placeholder="T002" className={`${campo} font-mono disabled:opacity-60`} /></Campo>
          <Campo etiqueta="Correlativo actual"><input type="number" min={0} value={correlativo} onChange={(e) => setCorrelativo(e.target.value)} className={`${campo} font-mono`} /></Campo>
        </div>
        <Campo etiqueta="Caja vinculada (opcional)">
          <select value={cajaId} onChange={(e) => setCajaId(e.target.value)} className={campo}>
            <option value="">Sin caja específica</option>
            {cajas.map((c) => <option key={c.id} value={c.id}>{c.nombre} ({c.codigo})</option>)}
          </select>
        </Campo>
        {serie && (
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={activo} onChange={(e) => setActivo(e.target.checked)} className="size-4 accent-marca" /> Serie activa
          </label>
        )}
      </FormularioAccion>
    </Modal>
  );
}

function FormImpresora({ imp, dispositivos, onCerrar }: { imp?: Impresora; dispositivos: Dispositivo[]; onCerrar: () => void }) {
  const { cabecera } = useSucursal();
  const [nombre, setNombre] = useState(imp?.nombre ?? "");
  const [tipo, setTipo] = useState<ConexionImp>(imp?.tipo_conexion ?? "USB");
  const [direccion, setDireccion] = useState(imp?.direccion ?? "");
  const [ancho, setAncho] = useState<58 | 80>(imp?.ancho_papel_mm === 58 ? 58 : 80);
  const [dispositivoId, setDispositivoId] = useState(imp?.dispositivo_id ?? "");
  const [pred, setPred] = useState(imp?.es_predeterminada ?? false);
  const [activo, setActivo] = useState(imp?.activo ?? true);

  const accion = useAccion(
    () => {
      const body = {
        nombre: nombre.trim(),
        tipo_conexion: tipo,
        direccion: direccion.trim() || undefined,
        ancho_papel_mm: ancho,
        dispositivo_id: dispositivoId || undefined,
        es_predeterminada: pred,
        activo,
      };
      return imp
        ? ok(api.PATCH("/impresoras/{id}", { params: { path: { id: imp.id }, header: cabecera }, body }))
        : ok(api.POST("/impresoras", { params: { header: cabecera }, body }));
    },
    { invalidar: ["impresoras"], exito: "Impresora guardada", alTerminar: onCerrar },
  );

  return (
    <Modal titulo={imp ? `Editar · ${imp.nombre}` : "Nueva impresora"} onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar">
        <Campo etiqueta="Nombre"><input required minLength={2} maxLength={80} value={nombre} onChange={(e) => setNombre(e.target.value)} placeholder="Térmica Caja 1" className={campo} /></Campo>
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Tipo de conexión">
            <select value={tipo} onChange={(e) => setTipo(e.target.value as ConexionImp)} className={campo}>
              <option value="USB">USB</option>
              <option value="RED">Red / IP (ESC/POS 9100)</option>
              <option value="BLUETOOTH_BLE">Bluetooth BLE</option>
              <option value="BLUETOOTH_SERIAL">Bluetooth Serial</option>
              <option value="SISTEMA">Sistema (PDF / OS)</option>
            </select>
          </Campo>
          <Campo etiqueta="Ancho de papel">
            <select value={ancho} onChange={(e) => setAncho(e.target.value === "58" ? 58 : 80)} className={campo}>
              <option value={80}>80 mm</option>
              <option value={58}>58 mm</option>
            </select>
          </Campo>
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Dirección / Puerto / IP"><input maxLength={150} value={direccion} onChange={(e) => setDireccion(e.target.value)} placeholder="192.168.1.50:9100 o USB001" className={`${campo} font-mono`} /></Campo>
          <Campo etiqueta="Dispositivo asignado">
            <select value={dispositivoId} onChange={(e) => setDispositivoId(e.target.value)} className={campo}>
              <option value="">Todos en la sucursal</option>
              {dispositivos.map((d) => <option key={d.id} value={d.id}>{d.nombre}</option>)}
            </select>
          </Campo>
        </div>
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={pred} onChange={(e) => setPred(e.target.checked)} className="size-4 accent-marca" /> Impresora predeterminada
        </label>
        {imp && (
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={activo} onChange={(e) => setActivo(e.target.checked)} className="size-4 accent-marca" /> Activa
          </label>
        )}
      </FormularioAccion>
    </Modal>
  );
}
