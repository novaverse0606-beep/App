import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zync/app/app.dart';
import 'package:zync/features/auth/application/auth_controller.dart';
import 'package:zync/features/auth/presentation/login_screen.dart';
import 'package:zync/features/splash/presentation/splash_screen.dart';

import '../../fakes.dart';

Future<void> launch(WidgetTester tester, TestBackend backend) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(overrides: backend.overrides, child: const ZyncApp()),
  );
  await tester.pump(SplashScreen.duration);
  await tester.pumpAndSettle();
}

Finder field(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(TextFormField));

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  test('validaciones de acceso', () {
    expect(AuthValidator.email('ana@zync'), isNotNull);
    expect(AuthValidator.email('ana@zync.app'), isNull);
    expect(AuthValidator.password('1234567'), isNotNull);
    expect(AuthValidator.password('12345678'), isNull);
  });

  testWidgets('sin sesión muestra el inicio de sesión y valida', (
    tester,
  ) async {
    await launch(tester, TestBackend());
    expect(find.byType(LoginScreen), findsOneWidget);
    await tapText(tester, 'Iniciar sesión');
    expect(find.text('Escribe tu correo.'), findsOneWidget);
    expect(find.text('Escribe tu contraseña.'), findsOneWidget);
  });

  testWidgets('registro completo → Chats → perfil → cerrar sesión', (
    tester,
  ) async {
    final backend = TestBackend();
    await launch(tester, backend);
    await tapText(tester, 'Crear cuenta');
    expect(find.text('Crea tu cuenta'), findsOneWidget);

    await tester.enterText(field('Nombre visible'), 'Ana López');
    await tester.enterText(field('Nombre de usuario'), 'Ana_99');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(
      find.text('ana_99'),
      findsOneWidget,
      reason: 'se fuerza a minúsculas',
    );
    expect(find.text('¡Disponible!'), findsOneWidget);
    await tester.enterText(field('Correo electrónico'), 'ana@zync.app');
    await tester.enterText(field('Contraseña'), 'secreto123');
    await tester.enterText(field('Repite la contraseña'), 'secreto123');
    await tapText(tester, 'Crear cuenta');

    expect(find.text('Aún no hay conversaciones'), findsOneWidget);
    final uid = backend.auth.currentUser!.uid;
    expect((await backend.db.doc('usernames/ana_99').get()).data(), {
      'uid': uid,
    });
    expect(backend.presence.events, contains('online:$uid'));

    await tapText(tester, 'Perfil');
    expect(find.text('Ana López'), findsOneWidget);
    expect(find.text('@ana_99'), findsOneWidget);

    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    expect(find.text('ana@zync.app'), findsOneWidget);
    // Este dispositivo quedó registrado para recibir push.
    final device = backend.db.doc('users/$uid/devices/device-1');
    expect((await device.get()).data()!['fid'], 'fid-1');
    await tester.scrollUntilVisible(
      find.text('Cerrar sesión'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tapText(tester, 'Cerrar sesión');
    await tapText(tester, 'Cerrar sesión'); // confirmar en el diálogo
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(backend.auth.currentUser, isNull);
    expect(backend.presence.events, contains('offline:$uid'));
    // Y se dio de baja al cerrar sesión.
    expect((await device.get()).exists, isFalse);
    expect(backend.push.calls, contains('unregister'));
  });

  testWidgets('registro con username ocupado no crea la cuenta', (
    tester,
  ) async {
    final backend = TestBackend();
    await backend.db.doc('usernames/ana').set({'uid': 'otro'});
    await launch(tester, backend);
    await tapText(tester, 'Crear cuenta');
    await tester.enterText(field('Nombre visible'), 'Ana');
    await tester.enterText(field('Nombre de usuario'), 'ana');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('Ese nombre de usuario ya está en uso.'), findsOneWidget);
    await tester.enterText(field('Correo electrónico'), 'ana@zync.app');
    await tester.enterText(field('Contraseña'), 'secreto123');
    await tester.enterText(field('Repite la contraseña'), 'secreto123');
    await tapText(tester, 'Crear cuenta');
    expect(backend.auth.currentUser, isNull);
  });

  testWidgets('cuenta sin perfil debe completarlo', (tester) async {
    final backend = TestBackend(
      auth: MockFirebaseAuth(
        signedIn: true,
        mockUser: MockUser(uid: 'u9', email: 'x@zync.app'),
      ),
    );
    await launch(tester, backend);
    expect(find.text('Completa tu perfil'), findsOneWidget);
    await tester.enterText(field('Nombre visible'), 'Equis');
    await tester.enterText(field('Nombre de usuario'), 'equis');
    await tester.pump(const Duration(milliseconds: 600));
    await tapText(tester, 'Continuar');
    expect(find.text('Aún no hay conversaciones'), findsOneWidget);
    expect(
      (await backend.db.doc('users/u9').get()).data()!['username'],
      'equis',
    );
  });

  testWidgets('inicio de sesión con cuenta existente', (tester) async {
    final backend = await TestBackend.signedInWithProfile();
    await backend.auth.signOut();
    await launch(tester, backend);
    await tester.enterText(field('Correo electrónico'), 'ana@zync.test');
    await tester.enterText(field('Contraseña'), 'secreto123');
    await tapText(tester, 'Iniciar sesión');
    expect(find.text('Aún no hay conversaciones'), findsOneWidget);
  });

  testWidgets('recuperar contraseña muestra confirmación', (tester) async {
    await launch(tester, TestBackend());
    await tapText(tester, '¿Olvidaste tu contraseña?');
    await tester.enterText(field('Correo electrónico'), 'ana@zync.app');
    await tapText(tester, 'Enviar enlace');
    expect(find.textContaining('recibirás un correo'), findsOneWidget);
    await tapText(tester, 'Volver a iniciar sesión');
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('editar perfil y privacidad', (tester) async {
    final backend = await TestBackend.signedInWithProfile();
    await launch(tester, backend);
    await tapText(tester, 'Perfil');
    await tapText(tester, 'Editar perfil');
    await tester.enterText(field('Nombre visible'), 'Ana María');
    await tester.enterText(field('Biografía'), 'Diseño y café');
    await tapText(tester, 'Guardar');
    expect(find.text('Perfil actualizado'), findsOneWidget);
    expect(find.text('Diseño y café'), findsOneWidget);
    final user = (await backend.db.doc('users/u1').get()).data()!;
    expect(user['displayName'], 'Ana María');

    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    final settings = (await backend.db.doc('users/u1/private/settings').get())
        .data()!;
    expect(settings['privacy'], {'lastSeen': 'nobody'});
    expect(find.textContaining('Nadie la ve'), findsOneWidget);
  });
}
