import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:zync/core/diagnostics/crash_reporter.dart';

import 'chats/chat_flow_test.dart' show chatId, launch, seededBackend;

class FakeCrashReporter implements CrashReporter {
  final enabled = <bool>[];

  @override
  Future<void> setEnabled(bool value) async => enabled.add(value);

  @override
  Future<void> record(
    Object error,
    StackTrace? stack, {
    bool fatal = false,
  }) async {}
}

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('"escribiendo…" llega por Realtime Database', (tester) async {
    final b = await seededBackend();
    await launch(tester, b);

    b.typing.set(chatId, 'u2', typing: true);
    await tester.pump();
    await tester.pump();
    expect(find.text('escribiendo…'), findsOneWidget, reason: 'lista');

    await tester.tap(find.text('Beto Ruiz'));
    await tester.pumpAndSettle();
    expect(find.text('escribiendo…'), findsOneWidget, reason: 'cabecera');

    await tester.enterText(find.byType(TextField).last, 'Hola');
    await tester.pump();
    expect(b.typing.writes, contains('$chatId:u1:true'));

    b.typing.set(chatId, 'u2', typing: false);
    await tester.pump();
    await tester.pump();
    expect(find.text('escribiendo…'), findsNothing);
  });

  testWidgets('ajustes: desactivar informes de fallos', (tester) async {
    final b = await seededBackend();
    final reporter = FakeCrashReporter();
    b.extraOverrides.add(crashReporterProvider.overrideWithValue(reporter));
    await launch(tester, b);
    await tester.tap(find.text('Perfil').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Enviar informes de fallos'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    final tile = find.widgetWithText(
      SwitchListTile,
      'Enviar informes de fallos',
    );
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    expect(reporter.enabled, [false]);
    expect(await tester.runAsync(CrashReportPreference.load), isFalse);
  });
}
