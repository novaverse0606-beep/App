import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/widgets.dart';

/// Sección "Chats". Su contenido real se implementa en la etapa 4.
class ChatsScreen extends StatelessWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chats')),
      body: const ResponsiveCenter(
        child: EmptyState(
          icon: Icons.chat_bubble_outline_rounded,
          title: 'Aún no hay conversaciones',
          message: 'Cuando hables con alguien, tus chats aparecerán aquí.',
        ),
      ),
    );
  }
}
