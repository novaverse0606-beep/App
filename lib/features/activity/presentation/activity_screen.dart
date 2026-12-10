import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/widgets.dart';

/// Sección "Actividad". Su contenido real se implementa en la etapa 7.
class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Actividad')),
      body: const ResponsiveCenter(
        child: EmptyState(
          icon: Icons.notifications_none_rounded,
          title: 'Todo al día',
          message: 'Reacciones, menciones y respuestas a tus historias aparecerán aquí.',
        ),
      ),
    );
  }
}
