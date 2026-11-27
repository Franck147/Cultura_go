# Cultura Fit · Backend (Go)

API REST del ERP/POS en Go con Clean Architecture.

| Módulo | Estado |
|---|---|
| Cimientos (config, PostgreSQL, transacciones con auditoría, migraciones, cadena HTTP, validación contra el contrato) | ✔ Fase 2 |
| **Auth/RBAC** (login, refresh, logout, PIN, contexto, perfil, contraseña, roles, empleados) | ✔ Fase 3 |
| **Contexto** (empresa, sucursales, métodos de pago, series, dispositivos POS) | ✔ Fase 3 |
| **Catálogo** (categorías, marcas, atributos, SKUs, proveedores, productos con variantes/combos/precios por sucursal, escaneo de códigos) | ✔ Fase 3 |
| **Inventario/Kardex** (stock, mínimos, Kardex, lotes por vencer, reposición, ajustes, transferencias) y **Compras** | ✔ Fase 3 |
| **Ventas/POS** (registrar online/offline, historial, KPIs, abonos, anulación, devoluciones) y **Caja** (cajas, jornadas, turnos con cierre ciego, movimientos, conceptos) | ✔ Fase 3 |
| **Clientes** (CRM con métricas, alta idempotente por id y documento, consulta DNI/RUC con caché) y **Dashboard** (widgets de Inicio) | ✔ Fase 3 |
| **Sync offline** (estado, pull por `version_sync` con ventana segura y paginado, push idempotente por operación que reutiliza los casos de uso) | ✔ Fase 3 |

101 de las 104 operaciones del contrato están implementadas. Responden 501 hasta integrar el servicio externo: la subida de archivos de imagen (`multipart` → `.webp` en Cloudflare R2; las imágenes por URL externa ya funcionan) y, en Ventas, `descargarArchivoVenta` (PDF/XML/CDR), `enviarVentaWhatsapp` y `reintentarComprobante` (SUNAT vía APIsPERU).

| Pieza | Elección | Motivo |
|---|---|---|
| Lenguaje | Go 1.27 | Binario único y liviano para un VPS de 4 GB; concurrencia nativa |
| HTTP | Gin 1.12 | Compatible con `net/http`, ecosistema amplio |
| PostgreSQL | pgx/v5 (pool) | Driver nativo, soporta los `SQLSTATE` propios (`CF001`…) |
| Contrato | `../api/openapi.yaml` + oapi-codegen (modelos) + kin-openapi (validación en runtime) | Una sola fuente de verdad para backend, Flutter y panel web |
| Dinero | shopspring/decimal | Nunca `float64` para importes |
| IDs | UUIDv7 (google/uuid) | Mismo formato que la base y el POS offline |
| Logs | `log/slog` JSON | Estándar, listo para Dokploy/Loki |

## Estructura

```
backend/
├── cmd/
│   ├── api/                 servidor REST: raíz de composición (único lugar que conecta capas)
│   └── migrate/             aplica ../database/migrations con checksum + seeds
├── internal/
│   ├── domain/              entidades, reglas puras y puertos (interfaces de repositorio)
│   │   ├── shared/          ID, Actor, Decimal y errores de dominio con códigos estables
│   │   ├── auth/            usuario, empleado, sesión, claims; repos y emisor de tokens
│   │   ├── catalogo/        producto, variante, SKU, combo
│   │   ├── inventario/      stock, Kardex, ajustes, transferencias
│   │   ├── ventas/          venta, líneas, pagos, devoluciones; repos de ventas y series
│   │   ├── caja/            jornada, turno, arqueo, movimientos
│   │   └── sincronizacion/  operaciones offline, cambios para pull
│   ├── application/         casos de uso por módulo (interfaces) + TxManager, Reloj, Actor en contexto
│   ├── infrastructure/
│   │   ├── config/          variables de entorno (12-factor)
│   │   ├── postgres/        pool, TxManager con SET LOCAL de auditoría, SQLSTATE → dominio, migrador, repositorios
│   │   └── security/        JWT HS256, refresh opaco (HMAC), bcrypt, limitador de intentos
│   ├── arranque/            raíz de composición compartida por cmd/api y las pruebas e2e
│   ├── e2e/                 API completa contra PostgreSQL 17 real; valida cada respuesta contra el contrato
│   └── presentation/http/
│       ├── openapi/         modelos + contrato embebido GENERADOS (no editar openapi.gen.go)
│       ├── middleware/      request-id, recuperación, registro, CORS, contrato, seguridad
│       ├── respuesta/       Problem Details (RFC 9457)
│       ├── handlers/        adaptadores HTTP → casos de uso
│       └── router.go
├── arquitectura_test.go     hace cumplir la regla de dependencias
├── oapi-codegen.yaml
└── .env.example
```

