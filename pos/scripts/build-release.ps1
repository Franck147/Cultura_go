param(
  [ValidateSet('apk', 'appbundle', 'windows', 'web', 'all')]
  [string]$Target = 'apk',
  [string]$ApiUrl = 'https://api.culturafit.pe/api/v1'
)

$ErrorActionPreference = 'Stop'
$flutterCmd = Get-Command flutter -ErrorAction SilentlyContinue
if (-not $flutterCmd) {
  $env:Path = "$env:USERPROFILE\sdk\flutter\bin;$env:Path"
}

Push-Location (Split-Path $PSScriptRoot -Parent)
try {
  $define = "--dart-define=API_URL=$ApiUrl"
  flutter pub get

  if ($Target -eq 'apk' -or $Target -eq 'all') {
    flutter build apk --release $define
  }
  if ($Target -eq 'appbundle' -or $Target -eq 'all') {
    flutter build appbundle --release $define
  }
  if ($Target -eq 'windows' -or $Target -eq 'all') {
    flutter build windows --release $define
  }
  if ($Target -eq 'web' -or $Target -eq 'all') {
    flutter build web --release $define
  }
} finally {
  Pop-Location
}
