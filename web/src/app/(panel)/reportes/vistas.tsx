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
    <Tarjeta titulo="Aperturas de caja y arqueos">
      {d.items.length === 0 ? <Vacio texto="Sin aperturas de caja en el rango" /> : (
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

export function VistaResumenFinanciero({ d }: { d: components["schemas"]["ReporteResumenFinanciero"] }) {
  const tendencia = d.tendencia_diaria.map((x) => ({
    etiqueta: String(x.fecha).slice(5, 10),
    detalle: fecha(x.fecha),
    valor: Number(x.total),
  }));

  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <Kpi
          etiqueta="Ventas netas"
          valor={soles(d.ventas_netas)}
          detalle={`${d.cantidad_ventas} tickets · Brutas: ${soles(d.ventas_brutas)}`}
        />
        <Kpi
          etiqueta="Descuentos aplicados"
          valor={soles(d.total_descuentos)}
          detalle={`En gastos: ${soles(d.gastos_descuentos)}`}
        />
        <Kpi
          etiqueta="Gastos operativos"
          valor={soles(d.gastos_operativos)}
          detalle={`Total egresos: ${soles(d.total_gastos)}`}
        />
        <Kpi
          etiqueta="Utilidad neta"
          valor={soles(d.utilidad_neta)}
          detalle={`Margen: ${d.margen_rentabilidad.toFixed(1)}% · Ticket prom.: ${soles(d.ticket_promedio)}`}
        />
      </div>

      <div className="grid gap-6 xl:grid-cols-3">
        <Tarjeta titulo="Tendencia diaria de ventas" className="xl:col-span-2">
          {tendencia.length === 0 ? (
            <Vacio texto="Sin ventas en el período seleccionado" />
          ) : (
            <Columnas datos={tendencia} titulo="Ventas netas por día en el período" />
          )}
        </Tarjeta>
        <Tarjeta titulo="Cobros por método de pago">
          {d.por_metodo.length === 0 ? (
            <Vacio texto="Sin cobros en el período" />
          ) : (
            <Barras
              datos={d.por_metodo.map((m) => ({
                etiqueta: m.metodo,
                valor: Number(m.total),
                nota: `${m.operaciones} op.`,
              }))}
            />
          )}
        </Tarjeta>
      </div>

      <Tarjeta
        titulo="Rendimiento por cajero"
        acciones={<span className="text-xs text-tenue">Clientes activos en la empresa: {d.clientes_activos}</span>}
      >
        {d.por_cajero.length === 0 ? (
          <Vacio texto="Sin ventas por cajero en el período" />
        ) : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead>
                <tr>
                  <th className={estiloTabla.th}>Cajero</th>
                  <th className={estiloTabla.th}>Rol</th>
                  <th className={`${estiloTabla.th} text-right`}>Tickets</th>
                  <th className={`${estiloTabla.th} text-right`}>Efectivo</th>
                  <th className={`${estiloTabla.th} text-right`}>Tarjeta</th>
                  <th className={`${estiloTabla.th} text-right`}>Yape / Plin</th>
                  <th className={`${estiloTabla.th} text-right`}>Transf.</th>
                  <th className={`${estiloTabla.th} text-right`}>Ticket prom.</th>
                  <th className={`${estiloTabla.th} text-right`}>Total</th>
                  <th className={`${estiloTabla.th} text-right`}>% Part.</th>
                </tr>
              </thead>
              <tbody>
                {d.por_cajero.map((c) => (
                  <tr key={c.usuario_id} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}>
                      <p className="font-medium">{c.nombre}</p>
                      {c.email && <p className="text-xs text-tenue">{c.email}</p>}
                    </td>
                    <td className={estiloTabla.td}><Insignia tono="gris">{c.rol}</Insignia></td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{c.cantidad_ventas}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(c.efectivo)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(c.tarjeta)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(c.yape_plin)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(c.transferencia)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(c.ticket_promedio)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{soles(c.total_recaudado)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>
                      <Insignia tono="azul">{c.participacion_porc.toFixed(1)}%</Insignia>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </Tarjeta>

      <Tarjeta titulo={`Detalle de tickets (${d.tickets_truncados ? `${d.tickets.length} más recientes` : d.tickets.length})`}>
        {d.tickets_truncados && (
          <p className="mb-3 rounded-lg bg-amber-50 px-3 py-2 text-xs text-amber-900 dark:bg-amber-950/50 dark:text-amber-200">
            El período tiene más tickets de los que se muestran aquí. Exporta a CSV para descargarlos todos.
          </p>
        )}
        {d.tickets.length === 0 ? (
          <Vacio texto="Sin tickets emitidos en el rango" />
        ) : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead>
                <tr>
                  <th className={estiloTabla.th}>Ticket</th>
                  <th className={estiloTabla.th}>Fecha</th>
                  <th className={estiloTabla.th}>Sucursal</th>
                  <th className={estiloTabla.th}>Cajero</th>
                  <th className={estiloTabla.th}>Cliente</th>
                  <th className={estiloTabla.th}>Método</th>
                  <th className={`${estiloTabla.th} text-right`}>Desc.</th>
                  <th className={`${estiloTabla.th} text-right`}>Total</th>
                </tr>
              </thead>
              <tbody>
                {d.tickets.map((t) => (
                  <tr key={t.id} className={estiloTabla.fila}>
                    <td className={`${estiloTabla.td} font-mono text-xs`}>{t.numero_completo}</td>
                    <td className={estiloTabla.td}>{fechaHora(t.fecha_emision)}</td>
                    <td className={estiloTabla.td}>{t.sucursal}</td>
                    <td className={estiloTabla.td}>{t.cajero}</td>
                    <td className={estiloTabla.td}>
                      <p>{t.cliente}</p>
                      {t.documento_cliente && <p className="font-mono text-xs text-tenue">{t.documento_cliente}</p>}
                    </td>
                    <td className={estiloTabla.td}>{t.metodo_pago}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums text-tenue`}>{soles(t.descuento)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{soles(t.total)}</td>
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

export function VistaBitacoraMovimientos({ d }: { d: components["schemas"]["ReporteBitacoraMovimientos"] }) {
  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <Kpi etiqueta="Total registros" valor={d.total_registros} />
        {d.resumen_categorias.slice(0, 3).map((c) => (
          <Kpi key={c.categoria} etiqueta={c.categoria} valor={`${c.cantidad} mov.`} detalle={c.monto_total ? soles(c.monto_total) : undefined} />
        ))}
      </div>
      <Tarjeta titulo={`Bitácora (${d.items.length})`}>
        {d.items.length === 0 ? <Vacio texto="Sin movimientos en este filtro" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Fecha</th>
                <th className={estiloTabla.th}>Módulo</th>
                <th className={estiloTabla.th}>Referencia</th>
                <th className={estiloTabla.th}>Descripción</th>
                <th className={estiloTabla.th}>Sucursal</th>
                <th className={estiloTabla.th}>Usuario</th>
                <th className={`${estiloTabla.th} text-right`}>Cant. / Monto</th>
                <th className={estiloTabla.th}>Estado</th>
              </tr></thead>
              <tbody>
                {d.items.map((x) => (
                  <tr key={`${x.categoria}-${x.id}`} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}>{fechaHora(x.fecha)}</td>
                    <td className={estiloTabla.td}><Insignia tono={x.categoria === "VENTAS" ? "verde" : x.categoria === "CAJA" ? "azul" : x.categoria === "INVENTARIO" ? "ambar" : "gris"}>{x.categoria}</Insignia></td>
                    <td className={`${estiloTabla.td} font-mono text-xs`}>{x.referencia}</td>
                    <td className={estiloTabla.td}>{x.descripcion}</td>
                    <td className={estiloTabla.td}>{x.sucursal}</td>
                    <td className={estiloTabla.td}>{x.usuario}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-medium`}>
                      {x.monto != null ? soles(x.monto) : x.cantidad != null ? cantidad(x.cantidad) : "—"}
                    </td>
                    <td className={estiloTabla.td}>{x.estado ? <Insignia tono="gris">{x.estado}</Insignia> : "—"}</td>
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

export function VistaMovimientosInventario({ d }: { d: components["schemas"]["ReporteMovimientosInventario"] }) {
  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-3">
        <Kpi etiqueta="Total entradas" valor={cantidad(d.total_entradas)} />
        <Kpi etiqueta="Total salidas" valor={cantidad(d.total_salidas)} />
        <Kpi etiqueta="Valorizado mov." valor={d.total_valorizado != null ? soles(d.total_valorizado) : "—"} />
      </div>
      <Tarjeta titulo={`Movimientos de inventario (${d.items.length})`}>
        {d.items.length === 0 ? <Vacio texto="Sin movimientos de inventario" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Fecha</th>
                <th className={estiloTabla.th}>Sucursal</th>
                <th className={estiloTabla.th}>Producto</th>
                <th className={estiloTabla.th}>Tipo</th>
                <th className={`${estiloTabla.th} text-right`}>Entrada / Salida</th>
                <th className={`${estiloTabla.th} text-right`}>Saldo</th>
                <th className={estiloTabla.th}>Documento</th>
                <th className={estiloTabla.th}>Usuario</th>
              </tr></thead>
              <tbody>
                {d.items.map((x) => {
                  const esEntrada = Number(x.entrada) > 0;
                  return (
                    <tr key={x.id} className={estiloTabla.fila}>
                      <td className={estiloTabla.td}>{fechaHora(x.fecha)}</td>
                      <td className={estiloTabla.td}>{x.sucursal}</td>
                      <td className={estiloTabla.td}>
                        <p className="font-medium">{x.producto}</p>
                        <p className="font-mono text-xs text-tenue">{x.sku}{x.lote ? ` · Lote ${x.lote}` : ""}</p>
                      </td>
                      <td className={estiloTabla.td}><Insignia tono={esEntrada ? "verde" : "ambar"}>{x.tipo}</Insignia></td>
                      <td className={`${estiloTabla.td} text-right tabular-nums font-semibold ${esEntrada ? "text-emerald-700 dark:text-emerald-300" : "text-red-700 dark:text-red-400"}`}>
                        {esEntrada ? `+${cantidad(x.entrada)}` : `-${cantidad(x.salida)}`}
                      </td>
                      <td className={`${estiloTabla.td} text-right tabular-nums`}>{cantidad(x.saldo_cantidad)}</td>
                      <td className={estiloTabla.td}>{x.documento ?? x.documento_tipo ?? "—"}</td>
                      <td className={estiloTabla.td}>{x.usuario ?? "—"}</td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </Tarjeta>
    </div>
  );
}

export function VistaMovimientosCaja({ d }: { d: components["schemas"]["ReporteMovimientosCaja"] }) {
  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-3">
        <Kpi etiqueta="Total ingresos" valor={soles(d.total_ingresos)} />
        <Kpi etiqueta="Total egresos" valor={soles(d.total_egresos)} />
        <Kpi etiqueta="Flujo neto" valor={soles(d.neto)} />
      </div>
      {d.por_concepto.length > 0 && (
        <Tarjeta titulo="Resumen por concepto">
          <Barras datos={d.por_concepto.map((c) => ({ etiqueta: `${c.concepto} (${c.tipo})`, valor: Number(c.total), nota: `${c.operaciones} op.` }))} />
        </Tarjeta>
      )}
      <Tarjeta titulo={`Movimientos de caja (${d.items.length})`}>
        {d.items.length === 0 ? <Vacio texto="Sin movimientos de caja" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Fecha</th>
                <th className={estiloTabla.th}>Sucursal</th>
                <th className={estiloTabla.th}>Tipo</th>
                <th className={estiloTabla.th}>Concepto</th>
                <th className={estiloTabla.th}>Método</th>
                <th className={estiloTabla.th}>Usuario</th>
                <th className={`${estiloTabla.th} text-right`}>Monto</th>
                <th className={estiloTabla.th}>Estado</th>
              </tr></thead>
              <tbody>
                {d.items.map((x) => (
                  <tr key={x.id} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}>{fechaHora(x.fecha)}</td>
                    <td className={estiloTabla.td}>{x.sucursal}</td>
                    <td className={estiloTabla.td}><Insignia tono={x.tipo === "INGRESO" ? "verde" : "rojo"}>{x.tipo}</Insignia></td>
                    <td className={estiloTabla.td}>
                      <p className="font-medium">{x.concepto}</p>
                      {x.descripcion && <p className="text-xs text-tenue">{x.descripcion}</p>}
                    </td>
                    <td className={estiloTabla.td}>{x.metodo_pago}</td>
                    <td className={estiloTabla.td}>{x.usuario}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-semibold ${x.tipo === "EGRESO" ? "text-red-700 dark:text-red-400" : "text-emerald-700 dark:text-emerald-300"}`}>
                      {x.tipo === "EGRESO" ? "-" : "+"}{soles(x.monto)}
                    </td>
                    <td className={estiloTabla.td}><Insignia tono={x.estado === "ANULADO" ? "rojo" : "gris"}>{x.estado}</Insignia></td>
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

export function VistaDevoluciones({ d }: { d: components["schemas"]["ReporteDevoluciones"] }) {
  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-3">
        <Kpi etiqueta="Devoluciones" valor={d.cantidad} />
        <Kpi etiqueta="Total devuelto" valor={soles(d.total_devuelto)} />
        <Kpi etiqueta="Reembolsado" valor={soles(d.total_reembolsado)} />
      </div>
      <Tarjeta titulo={`Detalle (${d.items.length})`}>
        {d.items.length === 0 ? <Vacio texto="Sin devoluciones en el rango" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Fecha</th>
                <th className={estiloTabla.th}>Sucursal</th>
                <th className={estiloTabla.th}>Ticket</th>
                <th className={estiloTabla.th}>Cliente</th>
                <th className={estiloTabla.th}>Motivo</th>
                <th className={estiloTabla.th}>Reintegra</th>
                <th className={`${estiloTabla.th} text-right`}>Total</th>
                <th className={`${estiloTabla.th} text-right`}>Reembolso</th>
              </tr></thead>
              <tbody>
                {d.items.map((x) => (
                  <tr key={x.id} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}>{fechaHora(x.fecha)}</td>
                    <td className={estiloTabla.td}>{x.sucursal}</td>
                    <td className={`${estiloTabla.td} font-mono text-xs`}>{x.numero_venta}</td>
                    <td className={estiloTabla.td}>{x.cliente}</td>
                    <td className={estiloTabla.td}>{x.motivo}</td>
                    <td className={estiloTabla.td}><Insignia tono={x.reintegra_stock ? "verde" : "gris"}>{x.reintegra_stock ? "Sí" : "No"}</Insignia></td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.total)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{soles(x.monto_reembolsado)}</td>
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

export function VistaAjustesTransferencias({ d }: { d: components["schemas"]["ReporteAjustesTransferencias"] }) {
  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-2">
        <Kpi etiqueta="Ajustes" valor={d.total_ajustes} />
        <Kpi etiqueta="Transferencias" valor={d.total_transferencias} />
      </div>
      <Tarjeta titulo={`Movimientos (${d.items.length})`}>
        {d.items.length === 0 ? <Vacio texto="Sin ajustes ni transferencias en el rango" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Fecha</th>
                <th className={estiloTabla.th}>Clase</th>
                <th className={estiloTabla.th}>N.º</th>
                <th className={estiloTabla.th}>Origen → Destino</th>
                <th className={estiloTabla.th}>Subtipo / Motivo</th>
                <th className={`${estiloTabla.th} text-right`}>Líneas</th>
                <th className={estiloTabla.th}>Usuario</th>
                <th className={estiloTabla.th}>Estado</th>
              </tr></thead>
              <tbody>
                {d.items.map((x) => (
                  <tr key={`${x.clase}-${x.id}`} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}>{fechaHora(x.fecha)}</td>
                    <td className={estiloTabla.td}><Insignia tono={x.clase === "AJUSTE" ? "ambar" : "azul"}>{x.clase}</Insignia></td>
                    <td className={`${estiloTabla.td} font-mono text-xs`}>{x.numero}</td>
                    <td className={estiloTabla.td}>{x.sucursal_origen}{x.sucursal_destino ? ` → ${x.sucursal_destino}` : ""}</td>
                    <td className={estiloTabla.td}>
                      <p className="font-medium">{x.subtipo}</p>
                      {x.motivo && <p className="text-xs text-tenue">{x.motivo}</p>}
                    </td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{x.cantidad_lineas}</td>
                    <td className={estiloTabla.td}>{x.usuario}</td>
                    <td className={estiloTabla.td}><Insignia tono={x.estado === "APLICADO" || x.estado === "RECIBIDA" ? "verde" : "gris"}>{x.estado}</Insignia></td>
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

export function VistaProducciones({ d }: { d: components["schemas"]["ReporteProducciones"] }) {
  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-3">
        <Kpi etiqueta="Tandas" valor={d.total_tandas} />
        <Kpi etiqueta="Unidades" valor={cantidad(d.total_unidades)} />
        <Kpi etiqueta="Costo total" valor={d.costo_total != null ? soles(d.costo_total) : "—"} />
      </div>
      <Tarjeta titulo={`Producciones (${d.items.length})`}>
        {d.items.length === 0 ? <Vacio texto="Sin producciones registradas" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Fecha</th>
                <th className={estiloTabla.th}>Sucursal</th>
                <th className={estiloTabla.th}>Producto</th>
                <th className={`${estiloTabla.th} text-right`}>Cantidad</th>
                <th className={`${estiloTabla.th} text-right`}>Costo unit.</th>
                <th className={`${estiloTabla.th} text-right`}>Costo total</th>
                <th className={estiloTabla.th}>Usuario</th>
              </tr></thead>
              <tbody>
                {d.items.map((x) => (
                  <tr key={x.id} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}>{fechaHora(x.fecha)}</td>
                    <td className={estiloTabla.td}>{x.sucursal}</td>
                    <td className={estiloTabla.td}>
                      <p className="font-medium">{x.producto}</p>
                      {x.observacion && <p className="text-xs text-tenue">{x.observacion}</p>}
                    </td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-medium`}>{cantidad(x.cantidad)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{x.costo_unitario != null ? soles(x.costo_unitario) : "—"}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{x.costo_total != null ? soles(x.costo_total) : "—"}</td>
                    <td className={estiloTabla.td}>{x.usuario}</td>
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

export function VistaCuentasPorPagar({ d }: { d: components["schemas"]["ReporteCuentasPorPagar"] }) {
  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-3">
        <Kpi etiqueta="Total facturado" valor={soles(d.total_facturado)} />
        <Kpi etiqueta="Total pagado" valor={soles(d.total_pagado)} />
        <Kpi etiqueta="Saldo pendiente" valor={soles(d.saldo_pendiente)} />
      </div>
      <Tarjeta titulo={`Cuentas por pagar (${d.items.length})`}>
        {d.items.length === 0 ? <Vacio texto="Sin cuentas por pagar en el filtro" /> : (
          <div className={estiloTabla.contenedor}>
            <table className={estiloTabla.tabla}>
              <thead><tr>
                <th className={estiloTabla.th}>Sucursal</th>
                <th className={estiloTabla.th}>Proveedor</th>
                <th className={estiloTabla.th}>Documento</th>
                <th className={estiloTabla.th}>Emisión</th>
                <th className={estiloTabla.th}>Vence</th>
                <th className={`${estiloTabla.th} text-right`}>Total</th>
                <th className={`${estiloTabla.th} text-right`}>Pagado</th>
                <th className={`${estiloTabla.th} text-right`}>Saldo</th>
                <th className={estiloTabla.th}>Estado</th>
              </tr></thead>
              <tbody>
                {d.items.map((x) => (
                  <tr key={x.id} className={estiloTabla.fila}>
                    <td className={estiloTabla.td}>{x.sucursal}</td>
                    <td className={estiloTabla.td}>{x.proveedor}</td>
                    <td className={`${estiloTabla.td} font-mono text-xs`}>{x.documento}</td>
                    <td className={estiloTabla.td}>{fecha(x.fecha_emision)}</td>
                    <td className={estiloTabla.td}>{x.fecha_vencimiento ? fecha(x.fecha_vencimiento) : "—"}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.monto_total)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums`}>{soles(x.monto_pagado)}</td>
                    <td className={`${estiloTabla.td} text-right tabular-nums font-semibold`}>{soles(x.saldo)}</td>
                    <td className={estiloTabla.td}>
                      <Insignia tono={x.estado === "PAGADA" ? "verde" : x.estado === "PARCIAL" ? "ambar" : "rojo"}>{x.estado}</Insignia>
                    </td>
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
