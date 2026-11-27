# Cultura Fit · Fase 1 · Modelo de datos PostgreSQL

ERP + POS omnicanal multi-sucursal para suplementos deportivos. Esquema para **PostgreSQL 16/17**, neutral respecto del backend (Go o Laravel): migraciones SQL puras, numeradas.

```
database/
├── migrations/          16 archivos, aplicar en orden (o con `go run ./cmd/migrate` desde backend/)
│   ├── 001_base.sql                    extensiones, uuid_v7(), validación DNI/RUC, triggers genéricos
│   ├── 002_plataforma.sql              catálogos SUNAT, ubigeo, planes, permisos, usuarios
│   ├── 003_empresa.sql                 empresas, ajustes, sucursales, RBAC, cajas, dispositivos, impresoras, métodos de pago, series
│   ├── 004_catalogo.sql                categorías, marcas, atributos, SKUs, lotes, productos, variantes, combos, proveedores, clientes
│   ├── 005_jornadas_turnos.sql         jornadas, turnos de caja, arqueos, conceptos de caja
│   ├── 006_ventas.sql                  ventas, líneas, pagos mixtos, devoluciones + reglas de integridad
│   ├── 007_compras.sql                 compras y líneas (preparado para OCR)
│   ├── 008_inventario_kardex.sql       stock, stock por lote, transferencias, ajustes, KARDEX + trigger
│   ├── 009_movimientos_caja.sql        ingresos / egresos de caja
│   ├── 010_facturacion_electronica.sql comprobantes SUNAT, envíos, resúmenes RC/RA, WhatsApp
│   ├── 011_sync_auditoria.sql          sincronización offline, auditoría, triggers transversales
│   ├── 012_operaciones.sql             provisionamiento y funciones transaccionales
│   ├── 013_vistas.sql                  vistas de dashboard y reportes
│   ├── 014_sesiones_rotacion.sql       refresh token anterior para reintentos del POS (Fase 3)
│   ├── 015_caja_anulacion_motivo.sql   motivo al anular movimientos de caja (Fase 3)
│   └── 016_sync_error_codigo.sql       código de error de la API en sync_operaciones (Fase 3)
├── seeds/
│   ├── 001_catalogos.sql               catálogos SUNAT, permisos y matriz de 5 roles (producción)
│   └── 002_demo_cultura_fit.sql        empresa demo, 3 sucursales, catálogo y stock (solo desarrollo)
└── tests/
    ├── smoke_test.sql                  un día completo de operación con 57 verificaciones (termina en ROLLBACK)
    └── validar.mjs                     PostgreSQL 17 embebido + migraciones + seeds + humo + concurrencia
```

**Tamaño:** 70 tablas · 13 vistas · 245 índices · 207 llaves foráneas · 122 triggers · 36 funciones.

## Cómo aplicarlo

La base debe crearse en **UTF-8**.

```powershell
createdb -E UTF8 -T template0 culturafit
```

```powershell
Get-ChildItem database\migrations\*.sql, database\seeds\001_catalogos.sql | ForEach-Object { psql -v ON_ERROR_STOP=1 -d culturafit -f $_.FullName }
```

Validación completa sin instalar PostgreSQL (descarga binarios de PostgreSQL 17 vía npm):

```powershell
cd database\tests; npm install; npm run validar
```

## Decisiones de diseño

