# Cultura Fit

ERP + POS omnicanal multi-sucursal para la cadena de suplementos deportivos Cultura Fit (3 sucursales en Ayacucho, escalable a varias empresas; **sin SUNAT, IGV ni ICBPER**).

| Carpeta | Contenido | Estado |
|---|---|---|
| [`database/`](database/README.md) | Esquema PostgreSQL 16/17: 18 migraciones (incl. descuento como gasto y combos/batidos/postres), catálogos base, ubigeo nacional, Kardex ACID, RLS opcional y pruebas | Completa ✔ |
| [`api/openapi.yaml`](api/openapi.yaml) | Contrato REST v1 (**156 operaciones**): auth/RBAC, recuperación/invitaciones, catálogo, inventario/Kardex, compras, cotizaciones, CxP, POS (tickets), caja, clientes, DNI Decolecta, configuración, suscripción, 11 reportes y sync | Completa ✔ |
| [`backend/`](backend/README.md) | API en Go con Clean Architecture, rate limit en Postgres, SMTP, subida WebP (R2/local), consulta DNI y `Dockerfile` multietapa | Completa (156/156 operaciones) ✔ |
| [`web/`](web/README.md) | Panel administrativo en Next.js 16 `standalone` con BFF cookies `httpOnly`, diseño unificado, modo claro/oscuro, animaciones, cotizaciones, CxP, invitaciones, reportes y configuración | Completa ✔ |
| [`pos/`](pos/README.md) | App Flutter (Android / Windows / Web) con Riverpod + Drift offline-first, cámara escáner, ESC/POS TCP/Bluetooth + PDF 58/80 mm + WhatsApp, cotizaciones, CxP y script/firma release | Completa ✔ |
| [`docs/despliegue.md`](docs/despliegue.md) | Guía de despliegue VPS/Docker/Dokploy, backups PostgreSQL (`scripts/`), RLS opcional y CI (`.github/workflows/ci.yml`) | Completa ✔ |
| [`docs/diseno.md`](docs/diseno.md) | Sistema de diseño unificado (paleta claro/oscuro, tipografía, espaciado, breakpoints, animaciones) | Completa ✔ |
| [`docs/sync-offline.md`](docs/sync-offline.md) | Protocolo de sincronización POS offline ↔ servidor | Completa ✔ |
| [`docs/pendientes.md`](docs/pendientes.md) | Resumen de estado de módulos e infraestructura | Actualizado ✔ |

## Arranque rápido

### Con Docker Compose (producción / staging)

```bash
cp .env.example .env
# Configurar POSTGRES_PASSWORD, JWT_SECRET y dominios en .env
docker compose up -d --build
```

### Desarrollo local (sin Docker para API)

```powershell
cd backend
$env:DATABASE_URL = "postgres://postgres:postgres@localhost:5432/culturafit?sslmode=disable"
go run ./cmd/migrate -seeds catalogos,ubigeo,demo; go run ./cmd/api
```
