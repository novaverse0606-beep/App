# Seguridad de Zync

Estado a la Etapa 9. Este documento describe lo que **sí** está implementado,
lo que **no** y los riesgos conocidos, sin exagerar ninguna garantía.

## 1. Resumen

| Aspecto | Estado |
|---|---|
| Cifrado en tránsito | ✅ TLS (lo pone Firebase/Google en todas las conexiones). |
| Cifrado en reposo | ✅ Lo aplica Google Cloud a Firestore, Storage y RTDB. |
| **Cifrado de extremo a extremo (E2EE)** | ❌ **No existe.** El servidor (y quien administre el proyecto de Firebase) puede leer los mensajes. Hay un punto de extensión preparado (§5). |
| Control de acceso | ✅ Reglas de Firestore, Storage y Realtime Database, probadas contra los emuladores oficiales (58 pruebas). |
| Operaciones privilegiadas | ✅ Solo en Cloud Functions (Admin SDK) con validación propia (22 pruebas de integración). |
| Secretos | ✅ La clave de Anthropic vive en Secret Manager; nada secreto en el código ni en el repositorio. |
| App Check / límites de frecuencia | ❌ No implementados (ver §6 y §7). |

## 2. Modelo de amenazas

Se asume que **el cliente no es de fiar**: cualquiera puede modificar la app o
llamar directamente a las APIs de Firebase con su propia cuenta. Por eso toda
regla de negocio que protege a otros usuarios se comprueba en el servidor
(reglas o Functions), nunca solo en la interfaz.

Atacantes considerados:

- **Usuario con sesión pero ajeno a un chat**: no debe leer ni escribir en él.
- **Miembro malicioso**: no debe suplantar a otros, editar mensajes ajenos,
  inflar contadores, expulsar a otros sin ser administrador, ni escribir
  avisos de sistema.
- **Ex miembro**: pierde el acceso al salir (salvo lo descrito en §6).
- **Visitante sin sesión**: no accede a nada.

Fuera de alcance hoy: un administrador del proyecto de Firebase o un servidor
comprometido (solo E2EE protegería frente a ellos).

## 3. Controles por capa

### Autenticación
- Firebase Auth (correo y contraseña). Borrar la cuenta exige haber iniciado
  sesión hace ≤ 5 min (`deleteAccount`).

### Cloud Firestore (`firestore.rules`)
- Todo lo no listado está denegado (`match /{document=**}`).
- **Perfiles:** cualquiera con sesión los lee; solo el dueño los cambia, con
  validación de formato. Nombres de usuario únicos mediante `usernames/{name}`
  en la misma transacción.
- **Ajustes privados, contactos, favoritos, dispositivos, ajustes por chat:**
  solo el dueño.
- **Chats:** solo miembros leen (o cualquiera con sesión si es un canal
  público). Cada miembro solo cambia *su* estado de lectura/entrega y solo
  puede poner *su* contador de no leídos a 0. El último mensaje solo lo
  escribe quien lo envía, con la hora del servidor. Administración (miembros,
  nombre, foto) solo administradores; cada cambio va firmado con `updatedBy`.
- **Mensajes:** el remitente debe ser `auth.uid`; en canales solo publican
  administradores; editar solo lo propio; eliminar para todos el autor o un
  administrador; una reacción por usuario; no se borran físicamente desde el
  cliente; los avisos `system` solo los crea el servidor.
- **Historias:** visibles para el autor, para `everyone` o para los contactos
  guardados en `viewerIds`; caducan (≤ 25 h).
- **Actividad, presencia publicada, memoria de IA:** las crean solo Functions.

### Storage (`storage.rules`)
- Adjuntos de chat: solo miembros suben (con `uploaderUid` = `auth.uid`) y
  leen; tipos y tamaños limitados (imágenes 15 MB, archivos 50 MB, voz 10 MB).
- Avatares, fotos de grupo e historias: legibles con sesión; solo el dueño o
  un administrador escribe.

### Realtime Database (`database.rules.json`)
- `status/{uid}`: solo el dueño, con formato validado.
- `typing/{chatId}/{uid}`: solo miembros (según `chatMembers`, que mantiene la
  Function `onChatWritten`), cada uno su propia marca con hora del servidor.
- `chatMembers`: ningún cliente lo lee ni lo escribe.

### Cloud Functions
- Usan el Admin SDK (saltan las reglas), así que cada callable comprueba
  sesión, pertenencia y consentimiento por sí misma.
- Push: respetan preferencias y silencios en el servidor; borran destinos
  inválidos.

### Notificaciones push
- Con «vista previa» desactivada el push solo dice «Nuevo mensaje».
- Los canales **públicos** usan temas de FCM. Suscribirse a un tema no exige
  permisos, por eso **nunca** se usan temas para grupos, chats directos ni
  canales privados.