| Tema | Decisión | Por qué |
|---|---|---|
| Multi-empresa | Esquema compartido con `empresa_id` en toda tabla de negocio; empresa → sucursales | Escala a varias empresas sin duplicar esquemas. Al insertar una empresa se provisionan solos configuración, 5 métodos de pago, 5 roles con permisos y conceptos de caja. |
| Llaves | `uuid` **v7** (`uuid_v7()`) | El POS offline genera IDs sin colisiones; v7 es ordenable por tiempo y mantiene los índices compactos. El `id` de la venta es su llave de idempotencia. |
| Producto ≠ stock | `productos` → `producto_variantes` (lo que se vende) → `skus` (lo que se cuenta) con `factor_sku` | Resuelve el **SKU compartido**: el pote de 5 lb (factor 74) y el scoop (factor 1) descuentan del mismo SKU. Combos en `combo_componentes`. Servicios sin SKU. |
| Kardex | `movimientos_stock` es el **único** camino para cambiar stock. Un trigger bloquea la fila de `stock`, calcula saldo y costo promedio ponderado, valida negativos y actualiza lotes | Stock = suma del Kardex siempre (lo verifica la prueba). Escrituras directas a `stock` se rechazan (`CF001`). Kardex inmutable. |
| Costeo | Costo promedio ponderado por sucursal, sin IGV; las salidas se valorizan al promedio; las transferencias trasladan el costo | Método aceptado por SUNAT, simple y estable con transferencias. |
| Lotes | `lotes` por SKU, `stock_lotes` por sucursal; salida **FEFO** automática (`fn_kardex_salida`) | Suplementos con vencimiento; alerta en `v_lotes_por_vencer`. |
| Concurrencia | Bloqueo de fila de stock en orden de `sku_id`; `secuencia` asignada bajo bloqueo | 8 ventas simultáneas sobre 5 unidades: 5 confirmadas, 3 rechazadas, stock 0. |
| Ventas | `BORRADOR → COMPLETADA → ANULADA`; `fn_confirmar_venta` valida totales, serie, reglas SUNAT y descuenta stock en una transacción | Una venta emitida es inmutable (solo admite abonos y anulación). Pago mixto = varias filas en `venta_pagos`; el vuelto y el saldo se calculan solos. |
| Caja | Jornada (sucursal/día) ⊃ turnos (caja/cajero) ⊃ arqueo por método; cierre ciego o declarado | Esperado = inicial + cobros + ingresos − egresos, por método de pago. |
| SUNAT | `comprobantes_electronicos.payload` guarda exactamente lo enviado; cola de reintentos indexada; bitácora `comprobante_envios`; resúmenes RC/RA | Documento autocontenido y auditable; reporte de errores de envío directo. |
| Numeración | `series` + `fn_siguiente_correlativo` (bloqueo de fila). Series ligables a una caja | Cada caja numera offline con su propia serie (p. ej. `B002`) sin chocar con otras. |
| Tipos | `numeric(14,2)` importes · `numeric(18,6)` costos/valores unitarios · `numeric(14,3)` cantidades · `text` + `CHECK` en vez de `ENUM` | Sin errores de flotante; estados ampliables sin migraciones dolorosas. |
| Nombres | Tablas y columnas de dominio en español; `created_at` / `updated_at` / `deleted_at` en inglés | Lenguaje ubicuo del negocio peruano y compatibilidad directa con Eloquent / ORMs de Go. |

## Mapa de módulos → modelo

| Módulo del sistema | Tablas | Vistas / funciones |
|---|---|---|
| 0 · Contexto multi-sucursal | `empresas`, `sucursales`, `empleado_sucursales` | — |
| 1 · Inicio (dashboard) | `jornadas`, `ventas`, `venta_pagos`, `clientes`, `stock` | `v_ventas_diarias`, `v_cobros_por_metodo`, `v_ventas_por_producto`, `v_reponer_pronto`, `v_stock_variantes`, `v_jornadas_resumen` |
| 2 · Configuración | `empresa_configuracion`, `empresa_integraciones`, `cuentas_cobro`, `metodos_pago`, `sucursal_metodos_pago`, `series`, `impresoras`, `dispositivos`, `suscripciones` | `fn_provisionar_empresa` |
| 3 · Inventario y Kardex | `categorias`, `marcas`, `atributos`, `atributo_valores`, `skus`, `lotes`, `productos`, `producto_variantes`, `variante_valores`, `codigos_barra`, `producto_imagenes`, `combo_componentes`, `variante_precios_sucursal`, `proveedores`, `stock`, `stock_lotes`, `movimientos_stock`, `transferencias`, `ajustes_inventario` | `v_kardex`, `v_inventario_valorizado`, `v_lotes_por_vencer`, `fn_despachar_transferencia`, `fn_recibir_transferencia`, `fn_aplicar_ajuste` |
| 4 · Vender (POS) | `ventas`, `venta_detalles`, `venta_pagos`, `clientes` | `fn_siguiente_correlativo`, `fn_confirmar_venta`, `fn_explotar_variante` |
| 5 · Ventas (historial) | `ventas`, `devoluciones`, `comprobantes_electronicos`, `envios_whatsapp` | `fn_anular_venta`, `fn_aplicar_inventario_devolucion` |
| 6 · Cajas, turnos, movimientos, jornadas | `cajas`, `turnos_caja`, `turno_arqueos`, `movimientos_caja`, `conceptos_caja`, `jornadas` | `fn_resumen_turno`, `fn_cerrar_turno`, `fn_cerrar_jornada`, `v_turnos_resumen` |
| 6 · Compras | `compras`, `compra_detalles` | `fn_registrar_compra`, `fn_anular_compra` |
| 6 · Empleados, roles y permisos | `usuarios`, `empleados`, `roles`, `rol_permisos`, `permisos`, `permisos_rol_base`, `sesiones` | — |
| 6 · Clientes (CRM) | `clientes`, `consultas_documentos` (caché RENIEC/SUNAT) | `v_clientes_metricas` |
| 6 · Reportes | todas las anteriores | `v_ventas_por_empleado`, `v_comprobantes_con_error` + vistas de arriba |
| Offline / auditoría | `sync_lotes`, `sync_operaciones`, `sync_eliminaciones`, `auditoria` | triggers `tg_version_sync`, `tg_sync_tombstone`, `tg_auditar` |

## Diagrama del núcleo transaccional

