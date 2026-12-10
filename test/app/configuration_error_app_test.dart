import 'package:flutter_test/flutter_test.dart';
import 'package:zync/app/app.dart';
import 'package:zync/app/configuration_error_app.dart';

void main() {
  testWidgets('pantalla de configuración pendiente', (tester) async {
    await tester.pumpWidget(const ConfigurationErrorApp(details: 'detalle técnico'));
    expect(find.text('Configuración pendiente'), findsOneWidget);
    expect(find.text('detalle técnico'), findsOneWidget);
  });

  testWidgets('la app raíz arranca', (tester) async {
    await tester.pumpWidget(const ZyncApp());
    expect(find.text('Zync'), findsOneWidget);
  });
}
