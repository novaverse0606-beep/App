import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/widgets.dart';

/// Sección "Perfil". Su contenido real se implementa en la etapa 3.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Perfil')),
      body: const ResponsiveCenter(
        child: EmptyState(
          icon: Icons.person_outline_rounded,
          title: 'Tu perfil',
          message:
              'Tu foto, nombre y biografía aparecerán aquí al iniciar sesión.',
        ),
      ),
    );
  }
}
