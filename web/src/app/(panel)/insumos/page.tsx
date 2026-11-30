"use client";

import { useState } from "react";
import { Building2, Plus, Wheat } from "lucide-react";
import { api, ok } from "@/lib/api/cliente";
import { useAccion } from "@/lib/acciones";
import { useSucursal } from "@/lib/hooks";
import { tienePermiso } from "@/lib/sesion";
import { cantidad, soles } from "@/lib/formato";
import { PaginaAnimada } from "@/components/animacion";
import { Campo, FormularioAccion, Modal, aCantidad, campo } from "@/components/formulario";
import { Boton, Encabezado, EsqueletoTabla, Insignia, MensajeError, Tarjeta, Vacio, estiloTabla } from "@/components/ui";
import { ModalStockSucursales } from "@/components/modal-stock-sucursales";
import { unidadCorta, useProductosDeLinea } from "@/components/recetas";

const UNIDADES = [
  { codigo: "G", texto: "Gramos (g)" },
  { codigo: "ML", texto: "Mililitros (ml)" },
  { codigo: "SRV", texto: "Scoops" },
  { codigo: "UND", texto: "Unidades" },
  { codigo: "KG", texto: "Kilogramos (kg)" },
  { codigo: "L", texto: "Litros (L)" },
];

/**
 * Ingredientes de batidos y postres (frutos secos, leche, avena…). Se cuentan
 * en su unidad base y no se ofrecen en el POS. Las reposiciones entran por
 * Compras o ajustes de Inventario.
 */