**Regla de dependencias** (verificada por `arquitectura_test.go`): `presentation → application → domain ← infrastructure`. El dominio no importa pgx ni Gin; la presentación no conoce PostgreSQL; solo `cmd/` conecta implementaciones concretas.

## Ciclo de una petición

```
RequestID → Recuperación → Registro → CORS
  → Contrato.Validar   ubica la operación en openapi.yaml; valida path, query, cabeceras y cuerpo → 400
  → Seguridad          si exige bearerAuth: token → Actor (empresa, empleado, X-Sucursal-Id, permisos)
                       → 401; comprueba x-permiso de la operación → 403
  → Handler            DTO generado → comando del caso de uso
  → Caso de uso        TxManager.EnTransaccion (SET LOCAL app.usuario_id / empresa_id / ip, máx. 30 s)
                       → repositorios → funciones fn_* de la base (stock, ventas, caja)
  → Respuesta          modelo del contrato; errores CFxxx/SQLSTATE → shared.Error → Problem JSON
Operación del contrato sin handler → 501 NO_IMPLEMENTADO · ruta inexistente → 404
```

Los permisos no se programan a mano: cada operación declara `x-permiso` en el contrato y el middleware lo aplica. Una prueba verifica que todo `x-permiso` exista en `database/seeds/001_catalogos.sql`.

## Autenticación y permisos

| Aspecto | Implementación |
|---|---|
| Access token | JWT HS256, 15 min (`ACCESS_TTL`), con empresa, empleado, sesión y dispositivo. Se valida contra la sesión en **cada** petición: cerrar sesión, desactivar un empleado o cambiar contraseña surte efecto de inmediato |
| Refresh token | Opaco (32 bytes), 30 días deslizantes (`REFRESH_TTL`); en la base solo su HMAC. Rota en cada uso; el anterior vale 30 s más para que el POS pueda reintentar si se cortó la red (migración 014) |
| Contraseñas y PIN | bcrypt (costo 12), compatible con los hashes `$2a$` de `pgcrypto` en los seeds |
| Fuerza bruta | 5 fallos por cuenta (correo, PIN o contraseña) bloquean 15 min; 50 por IP, porque los cajeros de una tienda comparten IP → `429 DEMASIADOS_INTENTOS`. En memoria: válido mientras haya una sola instancia de la API |
| Sucursal activa | `X-Sucursal-Id` se valida contra las sucursales permitidas al empleado → `403 SUCURSAL_NO_PERMITIDA` |
| Permisos | `x-permiso` de cada operación del contrato, contra los permisos del rol leídos en cada petición |
| POS | El login con `dispositivo` registra el equipo y le asigna la caja (si la sucursal tiene una sola) con sus series para numerar offline. `POST /auth/pin` cambia de cajero en ese equipo y cierra la sesión anterior |
| Reglas RBAC | El rol ADMINISTRADOR no pierde permisos ni se desactiva; el propietario no se desactiva ni cambia de rol; nadie se desactiva a sí mismo; desactivar un empleado revoca sus sesiones en la empresa |
| Multiempresa | El token está ligado a una empresa; `POST /auth/contexto` emite uno nuevo para otra y revoca el anterior |

En desarrollo, sin `JWT_SECRET` se usa un secreto aleatorio (las sesiones no sobreviven a un reinicio).

## Catálogo e inventario

