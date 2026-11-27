# Cultura Fit · Estado del sistema y pendientes

Estado al 27/11/2026 (**SUNAT, IGV e ICBPER eliminados y fuera de alcance**).

| Fase / Capa | Estado |
|---|---|
| 1 · Esquema PostgreSQL | ✔ Completa (15 migraciones, Kardex, funciones transaccionales, pruebas en `database/tests`) |
| 2 · Clean Architecture + contrato REST + sync | ✔ Completa (`api/openapi.yaml`, 137 operaciones; `docs/sync-offline.md`) |
| 3 · Backend Go | ✔ Completa (**137 de 137 operaciones**): Auth/RBAC, contexto, catálogo/atributos/marcas/categorías, inventario/Kardex/transferencias/compras, ventas/tickets/abonos/anulaciones/devoluciones, caja, clientes, consulta DNI Decolecta, imágenes WebP ≤500×500 (Cloudflare R2 / local), configuración, 11 reportes JSON+CSV y sync offline |
| 4 · App Flutter (POS & ERP) | ✔ Completa (`pos/`, Android / Windows Desktop / Web): diseño unificado (`docs/diseno.md`), modo claro/oscuro, responsivo con animaciones, cambio de sucursal y de cajero por PIN, lector USB/Bluetooth, venta libre, descuentos, cliente, pago mixto y crédito, PDF térmico 58/80 mm + WhatsApp `wa.me`, offline-first (Drift) + todos los módulos ERP |
| Panel web administrativo | ✔ Completa (`web/`, Next.js 16 + `motion`): diseño unificado (`docs/diseno.md`), modo claro/oscuro, responsivo, `Ctrl+K`, POS/Vender, Ventas/Abonos, Productos/Variantes/Atributos/SKUs/WebP, Proveedores, Equipo/Roles, 11 Reportes JSON+CSV, Configuración completa y Perfil |
| Despliegue (VPS + Dokploy) | ✘ Fuera del repositorio de código (infraestructura pendiente de aprovisionar) |

---

## 1. Completado respecto al mapa anterior

- **Eliminación total de tributación/SUNAT:** Sin comprobantes electrónicos SUNAT, IGV ni ICBPER en base de datos, OpenAPI, backend, panel web, app Flutter ni documentación. Emisión centrada en Tickets de venta internos.
- **Imágenes y almacenamiento:** Subida multipart en `POST /productos/{id}/imagenes` con conversión/redimensionado a `.webp` (máx. 500×500 px) hacia Cloudflare R2 o almacenamiento local de respaldo.
- **Consulta DNI (RENIEC):** Integración con **Decolecta** en backend con caché en `consultas_documentos`.
- **Comprobantes y difusión:** Generación de **PDF térmico (58 y 80 mm)** con `pdf`/`printing` en Flutter, impresión HTML térmica en web y enlace **`wa.me`** con resumen del ticket.
- **Configuración (Módulo 2):** Edición de empresa y logo, cuentas de cobro, reglas operativas, CRUD de sucursales, métodos de pago (globales y por sucursal), series e impresoras por dispositivo.
- **Reportes (Módulo 6.9):** Los **11 informes** gerenciales/operativos con filtros por sucursal/fechas y exportación CSV/JSON.
- **Catálogo, RBAC y UX:** Buscador global `Ctrl+K`, categorías/marcas/atributos/variantes/combos/imágenes/SKUs/precios por sucursal, proveedores, roles/empleados, ordenación de ventas `(fecha_emision DESC, id DESC)`, cambio rápido de cajero por PIN (online y offline) y selector de sucursal.

---

## 2. Fuera de alcance del contrato v1 / pendiente de infraestructura

### Infraestructura, secretos y despliegue
- `Dockerfile` multietapa del backend, configuración de Dokploy/Coolify, dominio/TLS y variables de entorno productivas (`JWT_SECRET`, `DATABASE_URL`, `CORS_ORIGENES`, token Decolecta, credenciales Cloudflare R2).
- PostgreSQL 17 en VPS, copias de seguridad automáticas (`pg_dump`/WAL), prueba de restauración, monitoreo/logs y CI en GitHub Actions (`go vet`, `go test ./...`, validación OpenAPI, build web y `flutter test`).
- Cifrado en reposo de `empresa_integraciones.credenciales_cifradas` (AES-256-GCM con clave en variable de entorno).

### Funcionalidades explícitamente fuera de alcance en v1
- **Cotizaciones** (módulo y tablas no incluidos en v1).
- **Recuperación de contraseña** por correo e **invitación de empleados por email** (el alta de empleados asigna contraseña inicial directamente).
- **Cuentas por pagar** a proveedores más allá de los egresos de caja.
- **Gestión comercial de suscripción/facturación** (solo visualización informativa cuando aplique).
- **Escáner por cámara nativa** en escritorio/móvil (se soporta lector físico USB/Bluetooth y búsqueda instantánea por código).
- **Impresión térmica ESC/POS cruda por Bluetooth/USB** adicional a la impresión PDF térmica (58/80 mm) del sistema.

### Seguridad web, datos maestros y deuda técnica conocida
- **Panel web en Internet:** Hoy los tokens viven en `localStorage`; migrar a cookies `httpOnly` (BFF) antes de exponer públicamente.
- **Ubigeo:** Cargar el ubigeo nacional completo del INEI (el seed incluye los 5 distritos de Huamanga).
- **Row-Level Security:** Evaluar RLS en PostgreSQL (actualmente el aislamiento por empresa lo aplica el backend y está cubierto en pruebas E2E).
- **Seed de demostración:** `002_demo_cultura_fit.sql` contiene usuarios demo; no ejecutar en producción.
- **Deuda técnica conocida:** Mensajes de validación `kin-openapi` en inglés; limitador de login en memoria (válido para 1 instancia); `cliente.guardar` en sync usa transacciones separadas; devolución de venta al crédito no descuenta automáticamente el saldo pendiente; faltan pruebas de carga y de concurrencia directa sobre la API.
