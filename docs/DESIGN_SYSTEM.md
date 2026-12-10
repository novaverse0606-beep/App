# Sistema visual

## Paleta (`lib/core/theme/app_colors.dart`)
| Token | Valor | Uso |
|---|---|---|
| `black` | #080808 | Fondo de pantallas |
| `blackSecondary` | #111111 | Superficies: hojas, diálogos |
| `greyDark` | #1C1C1C | Campos, tarjetas, burbujas recibidas |
| `greyMid` | #303030 | Bordes, deshabilitado, anillos vistos |
| `greyLight` | #A0A0A0 | Texto secundario, iconos inactivos |
| `white` | #F5F5F5 | Texto principal |
| `lime` | #B7FF00 | Acento: botones primarios, enviados, activo, selección |

Derivados de la paleta (no son colores nuevos): `limeSoft` (lima 16 %),
`limeGlow` (lima 40 %), `greyFaint`.
Único color funcional fuera de la paleta: `danger` #FF5C5C, solo para errores
y acciones destructivas.

## Tipografía
**Inter** (Regular, Medium, SemiBold, Bold) incluida en `assets/fonts/inter`
(licencia SIL OFL, registrada en la pantalla de licencias). Se incluye en la app
para que Android e iOS se vean iguales sin descargas. Escala en
`app_typography.dart`, con espaciado entre letras 0 en textos de lectura.

## Tokens (`app_tokens.dart`)
- Espaciado: 2 · 4 · 8 · 12 · 16 · 24 · 32 · 48.
- Radios: 10 · 14 · 20 · 28 · píldora.
- Duraciones: 150 / 250 / 400 ms. `AppDurations.of(context, …)` devuelve 0
  si el usuario activó "Quitar animaciones".
- Iluminación: `AppGlow.lime()`: una sola sombra difusa (barata de pintar).
- `AppBreakpoints.expanded` = 840 px → riel lateral en lugar de la barra inferior.

## Componentes (`lib/shared/widgets/`)
| Componente | Descripción |
|---|---|
| `ZyncMark`, `ZyncLogo` | Marca vectorial (mismo trazo que el icono Android), animable |
| `AppButton` (+ `.secondary`, `.ghost`, `.danger`) | Estado de carga; sin acción se deshabilita (accesible) |
| `AppTextField` | Formulario; ver/ocultar contraseña; validación al interactuar |
| `AppSearchField` | Búsqueda tipo píldora con borrar |
| `UserAvatar` | Foto con caché o iniciales, punto "en línea", anillo de historias |
| `CountBadge` | Contador no leídos (99+), variante silenciada |
| `EmptyState`, `ErrorState`, `LoadingView`, `SkeletonListTile` | Estados de pantalla |
| `showSnack`, `showConfirmDialog`, `showActionSheet` | Retroalimentación |
| `ResponsiveCenter`, `SectionHeader` | Maquetación |
| `ZyncNavigationBar` | Barra inferior con indicador lima deslizante y contadores |
| `PressableScale` | Escala al presionar (solo transformación) |

## Navegación
`go_router` + `StatefulShellRoute.indexedStack`: Chats · Contactos · Historias ·
Actividad · Perfil. Cada pestaña conserva su pila y su scroll; tocar la pestaña
activa vuelve a su raíz.

## Arranque
El arranque nativo (Android `launch_background.xml`, iOS `LaunchScreen`) muestra
fondo negro + marca; el splash de Flutter empieza igual y anima el trazo, el
halo y el nombre (1,5 s; 0,3 s con animaciones reducidas). Sin destello blanco.
Icono adaptativo de Android (8+) con la marca y versión monocroma (Android 13).