| Regla | Dónde |
|---|---|
| Cada variante BIEN tiene un SKU físico. Si no se indica uno compartido, se crea uno propio (`NOMBRE-…-xxxxxxxx`, no compartido) | `application/catalogo.crearSkusPropios` |
| Servicios y combos no tienen SKU; un combo necesita componentes y no puede contener otro combo; una sola variante principal; códigos de barra únicos en la empresa | `domain/catalogo.Producto.Normalizar` + índices de la base |
| `inventario_inicial` del formulario de producto se registra como ajuste `STOCK_INICIAL` por sucursal (Kardex), convertido a unidad base con `factor_sku`; el SKU con lotes exige lote y vencimiento | `application/catalogo.cargarInventarioInicial` |
| No se cambia el SKU ni el factor de una variante cuyo SKU ya tiene Kardex o que ya se vendió (reinterpretaría el stock) | `construirVariante` + `TieneMovimientos` |
| El stock de una variante es `saldo del SKU / factor` (pote cerrado = 74 scoops); el de un combo, el mínimo de sus componentes | vista `v_stock_variantes` |
| Costos, margen y valorización del Kardex solo con `productos.ver_costos`; el margen se calcula sobre el precio sin IGV | handlers + `domain/catalogo.Margen` |
| Conteo físico: el servidor calcula la diferencia contra el saldo (del lote si se indica); mermas, vencidos y consumo interno solo retiran; las entradas de SKUs con lotes exigen lote | `application/inventario.CrearAjuste` + `TipoAjuste.Admite` |
| Despachar una transferencia, aplicar un ajuste o registrar/anular una compra exige que la sucursal activa sea la del documento; recibir, que sea la de destino | `enSucursal` |
| Compras: subtotal por línea `cantidad × costo − descuento`, IGV solo en facturas; una factura del mismo proveedor no se registra dos veces | `domain/inventario.Compra.Calcular` + índice único |
| Ajustes, transferencias y compras aceptan `id` del cliente (idempotentes) | servicios |
| Listados alfabéticos con cursor compuesto (clave normalizada + id): estables aunque se inserten productos entre páginas | `postgres/comun.go` |

## Ventas y caja

