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
| Escritura | **Realtime Database** `typing/{chatId}/{uid}` con `onDisconnect` (expira a los 6 s) | No reescribe el chat de Firestore en cada pulsación (ni despierta a sus oyentes ni dispara Functions). Etapa 9. |
| Errores en producción | **Crashlytics**, desactivable por el usuario | Recogida automática apagada hasta leer la preferencia; sin identificar al usuario. |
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

## 5. AI_CORE (Etapa 8)

Contratos del cliente (`lib/ai_core/domain/`):

- `AiGateway` — `ask`, `remember`, `learn`, `transcribe`. Hoy lo implementa
  `CallableAiGateway` (Cloud Functions); un modelo en el dispositivo podría
  implementar el mismo contrato más adelante.
- `MemoryRepository` — ver y borrar recuerdos (`aiMemory/{uid}/entries`): uno,
  todos o los de un chat. **El cliente no puede crearlos**: solo las Functions.
- `AiSettingsRepository` — ajustes de IA del usuario (`users/{uid}/private/ai`).
- `AiEventSink` — recibe `MessageObserved`; `LearningScheduler` agrupa mensajes
  propios nuevos de chats autorizados (lotes de 15) y llama a `learn`.

Servidor (`functions/src/ai/`):

| Pieza | Proveedor real | En el emulador |
|---|---|---|
| Extracción de recuerdos y respuestas | Claude (API de Anthropic), salida JSON con esquema | reglas deterministas |
| Embeddings | Vertex AI `text-multilingual-embedding-002` | bolsa de palabras con hash (64 dim) |
| Transcripción | Speech-to-Text v2 `batchRecognize` (`chirp_3`) | texto fijo de prueba |

Callables: `aiAsk`, `aiRemember`, `aiLearn`, `transcribeVoice`.

Políticas obligatorias (comprobadas **en el servidor**, no solo en la UI):

1. Todo desactivado por defecto; activar requiere aceptar un texto de
   consentimiento que nombra a los proveedores (Anthropic y Google Cloud).
2. Memoria aislada por usuario (ruta + reglas + comprobaciones en Functions).
3. Solo se aprende de chats autorizados uno a uno, de los que el usuario es
   miembro. Revocar un chat borra sus recuerdos.
4. Por defecto solo de **los mensajes propios**; incluir los de los demás es
   una opción aparte con confirmación. Nunca se aprende de mensajes eliminados,
   cifrados (`enc ≠ none`) ni de sistema.
5. El usuario puede ver, añadir y borrar cada recuerdo, o todos.
6. **No** se entrena ningún modelo con mensajes privados: el aprendizaje es
   memoria contextual + embeddings + recuperación (RAG). Los prompts tratan los
   mensajes como datos, no como instrucciones, y excluyen datos sensibles.
7. La clave de Anthropic vive en Secret Manager (`ANTHROPIC_API_KEY`); Google
   Cloud usa la cuenta de servicio de las Functions.

Decisiones:

- **Búsqueda por similitud del coseno en memoria** sobre ≤ 1000 recuerdos por
  usuario, en vez de un índice vectorial: suficiente y sin infraestructura extra.
- **Cursor por chat** (`aiState/{uid}.cursors`): cada mensaje se procesa una vez;
  volver a autorizar un chat continúa donde se quedó.
- **La conversación con el asistente no se guarda** (solo vive en memoria).
- **La transcripción se guarda en el propio mensaje** (`transcript`): los
  miembros ya tienen el audio, así que no expone nada nuevo y se hace una vez.
- **Límites diarios** por usuario (`aiUsage/{uid}`): 60 preguntas, 30
  aprendizajes, 100 recuerdos manuales, 40 transcripciones.

## 6. Seguridad

- Reglas de Firestore/Storage/RTDB: acceso solo a miembros del chat, validación
  de tipos y tamaños, campos inmutables (autor, fecha), usernames únicos.
- Operaciones privilegiadas (borrar cuenta, revocar sesiones, push) solo en Functions.
- Reglas probadas contra el emulador oficial: `cd test_rules && npm test`.
- Detalle, riesgos conocidos y recomendaciones: `docs/SECURITY.md`.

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

