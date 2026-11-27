# Sistema de Diseño Unificado — Cultura Fit (Web y POS Flutter)

Fuente única de verdad visual y de interacción para **Next.js (`web/`)** y **Flutter (`pos/`)**. Ambos clientes comparten exactamente la misma paleta, jerarquía tipográfica, radios, espaciados, tonos semánticos y tiempos de animación para ofrecer una experiencia consistente en escritorio, tablet y móvil.

---

## 1. Paleta y Tokens de Color

### Modo Claro (Light)

| Token | Hex | Uso |
|---|---|---|
| `--fondo` | `#F6F7F5` | Fondo general de pantalla |
| `--superficie` | `#FFFFFF` | Tarjetas, modales, cajones, barra superior |
| `--superficie-alt` | `#F0F2EE` | Encabezados de tabla, hover suave, chips neutros |
| `--borde` | `#E4E6E1` | Divisores y bordes de `1px` |
| `--tinta` | `#18201A` | Texto principal e iconos de énfasis |
| `--tenue` | `#66706A` | Etiquetas secundarias, subtítulos, metadatos |
| `--marca` | `#0F8A5F` | Acción primaria, acentos activos, barras de gráfico |
| `--marca-oscuro` | `#0B6E4B` | Hover / estado presionado de acción primaria |
| `--marca-suave` | `#E7F5EF` | Fondo suave de selección / resaltado de marca |
| `--barra` | `#0F1A14` | Barra lateral fija y panel de marca |

### Modo Oscuro (Dark)

| Token | Hex | Uso |
|---|---|---|
| `--fondo` | `#0B110D` | Fondo general de pantalla |
| `--superficie` | `#131C17` | Tarjetas, modales, cajones, barra superior |
| `--superficie-alt` | `#1A2620` | Encabezados de tabla, hover suave, chips neutros |
| `--borde` | `#24332B` | Divisores y bordes de `1px` |
| `--tinta` | `#EEF3EF` | Texto principal e iconos de énfasis |
| `--tenue` | `#95A59C` | Etiquetas secundarias, subtítulos, metadatos |
| `--marca` | `#16A36E` | Acción primaria, acentos activos, barras de gráfico |
| `--marca-oscuro` | `#0F8A5F` | Hover / estado presionado de acción primaria |
| `--marca-suave` | `#122D22` | Fondo suave de selección / resaltado de marca |
| `--barra` | `#080D0A` | Barra lateral fija y panel de marca |

### Tonos Semánticos

| Tono | Claro (fondo / texto / borde) | Oscuro (fondo / texto / borde) | Uso |
|---|---|---|---|
| **Verde (`verde`)** | `#ECFDF5` / `#047857` / `#A7F3D0` | `#064E3B/40` / `#6EE7B7` / `#065F46` | Stock OK, jornada abierta, operación completada |
| **Ámbar (`ambar`)** | `#FFFBEB` / `#B45309` / `#FDE68A` | `#78350F/40` / `#FCD34D` / `#92400E` | Stock bajo, crédito pendiente, alerta |
| **Rojo (`rojo`)** | `#FEF2F2` / `#B91C1C` / `#FECACA` | `#7F1D1D/40` / `#FCA5A5` / `#991B1B` | Sin stock, anulado, error, acción destructiva |
| **Azul (`azul`)** | `#F0F9FF` / `#0369A1` / `#BAE6FD` | `#0C4A6E/40` / `#7DD3FC` / `#075985` | Offline, servicio, en tránsito |
| **Gris (`gris`)** | `#F4F4F5` / `#3F3F46` / `#E4E4E7` | `#27272A` / `#D4D4D8` / `#3F3F46` | Inactivo, borrador, neutro |

---

## 2. Tipografía, Radios y Espaciado

