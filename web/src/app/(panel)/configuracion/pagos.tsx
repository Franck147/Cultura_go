"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Pencil, Plus, Trash2 } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { useSucursal } from "@/lib/hooks";
import { Campo, FormularioAccion, Modal, campo } from "@/components/formulario";
import { Boton, Cargando, Insignia, MensajeError, Tarjeta, Vacio, estiloTabla } from "@/components/ui";

type MetodoPago = components["schemas"]["MetodoPago"];
type TipoMetodo = components["schemas"]["TipoMetodoPago"];
type CuentaCobro = components["schemas"]["CuentaCobro"];

export function SeccionPagos() {
  const { id: sucursalId, cabecera } = useSucursal();
  const [modalMetodo, setModalMetodo] = useState<{ item?: MetodoPago } | null>(null);
  const [modalCuenta, setModalCuenta] = useState<{ item?: CuentaCobro } | null>(null);

  const metodos = useQuery({
    queryKey: ["metodos-globales", sucursalId],
    enabled: !!sucursalId,
    queryFn: () => ok(api.GET("/metodos-pago", { params: { header: cabecera } })),
  });
  const cuentas = useQuery({ queryKey: ["cuentas-cobro"], queryFn: () => ok(api.GET("/cuentas-cobro")) });

  const eliminarCuenta = useAccion(
    (id: string) => ok(api.DELETE("/cuentas-cobro/{id}", { params: { path: { id } } })),
    { invalidar: ["cuentas-cobro", "empresa"], exito: "Cuenta de cobro eliminada" },
  );

  return (
    <div className="space-y-6">
      <Tarjeta
        titulo="Métodos de pago"
        acciones={<Boton onClick={() => setModalMetodo({})}><Plus className="size-4" /> Nuevo método</Boton>}
      >
        {metodos.isPending ? <Cargando /> : metodos.error ? <MensajeError error={metodos.error} /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead>
                <tr>
                  <th className={estiloTabla.th}>Código</th>
                  <th className={estiloTabla.th}>Nombre</th>
                  <th className={estiloTabla.th}>Tipo</th>
                  <th className={estiloTabla.th}>Referencia</th>
                  <th className={estiloTabla.th}>Estado</th>
                  <th className={estiloTabla.th}><span className="sr-only">Editar</span></th>
                </tr>
              </thead>
              <tbody>
                {(metodos.data?.data ?? []).map((m) => (
                  <tr key={m.id} className={estiloTabla.fila}>
                    <td className={`${estiloTabla.td} font-mono text-xs`}>{m.codigo}</td>
                    <td className={`${estiloTabla.td} font-medium text-tinta`}>{m.nombre}</td>
                    <td className={estiloTabla.td}><Insignia>{m.tipo}</Insignia></td>
                    <td className={estiloTabla.td}>{m.requiere_referencia ? "Obligatoria" : "Opcional"}</td>
                    <td className={estiloTabla.td}><Insignia tono={m.activo !== false ? "verde" : "gris"}>{m.activo !== false ? "Activo" : "Inactivo"}</Insignia></td>
                    <td className={`${estiloTabla.td} text-right`}>
                      <button type="button" onClick={() => setModalMetodo({ item: m })} className="rounded p-1.5 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label={`Editar ${m.nombre}`}>
                        <Pencil className="size-4" />
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Tarjeta>

      <Tarjeta
        titulo="Cuentas para cobros (bancos y billeteras)"
        acciones={<Boton onClick={() => setModalCuenta({})}><Plus className="size-4" /> Nueva cuenta</Boton>}
      >
        {cuentas.isPending ? <Cargando /> : cuentas.error ? <MensajeError error={cuentas.error} /> : (cuentas.data?.data.length ?? 0) === 0 ? (
          <Vacio texto="Sin cuentas de cobro registradas" />
        ) : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead>
                <tr>
                  <th className={estiloTabla.th}>Entidad</th>
                  <th className={estiloTabla.th}>Titular</th>
                  <th className={estiloTabla.th}>Cuenta / Teléfono</th>
                  <th className={estiloTabla.th}>Tickets</th>
                  <th className={estiloTabla.th}><span className="sr-only">Acciones</span></th>
                </tr>
              </thead>
              <tbody>
                {cuentas.data!.data.map((c) => (
                  <tr key={c.id} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}><span className="font-medium text-tinta">{c.entidad}</span> <Insignia>{c.tipo}</Insignia></td>
                    <td className={estiloTabla.td}>{c.titular}</td>
                    <td className={`${estiloTabla.td} font-mono text-xs`}>
                      {c.numero_cuenta ?? c.telefono ?? "—"}
                      {c.cci && <span className="block text-tenue">CCI: {c.cci}</span>}
                    </td>
                    <td className={estiloTabla.td}>{c.mostrar_en_tickets ? "Visible" : "Oculta"}</td>
                    <td className={`${estiloTabla.td} text-right`}>
                      <div className="flex justify-end gap-1">
                        <button type="button" onClick={() => setModalCuenta({ item: c })} className="rounded p-1.5 text-tenue hover:bg-superficie-alt hover:text-tinta" aria-label="Editar cuenta">
                          <Pencil className="size-4" />
                        </button>
                        <button type="button" onClick={() => eliminarCuenta.mutate(c.id)} className="rounded p-1.5 text-red-600 hover:bg-red-50 dark:hover:bg-red-950/40" aria-label="Eliminar cuenta">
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

      {modalMetodo && (
        <FormMetodo
          key={modalMetodo.item?.id ?? "nuevo"}
          metodo={modalMetodo.item}
          cuentas={cuentas.data?.data ?? []}
          onCerrar={() => setModalMetodo(null)}
        />
      )}
      {modalCuenta && <FormCuenta key={modalCuenta.item?.id ?? "nueva"} cuenta={modalCuenta.item} onCerrar={() => setModalCuenta(null)} />}
    </div>
  );
}

function FormMetodo({ metodo, cuentas, onCerrar }: { metodo?: MetodoPago; cuentas: CuentaCobro[]; onCerrar: () => void }) {
  const [codigo, setCodigo] = useState(metodo?.codigo ?? "");
  const [nombre, setNombre] = useState(metodo?.nombre ?? "");
  const [tipo, setTipo] = useState<TipoMetodo>(metodo?.tipo ?? "BILLETERA");
  const [reqRef, setReqRef] = useState(metodo?.requiere_referencia ?? false);
  const [permiteVuelto, setPermiteVuelto] = useState(metodo?.permite_vuelto ?? false);
  const [cuentaId, setCuentaId] = useState(metodo?.cuenta_cobro_id ?? "");
  const [comision, setComision] = useState(metodo?.comision_porcentaje ?? "");
  const [activo, setActivo] = useState(metodo?.activo ?? true);

  const accion = useAccion(
    () =>
      metodo
        ? ok(
            api.PATCH("/metodos-pago/{id}", {
              params: { path: { id: metodo.id } },
              body: {
                nombre: nombre.trim(),
                tipo: metodo.es_sistema ? undefined : tipo,
                requiere_referencia: reqRef,
                permite_vuelto: permiteVuelto,
                cuenta_cobro_id: cuentaId || undefined,
                comision_porcentaje: comision.trim() || undefined,
                activo: metodo.es_sistema ? true : activo,
              },
            }),
          )
        : ok(
            api.POST("/metodos-pago", {
              body: {
                codigo: codigo.trim().toUpperCase(),
                nombre: nombre.trim(),
                tipo,
                requiere_referencia: reqRef,
                permite_vuelto: permiteVuelto,
                cuenta_cobro_id: cuentaId || undefined,
                comision_porcentaje: comision.trim() || undefined,
                orden: 10,
                activo: true,
              },
            }),
          ),
    { invalidar: ["metodos-globales", "metodos-pago", "metodos-sucursal", "sucursal-metodos"], exito: "Método de pago guardado", alTerminar: onCerrar },
  );

  return (
    <Modal titulo={metodo ? `Editar · ${metodo.nombre}` : "Nuevo método de pago"} onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar">
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Código"><input required disabled={!!metodo} value={codigo} onChange={(e) => setCodigo(e.target.value.toUpperCase())} placeholder="IZIPAY" className={`${campo} font-mono disabled:opacity-60`} /></Campo>
          <Campo etiqueta="Tipo">
            <select disabled={!!metodo?.es_sistema} value={tipo} onChange={(e) => setTipo(e.target.value as TipoMetodo)} className={campo}>
              <option value="EFECTIVO">Efectivo</option>
              <option value="TARJETA">Tarjeta</option>
              <option value="BILLETERA">Billetera digital</option>
              <option value="TRANSFERENCIA">Transferencia</option>
              <option value="OTRO">Otro</option>
            </select>
          </Campo>
          <Campo etiqueta="Nombre"><input required minLength={2} maxLength={60} value={nombre} onChange={(e) => setNombre(e.target.value)} className={campo} /></Campo>
          <Campo etiqueta="Comisión % (opcional)"><input inputMode="decimal" value={comision} onChange={(e) => setComision(e.target.value)} placeholder="0.00" className={campo} /></Campo>
          <Campo etiqueta="Cuenta vinculada (opcional)" className="sm:col-span-2">
            <select value={cuentaId} onChange={(e) => setCuentaId(e.target.value)} className={campo}>
              <option value="">— Ninguna —</option>
              {cuentas.map((c) => <option key={c.id} value={c.id}>{c.entidad} · {c.titular}</option>)}
            </select>
          </Campo>
        </div>
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={reqRef} onChange={(e) => setReqRef(e.target.checked)} className="size-4 accent-marca" /> Exigir número de operación / voucher al cobrar
        </label>
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={permiteVuelto} onChange={(e) => setPermiteVuelto(e.target.checked)} className="size-4 accent-marca" /> Permite vuelto
        </label>
        {metodo && !metodo.es_sistema && (
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={activo} onChange={(e) => setActivo(e.target.checked)} className="size-4 accent-marca" /> Activo
          </label>
        )}
      </FormularioAccion>
    </Modal>
  );
}

function FormCuenta({ cuenta, onCerrar }: { cuenta?: CuentaCobro; onCerrar: () => void }) {
  const [tipo, setTipo] = useState<"BANCARIA" | "BILLETERA">(cuenta?.tipo ?? "BILLETERA");
  const [entidad, setEntidad] = useState(cuenta?.entidad ?? "");
  const [titular, setTitular] = useState(cuenta?.titular ?? "");
  const [numero, setNumero] = useState(cuenta?.numero_cuenta ?? "");
  const [cci, setCci] = useState(cuenta?.cci ?? "");
  const [telefono, setTelefono] = useState(cuenta?.telefono ?? "");
  const [mostrar, setMostrar] = useState(cuenta?.mostrar_en_tickets ?? true);

  const accion = useAccion(
    () => {
      const body = {
        tipo,
        entidad: entidad.trim(),
        titular: titular.trim(),
        numero_cuenta: tipo === "BANCARIA" ? numero.trim() || undefined : undefined,
        cci: tipo === "BANCARIA" ? cci.trim() || undefined : undefined,
        telefono: tipo === "BILLETERA" ? telefono.trim() || undefined : undefined,
        mostrar_en_tickets: mostrar,
      };
      return cuenta
        ? ok(api.PATCH("/cuentas-cobro/{id}", { params: { path: { id: cuenta.id } }, body }))
        : ok(api.POST("/cuentas-cobro", { body: { ...body, orden: 0, activo: true } }));
    },
    { invalidar: ["cuentas-cobro", "empresa"], exito: "Cuenta guardada", alTerminar: onCerrar },
  );

  return (
    <Modal titulo={cuenta ? "Editar cuenta de cobro" : "Nueva cuenta de cobro"} onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Guardar">
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Tipo">
            <select value={tipo} onChange={(e) => setTipo(e.target.value as "BANCARIA" | "BILLETERA")} className={campo}>
              <option value="BILLETERA">Billetera (Yape / Plin)</option>
              <option value="BANCARIA">Cuenta bancaria</option>
            </select>
          </Campo>
          <Campo etiqueta="Entidad"><input required minLength={2} maxLength={40} value={entidad} onChange={(e) => setEntidad(e.target.value)} placeholder="BCP, BBVA, Yape…" className={campo} /></Campo>
          <Campo etiqueta="Titular" className="sm:col-span-2"><input required minLength={2} maxLength={150} value={titular} onChange={(e) => setTitular(e.target.value)} className={campo} /></Campo>
          {tipo === "BANCARIA" ? (
            <>
              <Campo etiqueta="N.º de cuenta"><input required maxLength={30} value={numero} onChange={(e) => setNumero(e.target.value)} className={`${campo} font-mono`} /></Campo>
              <Campo etiqueta="CCI (20 dígitos)"><input maxLength={20} pattern="^[0-9]{20}$" value={cci} onChange={(e) => setCci(e.target.value)} className={`${campo} font-mono`} /></Campo>
            </>
          ) : (
            <Campo etiqueta="Teléfono / Celular" className="sm:col-span-2"><input required maxLength={20} value={telefono} onChange={(e) => setTelefono(e.target.value)} className={`${campo} font-mono`} /></Campo>
          )}
        </div>
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={mostrar} onChange={(e) => setMostrar(e.target.checked)} className="size-4 accent-marca" /> Visible en tickets y resúmenes
        </label>
      </FormularioAccion>
    </Modal>
  );
}
