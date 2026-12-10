import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/widgets.dart';

/// Sección "Contactos". Su contenido real se implementa en la etapa 6.
class ContactsScreen extends StatelessWidget {
  const ContactsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Contactos')),
      body: const ResponsiveCenter(
        child: EmptyState(
          icon: Icons.people_outline_rounded,
          title: 'Sin contactos todavía',
          message: 'Busca personas por su nombre de usuario para agregarlas.',
        ),
      ),
    );
  }
}
