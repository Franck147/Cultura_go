# Despliegue de pruebas en Azure (VM Ubuntu + Docker)

Una sola VM corre PostgreSQL, la API Go, el panel Next.js y Caddy (HTTPS automático con Let's Encrypt).

| Ruta pública | Destino |
|---|---|
| `https://<dominio>/` | Panel web (Next.js con su BFF en `/api/v1`) |
| `https://<dominio>/servidor/api/v1` | API para la app POS (compilar con `-ApiUrl` apuntando aquí) |
| `https://<dominio>/uploads/...` | Imágenes de productos |

## Archivos

- `docker-compose.azure.yml`: se suma al `docker-compose.yml` de la raíz; agrega Caddy y deja la API y el panel sin puertos públicos.
- `Caddyfile`: reglas de la tabla anterior.

En la VM, el proyecto vive en `~/culturafit` (copia del repositorio) y su `.env` incluye:

```bash
DOMINIO=culturafit.westus2.cloudapp.azure.com
COMPOSE_FILE=docker-compose.yml:deploy/azure/docker-compose.azure.yml
# + las variables de .env.example con secretos generados (openssl rand -hex 32)
```

## Actualizar

```bash
cd ~/culturafit && sudo docker compose up -d --build
```

## Copias de seguridad

`scripts/backup_postgres.sh` corre cada día a las 23:30 (hora de Lima, antes del apagado de las 00:00) y guarda 14 días en `~/backups`:

```cron
30 23 * * * cd /home/azureuser/culturafit && PG_CONTAINER=culturafit-postgres-1 BACKUP_DIR=/home/azureuser/backups bash scripts/backup_postgres.sh >> /home/azureuser/backups/backup.log 2>&1
```

Restaurar: `scripts/restore_postgres.sh`. Para una copia fuera de la VM, definir `R2_BACKUP_BUCKET` y `R2_ENDPOINT` (Cloudflare R2) o copiar `~/backups` a Azure Blob Storage.

## Horario

- Apagado automático: 00:00 hora de Lima (Auto-shutdown de la VM).
- Encendido: 08:00 hora de Lima (Logic App `culturafit-encender-8am`).
