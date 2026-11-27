# Cultura Fit · POS (Flutter, Android)

App de caja para tablets y celulares Android. Vende con o sin internet y se sincroniza con la API según [`../docs/sync-offline.md`](../docs/sync-offline.md).

| Pieza | Elección |
|---|---|
| Framework | Flutter 3.50 (Dart 3.14), Material 3 con el verde de marca `#0F8A5F` |
| Estado | Riverpod 3 (`Notifier` / `AsyncNotifier`, sin generación de código) |
| Base local | Drift 2.35 sobre SQLite (en el navegador, SQLite WASM + IndexedDB) |
| HTTP | Dio 5, con renovación del token ante un `401` y reintento |
| Tokens | `flutter_secure_storage` (Keystore en Android) |

## Qué hace hoy

| Pantalla | Funciones |
|---|---|
| **Login** | Correo y contraseña; registra el equipo como dispositivo (`identificador` estable) y lo liga a la caja de su sucursal; dirección del servidor configurable |
| **Vender** | Catálogo local con búsqueda sin tildes por nombre o código; lector de códigos USB/Bluetooth (escribe el código + Enter); stock por presentación (pote/scoop); carrito con cantidades e ICBPER; cobro con efectivo (vuelto y billetes rápidos) o billeteras con número de operación |
| **Caja** | Abre turno (y la jornada si no existe), ventas del turno hechas en el equipo, cierre ciego con efectivo contado y diferencia calculada por el servidor |
| **Sincronizar** | En línea / sin conexión, última sincronización, operaciones en cola con su estado (`APLICADA`, `RECHAZADA`, `OMITIDA`…) y su error |

### Offline

- **Ventas:** con conexión y sin cola pendiente van a `POST /ventas` y el servidor numera. Sin conexión, o si hay operaciones anteriores sin enviar (para no alterar el orden), se numeran con la serie de la caja (`T001-000042`) y se encola `venta.crear` con `es_offline`, `serie_id`, `numero` y `fecha_emision`.
- **Caja:** abrir y cerrar turno sin conexión encola `jornada.abrir` → `turno.abrir` → `turno.cerrar` con sus dependencias.
- **Sincronización:** al entrar, cada 45 s y tras cada venta offline. Primero push (lotes de hasta 500) y luego pull con el cursor guardado; después recalcula el catálogo y vuelve a descontar las ventas que aún no llegan al servidor.
- **Réplica:** las 27 tablas del pull se guardan en una tabla genérica `filas (tabla, id, version, datos JSON)` y se consultan con `json_extract`. Así un cambio de columnas en el backend no obliga a migrar la base del equipo. El catálogo vendible (`catalogo`) se deriva de ahí.
- Solo **tickets** por ahora: boletas y facturas quedan para cuando se integre SUNAT.

## Estructura

```
lib/
├── main.dart                 arranque y enrutado por sesión
├── nucleo/                   dinero en céntimos, normalización de texto
├── datos/
│   ├── api.dart              cliente HTTP, errores Problem, tokens
│   └── base_local.dart       Drift: réplica, cola, catálogo, ventas locales, ajustes
├── estado/                   sesión, sincronización, caja, ventas (Riverpod)
└── ui/                       login, vender, cobro, caja, sincronizar, tema
web/sqlite3.wasm, web/drift_worker.js   SQLite para la vista previa web (sqlite3 3.9.2, drift 2.35.4)
```

## Desarrollo

SDKs en `%USERPROFILE%\sdk`: `flutter` (3.50.1), `jdk-17.0.21.1+2`, `android` (platform 36, build-tools 36, NDK 28.2). La API local debe estar corriendo (`backend/scripts/local.ps1`).

```powershell
cd pos
C:\Users\PC\sdk\flutter\bin\flutter.bat pub get
C:\Users\PC\sdk\flutter\bin\dart.bat run build_runner build   # tras cambiar tablas de Drift
C:\Users\PC\sdk\flutter\bin\flutter.bat analyze
C:\Users\PC\sdk\flutter\bin\flutter.bat test
C:\Users\PC\sdk\flutter\bin\flutter.bat build apk --debug      # build\app\outputs\flutter-apk\app-debug.apk
```

**Probar en un celular Android:** activa *Opciones de desarrollador → Depuración USB*, conéctalo y ejecuta `flutter run`. También puedes copiar el APK de debug al teléfono e instalarlo. En el login, en **Servidor**, usa `http://IP-de-tu-PC:8080/api/v1`; la PC y el celular deben estar en la misma red y el firewall debe permitir el puerto 8080. El HTTP sin cifrar solo está permitido en debug.

**Emulador:** necesita la *Plataforma del hipervisor de Windows* activada (requiere reiniciar). El emulador ve la PC en `http://10.0.2.2:8080/api/v1`, el valor por defecto.

**Vista previa en el navegador** (para revisar pantallas sin Android): `powershell -File pos\scripts\web.ps1` → http://localhost:5080. La API local ya permite ese origen.

## Pendiente

- Impresión térmica ESC/POS (Bluetooth/USB, 58 y 80 mm) y PDF del ticket.
- Escaneo con la cámara (`mobile_scanner`).
- Cambio de cajero por PIN sin cerrar sesión, también offline (los `pin_hash` ya llegan en la réplica).
- Cliente en la venta, descuentos y precio libre (según permisos), pago mixto, venta al crédito.
- Anulaciones, devoluciones y movimientos de caja desde el POS (la API y la sync ya los soportan).
- Boletas y facturas (cuando se integre SUNAT).
- Si una venta online llega al servidor pero se pierde la respuesta, el POS la reenvía como offline con otro número local; el servidor la reconoce por `id` (no la duplica), pero el número mostrado en el equipo puede diferir del real.