```mermaid
erDiagram
    empresas ||--o{ sucursales : tiene
    sucursales ||--o{ cajas : tiene
    sucursales ||--o{ jornadas : abre
    jornadas ||--o{ turnos_caja : agrupa
    cajas ||--o{ turnos_caja : registra
    productos ||--o{ producto_variantes : "se vende como"
    skus ||--o{ producto_variantes : "descuenta de"
    skus ||--o{ lotes : tiene
    sucursales ||--o{ stock : guarda
    skus ||--o{ stock : "saldo por sucursal"
    lotes ||--o{ stock_lotes : "saldo por sucursal"
    skus ||--o{ movimientos_stock : kardex
    turnos_caja ||--o{ ventas : cobra
    ventas ||--|{ venta_detalles : contiene
    ventas ||--o{ venta_pagos : "pago mixto"
    venta_detalles ||--o{ movimientos_stock : "salida FEFO"
    ventas ||--o| comprobantes_electronicos : "boleta/factura"
    ventas ||--o{ devoluciones : "NC / anulación"
    compras ||--|{ compra_detalles : contiene
    compra_detalles ||--o{ movimientos_stock : entrada
    transferencias ||--|{ transferencia_detalles : contiene
    transferencia_detalles ||--o{ movimientos_stock : "salida + entrada"
    turnos_caja ||--o{ movimientos_caja : "ingresos/egresos"
```

## API transaccional para la Fase 3

El backend abre una transacción, fija el contexto y llama a las funciones; toda la lógica atómica vive en la base y se comporta igual para la API online y para la sincronización offline.

```sql
BEGIN;
SELECT set_config('app.usuario_id', :usuario, true), set_config('app.empresa_id', :empresa, true), set_config('app.ip', :ip, true);
-- INSERT ventas (estado BORRADOR) + venta_detalles + venta_pagos
SELECT fn_confirmar_venta(:venta_id);     -- valida y descuenta stock FEFO
COMMIT;
```

| Función | Hace |
|---|---|
| `fn_siguiente_correlativo(serie_id)` | Reserva el siguiente número de una serie activa. |
| `fn_confirmar_venta(venta_id, permitir_negativo)` | Cuadra totales con las líneas, valida serie, factura→RUC, boleta > S/ 700→documento, crédito→cliente; explota combos/factores y descuenta stock FEFO; fija el costo de cada línea. Las ventas `es_offline` se aceptan aunque dejen stock negativo (ya ocurrieron). |
| `fn_anular_venta(venta_id, usuario, motivo, turno)` | Devolución total, reingreso a los mismos lotes y costo, egreso de caja por método. La NC o baja SUNAT la emite el backend. |
| `fn_aplicar_inventario_devolucion(devolucion_id)` | Reingreso parcial respetando lotes y lo ya devuelto. |
| `fn_registrar_compra` / `fn_anular_compra` | Entrada con lote, conversión a unidad base y costo promedio; reversa. |
| `fn_despachar_transferencia` / `fn_recibir_transferencia` | Salida FEFO en origen (EN_TRANSITO) y entrada en destino con los mismos lotes y costo; recepción parcial. |
| `fn_aplicar_ajuste` | Stock inicial, conteo físico, mermas, vencidos, consumo interno. |
| `fn_resumen_turno` / `fn_cerrar_turno` / `fn_cerrar_jornada` | Esperado por método, arqueo ciego o declarado, consolidación diaria. |

**Errores propios** (`SQLSTATE`) para mapear a HTTP: `CF001` inmutable (409) · `CF002` stock insuficiente (409) · `CF003` serie inválida (422) · `CF004` regla de negocio (422) · `CF005` ya aplicado / idempotencia (409) · `CF404` no existe (404).

## Sincronización offline

- **Pull** (servidor → POS): las 27 tablas que necesita el POS tienen `version_sync` (secuencia global) indexado por `(empresa_id, version_sync)`, y los borrados físicos quedan en `sync_eliminaciones`.
- **Push** (POS → servidor): lotes en `sync_lotes`; cada operación en `sync_operaciones` con UUID del dispositivo como llave de idempotencia (reenviar no duplica). Las ventas offline llegan con `es_offline = true` y número de su serie de caja.
- Protocolo completo, incluida la regla del cursor seguro (ventana de 2 min + transacciones de máx. 30 s): [`../docs/sync-offline.md`](../docs/sync-offline.md).

## Pendientes y decisiones abiertas

1. **Ubigeo:** solo se cargaron 5 distritos de Huamanga; falta importar el catálogo nacional INEI.
2. **Row-Level Security:** el aislamiento entre empresas hoy depende del backend (`empresa_id` en cada consulta). Con varias empresas reales conviene activar RLS sobre `app.empresa_id`.
3. **Cotizaciones:** el requerimiento menciona cuentas de cobro "visibles en cotizaciones", pero no hay módulo de cotizaciones; no se modeló.
4. **Laravel:** si se elige Laravel + Sanctum, `personal_access_tokens` reemplaza a `sesiones`.
5. **Volumen:** con ~3 000 movimientos de Kardex al día no hace falta particionar; revisar al superar ~10 M filas en `movimientos_stock` o `auditoria`.
