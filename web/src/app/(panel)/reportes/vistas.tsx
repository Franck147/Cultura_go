"use client";

import type { components } from "@/lib/api/esquema";
import { cantidad, fecha, fechaHora, soles } from "@/lib/formato";
import { Barras, Columnas } from "@/components/graficos";
import { Insignia, Kpi, Tarjeta, Vacio, estiloTabla } from "@/components/ui";

export function VistaVentasDiarias({ d }: { d: components["schemas"]["ReporteVentasDiarias"] }) {
  const tendencia = d.items.map((x) => ({
    etiqueta: String(x.fecha).slice(5, 10),
    detalle: `${fecha(x.fecha)}${x.sucursal ? ` · ${x.sucursal}` : ""}`,
    valor: Number(x.ventas_netas),
  }));
  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <Kpi etiqueta="Total ventas" valor={soles(d.total_ventas)} detalle={`${d.cantidad_ventas} emitidas`} />
        <Kpi etiqueta="Devoluciones" valor={soles(d.devoluciones)} />
        <Kpi etiqueta="Ventas netas" valor={soles(d.ventas_netas)} />
        <Kpi etiqueta="Anuladas" valor={d.anuladas} />
      </div>
      {d.items.length > 0 && (
        <Tarjeta titulo="Evolución de ventas netas">
          <Columnas datos={tendencia} titulo="Ventas netas diarias" />
        </Tarjeta>
      )}
      <Tarjeta titulo="Detalle por día y sucursal">
        {d.items.length === 0 ? <Vacio texto="Sin datos en el período" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Fecha</th><th className={estiloTabla.th}>Sucursal</th>
                <th className={`${estiloTabla.th} text-right`}>Ventas</th><th className={`${estiloTabla.th} text-right`}>Total</th>
                <th className={`${estiloTabla.th} text-right`}>Devoluciones</th><th className={`${estiloTabla.th} text-right`}>Neto</th>
                <th className={`${estiloTabla.th} text-right`}>Ticket prom.</th><th className={`${estiloTabla.th} text-right`}>Crédito</th>
              </tr></thead>
              <tbody>
                {d.items.map((x, idx) => (
                  <tr key={`${x.fecha}-${x.sucursal_id ?? idx}`} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}>{fecha(x.fecha)}</td>
                    <td className={estiloTabla.td}>{x.sucursal ?? "Consolidado"}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{x.cantidad_ventas}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.total_ventas)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.devoluciones)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{soles(x.ventas_netas)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.ticket_promedio)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.total_credito)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Tarjeta>
    </div>
  );
}