### 6.3 Mensajería (Etapa 4)

- **Envío atómico:** el mensaje y el resumen del chat (`lastMessage`,
  `lastMessageAt` y marca propia de lectura) se
  escriben en un único *batch*; las reglas validan ambos con la misma hora.
- **Sin conexión:** Firestore guarda el mensaje en caché y lo muestra al
  instante con un reloj (pendiente); se envía solo al recuperar la red.
- **Estados:** reloj → ✓ enviado → ✓✓ gris entregado → ✓✓ lima leído. Se
  calculan con `memberState` del chat (un documento), no con un campo por
  mensaje, para no multiplicar escrituras. "Entregado" lo marca la app al
  recibir el chat en la lista; con la app cerrada lo hará la push (Etapa 7).
- **No leídos:** los incrementa la Function `onMessageCreated` (los clientes
  solo pueden poner su propio contador a 0).
- **Editar / eliminar para todos:** `onMessageUpdated` actualiza la vista
  previa del chat sin reordenar la lista y borra el adjunto de Storage
  (también cuando elimina un administrador que no subió el archivo).
- **"Escribiendo…":** se escribe como máximo cada 4 s y caduca a los 6 s,
  medido con el reloj local desde que se recibe (inmune a relojes desajustados).
  Desde la Etapa 9 vive en Realtime Database (`typing/{chatId}/{uid}`); se
  borra al enviar, al vaciar el texto, al salir del chat o al perder la
  conexión (`onDisconnect`). No se usa en canales (miles de oyentes).
- **Paginación:** se escuchan los últimos N mensajes y N crece de 40 en 40 al
  subir; lo ya descargado sale de la caché y los antiguos siguen en vivo.
- **Reenviar adjuntos:** se copian a la carpeta del chat destino porque las
  reglas de Storage solo dejan leer archivos a los miembros de cada chat.
- **Búsqueda:** por palabras completas (`keywords`, sin tildes); con E2EE se
  desactivará en el servidor y pasará al dispositivo.
- **Limitaciones conocidas:** tocar una cita o un resultado de búsqueda no
  salta al mensaje original (requiere lista indexada).

### 6.4 Notas de voz (Etapa 5)

- **Módulo `features/voice`** separado de la mensajería: `VoiceRecorder`
  (paquete `record`), `AudioEngine` (`just_audio`) y `MicPermission`
  (`permission_handler`) son interfaces; las pruebas usan versiones simuladas.
- **Formato:** AAC-LC mono 48 kbps en `.m4a` (~360 KB/min); límite de 15 min
  (se corta y envía solo) y 10 MB en Storage (`audio/*`).
- **Gestos:** mantener pulsado graba y soltar envía; deslizar a la izquierda
  cancela; deslizar hacia arriba bloquea. Un toque empieza ya bloqueado
  (accesible con lector de pantalla). En modo bloqueado: pausar/continuar,
  descartar y enviar. Menos de 1 s se descarta.
- **Onda:** niveles del micrófono cada 80 ms (dBFS → 0..1) reducidos a 50
  barras (máximo por tramo) y guardados en `attachment.waveform`; el
  reproductor la dibuja, marca lo escuchado y permite tocar/arrastrar para saltar.
- **Reproducción:** una sola nota a la vez en toda la app; velocidad 1×/1,5×/2×
  que se conserva entre notas; al grabar se pausa lo que suene.
- **Envío:** reutiliza la cola de subidas del chat (burbuja con progreso),
  continúa aunque se salga del chat y borra el archivo temporal al terminar.
- **iOS:** al generar `ios/Podfile` (primer `flutter build ios`), añadir
  `PERMISSION_MICROPHONE=1` a `GCC_PREPROCESSOR_DEFINITIONS`
  (requisito de `permission_handler`). Android ya declara `RECORD_AUDIO`.
- **Transcripción:** opción «Transcribir» del menú (Etapa 8, si el usuario la activó).
- **Pendiente:** marca de "escuchado" por destinatario y reproducción
  automática de la nota siguiente.

### 6.5 Contactos, grupos, canales e historias (Etapa 6)