| Regla | Dónde |
|---|---|
| `POST /ventas` en **una transacción**: arma las líneas desde el catálogo (descripción, afectación, ICBPER, precio de lista o el de la sucursal), recalcula impuestos, resuelve cliente, turno, serie y número, inserta en `BORRADOR` (ventas + venta_detalles + venta_pagos) y confirma con `fn_confirmar_venta` (stock FEFO, factura → RUC, boleta > S/ 700 → documento, crédito → cliente) | `application/ventas.Registrar` |
| Calculadora de impuestos pura: precios con IGV; por línea valor unitario y de venta, IGV e ICBPER (`cantidad × icbper_monto`); en cabecera gravadas/exoneradas/inafectas con el descuento global prorrateado (el último grupo absorbe el redondeo). Tasas de `empresa_configuracion`. Si no coincide con `total_esperado` → `422 TOTAL_NO_CUADRA` | `domain/ventas/impuestos.go` |
| Idempotencia por `id` del POS: reenviar devuelve `200` con la venta existente (también en carrera: el `23505` de la llave primaria se resuelve releyendo). Igual en jornadas, turnos, movimientos, devoluciones y abonos (por `id` del pago) | servicios |
| Numeración: online, la serie indicada o la de la caja del turno con `fn_siguiente_correlativo`; offline, `serie_id` + `numero` + `fecha_emision` obligatorios (la base acepta stock negativo y adelanta el correlativo). Un número offline repetido → `409 DUPLICADO`. `fecha_negocio` sale de `fecha_emision` en hora de Lima | `application/ventas.numerar` |
| Turno de la operación: el indicado (de la sucursal y abierto, salvo offline) o el turno abierto de la caja del dispositivo (o de la única caja activa de la sucursal). Con `requiere_caja_abierta` y sin turno → `422 CAJA_CERRADA` | `application/caja.TurnoOperativo` |
| Precio distinto al de lista o producto libre exigen `ventas.precio_libre`; descuentos (de línea o global), `ventas.descuento`; saldo pendiente, `ventas.credito` y cliente registrado; origen FACTURADOR, `facturador.emitir`. Online, Yape/Plin/tarjeta exigen referencia; el vuelto solo en efectivo; los pagos no exceden el total | `application/ventas`, `domain/ventas.AplicarPagos` |
| Cliente: `cliente_id` o datos del adquiriente; con `guardar` (por defecto) y documento se crea o actualiza en el CRM. `vendedor_id` es el usuario de un empleado activo | `resolverCliente` |
| Anulación total con `fn_anular_venta`: reingresa a los mismos lotes y costo y, si `reembolsar`, registra el egreso por método en el turno abierto. Ya anulada → `409 CF005`; con devoluciones → `422 CF004`. La NC o baja SUNAT llega con la integración | `application/ventas.Anular` |
| Devolución parcial, total o rebaja (`DESCUENTO`, sin reintegrar stock): líneas de la venta sin exceder lo pendiente; monto proporcional (con el descuento global prorrateado) si no se indica; reembolso ≤ devolución y ≤ lo cobrado; egreso `DEVOLUCION_CLIENTE` en el turno y `fn_aplicar_inventario_devolucion` | `domain/ventas.PrepararDevolucion` |
| Una jornada abierta por sucursal y un turno abierto por caja (índices únicos parciales y verificación previa con mensaje claro → `409 DUPLICADO`). El turno exige jornada abierta y caja activa de la sucursal | `application/caja` |
| **Cierre ciego**: con el turno abierto solo quien supervisa la caja (`jornadas.cerrar`) ve `monto_esperado` y `/turnos/{id}/resumen` (el cajero recibe `403`). Al cerrar (`fn_cerrar_turno`) se devuelven esperado, contado, diferencia y arqueo por método; el efectivo es obligatorio y los métodos digitales omitidos se dan por conciliados. Cierra quien lo abrió o un supervisor | `domain/caja.Turno.ParaVer`, `ValidarDeclarado` |
| Movimientos: concepto del mismo tipo; un egreso exige `caja.egreso` y, en efectivo, no supera el efectivo esperado del turno. Solo se anulan movimientos manuales de un turno abierto (los reembolsos se revierten con su documento) y con motivo (migración 015) | `domain/caja.Movimiento` |
| Toda mutación opera sobre la sucursal activa (`X-Sucursal-Id`); el contrato la declara ahora también en `actualizarCaja`, `cerrarJornada`, `cerrarTurno` y `anularMovimientoCaja` → `403 SUCURSAL_NO_PERMITIDA` | `caja.EnSucursal` |
| KPIs de cajas: efectivo = cobros en efectivo de ventas completadas + ingresos − egresos en efectivo, del día y del mes de negocio | `postgres.CajaRepo.Kpis` |

Todavía no se emite el comprobante electrónico: `comprobantes_electronicos.payload` debe guardar exactamente lo enviado a APIsPERU, así que se crea con esa integración. Ventas y devoluciones ya exponen `comprobante` cuando exista.

## Clientes y dashboard

| Regla | Dónde |
|---|---|
| Alta idempotente: el mismo `id` o el mismo documento en la empresa devuelven `200` con el registro vigente (el POS remapea su id local) | `application/clientes.Crear` |
| DNI de 8 dígitos y RUC con dígito verificador módulo 11 (igual que `fn_ruc_valido`), validados en el dominio para responder `400` con el campo exacto; nombres y correos normalizados | `domain/clientes.Normalizar` |
| Métricas por cliente (compras, total, última compra, deuda, recurrente con 2+ compras) con un `LATERAL` sobre sus ventas completadas; listado alfabético con cursor compuesto y búsqueda sin tildes por nombre, documento o teléfono | `postgres.ClientesRepo` |
| Consulta DNI/RUC: caché `consultas_documentos` (180 días DNI, 7 días RUC); sin proveedor contratado responde la caché aunque esté vencida o `503 SERVICIO_EXTERNO`. El proveedor se conecta implementando `domain/clientes.Consultor` | `application/clientes.ConsultarDocumento` |
| Dashboard de la sucursal y fecha (por defecto hoy): ventas, ticket, cobros por método, tendencia de 7 días completada con ceros, top 5 productos, reposición (10), variantes sin stock, clientes nuevos y la jornada del día | `application/dashboard` + `postgres.DashboardRepo` (vistas de `013_vistas.sql`) |

