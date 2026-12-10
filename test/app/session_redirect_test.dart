import 'package:flutter_test/flutter_test.dart';
import 'package:zync/app/router/app_routes.dart';
import 'package:zync/app/router/session_redirect.dart';
import 'package:zync/features/auth/application/session.dart';
import 'package:zync/features/profile/domain/app_user.dart';

const ready = SessionReady(
  AppUser(uid: 'u', username: 'ana', displayName: 'Ana'),
);

String? go(SessionStatus s, String loc, {bool splash = true}) =>
    sessionRedirect(session: s, location: loc, splashDone: splash);

void main() {
  test('el splash se respeta hasta terminar', () {
    expect(go(ready, AppRoutes.splash, splash: false), isNull);
    expect(go(ready, AppRoutes.chats, splash: false), AppRoutes.splash);
  });

  test('cargando no mueve al usuario', () {
    expect(go(const SessionLoading(), AppRoutes.splash), isNull);
    expect(go(const SessionLoading(), AppRoutes.login), isNull);
  });

  test('sin sesión solo pantallas públicas', () {
    expect(go(const SignedOut(), AppRoutes.splash), AppRoutes.login);
    expect(go(const SignedOut(), AppRoutes.chats), AppRoutes.login);
    expect(go(const SignedOut(), AppRoutes.settings), AppRoutes.login);
    expect(go(const SignedOut(), AppRoutes.register), isNull);
    expect(go(const SignedOut(), AppRoutes.forgotPassword), isNull);
  });

  test('cuenta sin perfil va a completar perfil', () {
    expect(
      go(const NeedsProfile('u'), AppRoutes.chats),
      AppRoutes.completeProfile,
    );
    expect(go(const NeedsProfile('u'), AppRoutes.completeProfile), isNull);
  });

  test('sesión lista sale de las pantallas de acceso', () {
    expect(go(ready, AppRoutes.splash), AppRoutes.chats);
    expect(go(ready, AppRoutes.login), AppRoutes.chats);
    expect(go(ready, AppRoutes.completeProfile), AppRoutes.chats);
    expect(go(ready, AppRoutes.settings), isNull);
    expect(go(ready, AppRoutes.editProfile), isNull);
  });
}