- **Contactos** (`users/{uid}/contacts/{contactUid}`): relación
  unidireccional, sin solicitud ni aceptación. Agregar a alguien no le da
  acceso a nada salvo a las historias que publiques para "Mis contactos".
  Límite práctico de 2000 (el mismo que `viewerIds` en las reglas).
- **Grupos y canales** (`GroupRepository`): el creador es administrador; los
  administradores editan nombre/foto/descripción, añaden, expulsan y nombran
  administradores. Si el único administrador sale, otro miembro pasa a serlo
  en la misma escritura. Grupos ≤ 256 miembros; canales ≤ 5000 suscriptores.
  Los miembros nuevos ven el historial anterior (se documenta como decisión:
  las reglas dan lectura por pertenencia).
- **Canales públicos** (`isPublic` + `searchKeys`): se buscan por nombre, se
  leen antes de unirse (también sus adjuntos en Storage) y cualquiera puede
  añadirse a sí mismo. En los privados solo los administradores añaden.
  Solo los administradores publican; los suscriptores no ven la lista completa.
- **Avisos de sistema** ("Ana añadió a Beto"): los crea la Function
  `onChatWritten` comparando el documento antes/después; el cliente firma
  cada cambio con `updatedBy` (las reglas exigen que sea el propio uid). Los
  clientes no pueden escribir mensajes `system`. Se muestran en segunda
  persona cuando corresponde ("Te añadió", "Saliste") y no suman no leídos.
  En canales no se registran altas, bajas ni administradores (ruido).
  *Coste:* un solo disparador (`onChatWritten`) por escritura del chat, que
  también refleja los miembros en RTDB; sale enseguida si no hay cambios.
- **Historias** (`stories/{id}`): texto (fondos de la paleta) o foto con pie;
  24 h. `viewerIds` = contactos del autor al publicar (consultas
  `array-contains` seguras). Audiencia "Todos": además visibles desde el
  perfil del autor. Visor con barras de progreso, tocar izquierda/derecha,
  mantener para pausar y deslizar para cerrar. Responder o reaccionar envía
  un mensaje privado al chat directo con `replyTo.storyId`; la reacción
  también queda en `viewers/{uid}`. El autor ve quién la vio (no cuenta él).
  "Vistas" se consulta una vez por historia y se actualiza al verlas.
- **Caducidad:** la app oculta las historias al pasar 24 h; la Function
  programada `cleanupExpiredStories` (cada hora) las borra y
  `onStoryDeleted` elimina su foto y visualizaciones. Opcionalmente se puede
  activar la política TTL de Firestore sobre `expiresAt` (ver
  `FIREBASE_SETUP.md`).

### 6.6 Notificaciones y Actividad (Etapa 7)

- **Registro del dispositivo** (`features/notifications`): al haber sesión,
  `PushController` (lo mantiene vivo `HomeShell`) pide permiso
  (Android 13+ `POST_NOTIFICATIONS`; iOS alerta/sonido/insignia), llama a
  `FirebaseMessaging.register()` y guarda el **FID** (Firebase Installation
  ID) que emite `onRegistered` en `users/{uid}/devices/{deviceId}`.
  *Decisión:* firebase_messaging 17 marcó `getToken`/`onTokenRefresh` como
  obsoletos; FCM ahora envía directamente al FID (`fid` en el Admin SDK 14),
  así que se usa ese modelo desde el principio. `deviceId` es un UUID
  aleatorio guardado en `shared_preferences` (no identifica el hardware); si
  FCM rota el FID se actualiza el mismo documento.
- **Cerrar sesión:** antes de `signOut` se borra el documento del dispositivo
  y se llama a `unregister()` (después las reglas ya no permitirían
  borrarlo). Eliminar la cuenta borra `devices` y `notifications` en la
  Function `deleteAccount`.
- **Primer plano:** el sistema no muestra los push con la app abierta; los
  muestra `FlutterLocalNotifier` en el canal `messages`, **salvo** los del
  chat que está en pantalla (`OpenChats`, que actualiza `ChatScreen`).
