import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zync/shared/widgets/widgets.dart';

import '../helpers.dart';

void main() {
  group('AppButton', () {
    testWidgets('ejecuta la acción', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        themed(AppButton(label: 'Entrar', onPressed: () => taps++)),
      );
      await tester.tap(find.text('Entrar'));
      expect(taps, 1);
    });

    testWidgets('cargando: muestra progreso y no responde', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        themed(
          AppButton(label: 'Entrar', isLoading: true, onPressed: () => taps++),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(AppButton));
      expect(taps, 0);
    });

    testWidgets('sin acción queda deshabilitado', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        themed(const AppButton(label: 'Enviar', onPressed: null)),
      );
      expect(find.bySemanticsLabel('Enviar'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Enviar')),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
      );
      handle.dispose();
    });
  });

  testWidgets('AppTextField muestra y oculta la contraseña', (tester) async {
    await tester.pumpWidget(
      themed(const AppTextField(label: 'Contraseña', obscure: true)),
    );
    EditableText field() =>
        tester.widget<EditableText>(find.byType(EditableText));
    expect(field().obscureText, isTrue);
    await tester.tap(find.byTooltip('Mostrar contraseña'));
    await tester.pump();
    expect(field().obscureText, isFalse);
    expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);
  });

  testWidgets('AppTextField valida al interactuar', (tester) async {
    await tester.pumpWidget(
      themed(
        AppTextField(
          label: 'Nombre',
          validator: (v) => (v ?? '').isEmpty ? 'Obligatorio' : null,
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField), 'a');
    await tester.enterText(find.byType(TextFormField), '');
    await tester.pump();
    expect(find.text('Obligatorio'), findsOneWidget);
  });

  testWidgets('AppSearchField limpia la búsqueda', (tester) async {
    String? last;
    await tester.pumpWidget(
      themed(
        SizedBox(width: 300, child: AppSearchField(onChanged: (v) => last = v)),
      ),
    );
    expect(find.byTooltip('Borrar búsqueda'), findsNothing);
    await tester.enterText(find.byType(TextField), 'ana');
    await tester.pump();
    expect(last, 'ana');
    await tester.tap(find.byTooltip('Borrar búsqueda'));
    await tester.pump();
    expect(last, '');
    expect(find.text('ana'), findsNothing);
  });

  group('CountBadge', () {
    test('formato', () {
      expect(CountBadge.format(5), '5');
      expect(CountBadge.format(100), '99+');
    });
    testWidgets('oculto en 0', (tester) async {
      await tester.pumpWidget(themed(const CountBadge(count: 0)));
      expect(find.byType(Text), findsNothing);
      await tester.pumpWidget(themed(const CountBadge(count: 120)));
      expect(find.text('99+'), findsOneWidget);
    });
  });

  testWidgets('UserAvatar: iniciales, en línea y anillo', (tester) async {
    await tester.pumpWidget(
      themed(
        const UserAvatar(
          initials: 'AL',
          online: true,
          storyRing: StoryRing.unseen,
        ),
      ),
    );
    expect(find.text('AL'), findsOneWidget);
    expect(find.byKey(const ValueKey('online-dot')), findsOneWidget);
    await tester.pumpWidget(themed(const UserAvatar(initials: 'AL')));
    expect(find.byKey(const ValueKey('online-dot')), findsNothing);
  });

  testWidgets('EmptyState con acción funcional', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      themed(
        EmptyState(
          icon: Icons.chat_bubble_outline_rounded,
          title: 'Vacío',
          message: 'Nada por aquí',
          actionLabel: 'Crear',
          onAction: () => tapped = true,
        ),
      ),
    );
    await tester.tap(find.text('Crear'));
    expect(tapped, isTrue);
  });

  testWidgets('showConfirmDialog devuelve la elección', (tester) async {
    bool? result;
    await tester.pumpWidget(
      themed(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showConfirmDialog(
              context,
              title: '¿Eliminar?',
              message: 'No se puede deshacer.',
              confirmLabel: 'Eliminar',
              destructive: true,
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(result, isTrue);

    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('showActionSheet devuelve la acción', (tester) async {
    String? result;
    await tester.pumpWidget(
      themed(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showActionSheet<String>(
              context,
              actions: const [
                SheetAction(
                  value: 'fav',
                  label: 'Favorito',
                  icon: Icons.star_outline_rounded,
                ),
                SheetAction(
                  value: 'del',
                  label: 'Eliminar',
                  icon: Icons.delete_outline,
                  destructive: true,
                ),
              ],
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favorito'));
    await tester.pumpAndSettle();
    expect(result, 'fav');
  });

  testWidgets('ZyncNavigationBar notifica la pestaña elegida', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            bottomNavigationBar: ZyncNavigationBar(
              selectedIndex: selected,
              onSelected: (i) => setState(() => selected = i),
              destinations: const [
                ZyncDestination(
                  icon: Icons.chat_bubble_outline,
                  selectedIcon: Icons.chat_bubble,
                  label: 'Chats',
                  badgeCount: 3,
                ),
                ZyncDestination(
                  icon: Icons.person_outline,
                  selectedIcon: Icons.person,
                  label: 'Perfil',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('3'), findsOneWidget);
    await tester.tap(find.text('Perfil'));
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(find.byIcon(Icons.person), findsOneWidget);
  });

  testWidgets('ZyncMark dibuja con progreso parcial sin errores', (
    tester,
  ) async {
    await tester.pumpWidget(themed(const ZyncMark(progress: 0.4)));
    expect(find.bySemanticsLabel('Zync'), findsOneWidget);
  });
}
