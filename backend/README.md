# Cultura Fit · Backend (Go)

API REST del ERP/POS en Go con Clean Architecture.

| Módulo | Estado |
|---|---|
| Cimientos (config, PostgreSQL, transacciones con auditoría, migraciones, cadena HTTP, validación contra el contrato) | ✔ Fase 2 |
| **Auth/RBAC** (login, refresh, logout, PIN, contexto, perfil, contraseña, roles, empleados) | ✔ Fase 3 |
| **Contexto** (empresa, sucursales, métodos de pago, series, dispositivos POS) | ✔ Fase 3 |
| **Catálogo** (categorías, marcas, atributos, SKUs, proveedores, productos con variantes/combos/precios por sucursal, escaneo de códigos) | ✔ Fase 3 |
| **Inventario/Kardex** (stock, mínimos, Kardex, lotes por vencer, reposición, ajustes, transferencias) y **Compras** | ✔ Fase 3 |
| Ventas/Caja, Clientes, Dashboard, Sync | Fase 3 · pendiente: responden `501 NO_IMPLEMENTADO` |

67 de las 104 operaciones del contrato están implementadas. La subida de archivos de imagen (`multipart` → `.webp` en Cloudflare R2) responde 501 hasta integrar R2; las imágenes por URL externa ya funcionan.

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

Variables de entorno: ver [`.env.example`](.env.example). `JWT_SECRET` es obligatoria en producción (≥ 32 caracteres).

## Pruebas

```powershell
go test ./...
```

La primera vez, `internal/e2e` descarga los binarios de PostgreSQL 17 (~30 MB, quedan en caché) y levanta una base temporal. Para omitirlas: `go test -short ./...`. Para usar una base propia **vacía**: variable `CULTURAFIT_TEST_DB_URL`.

| Prueba | Verifica |
|---|---|
| `internal/e2e` · Auth/RBAC (10 escenarios) | Contra PostgreSQL 17 real, con migraciones y seeds, y **cada respuesta validada contra el contrato**: login y perfil; bloqueo tras 5 fallos (429); rotación de refresh con reintento; logout que invalida el access token al instante; cajero limitado a su sucursal (403) y sin permisos de administración; registro de dispositivo con caja y series; cambio de cajero por PIN; roles y empleados (permisos desconocidos, duplicados, ADMINISTRADOR protegido, desactivación con efecto inmediato, autor en la auditoría); cambio de contraseña que cierra las otras sesiones; cambio de empresa con aislamiento entre empresas |
| `internal/e2e` · Catálogo e inventario (5 escenarios) | Maestros (duplicados sin distinguir tildes, edición parcial, valores en uso no se borran, RUC inválido); producto con lote, precio por sucursal, margen e inventario inicial; escaneo por código de barras y código interno (pote 5 lb = 592 / 74 = 8); SKU compartido pote/servicio (2 potes = 120 servicios, costo base 0.9); combo con disponibilidad = mínimo de componentes; cajero sin costos; paginación sin repetidos que cuadra con los KPIs; edición con variante nueva y bloqueo de cambio de factor; conteo físico, idempotencia, merma, stock insuficiente; transferencia con recepción parcial y sucursal equivocada (403); Kardex con documento de origen y sin valorización para el cajero; lotes por vencer; compra con IGV, duplicado, borrador registrado en otra sucursal (403) y anulación; invariante stock = suma del Kardex al final |
| `security_test.go` | JWT ida y vuelta, firma ajena, expiración, `alg=none`, refresh opaco, bcrypt, limitador |
| `domain/auth` | Reglas de roles (ADMINISTRADOR protegido, permisos desconocidos) y de sucursales permitidas |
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
| Ventas | calculadora de IGV (dominio puro), repo que inserta BORRADOR y llama `fn_confirmar_venta`, anulación, devoluciones | `domain/ventas/impuestos.go`, `infrastructure/postgres/ventas_repo.go` |
| Caja | jornadas, turnos, `fn_resumen_turno`, `fn_cerrar_turno`, movimientos | `infrastructure/postgres/caja_repo.go` |
| Clientes | CRUD con métricas (`v_clientes_metricas`) y consulta DNI/RUC con caché `consultas_documentos` | `infrastructure/postgres/clientes_repo.go`, `infrastructure/reniec` |
| Dashboard | agregar las vistas de ventas, cobros, reposición y jornada | `application/dashboard` |
| Sync | pull con ventana segura y push idempotente reutilizando los casos de uso | `application/sincronizacion/servicio.go` |
| Imágenes en R2 | conversión a `.webp` ≤ 500×500 y subida S3-compatible | `infrastructure/almacenamiento` |

Los mensajes de validación del contrato llegan hoy en inglés (kin-openapi); traducirlos es parte de la Fase 3.
