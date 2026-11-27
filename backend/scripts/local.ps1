# Cultura Fit · arranque local de desarrollo (Windows PowerShell 5.1)
#
#   powershell -ExecutionPolicy Bypass -File backend\scripts\local.ps1            # inicia PostgreSQL y la API
#   powershell -ExecutionPolicy Bypass -File backend\scripts\local.ps1 -Migrar    # además aplica migraciones y seeds demo
#   powershell -ExecutionPolicy Bypass -File backend\scripts\local.ps1 -Detener   # detiene PostgreSQL
#
# Rutas por defecto (se pueden cambiar con variables de entorno):
#   GO_HOME   = %USERPROFILE%\sdk\go1.27.3\go
#   PG_HOME   = %USERPROFILE%\sdk\pgsql17          (binarios de PostgreSQL 17 y carpeta data)
param([switch]$Migrar, [switch]$Detener)

$ErrorActionPreference = 'Stop'
$goHome = if ($env:GO_HOME) { $env:GO_HOME } else { "$env:USERPROFILE\sdk\go1.27.3\go" }
$pgHome = if ($env:PG_HOME) { $env:PG_HOME } else { "$env:USERPROFILE\sdk\pgsql17" }
$pgCtl = "$pgHome\bin\pg_ctl.exe"
$data = "$pgHome\data"

if ($Detener) {
    & $pgCtl -D $data stop
    return
}

# PostgreSQL: se inicia desacoplado de esta consola (si muere la consola, sigue vivo)
& $pgCtl -D $data status *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host 'Iniciando PostgreSQL 17 en 127.0.0.1:5432...'
    Start-Process -FilePath $pgCtl -WindowStyle Hidden -ArgumentList @(
        '-D', "`"$data`"", '-l', "`"$pgHome\postgres.log`"", '-o', '"-p 5432 -h 127.0.0.1"', 'start')
    Start-Sleep -Seconds 4
}

$env:Path = "$goHome\bin;$env:Path"
$env:DATABASE_URL = 'postgres://postgres:postgres@127.0.0.1:5432/culturafit?sslmode=disable'
$env:APP_ENTORNO = 'desarrollo'
$env:HTTP_ADDR = ':8080'
# Panel web (3000) y POS Flutter en modo web (5080) durante el desarrollo
$env:CORS_ORIGENES = 'http://localhost:3000,http://localhost:5080'
# Secreto fijo SOLO para desarrollo: así las sesiones sobreviven a reiniciar la API
$env:JWT_SECRET = 'solo-desarrollo-local-no-usar-en-produccion-32+'

Set-Location (Split-Path $PSScriptRoot -Parent)
if ($Migrar) {
    go run ./cmd/migrate -seeds catalogos,demo
}
Write-Host 'API en http://localhost:8080/api/v1/health  (Ctrl+C para detener)'
go run ./cmd/api