export default function PaginaInsumos() {
  const { sesion } = useSucursal();
  const puede = (p: string) => tienePermiso(sesion, p);
  const insumos = useProductosDeLinea("INSUMO");
  const [nuevo, setNuevo] = useState(false);
  const [stockInsumo, setStockInsumo] = useState<{ id: string; nombre: string } | null>(null);
  const verCostos = puede("productos.ver_costos");
  const verInventario = puede("inventario.ver");

  if (!puede("productos.ver")) {
    return <PaginaAnimada><Encabezado titulo="Insumos" /><Vacio texto="Tu rol no tiene acceso al catálogo" /></PaginaAnimada>;
  }

  return (
    <PaginaAnimada>
      <Encabezado
        titulo="Insumos"
        descripcion="Ingredientes de batidos y postres, en gramos, mililitros o scoops. No aparecen en el punto de venta."
        acciones={puede("productos.crear") && <Boton onClick={() => setNuevo(true)}><Plus className="size-4" /> Nuevo insumo</Boton>}
      />
      <Tarjeta>
        {insumos.isPending ? (
          <EsqueletoTabla />
        ) : insumos.error ? (
          <MensajeError error={insumos.error} />
        ) : insumos.data.data.length === 0 ? (
          <Vacio
            icono={Wheat}
            titulo="Registra tus insumos"
            texto="Por ejemplo: almendras en gramos, leche en ml o la proteína por scoop. Luego úsalos en las recetas."
            accion={puede("productos.crear") && <Boton onClick={() => setNuevo(true)}><Plus className="size-4" /> Nuevo insumo</Boton>}
          />
        ) : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead>
                <tr>
                  <th className={estiloTabla.th}>Insumo</th>
                  <th className={estiloTabla.th}>Unidad</th>
                  <th className={`${estiloTabla.th} text-right`}>Disponible</th>
                  {verCostos && <th className={`${estiloTabla.th} text-right`}>Costo por unidad</th>}
                  <th className={estiloTabla.th}>Estado</th>
                  {verInventario && <th className={estiloTabla.th}><span className="sr-only">Sucursales</span></th>}
                </tr>
              </thead>
              <tbody>
                {insumos.data.data.map((p) => {
                  const v = p.variantes[0];
                  const estado = v?.stock?.estado;
                  return (
                    <tr key={p.id} className={estiloTabla.fila}>
                      <td className={`${estiloTabla.td} font-medium`}>{p.nombre}</td>
                      <td className={estiloTabla.td}>{unidadCorta(p.unidad_medida)}</td>
                      <td className={`${estiloTabla.td} text-right tabular-nums`}>{cantidad(v?.stock?.disponible)} {unidadCorta(p.unidad_medida)}</td>
                      {verCostos && (
                        <td className={`${estiloTabla.td} text-right tabular-nums`}>
                          {v?.costo_referencial != null ? `S/ ${Number(v.costo_referencial).toFixed(4)}` : "—"}
                        </td>
                      )}
                      <td className={estiloTabla.td}>
                        <Insignia tono={estado === "SIN_STOCK" ? "rojo" : estado === "BAJO" ? "ambar" : "verde"}>
                          {estado === "SIN_STOCK" ? "Agotado" : estado === "BAJO" ? "Por reponer" : "Con stock"}
                        </Insignia>
                      </td>
                      {verInventario && (
                        <td className={`${estiloTabla.td} text-right`}>
                          <button
                            type="button"
                            onClick={() => setStockInsumo({ id: p.id, nombre: p.nombre })}
                            title="Ver y actualizar stock por sucursal"
                            className="inline-flex items-center gap-1 rounded-md border border-borde px-2 py-1 text-xs font-medium text-tenue hover:border-marca hover:text-marca"
                          >
                            <Building2 className="size-3.5" aria-hidden /> Sedes
                          </button>
                        </td>
                      )}
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </Tarjeta>
      <p className="mt-3 text-xs text-tenue">
        Para reponer un insumo registra una compra o un ajuste de inventario. El costo de referencia se usa para estimar el costo de cada receta.
      </p>
      {nuevo && <NuevoInsumo onCerrar={() => setNuevo(false)} />}
      {stockInsumo && <ModalStockSucursales productoId={stockInsumo.id} nombreInicial={stockInsumo.nombre} onCerrar={() => setStockInsumo(null)} />}
    </PaginaAnimada>
  );
}

function NuevoInsumo({ onCerrar }: { onCerrar: () => void }) {
  const { id: sucursalId } = useSucursal();
  const [nombre, setNombre] = useState("");
  const [unidad, setUnidad] = useState("G");
  const [costoPaquete, setCostoPaquete] = useState("");
  const [contenido, setContenido] = useState("");
  const [stock, setStock] = useState("");

  // El costo se ingresa como lo compras (S/ 25 la bolsa de 1000 g) y se guarda por unidad base.
  const costoUnidad = Number(costoPaquete) > 0 && Number(contenido) > 0 ? Number(costoPaquete) / Number(contenido) : 0;

  const accion = useAccion(
    () => ok(api.POST("/productos", {
      body: {
        nombre: nombre.trim(),
        tipo: "BIEN",
        linea: "INSUMO",
        unidad_medida: unidad,
        variantes: [{
          precio_venta: "0.00",
          costo_referencial: costoUnidad.toFixed(6),
          inventario_inicial: Number(stock) > 0 && sucursalId
            ? [{ sucursal_id: sucursalId, cantidad: aCantidad(stock), costo_unitario: costoUnidad.toFixed(6) }]
            : undefined,
        }],
      },
    })),
    { invalidar: ["productos", "stock"], exito: (p) => `Insumo «${p.nombre}» creado`, alTerminar: onCerrar },
  );

  return (
    <Modal titulo="Nuevo insumo" onCerrar={onCerrar}>
      <FormularioAccion onEnviar={() => accion.mutate(undefined)} onCancelar={onCerrar} enviando={accion.isPending} error={accion.error} textoEnviar="Crear insumo">
        <div className="grid gap-4 sm:grid-cols-3">
          <Campo etiqueta="Nombre" className="sm:col-span-2">
            <input required minLength={2} maxLength={150} value={nombre} onChange={(e) => setNombre(e.target.value)} className={campo} placeholder="Ej.: Almendras" />
          </Campo>
          <Campo etiqueta="Se mide en">
            <select value={unidad} onChange={(e) => setUnidad(e.target.value)} className={campo}>
              {UNIDADES.map((u) => <option key={u.codigo} value={u.codigo}>{u.texto}</option>)}
            </select>
          </Campo>
        </div>
        <div className="grid gap-4 sm:grid-cols-2">
          <Campo etiqueta="Precio de compra (S/)" ayuda="Lo que pagas por el paquete">
            <input inputMode="decimal" value={costoPaquete} onChange={(e) => setCostoPaquete(e.target.value)} className={campo} placeholder="Ej.: 25.00" />
          </Campo>
          <Campo etiqueta={`Contenido del paquete (${unidadCorta(unidad)})`}>
            <input inputMode="decimal" value={contenido} onChange={(e) => setContenido(e.target.value)} className={campo} placeholder="Ej.: 1000" />
          </Campo>
        </div>
        {costoUnidad > 0 && (
          <p className="-mt-2 text-xs text-tenue">Costo por {unidadCorta(unidad)}: {soles(costoUnidad)} ({costoUnidad.toFixed(4)})</p>
        )}
        <Campo etiqueta={`Stock inicial en esta sucursal (${unidadCorta(unidad)}, opcional)`}>
          <input inputMode="decimal" value={stock} onChange={(e) => setStock(e.target.value)} className={`${campo} w-40`} placeholder="0" />
        </Campo>
      </FormularioAccion>
    </Modal>
  );
}
