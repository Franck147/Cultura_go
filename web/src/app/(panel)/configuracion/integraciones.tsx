"use client";

import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Cloud, ShieldCheck } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import type { components } from "@/lib/api/esquema";
import { useAccion } from "@/lib/acciones";
import { fecha, soles } from "@/lib/formato";
import { Campo, FormularioAccion, campo } from "@/components/formulario";
import { Cargando, Insignia, Interruptor, MensajeError, Tarjeta } from "@/components/ui";

type Proveedor = components["schemas"]["ProveedorIntegracion"];
type Integracion = components["schemas"]["Integracion"];

const PROVEEDORES_DNI = {
  APISPERU: { nombre: "apisperu (dniruc.apisperu.com)", url: "https://dniruc.apisperu.com/api/v1", token: "Token de apisperu", ejemplo: "eyJ0eXAi..." },
  DECOLECTA: { nombre: "Decolecta", url: "https://api.decolecta.com/v1/reniec/dni", token: "Bearer Token de Decolecta", ejemplo: "sk_..." },
} as const;
type ProveedorDni = keyof typeof PROVEEDORES_DNI;

function TarjetaDni({ integ }: { integ?: Integracion }) {
  const cfg = (integ?.configuracion ?? {}) as Record<string, unknown>;
  const inicial: ProveedorDni =
    cfg.proveedor === "DECOLECTA" || cfg.proveedor === "APISPERU"
      ? cfg.proveedor
      : String(cfg.url ?? "").includes("decolecta") ? "DECOLECTA" : "APISPERU";
  const [activo, setActivo] = useState(integ?.activo ?? false);
  const [proveedor, setProveedor] = useState<ProveedorDni>(inicial);
  const [url, setUrl] = useState(String(cfg.url ?? PROVEEDORES_DNI[inicial].url));
  const [token, setToken] = useState("");
  const p = PROVEEDORES_DNI[proveedor];

  const guardar = useAccion(
    () =>
      ok(
        api.PUT("/empresa/integraciones/{proveedor}", {
          params: { path: { proveedor: "CONSULTA_DNI" satisfies Proveedor } },
          body: {
            activo,
            configuracion: { proveedor, url: url.trim() || p.url },
            credenciales: token.trim() ? { token: token.trim() } : undefined,
          },
        }),
      ),
    { invalidar: ["integraciones"], exito: "Consulta de DNI guardada", alTerminar: () => setToken("") },
  );

  return (
    <Tarjeta
      titulo="Consulta de DNI (RENIEC)"
      acciones={<Insignia tono={integ?.activo && integ?.configurado ? "verde" : "gris"}>{integ?.configurado ? (integ.activo ? "Activa" : "Inactiva") : "Sin configurar"}</Insignia>}
    >
      <FormularioAccion onEnviar={() => guardar.mutate(undefined)} onCancelar={() => {}} enviando={guardar.isPending} error={guardar.error} textoEnviar="Guardar credenciales">
        <Interruptor activo={activo} onCambiar={setActivo} etiqueta="Habilitar consulta automática por DNI" descripcion="En el punto de venta, al escribir un DNI que no está registrado se busca en RENIEC y se registra al cliente." />
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Proveedor">
            <select
              value={proveedor}
              onChange={(e) => {
                const nuevo = e.target.value as ProveedorDni;
                setProveedor(nuevo);
                setUrl(PROVEEDORES_DNI[nuevo].url);
              }}
              className={campo}
            >
              {(Object.keys(PROVEEDORES_DNI) as ProveedorDni[]).map((k) => <option key={k} value={k}>{PROVEEDORES_DNI[k].nombre}</option>)}
            </select>
          </Campo>
          <Campo etiqueta="Endpoint API"><input value={url} onChange={(e) => setUrl(e.target.value)} className={`${campo} font-mono text-xs`} /></Campo>
        </div>
        <Campo
          etiqueta={integ?.configurado ? `Nuevo ${p.token.charAt(0).toLowerCase()}${p.token.slice(1)} (vacío para conservar el actual)` : p.token}
          ayuda={proveedor === "APISPERU" ? "Pega solo el token que te enviaron por correo, sin la URL." : undefined}
        >
          <input type="password" value={token} onChange={(e) => setToken(e.target.value)} placeholder={p.ejemplo} autoComplete="off" className={`${campo} font-mono`} />
        </Campo>
      </FormularioAccion>
    </Tarjeta>
  );
}

