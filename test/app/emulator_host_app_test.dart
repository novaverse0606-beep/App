import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zync/app/emulator_host_app.dart';

void main() {
  test('valida direcciones', () {
    expect(isValidHost('192.168.1.20'), isTrue);
    expect(isValidHost('mi-pc.local'), isTrue);
    expect(isValidHost('192.168.1.300'), isFalse);
    expect(isValidHost('http://192.168.1.20'), isFalse);
    expect(isValidHost(''), isFalse);
  });

  testWidgets('pide la IP, avisa si no responde y conecta', (tester) async {
    final probed = <String>[];
    String? connected;
    var reachable = false;
    await tester.pumpWidget(
      EmulatorHostApp(
        initialHost: '192.168.1.5',
        onConnected: (h) => connected = h,
        probe: (h) async {
          probed.add(h);
          return reachable;
        },
      ),
    );
    expect(
      find.text('192.168.1.5'),
      findsOneWidget,
      reason: 'recuerda la última',
    );

    await tester.enterText(find.byType(TextField), 'no es una ip!');
    await tester.tap(find.text('Conectar'));
    await tester.pump();
    expect(find.textContaining('Escribe la IP'), findsOneWidget);
    expect(probed, isEmpty);

    await tester.enterText(find.byType(TextField), '192.168.1.20');
    await tester.tap(find.text('Conectar'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No hay emuladores en 192.168.1.20'),
      findsOneWidget,
    );
    expect(connected, isNull);

    reachable = true;
    await tester.tap(find.text('Conectar'));
    await tester.pump(); // sigue cargando mientras arranca la app
    expect(connected, '192.168.1.20');
  });
}
