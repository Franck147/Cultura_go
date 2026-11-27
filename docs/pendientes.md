# Cultura Fit · Qué falta

Estado al 26/11/2026, comparado con el prompt maestro (fases 1–4 y módulos 0–6).

| Fase | Estado |
|---|---|
| 1 · Esquema PostgreSQL | ✔ Completa (15 migraciones, 70 tablas, Kardex, funciones transaccionales, pruebas) |
| 2 · Clean Architecture + contrato REST + sync | ✔ Completa (`api/openapi.yaml`, 104 operaciones; `docs/sync-offline.md`) |
| 3 · Backend Go | ◐ **91 de 104 operaciones**: Auth/RBAC, contexto, catálogo, inventario/Kardex, compras y Ventas/Caja |
| 4 · App Flutter (POS) | ✘ No iniciada |
| Panel web administrativo | ◐ Next.js 16 en `web/`: consulta y acciones de Ventas, Caja, Productos e Inventario (ajustes, transferencias, compras) |
| Despliegue (VPS + Dokploy) | ✘ No iniciado |

---

## 1. Backend · operaciones del contrato pendientes (13)

Hoy responden `501 NO_IMPLEMENTADO`.

| Módulo | Operaciones | Notas |
|---|---|---|
| **Ventas** (3) | descargar PDF/XML/CDR, enviar por WhatsApp, reintentar SUNAT | Dependen de la integración SUNAT (APIsPERU), del PDF y de WhatsApp (§2). El resto de Ventas y toda Caja ya están implementados |
| **Clientes** (6) | listar, crear, obtener, editar, KPIs, consulta DNI/RUC | La consulta necesita un proveedor externo (ver §2) |
| **Dashboard** (1) | widgets de Inicio | Las vistas de la base ya existen (`v_ventas_diarias`, `v_cobros_por_metodo`, `v_reponer_pronto`…) |
| **Sync offline** (3) | estado, pull, push | Protocolo definido en `docs/sync-offline.md` |
| **Imágenes** | subida de archivos en `POST /productos/{id}/imagenes` | Conversión a `.webp` ≤ 500×500 y subida a Cloudflare R2. Las imágenes por URL ya funcionan |

## 2. Integraciones externas (nada implementado)

| Integración | Qué falta | Requiere de usted |
|---|---|---|
| **SUNAT vía APIsPERU** | Emitir boletas, facturas, notas de crédito/débito; proceso en segundo plano con reintentos; resumen diario (RC) y comunicación de baja (RA); guardar XML, CDR y PDF | Cuenta y token de APIsPERU (beta y producción), certificado digital cargado allí, usuario SOL |
| **Consulta DNI/RUC** | Cliente HTTP con caché en `consultas_documentos` | Elegir proveedor y obtener token |
| **WhatsApp** | Envío del PDF del comprobante | Elegir proveedor (Meta Cloud API u otro), número y plantilla aprobada |
| **Cloudflare R2** | Conversión a `.webp` y subida S3-compatible | Bucket, claves de acceso y dominio público |
| **PDF de comprobantes** | Ticket 58/80 mm y A4 con QR SUNAT | — |
| **Cifrado de credenciales** | Cifrar `empresa_integraciones.credenciales_cifradas` (AES-256-GCM, clave en variable de entorno) | — |

## 3. Funciones del prompt que aún no están en el contrato

El contrato v1 cubre auth, inventario, POS, caja, clientes y sync. Faltan, con endpoints nuevos:

- **Configuración (Módulo 2)**: editar empresa y logo, ajustes operativos, CRUD de sucursales, métodos de pago (global y por sucursal), cuentas de cobro, series e impresoras por dispositivo.
- **Reportes (Módulo 6.9)**: los 15 informes (ventas por producto/método/empleado/cliente, documentos SUNAT, jornadas, inventario valorizado, bajo stock, Kardex) y su exportación a PDF/Excel.
- **Suscripción**: pantalla del plan y vencimiento.
- **Recuperar contraseña** ("olvidé mi contraseña") e **invitación de empleados** por correo (hoy crear un empleado nuevo exige contraseña inicial).
- **Gestión de dispositivos**: listar y desactivar equipos POS.
- **Cotizaciones**: se mencionan en "cuentas para cobros" pero no hay módulo; tampoco tablas.
- **Cuentas por pagar** a proveedores más allá del egreso de caja.
- **Buscador global Ctrl+K**: se puede resolver en el cliente con los endpoints existentes.