function TarjetaR2({ integ }: { integ?: Integracion }) {
  const cfg = (integ?.configuracion ?? {}) as Record<string, unknown>;
  const [activo, setActivo] = useState(integ?.activo ?? false);
  const [endpoint, setEndpoint] = useState(String(cfg.endpoint ?? ""));
  const [bucket, setBucket] = useState(String(cfg.bucket ?? ""));
  const [publicUrl, setPublicUrl] = useState(String(cfg.public_url ?? ""));
  const [accessKey, setAccessKey] = useState("");
  const [secretKey, setSecretKey] = useState("");

  const guardar = useAccion(
    () => {
      const creds: Record<string, string> = {};
      if (accessKey.trim()) creds.access_key_id = accessKey.trim();
      if (secretKey.trim()) creds.secret_access_key = secretKey.trim();
      return ok(
        api.PUT("/empresa/integraciones/{proveedor}", {
          params: { path: { proveedor: "CLOUDFLARE_R2" satisfies Proveedor } },
          body: {
            activo,
            configuracion: {
              endpoint: endpoint.trim(),
              bucket: bucket.trim(),
              public_url: publicUrl.trim(),
            },
            credenciales: Object.keys(creds).length > 0 ? creds : undefined,
          },
        }),
      );
    },
    {
      invalidar: ["integraciones"],
      exito: "Almacenamiento Cloudflare R2 guardado",
      alTerminar: () => { setAccessKey(""); setSecretKey(""); },
    },
  );

  return (
    <Tarjeta
      titulo="Almacenamiento de imágenes · Cloudflare R2"
      acciones={<Insignia tono={integ?.activo && integ?.configurado ? "verde" : "gris"}>{integ?.configurado ? (integ.activo ? "R2 Activo" : "Inactivo") : "Local (/uploads)"}</Insignia>}
    >
      <FormularioAccion onEnviar={() => guardar.mutate(undefined)} onCancelar={() => {}} enviando={guardar.isPending} error={guardar.error} textoEnviar="Guardar R2">
        <Interruptor activo={activo} onCambiar={setActivo} etiqueta="Subir imágenes WebP a Cloudflare R2" descripcion="Si está inactivo, se guardan en el servidor local." />
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Endpoint S3 R2"><input value={endpoint} onChange={(e) => setEndpoint(e.target.value)} placeholder="https://<account>.r2.cloudflarestorage.com" className={`${campo} font-mono text-xs`} /></Campo>
          <Campo etiqueta="Bucket"><input value={bucket} onChange={(e) => setBucket(e.target.value)} placeholder="culturafit-media" className={`${campo} font-mono text-xs`} /></Campo>
          <Campo etiqueta="URL pública CDN" className="sm:col-span-2"><input value={publicUrl} onChange={(e) => setPublicUrl(e.target.value)} placeholder="https://media.culturafit.pe" className={`${campo} font-mono text-xs`} /></Campo>
          <Campo etiqueta="Access Key ID (opcional al editar)"><input type="password" value={accessKey} onChange={(e) => setAccessKey(e.target.value)} className={`${campo} font-mono`} /></Campo>
          <Campo etiqueta="Secret Access Key (opcional al editar)"><input type="password" value={secretKey} onChange={(e) => setSecretKey(e.target.value)} className={`${campo} font-mono`} /></Campo>
        </div>
      </FormularioAccion>
    </Tarjeta>
  );
}

export function SeccionIntegraciones() {
  const lista = useQuery({ queryKey: ["integraciones"], queryFn: () => ok(api.GET("/empresa/integraciones")) });
  if (lista.isPending) return <Cargando />;
  if (lista.error) return <MensajeError error={lista.error} />;
  const items = lista.data?.data ?? [];
  const dni = items.find((x) => x.proveedor === "CONSULTA_DNI");
  const r2 = items.find((x) => x.proveedor === "CLOUDFLARE_R2");

  return (
    <div className="space-y-6">
      <p className="flex items-center gap-2 text-xs text-tenue">
        <ShieldCheck className="size-4 text-marca" />
        Las credenciales sensibles se almacenan cifradas con AES-256-GCM y nunca regresan al navegador.
      </p>
      <TarjetaDni key={`dni-${dni?.updated_at ?? "0"}`} integ={dni} />
      <TarjetaR2 key={`r2-${r2?.updated_at ?? "0"}`} integ={r2} />
    </div>
  );
}