- **Segundo plano / cerrada:** el sistema muestra la notificación (canal,
  icono y color por defecto declarados en `AndroidManifest.xml`) y el
  manejador `firebaseMessagingBackgroundHandler` (isolate aparte) marca el
  mensaje como **entregado** (doble check gris), lo que antes solo ocurría
  con la app abierta.
- **Al tocar:** chat → la conversación; contacto nuevo → su perfil; resto →
  pestaña Actividad. Funciona también si la notificación abrió la app.
- **Servidor** (`functions/src/notifications.ts`): `sendPush` lee los
  dispositivos de cada destinatario, respeta sus preferencias
  (`private/settings.notifications`) y los chats silenciados
  (`chatSettings` `muted`/`mutedUntil`), envía con `sendEach` en lotes de 500
  y borra los dispositivos cuyo FID ya no existe. Una notificación por chat
  (`tag` en Android, `threadId` en iOS). Sin vista previa (o con `enc` ≠
  `none`) el texto es "Nuevo mensaje": el servidor nunca necesita el
  contenido si llega el cifrado de extremo a extremo.
  *En el emulador* no se llama a FCM: cada envío queda en `_emulatorPush`
  (solo Admin SDK) y así lo comprueban las pruebas.
- **Disparadores:** mensaje nuevo → push a los demás miembros (título "Ana",
  "Ana · Equipo" o el nombre del canal); respuesta a historia → elemento
  `story_reply` para el autor; reacción → elemento `reaction` + push (quitar
  la reacción borra el elemento); alta en grupo → `group_added` + push;
  `users/{uid}/contacts/{c}` creado → `contact_added` + push a `c`.
- **Actividad** (`notifications/{uid}/items`): solo la escriben Functions; el
  cliente lee, marca `read` y borra. Pestaña con secciones Nuevas/Anteriores,
  insignia con los no leídos, tocar abre el destino y lo marca como leído,
  "marcar todo como leído" y deslizar para borrar. IDs deterministas
  (`reaction_{msg}_{uid}`, `group_added_{chat}`…) para no duplicar.
- **Ajustes → Notificaciones:** Mensajes, Grupos y canales, Actividad,
  Mostrar vista previa (las reglas validan las 4 claves booleanas). Si el
  sistema denegó el permiso se avisa en esa sección.
- **Canales públicos por temas de FCM** (Etapa 9): cada publicación son dos
  envíos (`ch_{id}_p` con vista previa y `ch_{id}_n` sin ella) en lugar de
  leer ajustes y dispositivos de miles de suscriptores. Cada dispositivo se
  suscribe a uno solo según sus ajustes, a ninguno si silenció el canal o
  desactivó «Grupos y canales», y se da de baja de todos al cerrar sesión
  (`ChannelTopicSync`). Solo canales públicos: suscribirse a un tema no exige
  permisos, así que nunca se usa para contenido privado. Grupos, chats
  directos y canales privados siguen dispositivo a dispositivo.
  *Limitación:* un silencio temporal que caduca con la app cerrada vuelve a
  sonar al abrirla; quien publica puede recibir su propio aviso en otro
  dispositivo suyo.

## 7. Plan por etapas

1. **Arquitectura** — proyecto, dependencias, capas, contratos, modelo de datos, docs. ✅
2. **Sistema visual y componentes reutilizables.** ✅ (ver `docs/DESIGN_SYSTEM.md`)
3. **Autenticación y perfiles** (+ reglas de usuarios/usernames, presencia,
   eliminación de cuenta en Cloud Functions). ✅
4. **Mensajería en tiempo real** (+ reglas de chats/mensajes, Storage, Functions de no leídos). ✅
5. **Mensajes de voz** (grabar, onda, reproducir, velocidad). ✅
6. **Contactos, grupos, canales, historias** (+ avisos de sistema y limpieza de historias en Functions). ✅
7. **Notificaciones** (FCM + Functions), dispositivos, pestaña Actividad. ✅
8. **AI_CORE** (consentimiento, memoria con RAG, asistente, recuerdos, transcripción). ✅
9. **Pruebas, optimización y seguridad** ("escribiendo" en RTDB, temas FCM
   para canales, no leídos en lotes, disparador único de chats, Crashlytics,
   `docs/SECURITY.md`). ✅
