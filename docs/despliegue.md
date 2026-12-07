# Guía de despliegue en VPS (Docker / Dokploy) — Cultura Fit

Arquitectura recomendada para VPS Linux (2 vCPU, 4 GB RAM, 40 GB NVMe) con Docker Engine + Docker Compose o Dokploy/Coolify.

## 1. Preparar variables y secretos

En la raíz del repositorio en el VPS, copia `.env.example` a `.env` y genera claves aleatorias:

```bash
cp .env.example .env
openssl rand -hex 32   # usar para JWT_SECRET
openssl rand -hex 32   # usar para INTEGRACIONES_KEY
openssl rand -base64 24 # usar para POSTGRES_PASSWORD
```

Configura los dominios reales en `.env`:
- `CORS_ORIGENES=https://panel.culturafit.pe`
- `APP_PUBLIC_URL=https://panel.culturafit.pe`
- `COOKIE_SECURE=true` (mantener `false` solo si accedes por `http://localhost` sin TLS).
- Credenciales SMTP (`SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `SMTP_FROM`) para recuperación de contraseñas e invitaciones por correo.
- `DNI_API_TOKEN` (Decolecta) para consulta RENIEC.
- `R2_*` (Cloudflare R2) para almacenamiento de imágenes WebP; si queda vacío, las imágenes se guardan en el volumen persistente `/app/uploads`.

## 2. Levantar con Docker Compose

```bash
docker compose build
docker compose up -d
```

Al arrancar, el contenedor `backend` ejecuta `backend/docker-entrypoint.sh`:
1. Con `AUTO_MIGRAR=true`, aplica las 18 migraciones SQL de `database/migrations/` y ejecuta los seeds idempotentes `catalogos,ubigeo` (`001_catalogos.sql` + `003_ubigeo_peru.sql`). **Nunca** incluir `demo` en producción.
2. Inicia `/app/api` en `:8080` con `GET /api/v1/health`.
3. El contenedor `web` (Next.js `standalone`) sirve la interfaz en `:3000` comunicándose internamente con `http://backend:8080/api/v1` mediante cookies `httpOnly` (`SameSite=Lax`).

### Primera instalación: empresa y administradores

En producción no se cargan datos demo, así que la base empieza vacía. Crea la empresa y su propietario con el comando `crear-admin` (viene en la imagen del backend):

```bash
docker compose exec backend /app/crear-admin -nueva-empresa \
  -ruc 20XXXXXXXXX -razon-social "RAZÓN SOCIAL S.A.C." -nombre-comercial "Cultura Fit" \
  -sucursal "Tienda principal" -email dueno@tucorreo.com -nombres "Nombre"
```

Luego agrega más administradores (rol ADMINISTRADOR con acceso a todas las sucursales), uno por correo:

```bash
docker compose exec backend /app/crear-admin -email adler@tucorreo.com -nombres Adler
docker compose exec backend /app/crear-admin -email piero@tucorreo.com -nombres Piero
docker compose exec backend /app/crear-admin -email master1@tucorreo.com -nombres Master1
```

- El comando muestra **una sola vez** una contraseña inicial aleatoria; entrégala por un canal privado. Para fijarla tú, antepón `-e ADMIN_PASSWORD='...'` a `backend` en el `exec`.
- Cada administrador cambia luego su nombre, correo, teléfono y contraseña en **Mi perfil** (web o POS).
- El resto del equipo (cajeros, almacén) se crea desde **Configuración → Equipo** en el panel.

### Actualizar una instalación existente (migraciones 017 y 018)

Esta versión agrega el descuento a cliente registrado como gasto (017) y combos, batidos, postres e insumos con producción por lote (018). Ambas migraciones son aditivas y se probaron sobre una base en la versión 016 con datos.

1. Respalda la base **antes** de desplegar: `./scripts/backup_postgres.sh`.
2. `docker compose build && docker compose up -d`: el backend aplica 017 y 018 en una transacción por archivo, con bloqueo para que dos despliegues no migren a la vez.
3. Verifica `GET /api/v1/health` y entra al panel: el menú muestra *Gastos y salidas*, *Combos*, *Batidos*, *Postres* e *Insumos*.
4. Publica un nuevo release del POS Flutter (sección 6). Las versiones anteriores siguen funcionando, pero solo la nueva trae el login y el menú nuevos, oculta los insumos del catálogo de venta, registra descuentos en Gastos y administra combos, batidos, postres (con producción) e insumos.

Cambios de comportamiento a comunicar al equipo:
- La venta se cobra a precio de lista y el ticket ya no muestra descuentos. Si se rebaja algo al cliente, se registra desde la venta con **Descuento en gastos**: queda enlazado al ticket y sale del método con el que se cobró, para que la caja cuadre.
- Una venta, turno, ajuste, transferencia o compra solo se puede consultar desde su propia sucursal (desde la que envía o la que recibe, en las transferencias).

## 3. Reverse proxy y TLS (Dokploy / Caddy / Traefik)

- Expón `web` (`3000`) bajo `https://panel.culturafit.pe` con HTTPS automático.
- Expón `backend` (`8080`) bajo `https://api.culturafit.pe` para la app móvil/desktop Flutter POS.
- Mantén PostgreSQL (`5432`) solo en la red privada interna de Docker.

## 4. Copias de seguridad PostgreSQL y restauración

Programa un respaldo diario en el host mediante `cron` (`0 3 * * *`):

```bash
chmod +x scripts/backup_postgres.sh scripts/restore_postgres.sh
PG_CONTAINER="$(docker compose ps -q postgres)" BACKUP_DIR=/var/backups/culturafit ./scripts/backup_postgres.sh
```

Opcionalmente define `R2_BACKUP_BUCKET`, `R2_ENDPOINT` y credenciales `AWS_*` (compatibles S3) para replicar el `.dump` y `.sha256` fuera del VPS.

Para probar restauración en entorno de pruebas:

```bash
PG_CONTAINER="$(docker compose ps -q postgres)" ./scripts/restore_postgres.sh /var/backups/culturafit/culturafit_YYYYMMDDTHHMMSSZ.dump --confirmar
```

## 5. Row-Level Security (RLS) opcional en PostgreSQL

El aislamiento multitenant lo valida la capa Go y lo cubren pruebas E2E. Si necesitas aislamiento adicional a nivel de base de datos, aplica el script opcional:

```bash
docker compose exec -T postgres psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" < database/scripts/rls_opcional.sql
```

## 6. Compilar releases del POS Flutter (`pos/`)

1. Para Android release, copia `pos/android/key.properties.example` a `pos/android/key.properties` y apunta al archivo `.jks` generado con `keytool`.
2. Ejecuta desde Windows PowerShell:

```powershell
.\pos\scripts\build-release.ps1 -Target apk -ApiUrl "https://api.culturafit.pe/api/v1"
.\pos\scripts\build-release.ps1 -Target windows -ApiUrl "https://api.culturafit.pe/api/v1"
```

Con `-ApiUrl` el servidor queda fijo en la app: el login ya no muestra «Servidor API» y el cajero no puede cambiarlo. Sin `-ApiUrl` (builds de prueba) el campo sigue visible para apuntar a la PC de desarrollo.
