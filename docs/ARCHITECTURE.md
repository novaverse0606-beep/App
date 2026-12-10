# Zync — Arquitectura técnica

> "Zync" es un nombre de trabajo. Cambiarlo solo requiere tocar `pubspec.yaml`,
> `android:label`, `applicationId` y `AppStrings.appName`.

## 1. Entorno analizado (Etapa 1)

| Elemento | Estado |
|---|---|
| Flutter | 3.50.2 (stable), Dart 3.14.2 |
| Java | OpenJDK 21 |
| Node.js | 22 (para Cloud Functions y emuladores de Firebase) |
| Android SDK | **No disponible** en el entorno cloud (host `dl.google.com` bloqueado). `flutter analyze` y `flutter test` funcionan; el APK se compila en la máquina del desarrollador o habilitando ese host. |
| Proyecto Firebase | **No existe todavía.** Ver `docs/FIREBASE_SETUP.md`. |

Nota de Flutter 3.50: Material se distribuye en el paquete `material_ui`
(`import 'package:material_ui/material_ui.dart'`).

## 2. Decisiones técnicas

| Tema | Decisión | Motivo |
|---|---|---|
| Estado / DI | **Riverpod 3** (`flutter_riverpod`), sin generación de código | Testable, sin `BuildContext` en la lógica, sobreescribible en tests, sin `build_runner`. |
| Navegación | **go_router** con `StatefulShellRoute` (5 pestañas que conservan su estado) | Redirecciones por estado de sesión, deep links desde notificaciones. |
| Estructura | **Feature-first + capas** (`domain` / `data` / `presentation`) | Cada módulo es independiente; los widgets solo hablan con controladores. |
| Modelos | Entidades Dart puras en `domain`; *mappers* Firestore en `data` | El dominio no depende de Firebase → reemplazable y testeable. |
| Errores | `Result<T>` sellado + `AppFailure` tipadas | Sin excepciones que crucen capas; mensajes de error en español controlados. |
| Tiempo real | Cloud Firestore (snapshots) | Mensajes, chats, historias. |
| Presencia | **Realtime Database** con `onDisconnect` + Cloud Function que refleja en Firestore | Firestore no detecta desconexiones; RTDB sí. La función respeta la privacidad de "última conexión". |
| Estado de mensajes | Enviado / entregado / leído calculado con marcas por miembro en el chat (`memberState.{uid}.deliveredAt/readAt`) | 1 escritura por chat en lugar de 1 por mensaje y miembro → escala a grupos. "Pendiente" = escritura local aún no confirmada. |
| Escritura | Campo `typing.{uid}` con marca de tiempo (expira a los 6 s) | Sin documentos extra; se limpia solo. |
| Ajustes por chat | `users/{uid}/chatSettings/{chatId}` (silenciar, archivar, fijar) | Son privados de cada usuario, no del chat. |
| Favoritos | `users/{uid}/starred/{messageId}` | Privados del usuario. |
| Búsqueda | Chats/usuarios por prefijo; mensajes con `keywords[]` + `array-contains` | Firestore no tiene búsqueda de texto completo. Al llegar E2EE se migra a índice local en el dispositivo (documentado). |
| Audio | `record` (AAC-LC `.m4a`, 32 kbps mono) + `just_audio` + `permission_handler` | Archivos pequeños, reproducción eficiente, formato aceptado por servicios de transcripción. |
| Media | `image_picker`, `file_picker`, Firebase Storage, `cached_network_image` | Rutas de Storage por chat protegidas por reglas. |
| Notificaciones | FCM enviado desde Cloud Function `onMessageCreated` + `flutter_local_notifications` en primer plano | El cliente nunca envía push directamente (no hay claves en la app). |
| Servidor | Cloud Functions (TypeScript, 2ª gen) | Push, presencia, eliminación de cuenta, revocar sesiones, *gateway* de IA. |
| Cifrado | Interfaz `MessageCipher`; hoy `PlaintextCipher` (`enc: "none"`) | Preparado para E2EE sin cambiar el resto. **La app NO tiene cifrado de extremo a extremo actualmente.** Los datos van cifrados en tránsito (TLS) y en reposo por Google, pero el servidor puede leerlos. |
| IA | Módulo `lib/ai_core/` con contratos; proveedores locales o remotos intercambiables | Ver §5. |

## 3. Estructura de carpetas