## 4. Fase 4 · App Flutter (POS)

Todo pendiente:

- Proyecto Flutter (Android, Windows, Web) con Riverpod.
- Cliente Dart generado desde `api/openapi.yaml`.
- Drift: réplica de las 27 tablas de sincronización y cola local de operaciones.
- Login, registro del dispositivo, cambio de cajero por PIN, selector de sucursal.
- POS: escaneo por cámara y lector USB, carrito con variantes, descuentos, cliente, pago mixto, vuelto, venta offline con la serie de la caja.
- Impresión térmica ESC/POS (Bluetooth BLE/serial, USB y sistema; 58 y 80 mm).
- Jornada, turnos y arqueo ciego desde el POS.
- Sincronización push/pull según `docs/sync-offline.md`, con indicador de pendientes y conflictos.

## 5. Panel web administrativo

Iniciado en `web/` (Next.js 16, tipos generados desde `api/openapi.yaml`; ver `web/README.md`). Falta:

- Variantes con atributos (sabor/tamaño), combos, imágenes, categorías/marcas/proveedores y precios por sucursal: hoy se crean por la API; el panel crea productos de una sola presentación.
- Clientes, Dashboard consolidado, reportes y exportación (dependen de sus endpoints).
- Sesión en cookies `httpOnly` (BFF) antes de exponerlo en internet; hoy los tokens viven en `localStorage`.
- Los listados ordenan por `id` (UUIDv7). Ventas registradas con un UUIDv4 (por ejemplo, desde `api.http` con `{{$guid}}`) aparecen fuera de orden: conviene ordenar por `fecha_emision` con cursor compuesto en la API.

## 6. Infraestructura y despliegue

- `Dockerfile` del backend (multietapa) y configuración de Dokploy/Coolify.
- PostgreSQL 17 en el VPS, con copias de seguridad automáticas (pg_dump o WAL) y prueba de restauración.
- Dominio y TLS; variables de entorno de producción (`JWT_SECRET`, `DATABASE_URL`, `CORS_ORIGENES`).
- CI en GitHub Actions: `go vet`, `go test ./...` (incluye e2e con PostgreSQL embebido) y validación del contrato.
- Monitoreo y registro de logs.

## 7. Base de datos

- Cargar el **ubigeo nacional** completo del INEI (hoy solo 5 distritos de Huamanga).
- Decidir si se activa **Row-Level Security** por empresa (hoy el aislamiento lo garantiza el backend y está probado en e2e).
- El seed `002_demo_cultura_fit.sql` contiene usuarios y contraseña de **demostración**: no ejecutarlo en producción.

## 8. Deuda técnica conocida

- Los mensajes de validación del contrato salen en inglés (kin-openapi).
- El limitador de intentos de login vive en memoria: sirve con una sola instancia de la API.
- `application/sincronizacion/casos.go` es la interfaz de la Fase 2 que se reemplazará al implementar Sync.
- Ventas/Caja: no se emite aún el comprobante electrónico al confirmar, anular o devolver (llega con APIsPERU); una devolución de una venta al crédito no reduce su saldo pendiente; la exportación (catálogo 07 `40`) se acumula en `op_inafectas` porque la base no tiene columna propia.
- Ventas/Caja: no hay prueba de concurrencia sobre la API (dos POS con el mismo `id` a la vez); la idempotencia en carrera se resuelve releyendo tras el `23505`, pero no está ejercitada.
- Faltan pruebas de carga y de concurrencia sobre la API (la de la base ya existe).

## Orden sugerido

1. ~~Ventas/Caja~~ ✔ → 2. Clientes y Dashboard → 3. Sync → 4. Despliegue y CI → 5. SUNAT (APIsPERU) y PDF → 6. App Flutter → 7. Configuración y reportes → 8. Panel web.