function EditarSuscripcion({ s }: { s: components["schemas"]["Suscripcion"] }) {
  const [planCodigo, setPlanCodigo] = useState<"BASICO" | "EMPRESARIAL">(s.plan.codigo === "BASICO" ? "BASICO" : "EMPRESARIAL");
  const [estado, setEstado] = useState(s.estado);
  const [fin, setFin] = useState(s.fin ?? "");
  const [auto, setAuto] = useState(s.renovacion_automatica ?? true);
  const [obs, setObs] = useState(s.observaciones ?? "");

  const guardar = useAccion(
    () =>
      ok(
        api.PATCH("/suscripcion", {
          body: {
            plan_codigo: planCodigo,
            estado,
            fin: fin || undefined,
            renovacion_automatica: auto,
            observaciones: obs.trim() || undefined,
          },
        }),
      ),
    { invalidar: ["suscripcion"], exito: "Suscripción actualizada" },
  );

  return (
    <Tarjeta titulo="Administrar plan y vigencia">
      <FormularioAccion onEnviar={() => guardar.mutate(undefined)} onCancelar={() => {}} enviando={guardar.isPending} error={guardar.error} textoEnviar="Guardar plan">
        <div className="grid gap-4 sm:grid-cols-3">
          <Campo etiqueta="Plan">
            <select value={planCodigo} onChange={(e) => setPlanCodigo(e.target.value as "BASICO" | "EMPRESARIAL")} className={campo}>
              <option value="BASICO">Básico</option>
              <option value="EMPRESARIAL">Empresarial</option>
            </select>
          </Campo>
          <Campo etiqueta="Estado">
            <select value={estado} onChange={(e) => setEstado(e.target.value as typeof estado)} className={campo}>
              <option value="PRUEBA">Prueba</option>
              <option value="ACTIVA">Activa</option>
              <option value="VENCIDA">Vencida</option>
              <option value="SUSPENDIDA">Suspendida</option>
              <option value="CANCELADA">Cancelada</option>
            </select>
          </Campo>
          <Campo etiqueta="Vigencia hasta">
            <input type="date" value={fin} onChange={(e) => setFin(e.target.value)} className={campo} />
          </Campo>
          <Campo etiqueta="Observaciones" className="sm:col-span-3">
            <input value={obs} maxLength={300} onChange={(e) => setObs(e.target.value)} className={campo} />
          </Campo>
        </div>
        <Interruptor activo={auto} onCambiar={setAuto} etiqueta="Renovación automática" />
      </FormularioAccion>
    </Tarjeta>
  );
}

export function SeccionSuscripcion() {
  const sub = useQuery({ queryKey: ["suscripcion"], queryFn: () => ok(api.GET("/suscripcion")) });
  if (sub.isPending) return <Cargando />;
  if (sub.error) return <MensajeError error={sub.error} />;
  const s = sub.data;

  const barras = [
    { etiqueta: "Sucursales", usado: s.uso.sucursales, max: s.plan.max_sucursales },
    { etiqueta: "Usuarios activos", usado: s.uso.usuarios, max: s.plan.max_usuarios },
    { etiqueta: "Productos activos", usado: s.uso.productos, max: s.plan.max_productos },
  ];

  return (
    <div className="space-y-6">
      <Tarjeta
        titulo={`Plan ${s.plan.nombre}`}
        acciones={<Insignia tono={s.estado === "ACTIVA" ? "verde" : s.estado === "PRUEBA" ? "azul" : "ambar"}>{s.estado}</Insignia>}
      >
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div className="flex items-center gap-3">
            <div className="grid size-11 place-items-center rounded-xl bg-marca-suave text-marca">
              <Cloud className="size-5" />
            </div>
            <div>
              <p className="text-lg font-semibold text-tinta">{s.plan.nombre} ({s.plan.codigo})</p>
              <p className="text-xs text-tenue">
                Inicio: {fecha(s.inicio)}{s.fin ? ` · Vigencia hasta ${fecha(s.fin)}` : " · Sin fecha de vencimiento"}
              </p>
            </div>
          </div>
          <div className="text-right">
            <p className="text-2xl font-semibold tabular-nums text-tinta">{soles(s.precio)}</p>
            <p className="text-xs text-tenue">por mes</p>
          </div>
        </div>
      </Tarjeta>

      <Tarjeta titulo="Consumo frente a los límites del plan">
        <div className="space-y-4">
          {barras.map((b) => {
            const pct = b.max && b.max > 0 ? Math.min(100, Math.round((b.usado / b.max) * 100)) : 0;
            return (
              <div key={b.etiqueta}>
                <div className="mb-1.5 flex justify-between text-sm">
                  <span className="font-medium text-tinta">{b.etiqueta}</span>
                  <span className="tabular-nums text-tenue">
                    {b.usado} {b.max ? `/ ${b.max}` : "(ilimitado)"}
                  </span>
                </div>
                <div className="h-2.5 w-full overflow-hidden rounded-full bg-superficie-alt">
                  <div className={`h-2.5 rounded-full transition-all ${pct >= 90 ? "bg-amber-500" : "bg-marca"}`} style={{ width: b.max ? `${pct}%` : "15%" }} />
                </div>
              </div>
            );
          })}
        </div>
      </Tarjeta>

      <EditarSuscripcion key={s.plan.codigo + s.estado + (s.fin ?? "")} s={s} />
    </div>
  );
}
