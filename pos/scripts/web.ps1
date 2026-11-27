# Cultura Fit POS en el navegador (vista previa de desarrollo; el producto es la app Android).
# Requiere la API local con CORS para http://localhost:5080 (backend/scripts/local.ps1 ya lo configura).
$ErrorActionPreference = 'Stop'
$flutter = Join-Path $env:USERPROFILE 'sdk\flutter\bin\flutter.bat'
Set-Location (Split-Path $PSScriptRoot -Parent)
& $flutter build web --release --no-wasm-dry-run
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
node scripts/servir-web.mjs 5080
