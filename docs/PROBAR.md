# Probar Zync en tu ordenador

Esta guía sirve para usar la app con **datos de prueba**, sin crear un proyecto
de Firebase ni pagar nada. Todo funciona en tu ordenador con los emuladores
oficiales de Firebase.

## 1. Qué necesitas instalar (una sola vez)

| Programa | Para qué | Dónde |
|---|---|---|
| Git | Descargar el código | git-scm.com |
| Flutter (canal *stable*, reciente) | Compilar la app | docs.flutter.dev → Get started |
| Android Studio | El emulador de Android | developer.android.com/studio |
| Node.js 22 | Los emuladores de Firebase y las Functions | nodejs.org |
| Java JDK 21 | Los emuladores de Firebase | adoptium.net |

Después, en una terminal:

```bash
npm install -g firebase-tools
```
```bash
flutter doctor
```
`flutter doctor` debe mostrar ✓ en Flutter y en Android toolchain (si no,
sigue lo que te indique, por ejemplo aceptar licencias con
`flutter doctor --android-licenses`).

En Android Studio: **Device Manager → Create device** (un Pixel reciente con
Android 14 o 15) y pulsa ▶ para arrancarlo.

## 2. Descargar el proyecto

```bash
git clone https://github.com/novaverse0606-beep/App.git zync
```
```bash
cd zync
```
```bash
git checkout claude/zync-app
```
```bash
flutter pub get
```
```bash
cd functions && npm install && cd ..
```

## 3. Arrancar (cada vez que quieras probar)

Necesitas **tres terminales** abiertas en la carpeta `zync`.

**Terminal 1 — emuladores de Firebase** (déjala abierta):
```bash
cd functions && npm run emulators
```
Espera a ver `All emulators ready!`.

**Terminal 2 — datos de prueba** (cada vez que arranques los emuladores,
porque se borran al cerrarlos):
```bash
cd functions && npm run seed
```

**Terminal 3 — la app** (con el emulador de Android ya encendido):
```bash
flutter run --dart-define=USE_EMULATORS=true
```
La primera compilación tarda varios minutos.

## 4. Cuentas de prueba

| Correo | Contraseña | Quién es |
|---|---|---|
| `ana@zync.test` | `zync1234` | Tiene un chat con Beto, un grupo y un canal |
| `beto@zync.test` | `zync1234` | Publicó una historia |
| `carla@zync.test` | `zync1234` | Administra el canal «Novedades Zync» |

También puedes crear cuentas nuevas desde la app.

**Para hablar entre dos cuentas:** cierra sesión (Perfil → Ajustes → Cerrar
sesión) y entra con la otra, o arranca un segundo emulador de Android y
ejecuta `flutter run --dart-define=USE_EMULATORS=true -d <id>` (los ids salen
en `flutter devices`).

En `http://127.0.0.1:4000` ves todos los datos (usuarios, chats, mensajes)
cambiando en directo.

## 5. Con un teléfono Android de verdad (opcional)

1. Activa *Opciones de desarrollador → Depuración USB* y conéctalo por cable.
2. Redirige los puertos del teléfono a tu ordenador:
```bash
adb reverse tcp:9099 tcp:9099 && adb reverse tcp:8080 tcp:8080 && adb reverse tcp:9000 tcp:9000 && adb reverse tcp:9199 tcp:9199 && adb reverse tcp:5001 tcp:5001
```
3. Ejecuta la app indicando que los emuladores están en el propio teléfono:
```bash
flutter run --dart-define=USE_EMULATORS=true --dart-define=EMULATOR_HOST=127.0.0.1
```

## 6. Qué funciona y qué no en este modo

Funciona: registro e inicio de sesión, perfiles, chats, grupos, canales,
fotos y archivos, notas de voz (en el emulador activa el micrófono en
*⋯ → Extended controls → Microphone*), historias, actividad, ajustes,
presencia y «escribiendo…».

Con limitaciones:
- **Notificaciones push:** no llegan (necesitan un proyecto real). Las que se
  habrían enviado se ven en la colección `_emulatorPush` de `http://127.0.0.1:4000`.
- **Asistente de IA y transcripción:** responden con un simulador sencillo
  (por ejemplo «Transcripción de prueba de …»), no con Claude ni Google.
- **Informes de fallos:** desactivados.

## APK desde GitHub (sin instalar Flutter ni Android Studio)

GitHub compila el APK de pruebas en la nube cada vez que cambia la app. Solo
necesitas **Node.js 22**, **Java JDK 21** y `firebase-tools` en tu ordenador
(para los emuladores), y que el teléfono esté **en la misma wifi**.

1. **Descarga el APK:** en github.com/novaverse0606-beep/App → pestaña
   **Actions** → la ejecución más reciente de «APK de pruebas» con ✓ verde →
   abajo, en *Artifacts*, **zync-pruebas-apk** (hay que iniciar sesión en
   GitHub). Descomprime el `.zip`: dentro está `zync-pruebas.apk`.
2. **Instálalo** en el teléfono (pásalo por cable, correo o Drive). Android
   pedirá permitir instalar apps de esa fuente.
3. **Descarga el proyecto** en tu ordenador (sección 2, solo los comandos de
   `git` y `cd functions && npm install`).
4. **Arranca los emuladores abiertos a tu wifi** (déjalo abierto):
```bash
cd functions && npm run emulators:wifi
```
   Si Windows pregunta por el cortafuegos, permite el acceso a **Java** y
   **Node.js** en redes privadas.
5. **Datos de prueba** (en otra terminal):
```bash
cd functions && npm run seed
```
6. **Averigua la IP de tu ordenador:** en Windows, `ipconfig` → «Dirección
   IPv4» del adaptador wifi (algo como `192.168.1.20`); en Mac, Ajustes →
   Wi-Fi → Detalles.
7. **Abre la app** en el teléfono, escribe esa IP y pulsa **Conectar**. Si
   no encuentra los emuladores te lo dice; la próxima vez recordará la IP.

Este APK solo sirve con los emuladores: no se conecta a ningún proyecto real.
Los emuladores quedan visibles para los dispositivos de tu red mientras están
abiertos; ciérralos (Ctrl+C) al terminar.

## 7. Si algo falla

- *«Firebase no está configurado»*: falta `--dart-define=USE_EMULATORS=true`.
- *El APK de GitHub no encuentra los emuladores*: usa `npm run emulators:wifi`
  (no `npm run emulators`), revisa la IP y el cortafuegos, y que el teléfono
  no esté en la red de invitados ni con datos móviles.
- *No conecta / se queda cargando*: comprueba que la Terminal 1 sigue abierta
  y muestra `All emulators ready!`.
- *Error de versión de Dart al hacer `flutter pub get`*: `flutter upgrade`.
- *El puerto 8080 está ocupado*: cierra el programa que lo use (o cambia el
  puerto en `firebase.json` y en `lib/core/firebase/emulators.dart`).

Cuando quieras usarla con Firebase real, sigue `docs/FIREBASE_SETUP.md`.