## Sincronización offline

Protocolo completo en [`../docs/sync-offline.md`](../docs/sync-offline.md).

| Regla | Dónde |
|---|---|
| Pull: una consulta `UNION ALL` sobre las 27 tablas replicadas y `sync_eliminaciones`, ordenada por `version_sync`; `stock` solo de la sucursal activa; `version_sync` viaja como texto | `postgres.SyncRepo` |
| Cursor seguro: avanza solo sobre filas con `updated_at` anterior a ahora − 2 min (ninguna transacción dura más de 30 s); las recientes se entregan igual y se repiten en el siguiente pull. Si el cursor no puede avanzar, `has_more` es `false` para no entrar en bucle | `domain/sincronizacion.CortarPagina` |
| Push: cada operación en su propia transacción y en orden de `secuencia_local`, ejecutada por el **mismo caso de uso** que su endpoint online (mismas reglas, permisos e idempotencia por `id`) | `application/sincronizacion.Push` + `handlers.AplicadoresSync` |
| Estados: lo ya aplicado responde `DUPLICADA`; lo rechazado repite su resultado; `CF005` (ya cerrado/anulado) es `DUPLICADA`; stock, duplicados e inmutables son `CONFLICTO`; errores transitorios y dependencias no aplicadas son `OMITIDA` y no se registran, para reintentarse | `domain/sincronizacion.ClasificarError` |
| `jornada.abrir` sobre una sucursal que ya tiene jornada abierta se fusiona (devuelve el id existente); `cliente.guardar` con un documento ya registrado devuelve el id existente para que el POS remapee | `handlers/sync.go` |
| Auditoría por lote y operación en `sync_lotes` / `sync_operaciones` (código de error hasta 40 caracteres, migración 016) | `postgres.SyncRepo` |

## Contrato REST

[`../api/openapi.yaml`](../api/openapi.yaml): 104 operaciones en 12 grupos (Sistema, Auth, RBAC, Contexto, Catálogo, Inventario, Compras, Ventas, Clientes, Caja, Dashboard, Sync).

- Importes y cantidades viajan como **cadenas decimales** (`"389.00"`, `"1.500"`).
- Errores: `application/problem+json` con `code` estable (`CF002`, `VALIDACION`, `TOTAL_NO_CUADRA`…) y `trace_id` = `X-Request-Id`.
- Sucursal activa en `X-Sucursal-Id`; el token está ligado a la empresa (`POST /auth/contexto` para cambiarla).
- Recursos que el POS crea offline (ventas, devoluciones, turnos, jornadas, movimientos, clientes) aceptan `id` del cliente; reenviar es idempotente (`200` con el recurso existente).
- `POST /ventas`: el servidor recalcula IGV y totales; `total_esperado` del POS debe coincidir.
- Sincronización: [`../docs/sync-offline.md`](../docs/sync-offline.md).

Tras editar el contrato:

```powershell
go generate ./...
```

## Ejecutar

```powershell
$env:DATABASE_URL = "postgres://postgres:postgres@localhost:5432/culturafit?sslmode=disable"
```

```powershell
go run ./cmd/migrate -seeds catalogos,demo
```

```powershell
go run ./cmd/api
```

`-seeds catalogos` es necesario también en producción (permisos y catálogos SUNAT); `demo` solo en desarrollo. El migrador usa un advisory lock (dos despliegues no migran a la vez) y se niega a continuar si una migración ya aplicada fue editada.

En Windows, [`scripts/local.ps1`](scripts/local.ps1) inicia un PostgreSQL 17 local (por defecto en `%USERPROFILE%\sdk\pgsql17`) y la API en `http://localhost:8080`; `-Migrar` aplica migraciones y seeds demo y `-Detener` apaga PostgreSQL. Para probar a mano, [`api.http`](api.http) recorre login, apertura de jornada y turno, ventas, devolución, anulación, movimientos y cierre de caja con la extensión REST Client de VS Code.