- **Familia tipográfica:** Sans moderna geométrica (`Geist` en Web, fuente sans del sistema con fallback `Inter`/`Roboto` en Flutter) + Monoespaciada (`Geist Mono`) para SKUs, códigos de barras, N.º de ticket y series.
- **Cifras monetarias y cantidades:** Siempre con `tabular-nums` (`fontFeatureSettings: [FontFeature.tabularFigures()]` en Flutter) para alineación vertical en tablas, KPIs y calculadora de cobro. Moneda fija: `PEN · S/`.
- **Escala tipográfica:**
  - Título de página: `24px` (`1.5rem`), peso `600`, tracking `-0.02em`.
  - Título de tarjeta / modal: `14px–16px`, peso `600`.
  - Cuerpo / tabla / formulario: `14px`, altura de línea `20px`.
  - Etiquetas de tabla / metadatos: `12px`, peso `500`.
- **Radios:**
  - Controles (botones, inputs, selectores, insignias): `8px` (`rounded-lg`).
  - Tarjetas, KPIs y paneles de contenido: `12px` (`rounded-xl`).
  - Modales, hojas inferiores y cajones laterales: `16px` (`rounded-2xl`).
- **Regla de tarjetas y bordes:** Borde limpio `1px solid --borde`, sombra sutil (`0 1px 2px rgba(0,0,0,0.04)` en claro), sin gradientes agresivos ni decoración innecesaria.

---

## 3. Breakpoints y Adaptación Responsiva

| Rango | Clasificación | Layout Shell | Grillas & Tablas | POS (`/vender`) |
|---|---|---|---|---|
| `< 640px` | Móvil | Drawer lateral bajo demanda + barra inferior fija (5 accesos) | 1 columna en KPIs; tablas con scroll horizontal + modales como hoja inferior (`rounded-t-2xl`) | Grilla 2 cols + barra fija inferior con total y carrito desplegable |
| `640px – 1023px` | Tablet | Drawer lateral + barra superior completa con buscador | KPIs 2 cols; tarjetas y formularios en 2 cols | Grilla 2–3 cols + carrito en hoja modal o panel lateral |
| `>= 1024px` | Escritorio | Barra lateral fija (`240px`, `--barra`) + barra superior sticky | KPIs 4 cols; dashboard 3 cols; tablas completas | Vista dividida: catálogo izquierdo fluido + carrito sticky derecho (`380px–420px`) |

---

## 4. Movimiento y Microinteracciones

- **Curva estándar (ease-out fluida):** `cubic-bezier(0.22, 1, 0.36, 1)`.
- **Duraciones:**
  - Entrada de pantalla / sección: `180ms` (`opacity 0 → 1`, `translateY 8px → 0`).
  - Stagger de KPIs / ítems clave: `30ms` entre tarjetas (máx. `120ms` total).
  - Modales y cajones laterales: `220ms` con fade de backdrop (`180ms`) + scale/slide suave.
  - Indicador de pestaña activa: transición compartida (`layoutId` en Web, `AnimatedPositioned`/`TabBar` en Flutter) de `200ms`.
  - Gráficos y barras de progreso: `350ms` con la misma curva ease-out.
  - Hover en KPIs / tarjetas interactivas: elevación sutil (`translateY -1px`, `150ms`).
- **Accesibilidad:** Respetar siempre `prefers-reduced-motion` (`MotionConfig reducedMotion="user"` en Web y `MediaQuery.disableAnimationsOf(context)` en Flutter).

---

## 5. Jerarquía de Navegación

- **Principales:** `Inicio`, `Vender` (POS), `Ventas`, `Inventario`, `Productos`, `Caja`, `Clientes`, `Reportes`.
- **Gestión (`Más` / secundaria):** `Proveedores`, `Equipo y Roles`, `Configuración`.
- **Barra superior global:**
  1. Selector de contexto `Empresa > Sucursal activa` (cambia contexto sin recargar toda la app).
  2. Buscador global (`Ctrl+K` / `⌘K` en Web y escritorio; botón de lupa en móvil).
  3. Menú de usuario (`Mi Perfil`, `Suscripción`, `Configuración`, switch `Modo Oscuro`, `Cerrar Sesión`; y `Cambiar operador PIN` en POS Flutter).
