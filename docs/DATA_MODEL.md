# Modelo de datos

Todas las fechas se escriben con `FieldValue.serverTimestamp()`.
`uid` = id de Firebase Auth.

## Firestore

### `users/{uid}` — perfil público (legible por usuarios autenticados)
| Campo | Tipo | Notas |
|---|---|---|
| `username` | string | minúsculas, `^[a-z0-9_.]{3,24}$`, único vía `usernames/` |
| `displayName` | string | 1–50 |
| `bio` | string | 0–160 |
| `photoUrl` | string? | Storage `users/{uid}/avatar/*` |
| `createdAt` | timestamp | inmutable |
| `searchKeys` | string[] | prefijos de username y nombre para búsqueda |

### `usernames/{username}` → `{ uid }`
Creado/borrado en la **misma transacción** que el perfil. Reglas: solo el dueño.

### `presence/{uid}` — reflejo de RTDB escrito por Cloud Function
`online: bool`, `lastSeen: timestamp?` (null si el usuario oculta su última conexión).

### `users/{uid}/private/settings` — solo el dueño
`privacy: { lastSeen: everyone|nobody }` (con `nobody` tampoco se publica "en línea"),
`notifications: { messages, groups, activity, preview }` (booleanos, por defecto `true`;
los respeta `sendPush`).

### `users/{uid}/private/presence` — solo lectura del dueño
Último estado en bruto `{ state, lastChanged }`; lo escribe `mirrorPresence` para
recalcular `presence/{uid}` cuando cambia la privacidad sin depender de RTDB.

### `users/{uid}/private/ai` — solo el dueño (AI_CORE)
`enabled`, `learningEnabled`, `transcriptionEnabled`, `authorizedChatIds[]`,
`includeOthersMessages` (por defecto `false`), `updatedAt`.

### `users/{uid}/contacts/{contactUid}` — `{ addedAt, alias? }`
### `users/{uid}/chatSettings/{chatId}` — `{ muted, mutedUntil?, archived, pinned, pinnedAt? }`
### `users/{uid}/starred/{messageId}` — `{ chatId, starredAt }` (mensajes destacados)
### `users/{uid}/devices/{deviceId}` — `{ platform, model, appVersion, fid, createdAt, lastActiveAt }`
`deviceId`: UUID de la instalación. `fid`: Firebase Installation ID, destino de los push
(las Functions borran el documento si FCM lo da por no registrado).

### `chats/{chatId}`
| Campo | Tipo | Notas |
|---|---|---|
| `type` | `direct` \| `group` \| `channel` | |
| `members` | string[] | para consultas `array-contains` |
| `admins` | string[] | grupos/canales; en canales solo admins escriben |
| `title`, `photoUrl`, `description` | | grupos/canales |
| `createdBy`, `createdAt` | | inmutables |
| `lastMessage` | map | `{ id, senderId, type, preview, createdAt }` — lo escribe quien envía; `onMessageUpdated` corrige `preview` al editar/eliminar |
| `lastMessageAt` | timestamp | orden de la lista |
| `memberState` | map | `{ uid: { deliveredAt, readAt } }` → estado de entrega |
| `unread` | map | `{ uid: int }` — lo incrementa Cloud Functions; cada usuario solo puede ponerse el suyo a 0 |
| `pinnedMessageIds` | string[] | mensajes fijados |
| `isPublic` | bool | solo canales: buscable, legible y unible por cualquiera |
| `searchKeys` | string[] | prefijos del nombre (solo canales públicos) |
| `updatedBy` | string | uid de quien hizo el último cambio de miembros/datos (obligatorio en esos cambios) |

Id de chat directo: `direct_<uidMenor>_<uidMayor>` (evita duplicados sin consultas).

