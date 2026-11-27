# Cultura Fit

ERP + POS omnicanal multi-sucursal para la cadena de suplementos deportivos Cultura Fit (3 sucursales en Ayacucho, escalable a varias empresas).

| Carpeta | Contenido | Estado |
|---|---|---|
| [`database/`](database/README.md) | Esquema PostgreSQL 16/17: 15 migraciones, catálogos SUNAT, Kardex, funciones transaccionales, pruebas | Fase 1 ✔ |
| [`api/openapi.yaml`](api/openapi.yaml) | Contrato REST v1 (104 operaciones): auth/RBAC, catálogo, inventario, compras, POS, caja, clientes, dashboard, sync | Fase 2 ✔ |
| [`backend/`](backend/README.md) | API en Go con Clean Architecture (98 de 104 operaciones) | Fase 3: Auth/RBAC, contexto, catálogo, Inventario/Kardex, compras, Ventas/Caja, Clientes y Dashboard ✔ · Sync pendiente |
| [`docs/sync-offline.md`](docs/sync-offline.md) | Protocolo de sincronización POS offline ↔ servidor | Fase 2 ✔ |
| [`docs/pendientes.md`](docs/pendientes.md) | **Qué falta**: operaciones, integraciones, app, despliegue y deuda técnica | — |
| `app/` | POS Flutter (Riverpod + Drift + escáner + impresión ESC/POS) | Fase 4 |
| [`web/`](web/README.md) | Panel administrativo en Next.js 16 (ventas, caja, productos, inventario) sobre la misma API | En curso: Inicio (dashboard), ventas, caja, clientes, productos e inventario ✔ |

Arranque local rápido (requiere PostgreSQL con una base `culturafit` en UTF-8):

```powershell
cd backend
```

```powershell
$env:DATABASE_URL = "postgres://postgres:postgres@localhost:5432/culturafit?sslmode=disable"
```

```powershell
go run ./cmd/migrate -seeds catalogos,demo; go run ./cmd/api
```
