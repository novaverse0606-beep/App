import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../auth/application/session.dart';

/// Perfil propio (pestaña "Perfil").
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(currentUserProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Perfil'),
        actions: [
          IconButton(
            tooltip: 'Ajustes',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(AppRoutes.settings),
          ),
        ],
      ),
      body: userAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorState(
          message: 'No se pudo cargar tu perfil.',
          onRetry: () => ref.invalidate(currentUserProvider),
        ),
        data: (user) {
          if (user == null) return const LoadingView();
          return ResponsiveCenter(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.xl),
              children: [
                Center(
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: AppGlow.lime(intensity: 0.6),
                    ),
                    child: UserAvatar(
                      initials: user.initials,
                      photoUrl: user.photoUrl,
                      size: 112,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  user.displayName,
                  style: text.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '@${user.username}',
                  style: text.bodyLarge!.copyWith(color: AppColors.lime),
                  textAlign: TextAlign.center,
                ),
                if (user.bio.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    user.bio,
                    style: text.bodyLarge!.copyWith(color: AppColors.greyLight),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                AppButton.secondary(
                  label: 'Editar perfil',
                  icon: Icons.edit_outlined,
                  onPressed: () => context.push(AppRoutes.editProfile),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
