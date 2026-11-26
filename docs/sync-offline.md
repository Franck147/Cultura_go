# Cultura Fit · Protocolo de sincronización offline

Contrato entre el POS (Flutter + Drift) y la API para vender sin internet y reconciliar al volver la conexión. Endpoints: `GET /sync/estado`, `GET /sync/pull`, `POST /sync/push` en [`../api/openapi.yaml`](../api/openapi.yaml).

## Principios

1. **El servidor es la fuente de verdad del catálogo; el POS lo es de lo que ocurrió en la tienda.** Una venta offline ya se cobró y se entregó: el servidor la acepta aunque deje stock negativo (`es_offline = true`), y el Kardex lo deja trazado.
2. **Todo lo que nace en el POS tiene UUIDv7 propio.** El `id` de la venta, del turno o del cliente es la llave de idempotencia: reenviar nunca duplica.
3. **Cada caja numera con su propia serie** (`B002`, `T002`…), entregada al registrar el dispositivo (`POST /dispositivos`). Dos cajas offline nunca emiten el mismo número.
4. **Push antes que pull.** Así el pull ya refleja lo que el propio POS vendió.

## Réplica local (Drift)

El POS mantiene copia de las 27 tablas de `SyncCambios` (catálogo, precios, stock de su sucursal, clientes, métodos de pago, series, cajas, empleados con `pin_hash`, roles y permisos, configuración) más una tabla propia:

| `cola_operaciones` (solo local) | |
|---|---|
| `id` | UUIDv7 de la operación |
| `secuencia_local` | entero creciente por dispositivo |
| `tipo` | `venta.crear`, `turno.cerrar`, … |
| `datos` | JSON con el mismo esquema que el endpoint online |
| `depende_de` | ids de operaciones previas (p. ej. la venta depende de `turno.abrir`) |
| `estado` | `PENDIENTE` → `APLICADA` / `DUPLICADA` / `RECHAZADA` / `CONFLICTO` / `OMITIDA` |

## Pull (servidor → POS)

```
GET /sync/pull?cursor=<último cursor>&limit=1000     X-Sucursal-Id: <sucursal>
→ { cursor, has_more, cambios: { tabla: [filas] }, eliminaciones: [{tabla, id}] }
```

- Primera vez: `cursor=0` (carga completa). Repetir mientras `has_more`.
- Cada fila trae `id`, `version_sync`, `updated_at` y, si aplica, `deleted_at`. El POS hace **upsert por id**; `deleted_at` no nulo = ocultar. `eliminaciones` = borrar localmente.
- `stock` solo trae filas de la sucursal del encabezado.

**Cursor seguro.** `version_sync` sale de una secuencia global, pero las transacciones confirman fuera de orden: una transacción lenta puede publicar la versión 100 después de que otra publicó la 101. Si el cursor saltara a 101, la 100 se perdería para siempre. Regla del servidor:

1. Devuelve todas las filas con `version_sync > cursor`, ordenadas por versión.
2. El `cursor` de respuesta solo avanza sobre el **prefijo de filas cuyo `updated_at` sea anterior a `ahora − 2 min`** (`VentanaSeguraSync`).
3. Las filas más recientes se reenvían en el siguiente pull (el upsert es idempotente) hasta que salen de la ventana.

Es correcto porque ninguna transacción dura más de 30 s (`DuracionMaximaTx` en el `TxManager`, más `statement_timeout` e `idle_in_transaction_session_timeout` en el pool): una fila invisible no puede tener una versión menor que otra de hace más de 2 minutos.

## Push (POS → servidor)

```
POST /sync/push     X-Sucursal-Id: <sucursal>
{ lote_id, dispositivo_id, operaciones: [ {id, secuencia_local, tipo, creado_en, depende_de, datos}, … ≤ 500 ] }
→ { resultados: [ {id, tipo, estado, entidad_id, error} ] }     (siempre 200 si el lote es válido)
```

Procesamiento en el servidor (Fase 3):

1. Ordena por `secuencia_local` y aplica **cada operación en su propia transacción** (una falla no revierte las demás).
2. `INSERT INTO sync_operaciones … ON CONFLICT (id) DO NOTHING`. Si ya existía con estado final, responde `DUPLICADA` con el resultado previo.
3. Si alguna de `depende_de` falló en este lote o antes, responde `OMITIDA` sin ejecutar.
4. Ejecuta el **mismo caso de uso que el endpoint online** (`venta.crear` → `ventas.Servicio.Registrar`, etc.).
5. Guarda el resultado en `sync_operaciones` y `sync_lotes`.

| Tipo | Caso de uso | Reglas offline |
|---|---|---|
| `venta.crear` | `POST /ventas` | Trae `serie_id` + `numero` de la caja y `fecha_emision` del dispositivo; permite stock negativo; si es boleta/factura se encola a SUNAT al llegar |
| `venta.anular` / `devolucion.crear` / `venta.abonar` | endpoints homónimos | Dependen de la venta (`depende_de`) |
| `movimiento_caja.crear` | `POST /movimientos-caja` | Requiere el turno (dependencia) |
| `jornada.abrir` | `POST /jornadas` | Si la sucursal ya tiene otra jornada abierta (abierta online), se **fusiona**: `APLICADA` con `entidad_id` = jornada existente y el POS remapea |
| `turno.abrir` / `turno.cerrar` | `/turnos` | Idempotentes por id; el cierre recalcula el esperado en el servidor |
| `cliente.guardar` | `POST /clientes` | Si el documento ya existe con otro id, `APLICADA` con `entidad_id` del cliente existente; el POS remapea sus ventas locales |

**Estados finales.** `APLICADA` y `DUPLICADA` son éxito (no reintentar). `RECHAZADA` es definitiva (p. ej. una venta con total que no cuadra): el POS la marca para revisión del supervisor. `CONFLICTO` requiere intervención humana. `OMITIDA` se reintenta cuando su dependencia se resuelva.

## Reintentos y errores de red

- Timeout, 5xx o caída de red: reenviar el **mismo** `lote_id` con las mismas operaciones (idempotente). Backoff exponencial con tope de 5 min.
- `401 TOKEN_EXPIRADO`: refrescar con `POST /auth/refresh` y reintentar; si el refresh falla, el POS sigue vendiendo offline y pide iniciar sesión cuando haya conexión.
- Reloj: al conectar, `GET /sync/estado`; si el reloj del dispositivo difiere más de 5 min del servidor, el POS avisa (la `fecha_emision` de los comprobantes depende de él).

## Qué ve el cajero

- Stock local: el POS descuenta al vender; el siguiente pull trae el saldo real de la sucursal.
- Indicador de sincronización: operaciones pendientes, última sincronización y alertas de `RECHAZADA`/`CONFLICTO`.
- Boletas y facturas offline se imprimen con su número; el envío a SUNAT ocurre al sincronizar (SUNAT acepta el envío posterior dentro del plazo vigente).