### `chats/{chatId}/messages/{messageId}`
| Campo | Tipo | Notas |
|---|---|---|
| `senderId` | string | inmutable, = auth.uid |
| `type` | `text` \| `image` \| `file` \| `voice` \| `system` | |
| `text` | string? | ≤ 4000 |
| `enc` | string | esquema de cifrado; hoy `"none"` |
| `attachment` | map? | `{ url, storagePath, name, mimeType, sizeBytes, width?, height?, durationMs?, waveform? }` |
| `replyTo` | map? | `{ messageId, senderId, preview, type }` |
| `forwardedFrom` | map? | `{ chatId, messageId, senderId }` |
| `reactions` | map | `{ uid: "emoji" }` |
| `keywords` | string[] | búsqueda (≤ 30) |
| `createdAt`, `editedAt?` | timestamp | |
| `deletedForAll` | bool | borra contenido, conserva marcador |
| `deletedFor` | string[] | "eliminar para mí" |
| `transcript` | map? | `{ status: pending\|done\|failed, text?, lang? }` — solo lo escribe `transcribeVoice` |
| `system` | map? | solo `type: system` (lo escribe `onChatWritten`): `{ action, targets[], title? }` |

### `stories/{storyId}`
`authorId`, `type: image|text`, `mediaUrl?`, `mediaPath?` (`stories/{uid}/…`), `text?` (texto o pie), `background?` (ARGB),
`createdAt`, `expiresAt` (+24 h, TTL de Firestore), `audience: contacts|everyone`,
`viewerIds[]` (contactos del autor al publicar, sin el autor; permite consultas `array-contains` seguras),
`viewers` subcolección `{ viewedAt, reaction? }`. Las respuestas privadas se
envían como mensaje en el chat directo con `replyTo.storyId`.

### `notifications/{uid}/items/{id}` — feed de "Actividad"
`type: reaction|story_reply|group_added|contact_added`, `actorId`, `chatId?`, `messageId?`,
`storyId?`, `emoji?`, `preview?`, `title?` (nombre del grupo), `createdAt`, `read`.
Solo lo escriben Functions; el cliente lee, cambia `read` y borra. IDs: `reaction_{msg}_{uid}`,
`story_reply_{msg}`, `group_added_{chat}`, `contact_added_{uid}`.

### `_emulatorPush/{id}` — solo en el emulador
Registro de los push que se habrían enviado (las pruebas lo consultan): `uid` y `fid`
para envíos por dispositivo, `topic` para canales públicos.

### `aiMemory/{uid}/entries/{id}` — AI_CORE
`text`, `kind: fact|preference`, `embedding: number[]`, `source: { chatId?, messageIds[] }`
(sin `chatId` si lo añadió el usuario), `createdAt`, `lastUsedAt`.
El dueño lee y borra; **solo las Functions crean o modifican** (máx. 1000 por usuario).

### `aiState/{uid}` — solo servidor
`cursors: { chatId: timestamp }` — último mensaje procesado por chat.

### `aiUsage/{uid}` — solo servidor
`{ day: "YYYY-MM-DD", ask, learn, remember, transcribe }` — límites diarios.

## Realtime Database
`status/{uid}: { state: online|offline, lastChanged }` — solo el dueño escribe.

`typing/{chatId}/{uid}: timestamp` — "escribiendo…". Solo miembros leen; cada
uno escribe su marca (hora del servidor). Se borra con `onDisconnect`.

`chatMembers/{chatId}/{uid}: true` — copia de `chats/{id}.members` que mantiene
`onChatWritten`; las reglas de RTDB la usan (no pueden leer Firestore). Ningún
cliente la lee ni la escribe.

## Storage
```
users/{uid}/avatar/{file}              # dueño escribe, autenticados leen, ≤ 5 MB imagen
chats/{chatId}/images/{file}           # miembros, ≤ 15 MB
chats/{chatId}/files/{file}            # miembros, ≤ 50 MB
chats/{chatId}/voice/{file}            # miembros, audio/*, ≤ 10 MB
# Las subidas a chats llevan customMetadata.uploaderUid = auth.uid
groups/{chatId}/photo/{file}           # admins escriben, autenticados leen, ≤ 5 MB
stories/{uid}/{file}                   # dueño escribe, autenticados leen, ≤ 15 MB
```