### AI_CORE
- Desactivado por defecto; consentimiento explícito que nombra a los
  proveedores (Anthropic y Google Cloud). Comprobado en el servidor.
- Solo chats autorizados uno a uno; por defecto solo los mensajes propios;
  nunca mensajes eliminados ni cifrados.
- Memoria aislada por usuario, visible y borrable. **No se entrena ningún
  modelo** con mensajes: es recuperación de recuerdos (RAG).
- Los prompts tratan el contenido de los mensajes como datos, no como
  instrucciones (mitigación de *prompt injection*, no garantía).
- Límites diarios por usuario para acotar abuso y coste.

### Informes de fallos (Crashlytics)
- Solo en producción y desactivables (Ajustes → Privacidad). La recogida
  automática está apagada hasta leer esa preferencia.
- No se asocian a la cuenta (no se llama a `setUserIdentifier`). Una traza
  de error podría incluir fragmentos de datos de la app; no se envía el
  contenido de los mensajes a propósito.

## 4. Datos personales

- **Se guardan:** perfil, contactos, chats y mensajes, historias (24 h),
  dispositivos (para push), ajustes, actividad y, si se activa, recuerdos de IA.
- **Borrar cuenta** (`deleteAccount`): perfil, historias, actividad, memoria
  y estado de IA, archivos propios y la cuenta de Auth. Sale de grupos y
  canales. **Los chats directos se conservan** para el otro participante.
- **Proveedores externos:** Google (Firebase, Vertex AI, Speech-to-Text) y,
  con consentimiento, Anthropic (Claude) para el asistente.

## 5. Preparación para E2EE (no implementado)

Lo que ya está preparado:
- Campo `enc` en cada mensaje (hoy `"none"`) e interfaz `MessageCipher`
  (`lib/core/security/message_cipher.dart`).
- Con `enc ≠ none`: la vista previa del chat y del push no revela contenido;
  AI_CORE ignora el mensaje; el servidor no puede indexarlo.

Lo que faltaría (trabajo grande, no una opción a activar):
1. Protocolo auditado (Signal/X3DH + Double Ratchet para 1:1; MLS para grupos).
2. Claves por dispositivo publicadas en `users/{uid}/devices` y verificación
   de identidad (códigos de seguridad).
3. Multi-dispositivo y copias de seguridad cifradas.
4. Búsqueda e IA en el dispositivo (el servidor ya no verá el texto).
5. Cifrar adjuntos antes de subirlos.
6. Aun así, los metadatos (quién habla con quién y cuándo) seguirían siendo
   visibles para el servidor.

## 6. Riesgos conocidos y limitaciones

1. **URLs de descarga de Storage:** son enlaces con token. Quien tenga la URL
   (por ejemplo, un ex miembro que la guardó) puede descargar el archivo hasta
   que se borre; las reglas de Storage no se aplican a esas URLs.
2. **Sin App Check:** un cliente modificado puede usar las APIs con su cuenta.
   Las reglas limitan *qué* puede hacer, pero no la frecuencia (spam, consumo).
3. **Sin límite de frecuencia de mensajes** (sí en IA).
4. **Correos sin verificar:** alguien podría registrarse con un correo ajeno e
   impedir que su dueño lo use. Recomendado: verificación de correo.
5. **Perfiles visibles** para cualquier usuario con sesión (nombre, usuario,
   bio, foto). «Última conexión» solo admite «todos» o «nadie».
6. **Búsqueda de mensajes en el servidor:** se guardan palabras clave
   (`keywords`) junto al mensaje.
7. **Temas de canales públicos:** cualquiera puede suscribirse, pero solo
   reciben contenido que ya es público.
8. **Contenido no moderado:** no hay denuncias, bloqueo de usuarios ni
   moderación (necesarios antes de abrir canales públicos a gran escala).

## 7. Antes de publicar (lista de comprobación)

- [ ] Activar **App Check** (Play Integrity / App Attest) y exigirlo en
      Firestore, Storage, RTDB y Functions.
- [ ] Activar **protección contra enumeración de correos** y verificación de
      correo en Firebase Auth.
- [ ] Restringir las claves de API de Google (paquete + huella SHA en
      Android, bundle ID en iOS).
- [ ] Alertas de presupuesto en Google Cloud (IA, Functions, FCM).
- [ ] Copias de seguridad / recuperación a un momento dado de Firestore.
- [ ] Política TTL de historias (`docs/FIREBASE_SETUP.md`).
- [ ] Bloquear y denunciar usuarios; moderación de canales públicos.
- [ ] Definir un canal de contacto para reportar vulnerabilidades.
- [ ] Revisión de seguridad externa antes de prometer privacidad a usuarios.

## 8. Cómo se prueba

```bash
cd test_rules && npm test
```
```bash
cd functions && npm test
```
```bash
flutter test
```
Las reglas se prueban con escrituras idénticas a las de la app (si cambia el
cliente, esas pruebas fallan).
