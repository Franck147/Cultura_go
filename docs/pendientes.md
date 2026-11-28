# Cultura Fit · Estado del sistema

Estado actualizado (**SUNAT, IGV e ICBPER eliminados y fuera de alcance**).

| Capa / Módulo | Estado |
|---|---|
| 1 · Esquema PostgreSQL | ✔ Completa (`16` migraciones, `71` tablas, `12` vistas, ubigeo nacional Perú `003_ubigeo_peru.sql`, Kardex ACID, `rls_opcional.sql`, pruebas de humo y concurrencia en `database/tests`) |
| 2 · Contrato OpenAPI | ✔ Completa (`api/openapi.yaml`, **154 operaciones**, validación en español y tipos generados para Go y Next.js) |
| 3 · Backend Go | ✔ Completa (**154 de 154 operaciones**): Clean Architecture, Auth/RBAC, rate limit distribuido en PostgreSQL, SMTP (recuperación de clave e invitaciones), contexto multi-sucursal, catálogo/WebP R2, inventario/Kardex, compras (al contado/crédito con CxP automática), ventas/tickets/abonos/devoluciones, cotizaciones, cuentas por pagar, caja, clientes + DNI Decolecta, configuración, suscripción (`PATCH /suscripcion`), 11 reportes JSON+CSV y sync offline |
| 4 · Panel web (`web/`) | ✔ Completa (Next.js 16 `output: "standalone"` + BFF con cookies `httpOnly`, diseño unificado en `docs/diseno.md`, modo claro/oscuro, responsivo, animaciones `motion`, recuperación de clave e invitaciones, cotizaciones, cuentas por pagar, compras al crédito, POS/ventas/inventario/reportes/configuración) |
| 5 · App POS (`pos/`) | ✔ Completa (Flutter Android / Windows / Web con Riverpod + Drift offline-first, escáner por cámara `mobile_scanner` + lector USB/BT, ESC/POS TCP 9100 y Android Bluetooth SPP + PDF 58/80 mm + WhatsApp, cotizaciones, cuentas por pagar, recuperación de clave e invitaciones, firma Android release) |
| 6 · Despliegue y CI | ✔ Completa (`backend/Dockerfile`, `web/Dockerfile`, `docker-compose.yml`, `.env.example`, scripts de backup/restauración PostgreSQL, workflow CI en `.github/workflows/ci.yml` y guía en `docs/despliegue.md`) |

---

## Notas operativas antes de producción

- El seed `002_demo_cultura_fit.sql` contiene datos y usuarios de demostración; en producción ejecutar únicamente `catalogos,ubigeo`.
- Ver detalles paso a paso para Dokploy/VPS, generación de secretos `JWT_SECRET`/`INTEGRACIONES_KEY`, backups automáticos y compilación de binarios Flutter en [docs/despliegue.md](despliegue.md).
