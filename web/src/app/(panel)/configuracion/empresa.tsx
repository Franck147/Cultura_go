"use client";

import { useState } from "react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { ImagePlus } from "lucide-react";
import { api, ok, subirArchivo } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { actualizarPerfil } from "@/lib/sesion";
import { avisar } from "@/lib/avisos";
import { Campo, FormularioAccion, campo } from "@/components/formulario";
import { reducirImagen } from "@/lib/reducir-imagen";
import { Cargando, ImagenSegura, Interruptor, MensajeError, Tarjeta } from "@/components/ui";

type Empresa = components["schemas"]["Empresa"];
type Configuracion = components["schemas"]["Configuracion"];

function FormEmpresa({ emp }: { emp: Empresa }) {
  const qc = useQueryClient();
  const [f, setF] = useState({
    nombreComercial: emp.nombre_comercial,
    razonSocial: emp.razon_social,
    ruc: emp.ruc ?? "",
    rubro: emp.rubro ?? "",
    descripcion: emp.descripcion ?? "",
    whatsapp: emp.whatsapp ?? "",
    email: emp.email ?? "",
    web: emp.sitio_web ?? "",
    direccion: emp.direccion_fiscal ?? "",
    ubigeo: emp.ubigeo ?? "",
  });
  const [logoUrl, setLogoUrl] = useState(emp.logo_url ?? "");
  const [subiendo, setSubiendo] = useState(false);

  const ubigeos = useQuery({
    queryKey: ["ubigeos"],
    queryFn: () => ok(api.GET("/ubigeos")),
  });

  const guardar = useAccion(
    () =>
      ok(
        api.PATCH("/empresa", {
          body: {
            nombre_comercial: f.nombreComercial.trim(),
            razon_social: f.razonSocial.trim(),
            ruc: f.ruc.trim() || undefined,
            rubro: f.rubro.trim() || undefined,
            descripcion: f.descripcion.trim() || undefined,
            whatsapp: f.whatsapp.trim() || undefined,
            email: f.email.trim() || undefined,
            sitio_web: f.web.trim() || undefined,
            direccion_fiscal: f.direccion.trim() || undefined,
            ubigeo: f.ubigeo.trim() || undefined,
          },
        }),
      ),
    {
      invalidar: ["empresa"],
      exito: "Datos de la empresa actualizados",
      alTerminar: async () => {
        const perfil = await ok(api.GET("/auth/me"));
        actualizarPerfil(perfil);
      },
    },
  );

  async function subirLogo(archivo: File) {
    setSubiendo(true);
    try {
      const fd = new FormData();
      fd.append("archivo", await reducirImagen(archivo));
      const res = await subirArchivo<Empresa>("/empresa/logo", fd);
      setLogoUrl(res.logo_url ?? "");
      await qc.invalidateQueries({ queryKey: ["empresa"] });
      const perfil = await ok(api.GET("/auth/me"));
      actualizarPerfil(perfil);
      avisar("Logo actualizado en formato WebP");
    } catch (e) {
      avisar(e instanceof Error ? e.message : "No se pudo subir el logo", "error");
    } finally {
      setSubiendo(false);
    }
  }

  const inicialesEmpresa = (f.nombreComercial.trim() || "CF")
    .split(/\s+/)
    .slice(0, 2)
    .map((p) => p[0]?.toUpperCase() ?? "")
    .join("");

  return (
    <Tarjeta titulo="Mi empresa · Datos generales">
      <div className="mb-6 flex flex-wrap items-center gap-4 rounded-xl border border-borde bg-superficie-alt/60 p-4">
        {logoUrl.trim() ? (
          <ImagenSegura url={logoUrl} alt={f.nombreComercial} className="size-16 rounded-xl" />
        ) : (
          <div className="grid size-16 shrink-0 place-items-center rounded-xl bg-marca/15 text-lg font-bold text-marca ring-1 ring-inset ring-marca/25">
            {inicialesEmpresa || "CF"}
          </div>
        )}
        <div className="min-w-0 flex-1">
          <p className="font-medium text-tinta">{f.nombreComercial}</p>
          <p className="text-xs text-tenue">Moneda fija: {emp.moneda} ({emp.simbolo_moneda}) · Se optimiza automáticamente a WebP ≤ 500×500 px</p>
        </div>
        <label className="inline-flex cursor-pointer items-center gap-2 rounded-lg border border-borde bg-superficie px-3.5 py-2 text-sm font-medium text-tinta hover:bg-superficie-alt">
          <ImagePlus className="size-4" /> {subiendo ? "Subiendo…" : "Cambiar logo"}
          <input
            type="file"
            accept="image/png,image/jpeg,image/webp"
            disabled={subiendo}
            onChange={(e) => {
              const file = e.target.files?.[0];
              if (file) void subirLogo(file);
              e.target.value = "";
            }}
            className="hidden"
          />
        </label>
      </div>

      <FormularioAccion onEnviar={() => guardar.mutate(undefined)} onCancelar={() => {}} enviando={guardar.isPending} error={guardar.error} textoEnviar="Guardar datos">
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Nombre comercial"><input required minLength={2} maxLength={200} value={f.nombreComercial} onChange={(e) => setF({ ...f, nombreComercial: e.target.value })} className={campo} /></Campo>
          <Campo etiqueta="Razón social"><input required minLength={2} maxLength={200} value={f.razonSocial} onChange={(e) => setF({ ...f, razonSocial: e.target.value })} className={campo} /></Campo>
          <Campo etiqueta="RUC (opcional)"><input maxLength={11} value={f.ruc} onChange={(e) => setF({ ...f, ruc: e.target.value })} className={`${campo} font-mono`} /></Campo>
          <Campo etiqueta="Rubro"><input maxLength={120} value={f.rubro} onChange={(e) => setF({ ...f, rubro: e.target.value })} className={campo} /></Campo>
          <Campo etiqueta="WhatsApp"><input maxLength={20} value={f.whatsapp} onChange={(e) => setF({ ...f, whatsapp: e.target.value })} className={campo} /></Campo>
          <Campo etiqueta="Correo"><input type="email" value={f.email} onChange={(e) => setF({ ...f, email: e.target.value })} className={campo} /></Campo>
          <Campo etiqueta="Sitio web"><input maxLength={250} value={f.web} onChange={(e) => setF({ ...f, web: e.target.value })} className={campo} /></Campo>
          <Campo etiqueta="Ubigeo">
            <select value={f.ubigeo} onChange={(e) => setF({ ...f, ubigeo: e.target.value })} className={campo}>
              <option value="">— Seleccionar distrito —</option>
              {(ubigeos.data?.data ?? []).map((u) => (
                <option key={u.codigo} value={u.codigo}>
                  {u.codigo} · {u.distrito} ({u.provincia}, {u.departamento})
                </option>
              ))}
            </select>
          </Campo>
          <Campo etiqueta="Dirección fiscal" className="sm:col-span-2"><input maxLength={300} value={f.direccion} onChange={(e) => setF({ ...f, direccion: e.target.value })} className={campo} /></Campo>
          <Campo etiqueta="Descripción" className="sm:col-span-2"><textarea rows={2} maxLength={1000} value={f.descripcion} onChange={(e) => setF({ ...f, descripcion: e.target.value })} className={campo} /></Campo>
        </div>
      </FormularioAccion>
    </Tarjeta>
  );
}

