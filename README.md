# Cultura Fit

ERP + POS omnicanal multi-sucursal para la cadena de suplementos deportivos Cultura Fit (3 sucursales en Ayacucho, escalable a varias empresas).

| Carpeta | Contenido | Estado |
|---|---|---|
| [`database/`](database/README.md) | Esquema PostgreSQL 16/17: 16 migraciones, catálogos SUNAT, Kardex, funciones transaccionales, pruebas | Fase 1 ✔ |
| [`api/openapi.yaml`](api/openapi.yaml) | Contrato REST v1 (104 operaciones): auth/RBAC, catálogo, inventario, compras, POS, caja, clientes, dashboard, sync | Fase 2 ✔ |
| [`backend/`](backend/README.md) | API en Go con Clean Architecture (101 de 104 operaciones) | Fase 3: Auth/RBAC, contexto, catálogo, Inventario/Kardex, compras, Ventas/Caja, Clientes, Dashboard y Sync offline ✔ |
| [`docs/sync-offline.md`](docs/sync-offline.md) | Protocolo de sincronización POS offline ↔ servidor | Fase 2 ✔ |
| [`docs/pendientes.md`](docs/pendientes.md) | **Qué falta**: operaciones, integraciones, app, despliegue y deuda técnica | — |
| [`pos/`](pos/README.md) | POS Android en Flutter 3.50 (Riverpod + Drift): login con registro del equipo, venta con lector de códigos, cobro con vuelto, caja con cierre ciego, venta offline y sincronización | Fase 4 en curso: tickets online y offline ✔ · impresión, PIN y cámara pendientes |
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