```
zync/
├── lib/
│   ├── main.dart                 # Punto de entrada → bootstrap()
│   ├── bootstrap.dart            # Inicializa Firebase, emuladores, ProviderScope
│   ├── firebase_options.dart     # Generado por `flutterfire configure`
│   ├── app/                      # MaterialApp, router, shell de navegación
│   ├── core/                     # Transversal, sin lógica de negocio de features
│   │   ├── config/               # AppConfig (dart-define), constantes
│   │   ├── errors/               # AppFailure, Result
│   │   ├── firebase/             # Providers de instancias, rutas, conversores
│   │   ├── security/             # MessageCipher (preparación E2EE)
│   │   ├── theme/                # Paleta, tipografía, tema (Etapa 2)
│   │   └── utils/
│   ├── shared/widgets/           # Componentes reutilizables (Etapa 2)
│   ├── features/
│   │   ├── auth/                 # Registro, login, recuperación, sesión
│   │   ├── profile/              # Perfil, edición, username único
│   │   ├── presence/             # En línea / última conexión
│   │   ├── chats/                # Lista, chat 1:1, grupos, canales, mensajes
│   │   ├── voice/                # Grabación y reproducción de audio
│   │   ├── media/                # Subida de imágenes y archivos
│   │   ├── contacts/             # Búsqueda y contactos
│   │   ├── stories/              # Historias / estados
│   │   ├── notifications/        # FCM, actividad
│   │   └── settings/             # Privacidad, dispositivos, cuenta
│   │       └── <feature>/{domain,data,presentation}
│   └── ai_core/                  # AI_CORE (independiente de las features)
│       ├── domain/               # Contratos: modelos, memoria, consentimiento
│       ├── application/          # Orquestación (políticas, RAG)
│       └── data/                 # Implementaciones (no-op, Firestore, remotas)
├── functions/                    # Cloud Functions (TypeScript)
├── firestore.rules · storage.rules · database.rules.json · firestore.indexes.json
├── firebase.json                 # Emuladores y despliegue
├── test/                         # Pruebas unitarias y de widgets (espejo de lib/)
└── docs/                         # Arquitectura, modelo de datos, setup, seguridad
```

Regla de dependencias: `presentation → domain ← data`. `core` no importa
`features`. Las features no se importan entre sí salvo por sus `domain`.
`ai_core` solo depende de las entidades de dominio de `chats` (Chat, Message);
las features nunca dependen de la implementación de `ai_core`: le envían
eventos por la interfaz `AiEventSink`, de modo que puede desactivarse o
reemplazarse sin romper nada.

## 4. Modelo de datos

Ver `docs/DATA_MODEL.md`.

## 5. AI_CORE

Contratos (en `lib/ai_core/domain/`):

- `LanguageModelProvider` — generación de texto (asistente, resúmenes, sugerencias).
- `EmbeddingProvider` — vectores para memoria y búsqueda semántica.
- `TranscriptionProvider` — voz → texto.
- `MemoryRepository` — memorias **por usuario** (`aiMemory/{uid}/entries`), listar / buscar / eliminar.
- `AiConsentRepository` — ajustes de IA del usuario.
- `AiEventSink` — punto de entrada que reciben las features (mensaje enviado/recibido, audio).

Políticas obligatorias (aplicadas en `application/`, no en la UI):

1. Todo desactivado por defecto; el usuario lo activa explícitamente.
2. Memoria aislada por usuario (ruta + reglas de seguridad).
3. Solo chats autorizados uno a uno por el usuario.
4. Por defecto solo se aprende de **los mensajes propios** del usuario; nunca de
   chats en los que no participa.
5. El usuario puede ver y borrar cada recuerdo, o todos.
6. **No** se entrena ningún modelo global con mensajes privados: el aprendizaje
   es memoria contextual + embeddings + recuperación (RAG).
7. Las claves de proveedores remotos viven solo en Cloud Functions (*gateway*);
   un proveedor local en el dispositivo implementa los mismos contratos.

## 6. Seguridad

- Reglas de Firestore/Storage/RTDB: acceso solo a miembros del chat, validación
  de tipos y tamaños, campos inmutables (autor, fecha), usernames únicos.
- Operaciones privilegiadas (borrar cuenta, revocar sesiones, push) solo en Functions.
- Reglas probadas contra el emulador oficial: `cd test_rules && npm test`.
- Detalle en `docs/SECURITY.md` (Etapa 9).

### 6.1 Presencia y privacidad (Etapa 3)

- El cliente escribe su estado crudo en RTDB `status/{uid}` y registra
  `onDisconnect` para que el servidor lo marque *offline* si se cae la conexión.
- La Function `mirrorPresence` copia el estado crudo a
  `users/{uid}/private/presence` (solo legible por el dueño) y publica
  `presence/{uid}` aplicando la privacidad: con `lastSeen = nobody` no se
  publican ni *online* ni la última conexión.
- `onPrivacyChanged` recalcula `presence/{uid}` cuando cambian los ajustes.
- La opción «solo contactos» no existe todavía: un único documento público no
  puede mostrar valores distintos según quién lo lee (se evaluará en Etapa 6).

### 6.2 Eliminación de cuenta

`deleteAccount` (callable) exige reautenticación reciente (≤ 5 min), sale de
grupos/canales (promueve a otro admin o borra el grupo vacío), borra perfil,
historias, notificaciones, memoria de IA, archivos de Storage y la cuenta de Auth.
Los chats directos se conservan para el otro participante.

## 7. Plan por etapas

1. **Arquitectura** — proyecto, dependencias, capas, contratos, modelo de datos, docs. ✅
2. **Sistema visual y componentes reutilizables.** ✅ (ver `docs/DESIGN_SYSTEM.md`)
3. **Autenticación y perfiles** (+ reglas de usuarios/usernames, presencia,
   eliminación de cuenta en Cloud Functions). ✅
4. Mensajería en tiempo real (+ reglas de chats/mensajes, Storage).
5. Mensajes de voz.
6. Contactos, grupos, canales, historias.
7. Notificaciones (FCM + Functions), presencia, dispositivos.
8. AI_CORE (consentimiento, memoria, UI de recuerdos, proveedores).
9. Pruebas (incluidas reglas con emulador), corrección, optimización.
