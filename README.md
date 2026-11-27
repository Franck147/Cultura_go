# Cultura Fit

ERP + POS omnicanal multi-sucursal para la cadena de suplementos deportivos Cultura Fit (3 sucursales en Ayacucho, escalable a varias empresas; **sin SUNAT, IGV ni ICBPER**).

| Carpeta | Contenido | Estado |
|---|---|---|
| [`database/`](database/README.md) | Esquema PostgreSQL 16/17: 15 migraciones, catálogos base, Kardex, funciones transaccionales, pruebas | Completa ✔ |
| [`api/openapi.yaml`](api/openapi.yaml) | Contrato REST v1 (137 operaciones): auth/RBAC, catálogo, inventario/Kardex, compras, POS (tickets), caja, clientes, DNI Decolecta, configuración, 11 reportes y sync | Completa ✔ |
| [`backend/`](backend/README.md) | API en Go con Clean Architecture, subida WebP (R2/local) y consulta DNI | Completa (137/137 operaciones) ✔ |
| [`docs/diseno.md`](docs/diseno.md) | Sistema de diseño unificado (paleta claro/oscuro, tipografía, espaciado, breakpoints, animaciones) | Completa ✔ |
| [`docs/sync-offline.md`](docs/sync-offline.md) | Protocolo de sincronización POS offline ↔ servidor | Completa ✔ |
| [`docs/pendientes.md`](docs/pendientes.md) | Estado final, integraciones, alcance v1, despliegue VPS y deuda técnica | Actualizado ✔ |
| [`web/`](web/README.md) | Panel administrativo en Next.js 16 (responsivo, modo claro/oscuro, animaciones, POS, ventas, catálogo completo, proveedores, equipo/roles, 11 reportes y configuración) | Completa ✔ |
| [`pos/`](pos/README.md) | App Flutter (Android / Windows Desktop / Web) con Riverpod + Drift, mismo diseño unificado, offline-first, impresión PDF térmica 58/80 mm, WhatsApp, PIN cajero y módulos ERP | Completa ✔ |

Arranque local rápido (requiere PostgreSQL con una base `culturafit` en UTF-8):

```powershell
cd backend
$env:DATABASE_URL = "postgres://postgres:postgres@localhost:5432/culturafit?sslmode=disable"
go run ./cmd/migrate -seeds catalogos,demo; go run ./cmd/api
```