export function VistaVentasPorProducto({ d }: { d: components["schemas"]["ReporteVentasPorProducto"] }) {
  const tieneCostos = d.items.some((x) => x.costo !== undefined && x.costo !== null);
  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-2">
        <Kpi etiqueta="Total vendido" valor={soles(d.total_vendido)} />
        <Kpi etiqueta="Productos listados" valor={d.items.length} />
      </div>
      {d.items.length > 0 && (
        <Tarjeta titulo="Top productos por facturación">
          <Barras datos={d.items.slice(0, 10).map((x) => ({ etiqueta: x.descripcion, valor: Number(x.total_vendido), nota: `${cantidad(x.cantidad)} und.` }))} />
        </Tarjeta>
      )}
      <Tarjeta titulo="Ranking de productos">
        {d.items.length === 0 ? <Vacio texto="Sin ventas de productos en el rango" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Producto</th>
                <th className={`${estiloTabla.th} text-right`}>Cantidad</th>
                <th className={`${estiloTabla.th} text-right`}>Vendido</th>
                {tieneCostos && <th className={`${estiloTabla.th} text-right`}>Costo</th>}
                {tieneCostos && <th className={`${estiloTabla.th} text-right`}>Utilidad bruta</th>}
              </tr></thead>
              <tbody>
                {d.items.map((x, i) => (
                  <tr key={x.variante_id ?? x.producto_id ?? i} className={estiloTabla.fila}>
                    <td className={`${estiloTabla.td} font-medium`}>{x.descripcion}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{cantidad(x.cantidad)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-medium`}>{soles(x.total_vendido)}</td>
                    {tieneCostos && <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.costo)}</td>}
                    {tieneCostos && <td className={`${estiloTabla.td} text-right tabular-nums font-semibold text-emerald-700 dark:text-emerald-300`}>{soles(x.utilidad_bruta)}</td>}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Tarjeta>
    </div>
  );
}

export function VistaVentasPorMetodo({ d }: { d: components["schemas"]["ReporteVentasPorMetodo"] }) {
  return (
    <div className="space-y-6">
      <Kpi etiqueta="Total cobrado" valor={soles(d.total_cobrado)} />
      {d.items.length > 0 && (
        <Tarjeta titulo="Distribución por método de pago">
          <Barras datos={d.items.map((x) => ({ etiqueta: x.metodo, valor: Number(x.total), nota: `${x.operaciones} op.` }))} />
        </Tarjeta>
      )}
      <Tarjeta titulo="Detalle por método">
        {d.items.length === 0 ? <Vacio texto="Sin cobros en el rango" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Método</th><th className={estiloTabla.th}>Tipo</th>
                <th className={`${estiloTabla.th} text-right`}>Operaciones</th><th className={`${estiloTabla.th} text-right`}>Total</th>
              </tr></thead>
              <tbody>
                {d.items.map((x) => (
                  <tr key={x.metodo_pago_id} className={estiloTabla.fila}>
                    <td className={`${estiloTabla.td} font-medium`}>{x.metodo}</td>
                    <td className={estiloTabla.td}><Insignia>{x.tipo}</Insignia></td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{x.operaciones}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{soles(x.total)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Tarjeta>
    </div>
  );
}

export function VistaVentasPorEmpleado({ d }: { d: components["schemas"]["ReporteVentasPorEmpleado"] }) {
  return (
    <div className="space-y-6">
      <Kpi etiqueta="Total vendido" valor={soles(d.total_ventas)} />
      {d.items.length > 0 && (
        <Tarjeta titulo="Comparativa por vendedor / cajero">
          <Barras datos={d.items.map((x) => ({ etiqueta: x.empleado, valor: Number(x.total_ventas), nota: `${x.cantidad_ventas} ventas` }))} />
        </Tarjeta>
      )}
      <Tarjeta titulo="Detalle por colaborador">
        {d.items.length === 0 ? <Vacio texto="Sin ventas en el rango" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Colaborador</th><th className={`${estiloTabla.th} text-right`}>Cantidad</th>
                <th className={`${estiloTabla.th} text-right`}>Total vendido</th><th className={`${estiloTabla.th} text-right`}>Ticket promedio</th>
              </tr></thead>
              <tbody>
                {d.items.map((x) => (
                  <tr key={x.usuario_id} className={estiloTabla.fila}>
                    <td className={`${estiloTabla.td} font-medium`}>{x.empleado}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{x.cantidad_ventas}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{soles(x.total_ventas)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.ticket_promedio)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Tarjeta>
    </div>
  );
}

export function VistaVentasPorCliente({ d }: { d: components["schemas"]["ReporteVentasPorCliente"] }) {
  return (
    <div className="space-y-6">
      <Kpi etiqueta="Total vendido" valor={soles(d.total_ventas)} />
      <Tarjeta titulo="Top clientes">
        {d.items.length === 0 ? <Vacio texto="Sin compras de clientes en el rango" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Cliente</th><th className={estiloTabla.th}>Documento</th>
                <th className={`${estiloTabla.th} text-right`}>Compras</th><th className={`${estiloTabla.th} text-right`}>Total</th>
                <th className={`${estiloTabla.th} text-right`}>Saldo</th><th className={estiloTabla.th}>Última compra</th>
              </tr></thead>
              <tbody>
                {d.items.map((x, idx) => (
                  <tr key={x.cliente_id ?? idx} className={estiloTabla.fila}>
                    <td className={`${estiloTabla.td} font-medium`}>{x.cliente}</td>
                    <td className={`${estiloTabla.td} font-mono text-xs`}>{x.numero_documento ?? "—"}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{x.compras}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{soles(x.total_comprado)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums ${Number(x.saldo_pendiente) > 0 ? "text-red-600 dark:text-red-400 font-medium" : ""}`}>{soles(x.saldo_pendiente)}</td>
                    <td className={estiloTabla.td}>{fechaHora(x.ultima_compra)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Tarjeta>
    </div>
  );
}

export function VistaJornadas({ d }: { d: components["schemas"]["ReporteJornadas"] }) {
  return (
    <div className="space-y-6">
      <Kpi etiqueta="Total en jornadas" valor={soles(d.total_ventas)} />
      <Tarjeta titulo="Historial de jornadas">
        {d.items.length === 0 ? <Vacio texto="Sin jornadas en el rango" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Fecha</th><th className={estiloTabla.th}>Sucursal</th><th className={estiloTabla.th}>Estado</th>
                <th className={estiloTabla.th}>Apertura</th><th className={estiloTabla.th}>Cierre</th>
                <th className={`${estiloTabla.th} text-right`}>Inicial</th><th className={`${estiloTabla.th} text-right`}>Ventas</th>
                <th className={`${estiloTabla.th} text-right`}>Total</th>
              </tr></thead>
              <tbody>
                {d.items.map((x) => (
                  <tr key={x.jornada_id} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}>{fecha(x.fecha_operacion)}</td>
                    <td className={estiloTabla.td}>{x.sucursal}</td>
                    <td className={estiloTabla.td}><Insignia tono={x.estado === "ABIERTA" ? "verde" : "gris"}>{x.estado}</Insignia></td>
                    <td className={estiloTabla.td}>{x.abierta_por} · {fechaHora(x.abierta_en)}</td>
                    <td className={estiloTabla.td}>{x.cerrada_en ? `${x.cerrada_por ?? ""} · ${fechaHora(x.cerrada_en)}` : "—"}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.monto_inicial)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{x.cantidad_ventas}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{soles(x.total_ventas)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Tarjeta>
    </div>
  );
}

export function VistaTurnosArqueos({ d }: { d: components["schemas"]["ReporteTurnosArqueos"] }) {
  return (
    <Tarjeta titulo="Turnos de caja y arqueos">
      {d.items.length === 0 ? <Vacio texto="Sin turnos en el rango" /> : (
        <div className={estiloTabla.contenedor}>
          <table className={estiloTabla.tabla}>
            <thead><tr>
              <th className={estiloTabla.th}>Sucursal / Caja</th><th className={estiloTabla.th}>Cajero</th><th className={estiloTabla.th}>Estado</th>
              <th className={`${estiloTabla.th} text-right`}>Inicial</th><th className={`${estiloTabla.th} text-right`}>Ingresos</th>
              <th className={`${estiloTabla.th} text-right`}>Egresos</th><th className={`${estiloTabla.th} text-right`}>Esperado</th>
              <th className={`${estiloTabla.th} text-right`}>Declarado</th><th className={`${estiloTabla.th} text-right`}>Diferencia</th>
            </tr></thead>
            <tbody>
              {d.items.map((x) => {
                const dif = Number(x.diferencia ?? 0);
                return (
                  <tr key={x.turno_id} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}><p className="font-medium">{x.caja}</p><p className="text-xs text-tenue">{x.sucursal}</p></td>
                    <td className={estiloTabla.td}><p>{x.abierto_por}</p><p className="text-xs text-tenue">{fechaHora(x.abierto_en)}</p></td>
                    <td className={estiloTabla.td}><Insignia tono={x.estado === "ABIERTO" ? "verde" : "gris"}>{x.estado}</Insignia></td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.monto_inicial)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.ingresos)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.egresos)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.monto_esperado)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.monto_final)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-semibold ${x.diferencia ? (dif < 0 ? "text-red-600 dark:text-red-400" : dif > 0 ? "text-amber-600 dark:text-amber-400" : "text-emerald-600 dark:text-emerald-400") : ""}`}>
                      {x.diferencia ? soles(x.diferencia) : "—"}
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
    </Tarjeta>
  );
}

export function VistaInventarioValorizado({ d }: { d: components["schemas"]["ReporteInventarioValorizado"] }) {
  const tieneCostos = d.total_valorizado !== undefined && d.total_valorizado !== null;
  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-2">
        <Kpi etiqueta="Unidades totales" valor={cantidad(d.total_unidades)} />
        {tieneCostos && <Kpi etiqueta="Valor total del inventario" valor={soles(d.total_valorizado)} />}
      </div>
      <Tarjeta titulo="Stock valorizado">
        {d.items.length === 0 ? <Vacio texto="Sin stock valorizado" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Sucursal</th><th className={estiloTabla.th}>SKU</th><th className={estiloTabla.th}>Producto</th>
                <th className={`${estiloTabla.th} text-right`}>Cantidad</th>
                {tieneCostos && <th className={`${estiloTabla.th} text-right`}>Costo prom.</th>}
                {tieneCostos && <th className={`${estiloTabla.th} text-right`}>Valor total</th>}
              </tr></thead>
              <tbody>
                {d.items.map((x, i) => (
                  <tr key={`${x.sucursal_id}-${x.sku_id}-${i}`} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}>{x.sucursal}</td>
                    <td className={`${estiloTabla.td} font-mono text-xs`}>{x.sku}</td>
                    <td className={`${estiloTabla.td} font-medium`}>{x.nombre}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{cantidad(x.cantidad)} {x.unidad_base}</td>
                    {tieneCostos && <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.costo_promedio)}</td>}
                    {tieneCostos && <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{soles(x.valor_total)}</td>}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Tarjeta>
    </div>
  );
}

export function VistaBajoStock({ d }: { d: components["schemas"]["ReporteBajoStock"] }) {
  return (
    <Tarjeta titulo="Productos bajo stock mínimo">
      {d.items.length === 0 ? <Vacio texto="No hay SKUs debajo de su mínimo" /> : (
        <div className={estiloTabla.contenedor}>
          <table className={estiloTabla.tabla}>
            <thead><tr>
              <th className={estiloTabla.th}>Sucursal</th><th className={estiloTabla.th}>SKU</th><th className={estiloTabla.th}>Producto</th>
              <th className={`${estiloTabla.th} text-right`}>Actual</th><th className={`${estiloTabla.th} text-right`}>Mínimo</th>
              <th className={`${estiloTabla.th} text-right`}>Máximo</th><th className={`${estiloTabla.th} text-right`}>Pedir</th>
            </tr></thead>
            <tbody>
              {d.items.map((x, i) => (
                <tr key={`${x.sucursal_id}-${x.sku_id}-${i}`} className={estiloTabla.fila}>
                  <td className={estiloTabla.td}>{x.sucursal}</td>
                  <td className={`${estiloTabla.td} font-mono text-xs`}>{x.sku}</td>
                  <td className={`${estiloTabla.td} font-medium`}>{x.nombre}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums font-semibold text-red-600 dark:text-red-400`}>{cantidad(x.cantidad)} {x.unidad_base}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums`}>{cantidad(x.stock_minimo)}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums`}>{x.stock_maximo ? cantidad(x.stock_maximo) : "—"}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{cantidad(x.cantidad_sugerida)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </Tarjeta>
  );
}

export function VistaLotesPorVencer({ d }: { d: components["schemas"]["ReporteLotesPorVencer"] }) {
  return (
    <Tarjeta titulo="Lotes próximos a vencer o vencidos">
      {d.items.length === 0 ? <Vacio texto="Sin lotes en riesgo para la ventana elegida" /> : (
        <div className={estiloTabla.contenedor}>
          <table className={estiloTabla.tabla}>
            <thead><tr>
              <th className={estiloTabla.th}>Sucursal</th><th className={estiloTabla.th}>Lote</th><th className={estiloTabla.th}>Producto</th>
              <th className={estiloTabla.th}>Vencimiento</th><th className={`${estiloTabla.th} text-right`}>Días</th>
              <th className={`${estiloTabla.th} text-right`}>Cantidad</th><th className={estiloTabla.th}>Estado</th>
            </tr></thead>
            <tbody>
              {d.items.map((x) => (
                <tr key={x.lote_id} className={estiloTabla.fila}>
                  <td className={estiloTabla.td}>{x.sucursal}</td>
                  <td className={`${estiloTabla.td} font-mono text-xs`}>{x.lote}</td>
                  <td className={`${estiloTabla.td} font-medium`}>{x.nombre} <span className="font-mono text-xs text-tenue">({x.sku})</span></td>
                  <td className={estiloTabla.td}>{fecha(x.fecha_vencimiento)}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums`}>{x.dias_restantes}</td>
                  <td className={`${estiloTabla.td} text-right tabular-nums`}>{cantidad(x.cantidad)}</td>
                  <td className={estiloTabla.td}><Insignia tono={x.estado === "VENCIDO" ? "rojo" : x.estado === "POR_VENCER" ? "ambar" : "verde"}>{x.estado}</Insignia></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </Tarjeta>
  );
}

export function VistaCompras({ d }: { d: components["schemas"]["ReporteCompras"] }) {
  return (
    <div className="space-y-6">
      <Kpi etiqueta="Total compras registradas" valor={soles(d.total_compras)} />
      <Tarjeta titulo="Compras del período">
        {d.items.length === 0 ? <Vacio texto="Sin compras en el rango" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Fecha</th><th className={estiloTabla.th}>Sucursal</th><th className={estiloTabla.th}>Documento</th>
                <th className={estiloTabla.th}>Proveedor</th><th className={estiloTabla.th}>Condición</th>
                <th className={estiloTabla.th}>Estado</th><th className={`${estiloTabla.th} text-right`}>Total</th>
              </tr></thead>
              <tbody>
                {d.items.map((x) => (
                  <tr key={x.compra_id} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}>{fecha(x.fecha_emision)}</td>
                    <td className={estiloTabla.td}>{x.sucursal}</td>
                    <td className={estiloTabla.td}>{x.tipo_documento} {x.serie || x.numero ? `${x.serie ?? ""}-${x.numero ?? ""}` : ""}</td>
                    <td className={estiloTabla.td}>{x.proveedor ?? "—"}</td>
                    <td className={estiloTabla.td}>{x.condicion_pago}</td>
                    <td className={estiloTabla.td}><Insignia tono={x.estado === "REGISTRADA" ? "verde" : x.estado === "ANULADA" ? "rojo" : "gris"}>{x.estado}</Insignia></td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{soles(x.total)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Tarjeta>
    </div>
  );
}
