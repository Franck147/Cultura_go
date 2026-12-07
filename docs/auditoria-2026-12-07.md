# Informe de Auditoría Técnica · Cultura Fit

Fecha: 2026-12-07 · Alcance: backend Go + PostgreSQL (21 migraciones), panel Next.js 16, POS Flutter/Drift, despliegue de pruebas en Azure.
Sin cambios de código: este documento solo describe hallazgos y parches propuestos.

## Cómo se verificó

| Verificación | Resultado |
|---|---|
| `go vet ./...` (backend) | Sin observaciones |
| `go test ./...` contra un PostgreSQL 17 desechable en la VM (nunca la base de producción) | **Todo en verde**: 37 pruebas e2e (ventas, batidos, combos, recetas, devoluciones, caja, CxP, cotizaciones, sync, multi-sucursal, concurrencia de crédito, reportes) + pruebas de dominio, contrato OpenAPI y seguridad |
| `tsc --noEmit` y ESLint (panel web) | Sin errores |
| `flutter analyze` (POS) | Sin observaciones |
| Revisión manual de SQL (funciones `fn_*` y triggers `tg_*`), servicios Go, middleware y modelos Dart | Ver hallazgos |
| Prueba en vivo del panel (Inventario → "Todas las sucursales") | Muestra stock consolidado con desglose por sucursal |

## 1. Resumen ejecutivo

**Estado: ESTABLE.** No se encontraron fugas de datos entre sucursales ni errores de integridad en ventas, Kardex o caja. La lógica crítica vive en funciones PL/pgSQL transaccionales con bloqueos (`FOR UPDATE`), los movimientos de Kardex son inmutables por trigger y el contrato OpenAPI es la fuente única de tipos para Go y TypeScript.
Los riesgos reales son **operativos** (código sin commitear, sin backups automáticos) y dos casos borde de caja.

### Lo que está bien (verificado)

- **Aislamiento multi-sucursal:** la sucursal llega en la cabecera `X-Sucursal-Id`; `Autenticar` (`backend/internal/application/auth/servicio.go:702`) rechaza si el empleado no puede operar en ella. Los servicios usan `a.SucursalID` del actor, no del cuerpo. Donde el cuerpo trae otra sucursal (inventario inicial, precios por sucursal, transferencias) se valida pertenencia a la empresa y permiso (`catalogo/servicio.go:959-970`, `inventario/servicio.go:349-445`). Reportes y stock global se limitan a las sucursales del empleado (`reportes/servicio.go:37-45`, `inventario/servicio.go:84`).
- **RBAC:** cada operación declara `x-permiso` en el contrato y el middleware lo exige (`middleware/seguridad.go:66`). Roles base: Administrador, Supervisor, Cajero, Almacenero, Vendedor.
- **Ventas:** `fn_confirmar_venta` (`021_correcciones_auditoria.sql`) bloquea la venta, valida serie/sucursal, cuadra subtotal y total, y descuenta por `fn_explotar_variante`: producto directo, cada componente de un **combo** y cada **insumo de un batido** (los batidos son combos de insumos en g/ml).
- **Postres:** se producen por lote con `fn_registrar_produccion` (bloquea todos los SKUs en orden, valida receta, registra `CONSUMO_PRODUCCION` por insumo y `PRODUCCION` del postre con su costo). Es idempotente por id.
- **Devoluciones/anulaciones:** `fn_aplicar_inventario_devolucion` reingresa exactamente lo que salió por cada línea (incluye insumos de batidos y componentes de combos, por lote y al costo de salida). `fn_anular_venta` anula los cobros del turno y registra el egreso de reembolso por método.
- **Kardex:** `movimientos_stock` guarda `cantidad` (con signo), `saldo_cantidad` (stock nuevo), costo y saldo valorizado, usuario, dispositivo y la referencia tipada (`venta_detalle_id`, `compra_detalle_id`, `transferencia_detalle_id`, `ajuste_detalle_id`, `produccion_id`…). El stock anterior es `saldo_cantidad - cantidad`. UPDATE/DELETE bloqueados por `tg_inmutable` (`008_inventario_kardex.sql:273-277`).
- **Caja:** por defecto `requiere_caja_abierta = true` y `permitir_stock_negativo = false`. Los gastos (egresos) exigen permiso, concepto, usuario y se asocian al turno abierto; no pueden superar el efectivo esperado.
- **Clientes:** sin duplicados por documento (`ux_clientes_documento` por empresa, tipo y número).
- **Inventario por sucursal y general:** `/inventario/stock` (sucursal activa) y `/inventario/stock-global` (consolidado con desglose por sucursal), Kardex, ajustes, transferencias (despacho en origen y recepción en destino, cada uno con su permiso de sucursal), reposición y lotes por vencer.

## 2. Hallazgos (por prioridad)

### ALTA (operativos)

**A1 · El código desplegado no está en Git.**
Hay 19 archivos modificados y 3 rutas sin seguimiento (`backend/cmd/crear-admin/`, `backend/internal/e2e/mis_datos_test.go`, `backend/uploads/`). El servidor de Azure corre ese código. Si se pierde la PC, se pierde la versión en producción; además `backend/Dockerfile` copia `cmd/crear-admin` y fallaría al construir desde GitHub.
*Corrección:* commit + push (sin `backend/uploads/` con fotos demo; dejar un `.gitkeep`).

