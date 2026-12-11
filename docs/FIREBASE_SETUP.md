# Configurar Firebase

La app **no arranca contra datos falsos**: si Firebase no está configurado muestra
una pantalla explicando qué falta. Pasos (una sola vez):

## 1. Crear el proyecto
1. Entra en <https://console.firebase.google.com> → **Agregar proyecto** (p. ej. `zync-app`).
2. Plan **Blaze** (pago por uso) es necesario para Cloud Functions; el nivel gratuito
   incluido cubre el desarrollo.

## 2. Activar servicios
- **Authentication** → Método de acceso → **Correo electrónico/contraseña**.
- **Firestore Database** → Crear base de datos → modo producción → región (p. ej. `southamerica-east1` o `us-central1`).
- **Realtime Database** → Crear (misma región si existe) → modo bloqueado.
- **Storage** → Comenzar → modo producción.
- **Cloud Messaging** se activa automáticamente.

## 3. Conectar la app Flutter
```bash
npm install -g firebase-tools
```
```bash
dart pub global activate flutterfire_cli
```
```bash
firebase login
```
Desde la carpeta `zync/`:
```bash
flutterfire configure --project=<ID_DEL_PROYECTO> --platforms=android,ios --android-package-name=com.zync.app --ios-bundle-id=com.zync.app
```
Esto sobrescribe `lib/firebase_options.dart` y crea `android/app/google-services.json`.

## 4. Desplegar reglas, índices y funciones
```bash
firebase use <ID_DEL_PROYECTO>
```
```bash
firebase deploy --only firestore,storage,database,functions
```

La Function programada `cleanupExpiredStories` (historias caducadas) usa
Cloud Scheduler: se activa sola al desplegar en el plan Blaze.

**Opcional — política TTL para historias:** Firestore puede borrar por sí
mismo los documentos cuyo `expiresAt` ya pasó (el borrado también dispara
`onStoryDeleted`, que limpia la foto y las visualizaciones):
```bash
gcloud firestore fields ttls update expiresAt --collection-group=stories --enable-ttl --project=<ID_DEL_PROYECTO>
```

## 5. Notificaciones push
- **Android:** no requiere pasos extra. `google-services.json` (lo crea
  `flutterfire configure`) basta; el permiso `POST_NOTIFICATIONS` y el canal
  `messages` ya están en `AndroidManifest.xml`.
- **iOS** (cuando se compile para iPhone): en Apple Developer crea una
  **clave APNs** (.p8) y súbela en Firebase → Configuración del proyecto →
  Cloud Messaging → Apps de Apple. En Xcode activa *Push Notifications* y
  *Background Modes → Remote notifications* en el target Runner.
- **Probar:** inicia sesión en un teléfono, deja la app en segundo plano y
  envía un mensaje desde otra cuenta. En Firestore verás el dispositivo en
  `users/{uid}/devices`. Las Functions registran en los logs los
  dispositivos eliminados por FID inválido.

## 6. Asistente de IA (AI_CORE)
Es opcional: sin estos pasos la app funciona y el asistente responde
«no disponible».

1. **Clave de Anthropic** (Claude), guardada en Secret Manager — nunca en el código:
```bash
firebase functions:secrets:set ANTHROPIC_API_KEY
```
2. **APIs de Google Cloud** en el mismo proyecto (embeddings y transcripción):
```bash
gcloud services enable aiplatform.googleapis.com speech.googleapis.com --project=<ID_DEL_PROYECTO>
```
   La cuenta de servicio por defecto de las Functions necesita los roles
   *Vertex AI User* y *Cloud Speech Client*.
3. **Parámetros** (opcionales; `firebase deploy` los pregunta o se ponen en
   `functions/.env.<ID_DEL_PROYECTO>`):
   `AI_EMBEDDING_LOCATION` (por defecto `us-central1`), `AI_EMBEDDING_MODEL`
   (`text-multilingual-embedding-002`), `AI_SPEECH_LOCATION` (`us`),
   `AI_SPEECH_MODEL` (`chirp_3`), `AI_SPEECH_LANGUAGES` (`auto`).
   **Verifícalos** en la consola de Google Cloud: el modelo y la región de
   Speech-to-Text dependen de la disponibilidad de tu proyecto.
4. **Costes:** cada pregunta y cada lote de aprendizaje es una llamada de pago a
   Claude y a Vertex; cada transcripción, a Speech-to-Text. Los límites diarios
   por usuario (60 preguntas, 30 aprendizajes, 40 transcripciones) acotan el
   gasto; ajústalos en `functions/src/ai/core.ts`.
5. **Emulador:** no hace falta nada; las Functions usan proveedores de prueba
   deterministas. Si el emulador avisa de que no encuentra el secreto, crea
   `functions/.secret.local` con `ANTHROPIC_API_KEY=dummy` (está en `.gitignore`).

## 7. Crashlytics (informes de fallos)
1. En la consola: Crashlytics → *Habilitar*.
2. Vuelve a ejecutar `flutterfire configure` (añade los plugins de Gradle de
   Google Services y Crashlytics necesarios para símbolos nativos).
3. Solo envía informes en compilaciones `--release` contra Firebase real; en
   depuración o con emuladores se escriben en la consola.
4. La recogida automática está apagada en `AndroidManifest.xml` e
   `Info.plist`; la app la activa al arrancar si el usuario no la desactivó
   (Ajustes → Privacidad → «Enviar informes de fallos»).
5. Probar: provoca un error en una compilación de producción, reinicia la
   app y espera unos minutos a que aparezca en la consola.

**Al desplegar esta versión:** `firebase deploy` pedirá borrar las Functions
antiguas `onChatCreated`, `onChatUpdated` (ahora `onChatWritten`): acepta.
Los chats creados antes no tienen copia de miembros en RTDB hasta su próximo
cambio de miembros, así que en ellos no se verá «escribiendo…» hasta entonces
(en un proyecto nuevo no aplica).

## 8. Huella SHA (Android)
Para restablecer contraseña con enlaces y para producción, registra las huellas:
```bash
cd android && ./gradlew signingReport
```
Copia SHA-1 y SHA-256 en Configuración del proyecto → Tu app Android.

## 9. Desarrollo local con emuladores (opcional)
```bash
firebase emulators:start
```
```bash
flutter run --dart-define=USE_EMULATORS=true
```
En emulador Android el host es `10.0.2.2` (por defecto). En un teléfono físico:
`--dart-define=EMULATOR_HOST=<IP_de_tu_PC>`.

Con emuladores, las Functions no envían push reales: cada envío se guarda en
la colección `_emulatorPush` (visible en la interfaz del emulador de Firestore).

Si con emuladores no aparece «escribiendo…», abre la pestaña Realtime Database
de la interfaz del emulador y comprueba que `chatMembers` y `typing` están en la
misma base de datos (*namespace*) que usa la app: con un proyecto `demo-*` las
Functions escriben en la base por defecto del proyecto. En producción ambas usan
la base de datos por defecto. (No se pudo comprobar en un teléfono desde aquí.)
