# Cultura Fit · Panel web

Panel administrativo en **Next.js 16** (App Router, React 19, Tailwind 4) que consume la API REST del backend Go.

| Pantalla | Consulta | Acciones | Permisos |
|---|---|---|---|
| **Inicio** | `GET /dashboard`: jornada, vendido y ticket, clientes nuevos, sin stock, ventas de 7 días, cobros por método, más vendidos, reponer pronto, últimas ventas | — | `dashboard.ver` |
| **Clientes** | Cartera con compras, total, deuda y última compra; búsqueda y filtro con deuda | **Crear** (con consulta DNI/RENIEC cuando haya proveedor) y **editar** | `clientes.ver`, `clientes.crear`, `clientes.editar` |
| **Ventas** | KPIs por rango, historial con filtros y detalle (subtotal, descuentos, pagos, devoluciones) | **Anular** (con reembolso al turno) y **devolver** por unidades con reembolso estimado | `ventas.ver`, `ventas.anular`, `ventas.devolucion` |
| **Caja** | Cajas y turnos (cierre ciego), jornadas, movimientos | **Abrir/cerrar jornada**, **abrir turno**, **ingreso/egreso**, **cerrar turno con arqueo** (ciego o declarado, con resultado y diferencia), **anular movimiento**, **crear/editar cajas** | `turnos.ver`, `jornadas.*`, `turnos.*`, `caja.*`, `cajas.gestionar` |
| **Productos** | Catálogo con variantes, precio y stock | **Crear** (precio, códigos, inventario inicial con lote), **editar** precios/costos/datos, activar/desactivar, **eliminar** | `productos.*` |
| **Inventario** | Stock, lotes por vencer, ajustes, transferencias y compras | **Ajuste** (conteo, merma, vencimiento, consumo, manual), **transferir** y **recibir** (parcial), **registrar/anular compra** con lote | `inventario.*`, `compras.*` |

Todo opera sobre la **sucursal activa** (selector de la barra superior): cambiarla recarga los datos.

## Ejecutar

Requiere la API corriendo en `http://localhost:8080` (ver `../backend/scripts/local.ps1`). La API ya permite CORS desde `http://localhost:3000`.

```powershell
cd web
```

```powershell
npm install
```

```powershell
npm run dev
```

Abrir <http://localhost:3000> e ingresar con la cuenta demo `admin@culturafit.test` / `CulturaFit#2026` (solo desarrollo). Para otra URL de API, copiar `.env.example` a `.env.local`.

## Cómo está hecho

| Pieza | Decisión |
|---|---|
| Contrato | `src/lib/api/esquema.ts` se **genera** desde `../api/openapi.yaml` (`npm run api:tipos`): rutas, parámetros y respuestas tipados; si el contrato cambia, TypeScript señala lo que hay que ajustar |
| Cliente HTTP | `openapi-fetch` con un middleware que añade `Authorization` y `X-Sucursal-Id`, y ante un `401` renueva el access token con el refresh token (una vez) y reintenta las lecturas |
| Sesión | Tokens, perfil y sucursal activa en `localStorage` (`src/lib/sesion.ts`), leídos con `useSyncExternalStore` |
| Datos | TanStack Query; las claves incluyen la sucursal activa; listados con cursor (`next_cursor`) y "Cargar más" |
| Renderizado | Las páginas del panel son Client Components (los datos dependen del token del navegador). Con Cache Components activo, la validación de navegación instantánea queda en `manual-warning` |
| Escrituras | Los ids que crea el panel son UUIDv7 (`src/lib/uuid.ts`), como pide el contrato; cada acción invalida las consultas afectadas y muestra un aviso; los errores de la API (Problem Details) se muestran dentro del formulario |
| Formatos | Soles con `es-PE` y fechas en hora de Lima (`src/lib/formato.ts`) |

Tras editar el contrato: `npm run api:tipos` y `npm run build`.

## Pendiente

- Reportes y exportación (esperan sus endpoints en la API).
- Tokens en `localStorage`: aceptable para la intranet de la tienda; para exponerlo en internet conviene mover la sesión a cookies `httpOnly` con un BFF (route handlers de Next).