**A2 · Sin copias de seguridad automáticas de la base en la VM.**
Existe `scripts/backup_postgres.sh`, pero no está programado. Un error de disco o un borrado accidental pierde ventas.
*Corrección:* cron diario en la VM con `pg_dump` comprimido + copia fuera de la VM (Cloudflare R2 o Azure Blob).

### MEDIA

**M1 · Venta offline sincronizada después de cerrar el turno queda sin turno.**
`backend/internal/application/caja/servicio.go:467-478`: si el turno indicado ya cerró y no hay otro abierto en esa caja, devuelve `nil` y la venta (o gasto offline) se registra sin `turno_caja_id`. Su efectivo no entra en ningún arqueo: el cierre muestra **sobrante** y el reporte por turno no la incluye.
Pasa solo si el turno lo cierra otro equipo mientras el POS tenía ventas en cola (el propio POS sincroniza ventas antes de su cierre).
*Corrección:* (a) no permitir cerrar un turno mientras un dispositivo asignado a esa caja tenga operaciones pendientes, o (b) registrar la venta en el turno cerrado como "venta tardía" y mostrarla en el arqueo y en un reporte "Ventas sin turno". Ambas sin migrar datos existentes.

**M2 · Validación de egreso contra efectivo disponible sin bloqueo.**
`caja/servicio.go:633-640` lee `fn_resumen_turno` sin bloquear el turno; dos egresos simultáneos en la misma caja pueden pasar la validación y dejar el efectivo esperado en negativo.
*Corrección:* `SELECT 1 FROM turnos_caja WHERE id = $1 FOR UPDATE` dentro de la misma transacción antes de leer el resumen.

### BAJA

**B1 · POS: deuda del cliente en modo offline siempre 0.**
`pos/lib/datos/base_local.dart:231` y `pos/lib/ui/clientes.dart:239` leen `deuda_actual`, que no existe ni en la tabla `clientes` ni en el payload de sync (`to_jsonb(t)`). Offline la deuda se ve en 0 y el filtro `soloConDeuda` (sin usos) nunca devolvería clientes. Online funciona porque usa las métricas del API.
*Corrección:* calcular la deuda local desde las ventas con saldo sincronizadas, o exponer una vista `clientes_deuda` en sync.

**B2 · El backend acepta la cookie de sesión del panel además del Bearer.**
`middleware/seguridad.go:41-46`. Con el despliegue actual el backend también es público en `/servidor/*`, así que la cookie `cf_access_token` viaja a él. `SameSite=Lax` evita CSRF por POST desde otros sitios, por lo que no es explotable hoy, pero amplía la superficie.
*Corrección:* aceptar la cookie solo cuando la petición viene del BFF (cabecera interna) o restringir `/servidor/*` a Bearer.

**B3 · `backend/Dockerfile` copia dos veces `crear-admin` y copia `backend/uploads` (fotos demo) a la imagen.** Cosmético; en Azure se excluyeron las fotos.

**B4 · Datos: productos sin costo.** En el panel en vivo, "Jarabe" tiene stock 14 y valor S/ 0.00. Sin costo, el inventario valorizado y la utilidad bruta salen inflados. Registrar costo en la compra o en el inventario inicial.

## 3. Contratos Frontend ↔ Backend

| Capa | Cómo se garantiza | Estado |
|---|---|---|
| Go ↔ OpenAPI | Código generado (`openapi.gen.go`) + validación de cada request/response contra el contrato (`middleware/contrato.go`) + `contrato_test.go` | OK |
| Next.js ↔ OpenAPI | Tipos generados (`web/src/lib/api/esquema.ts`) + `openapi-fetch`; `tsc` sin errores | OK |
| Flutter ↔ API | Mapas JSON escritos a mano (`Map<String, dynamic>`); se cruzaron todas las claves leídas en `pos/lib` contra el contrato y las columnas de sync | 1 diferencia real: `deuda_actual` (B1). El resto son claves internas del ticket (`escpos.dart`, `ticket_pdf.dart`) o alias con respaldo (`nota_pie`) |
| Sync Drift ↔ Go | El pull envía filas completas (`to_jsonb(t)`, sin `pin_hash`) con `version_sync`; el push es idempotente por UUID del cliente | OK |

## 4. Plan de corrección seguro (en orden)

1. **Commit y push** del código actual (A1). Sin riesgo para datos.
2. **Backups diarios** en la VM con copia externa y una restauración de prueba (A2).
3. **Bloqueo de turno en egresos** (M2): cambio de una línea en una transacción existente, sin migración.
4. **Ventas tardías** (M1): opción (b), con columna nueva opcional y un reporte; las ventas existentes no cambian.
5. **Deuda offline en POS** (B1): solo app Flutter; recompilar el APK.
6. **Cookie solo vía BFF** (B2) y limpieza del Dockerfile (B3).
7. **Higiene de datos**: completar costos de productos (B4) y definir RUC y razón social reales.

Cada paso se puede aplicar y desplegar por separado: los pasos 3–6 no modifican datos existentes y las pruebas e2e actuales sirven de red de seguridad (agregar un caso por cada corrección).
