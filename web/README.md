# Cultura Fit · Panel web

Panel administrativo en **Next.js 16** (App Router, React 19, Tailwind 4) que consume la API REST del backend Go.

| Pantalla | Qué muestra | Permiso |
|---|---|---|
| **Inicio** | Jornada abierta, ventas e ingresos del día, efectivo, productos, últimas ventas y "reponer pronto" | cada widget según su permiso |
| **Ventas** | KPIs por rango de fechas, historial con filtros (fecha, comprobante, estado, búsqueda) y detalle: líneas con IGV/ICBPER, pagos con vuelto, devoluciones | `ventas.ver` |
| **Caja** | Cajas con su turno abierto (cierre ciego para quien no supervisa), turnos con esperado/contado/diferencia, jornadas y movimientos | `turnos.ver` |
| **Productos** | Catálogo con variantes, precio de la sucursal y stock | `productos.ver` |
| **Inventario** | Stock por variante (costo promedio solo con `productos.ver_costos`) y lotes por vencer | `inventario.ver` |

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
| Formatos | Soles con `es-PE` y fechas en hora de Lima (`src/lib/formato.ts`) |

Tras editar el contrato: `npm run api:tipos` y `npm run build`.

## Pendiente

- Acciones de escritura: crear/editar productos, ajustes, transferencias, compras, cajas y anulación/devolución desde el panel (la API ya las tiene).
- Clientes, Dashboard consolidado y reportes (esperan sus endpoints en la API).
- Tokens en `localStorage`: aceptable para la intranet de la tienda; para exponerlo en internet conviene mover la sesión a cookies `httpOnly` con un BFF (route handlers de Next).
