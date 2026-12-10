import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/widgets.dart';

/// Sección "Historias". Su contenido real se implementa en la etapa 6.
class StoriesScreen extends StatelessWidget {
  const StoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Historias')),
      body: const ResponsiveCenter(
        child: EmptyState(
          icon: Icons.amp_stories_outlined,
          title: 'No hay historias',
          message: 'Las historias de tus contactos duran 24 horas y aparecerán aquí.',
        ),
      ),
    );
  }
}
