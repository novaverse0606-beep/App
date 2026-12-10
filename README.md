# Zync

Mensajería móvil (Flutter + Firebase) con historias, grupos, canales, notas de
voz y una arquitectura preparada para un asistente de IA con memoria por usuario.

> La app **no** tiene cifrado de extremo a extremo todavía. Está preparada para
> incorporarlo (ver `lib/core/security/message_cipher.dart`).

## Documentación
- `docs/ARCHITECTURE.md` — decisiones técnicas, estructura, plan por etapas.
- `docs/DATA_MODEL.md` — colecciones de Firestore, RTDB y Storage.
- `docs/FIREBASE_SETUP.md` — cómo conectar tu proyecto Firebase.

## Comandos
```bash
flutter pub get
```
```bash
flutter analyze && flutter test
```
Pruebas de reglas de seguridad (requiere Java 11+ y `npm i -g firebase-tools`):
```bash
cd test_rules && npm install && npm test
```
Pruebas de Cloud Functions contra los emuladores:
```bash
cd functions && npm install && npm test
```
```bash
flutter run --dart-define=USE_EMULATORS=true
```