Variables de entorno: ver [`.env.example`](.env.example). `JWT_SECRET` es obligatoria en producción (≥ 32 caracteres).

## Pruebas

```powershell
go test ./...
```

La primera vez, `internal/e2e` descarga los binarios de PostgreSQL 17 (~30 MB, quedan en caché) y levanta una base temporal. Para omitirlas: `go test -short ./...`. Para usar una base propia **vacía**: variable `CULTURAFIT_TEST_DB_URL`.

| Prueba | Verifica |
|---|---|
| `internal/e2e` · Auth/RBAC (10 escenarios) | Contra PostgreSQL 17 real, con migraciones y seeds, y **cada respuesta validada contra el contrato**: login y perfil; bloqueo tras 5 fallos (429); rotación de refresh con reintento; logout que invalida el access token al instante; cajero limitado a su sucursal (403) y sin permisos de administración; registro de dispositivo con caja y series; cambio de cajero por PIN; roles y empleados (permisos desconocidos, duplicados, ADMINISTRADOR protegido, desactivación con efecto inmediato, autor en la auditoría); cambio de contraseña que cierra las otras sesiones; cambio de empresa con aislamiento entre empresas |
| `internal/e2e` · Clientes y dashboard (2 escenarios) | Alta normalizada, reenvío por id y por documento (200), RUC inválido, sin documento; edición parcial, permiso, documento duplicado (409), 404; búsqueda por nombre y documento, `con_deuda`, paginación sin repetidos; KPIs; consulta DNI sin proveedor (503), RUC inválido (400) y desde caché; dashboard que cuadra con `/ventas/resumen`, tendencia de 7 días, día sin operación y acceso del cajero. Al final del día de ventas: top producto, cobros por método y jornada cerrada |
| `internal/e2e` · Caja y ventas (2 escenarios) | **Caja:** cajas (permiso, duplicado, sucursal ajena, edición parcial); jornada única e idempotente; turno que exige jornada, caja de la sucursal y uno por caja; cierre ciego (el cajero no ve esperado ni resumen hasta cerrar; el supervisor sí); ingresos/egresos con concepto del tipo, tope de efectivo, filtros y paginación; anulación con motivo; cierre con diferencia −5.00 y arqueo; `CAJA_CERRADA` tras cerrar; consolidación de jornada y KPIs. **Ventas:** `CAJA_CERRADA` sin turno; IGV/ICBPER/exonerado (169.66 + 30.54 + 2.00 + 1.00) con vuelto; `TOTAL_NO_CUADRA`; FEFO por lote; reenvío idempotente sin doble descuento; permisos de precio libre y descuento; boleta con descuentos, producto libre y vendedor; boleta > S/ 700, factura sin RUC, stock insuficiente, referencia Yape, sobrepago; factura con cliente guardado y pago mixto; crédito con abono idempotente; venta offline con numeración local, continuidad de la serie y número repetido; filtros (incluido `cliente_id`), búsqueda y paginación; anulación con reembolso; devolución parcial idempotente; KPIs con rango; arqueo final en 0.00; jornada con 6 ventas; stock final e invariante del Kardex |
| `internal/e2e` · Sync offline (2 escenarios) | **Pull:** estado de sync, cabecera de sucursal obligatoria, cursor que no avanza dentro de la ventana segura, carga inicial paginada de 100 en 100 con cursor monótono, las 27 tablas presentes, stock solo de la sucursal activa, cambio reciente entregado sin mover el cursor. **Push:** dispositivo desconocido (400); un día offline enviado desordenado (jornada → turno → cliente → venta offline T002-000007 → egreso) aplicado en orden; venta descuadrada `RECHAZADA` y su anulación dependiente `OMITIDA`; contadores del lote; reenvío del lote todo `DUPLICADA` sin doble descuento de stock; remapeo de cliente por documento, fusión de jornada, devolución con reintegro, cierre ciego del turno (esperado 90.00, diferencia 0.00) y de la jornada; volver a cerrar un turno cerrado es `DUPLICADA` |
| `internal/e2e` · Catálogo e inventario (5 escenarios) | Maestros (duplicados sin distinguir tildes, edición parcial, valores en uso no se borran, RUC inválido); producto con lote, precio por sucursal, margen e inventario inicial; escaneo por código de barras y código interno (pote 5 lb = 592 / 74 = 8); SKU compartido pote/servicio (2 potes = 120 servicios, costo base 0.9); combo con disponibilidad = mínimo de componentes; cajero sin costos; paginación sin repetidos que cuadra con los KPIs; edición con variante nueva y bloqueo de cambio de factor; conteo físico, idempotencia, merma, stock insuficiente; transferencia con recepción parcial y sucursal equivocada (403); Kardex con documento de origen y sin valorización para el cajero; lotes por vencer; compra con IGV, duplicado, borrador registrado en otra sucursal (403) y anulación; invariante stock = suma del Kardex al final |
| `security_test.go` | JWT ida y vuelta, firma ajena, expiración, `alg=none`, refresh opaco, bcrypt, limitador |
| `domain/auth` | Reglas de roles (ADMINISTRADOR protegido, permisos desconocidos) y de sucursales permitidas |
| `domain/ventas` | Calculadora de IGV/ICBPER (gravado, exonerado, inafecto, descuento de línea y global prorrateado, cantidades fraccionarias, invariantes de cuadre), `TOTAL_NO_CUADRA`, pagos mixtos, crédito y sobrepago; devoluciones (prorrateo, total que cierra exacto, lo ya devuelto, reembolso, rebajas) |
| `domain/clientes`, `domain/dashboard` | Dígito verificador del RUC, normalización y validación de clientes; tendencia completada con ceros |
| `domain/sincronizacion` | Corte de página con ventana segura, clasificación de errores en estados de operación |
| `domain/caja` | Cierre ciego, declarado (efectivo obligatorio, métodos sin movimientos), movimientos válidos y anulables |
| `domain/catalogo`, `domain/inventario` | Código SKU normalizado, reglas de producto/combos/variantes, margen, cálculo de compras con y sin IGV, coherencia de ajustes |
| `TestContratoEsValido` | `openapi.yaml` es OpenAPI 3.0 válido |
| `TestCodigoGeneradoAlDia` | `openapi.gen.go` corresponde al contrato actual |
| `TestOperacionesBienFormadas` | 104 operaciones con `operationId` único, `x-permiso` y respuesta `default` (Problem) |
| `TestPermisosExistenEnSeed` | todo permiso del contrato existe en la base |
| `TestReglaDeDependencias` | ninguna capa importa hacia afuera |
| `TestTraducir*` | `CF001…CF005`, `23505`, deadlocks → errores de dominio |
| `TestCargarMigraciones` | orden, huecos y checksum independiente de CRLF |
| `router_test.go` | health, 501, 404, 405, validación de cuerpo y cabeceras, 401/403 por `x-permiso`, Actor en el contexto; las respuestas de error cumplen el esquema `Problem` |

## Fase 3 · qué falta y dónde va

Patrón a seguir (el de Auth/RBAC): puertos en `domain/<módulo>`, servicio en `application/<módulo>/servicio.go`, repositorio en `infrastructure/postgres/<módulo>_repo.go`, handlers en `presentation/http/handlers/<módulo>.go`, conexión en `arranque` y escenarios en `internal/e2e`.

| Módulo | Implementar | Ubicación |
|---|---|---|
| Comprobantes SUNAT | emitir boleta/factura al confirmar y NC/baja al anular o devolver (cola en `comprobantes_electronicos`), PDF ticket/A4 y WhatsApp; habilita `descargarArchivoVenta`, `enviarVentaWhatsapp` y `reintentarComprobante` | `infrastructure/apisperu`, `application/ventas` |
| Consulta DNI/RUC | cliente HTTP del proveedor elegido que implemente `domain/clientes.Consultor` | `infrastructure/consultadoc` |
| Imágenes en R2 | conversión a `.webp` ≤ 500×500 y subida S3-compatible | `infrastructure/almacenamiento` |

Los mensajes de validación del contrato llegan hoy en inglés (kin-openapi); traducirlos es parte de la Fase 3.