export function SeccionEmpresa() {
  const emp = useQuery({ queryKey: ["empresa"], queryFn: () => ok(api.GET("/empresa")) });
  if (emp.isPending) return <Cargando />;
  if (emp.error) return <MensajeError error={emp.error} />;
  return <FormEmpresa key={emp.data.id} emp={emp.data} />;
}

function FormReglas({ cfg }: { cfg: Configuracion }) {
  const [f, setF] = useState({
    modo: cfg.modo_operacion,
    requiereCaja: cfg.requiere_caja_abierta,
    stockNegativo: cfg.permitir_stock_negativo,
    nombreCorto: cfg.usar_nombre_corto,
    usarVariantes: cfg.usar_variantes,
    diasAlerta: String(cfg.dias_alerta_vencimiento ?? 30),
    notaPie: cfg.ticket_nota_pie ?? "",
    mostrarTerminos: cfg.ticket_mostrar_terminos ?? false,
    terminos: cfg.ticket_terminos ?? "",
  });

  const guardar = useAccion(
    () =>
      ok(
        api.PATCH("/empresa/configuracion", {
          body: {
            modo_operacion: f.modo,
            requiere_caja_abierta: f.requiereCaja,
            permitir_stock_negativo: f.stockNegativo,
            usar_nombre_corto: f.nombreCorto,
            usar_variantes: f.usarVariantes,
            dias_alerta_vencimiento: Number(f.diasAlerta) || 30,
            ticket_nota_pie: f.notaPie.trim() || undefined,
            ticket_mostrar_terminos: f.mostrarTerminos,
            ticket_terminos: f.terminos.trim() || undefined,
          },
        }),
      ),
    { invalidar: ["empresa"], exito: "Reglas operativas guardadas" },
  );

  return (
    <Tarjeta titulo="Reglas operativas del negocio y tickets">
      <FormularioAccion onEnviar={() => guardar.mutate(undefined)} onCancelar={() => {}} enviando={guardar.isPending} error={guardar.error} textoEnviar="Guardar ajustes">
        <Campo etiqueta="Modo de operación de caja">
          <select value={f.modo} onChange={(e) => setF({ ...f, modo: e.target.value as "CON_CAJA" | "LIBRE" })} className={campo}>
            <option value="CON_CAJA">Con apertura y cierre de caja</option>
            <option value="LIBRE">Registro libre</option>
          </select>
        </Campo>

        <div className="divide-y divide-borde rounded-xl border border-borde px-4 py-2">
          <Interruptor activo={f.requiereCaja} onCambiar={(v) => setF({ ...f, requiereCaja: v })} etiqueta="Requerir caja abierta para vender" descripcion="Bloquea el cobro si la sucursal no tiene la caja abierta." />
          <Interruptor activo={f.stockNegativo} onCambiar={(v) => setF({ ...f, stockNegativo: v })} etiqueta="Permitir ventas con stock cero o negativo" descripcion="Útil si se regulariza inventario luego de vender." />
          <Interruptor activo={f.nombreCorto} onCambiar={(v) => setF({ ...f, nombreCorto: v })} etiqueta="Usar nombre corto en POS y tickets" descripcion="Prioriza el alias breve cuando esté definido en el producto." />
          <Interruptor activo={f.usarVariantes} onCambiar={(v) => setF({ ...f, usarVariantes: v })} etiqueta="Habilitar variantes de producto" descripcion="Sabores, pesos y formatos por presentación." />
          <Interruptor activo={f.mostrarTerminos} onCambiar={(v) => setF({ ...f, mostrarTerminos: v })} etiqueta="Mostrar términos y condiciones en el ticket" />
        </div>

        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Días de anticipación para alerta de vencimiento">
            <input type="number" min={0} max={365} value={f.diasAlerta} onChange={(e) => setF({ ...f, diasAlerta: e.target.value })} className={campo} />
          </Campo>
          <Campo etiqueta="Nota al pie del ticket">
            <input maxLength={1000} value={f.notaPie} onChange={(e) => setF({ ...f, notaPie: e.target.value })} placeholder="¡Gracias por entrenar con nosotros!" className={campo} />
          </Campo>
          {f.mostrarTerminos && (
            <Campo etiqueta="Términos del comprobante" className="sm:col-span-2">
              <textarea rows={3} maxLength={2000} value={f.terminos} onChange={(e) => setF({ ...f, terminos: e.target.value })} className={campo} />
            </Campo>
          )}
        </div>
      </FormularioAccion>
    </Tarjeta>
  );
}

export function SeccionReglas() {
  const emp = useQuery({ queryKey: ["empresa"], queryFn: () => ok(api.GET("/empresa")) });
  if (emp.isPending) return <Cargando />;
  if (emp.error) return <MensajeError error={emp.error} />;
  return <FormReglas key={emp.data.id} cfg={emp.data.configuracion} />;
}
