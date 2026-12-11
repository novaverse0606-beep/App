import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/diagnostics/crash_reporter.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../../ai_core/ai_core.dart';
import '../../../app/router/app_routes.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/application/session.dart';
import '../../notifications/application/push_controller.dart';
import '../../notifications/domain/notification_settings.dart';
import '../application/settings_providers.dart';
import '../domain/privacy_settings.dart';
import 'delete_account_dialog.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _changePassword(BuildContext context, WidgetRef ref) async {
    final email = ref.read(authRepositoryProvider).currentEmail;
    if (email == null) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Cambiar contraseña',
      message:
          'Te enviaremos un enlace a $email para elegir una contraseña nueva.',
      confirmLabel: 'Enviar enlace',
    );
    if (!ok || !context.mounted) return;
    final result = await ref
        .read(authControllerProvider.notifier)
        .sendPasswordReset(email);
    if (!context.mounted) return;
    result.fold(
      (_) => context.showSnack('Enlace enviado a $email'),
      context.showFailure,
    );
  }

  Future<void> _togglePrivacy(
    BuildContext context,
    WidgetRef ref,
    PrivacySettings current,
    bool show,
  ) async {
    final result = await ref
        .read(settingsRepositoryProvider)
        .savePrivacy(
          ref.read(currentUidProvider),
          current.copyWith(
            lastSeen: show
                ? LastSeenVisibility.everyone
                : LastSeenVisibility.nobody,
          ),
        );
    if (!context.mounted) return;
    if (result case Err(:final failure)) context.showFailure(failure);
  }

  Future<void> _saveNotifications(
    BuildContext context,
    WidgetRef ref,
    NotificationSettings next,
  ) async {
    final result = await ref
        .read(settingsRepositoryProvider)
        .saveNotifications(ref.read(currentUidProvider), next);
    if (!context.mounted) return;
    if (result case Err(:final failure)) context.showFailure(failure);
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Cerrar sesión',
      message: '¿Seguro que quieres cerrar sesión en este dispositivo?',
      confirmLabel: 'Cerrar sesión',
    );
    if (!ok) return;
    final result = await ref.read(authControllerProvider.notifier).signOut();
    if (!context.mounted) return;
    if (result case Err(:final failure)) context.showFailure(failure);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final email = ref.watch(authRepositoryProvider).currentEmail ?? '';
    final privacy = ref.watch(privacySettingsProvider);
    final busy = ref.watch(authControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ResponsiveCenter(
        child: ListView(
          children: [
            const SectionHeader('Cuenta'),
            ListTile(
              leading: const Icon(Icons.alternate_email_rounded),
              title: const Text('Correo electrónico'),
              subtitle: Text(email),
            ),
            ListTile(
              leading: const Icon(Icons.lock_reset_rounded),
              title: const Text('Cambiar contraseña'),
              trailing: const Icon(Icons.chevron_right_rounded),
              enabled: !busy,
              onTap: () => _changePassword(context, ref),
            ),
            const SectionHeader('Privacidad'),
            switch (privacy) {
              AsyncData(:final value) => SwitchListTile(
                secondary: const Icon(Icons.visibility_outlined),
                title: const Text('Última conexión y en línea'),
                subtitle: Text(
                  value.lastSeen == LastSeenVisibility.everyone
                      ? 'Visible para todos'
                      : 'Nadie la ve (tú tampoco verás la de otros)',
                ),
                value: value.lastSeen == LastSeenVisibility.everyone,
                onChanged: (v) => _togglePrivacy(context, ref, value, v),
              ),
              AsyncError() => const ListTile(
                leading: Icon(
                  Icons.error_outline_rounded,
                  color: AppColors.danger,
                ),
                title: Text('No se pudieron cargar los ajustes de privacidad'),
              ),
              _ => const ListTile(
                leading: Icon(Icons.visibility_outlined),
                title: Text('Última conexión y en línea'),
                trailing: SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            },
            _CrashReportsTile(),
            const SectionHeader('Notificaciones'),
            ..._notificationTiles(context, ref),
            const SectionHeader('Inteligencia artificial'),
            ListTile(
              leading: const Icon(Icons.auto_awesome_outlined),
              title: const Text('Asistente IA'),
              subtitle: Text(
                (ref.watch(aiSettingsProvider).value?.enabled ?? false)
                    ? 'Activado'
                    : 'Desactivado',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push(AppRoutes.aiSettings),
            ),
            const SectionHeader('Información'),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Licencias de código abierto'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => showLicensePage(
                context: context,
                applicationName: AppStrings.appName,
                applicationIcon: const Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: ZyncMark(size: 48),
                ),
              ),
            ),
            const ListTile(
              leading: Icon(Icons.shield_outlined),
              title: Text('Cifrado'),
              subtitle: Text(
                'Tus mensajes viajan cifrados (TLS) y se guardan cifrados en '
                'los servidores, pero aún no tienen cifrado de extremo a extremo.',
              ),
              isThreeLine: true,
            ),
            const SectionHeader('Sesión'),
            ListTile(
              leading: const Icon(Icons.logout_rounded),
              title: const Text('Cerrar sesión'),
              enabled: !busy,
              onTap: () => _signOut(context, ref),
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_forever_outlined,
                color: AppColors.danger,
              ),
              title: const Text(
                'Eliminar cuenta',
                style: TextStyle(color: AppColors.danger),
              ),
              subtitle: const Text(
                'Borra tu perfil, tus datos y tus archivos.',
              ),
              enabled: !busy,
              onTap: () => showDeleteAccountDialog(context),
            ),
            const SizedBox(height: AppSpacing.xxl),
          ],
        ),
      ),
    );
  }

  List<Widget> _notificationTiles(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(notificationSettingsProvider);
    final permission = ref.watch(pushControllerProvider)?.permissionGranted;
    return switch (settings) {
      AsyncData(:final value) => [
        if (permission == false)
          const ListTile(
            leading: Icon(
              Icons.notifications_off_outlined,
              color: AppColors.danger,
            ),
            title: Text('Notificaciones desactivadas en el sistema'),
            subtitle: Text(
              'Actívalas en los ajustes del teléfono para recibir avisos.',
            ),
          ),
        SwitchListTile(
          secondary: const Icon(Icons.chat_bubble_outline_rounded),
          title: const Text('Mensajes'),
          subtitle: const Text('Chats individuales'),
          value: value.messages,
          onChanged: (v) =>
              _saveNotifications(context, ref, value.copyWith(messages: v)),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.groups_outlined),
          title: const Text('Grupos y canales'),
          value: value.groups,
          onChanged: (v) =>
              _saveNotifications(context, ref, value.copyWith(groups: v)),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.favorite_outline_rounded),
          title: const Text('Actividad'),
          subtitle: const Text('Reacciones, respuestas y contactos nuevos'),
          value: value.activity,
          onChanged: (v) =>
              _saveNotifications(context, ref, value.copyWith(activity: v)),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.short_text_rounded),
          title: const Text('Mostrar vista previa'),
          subtitle: Text(
            value.preview
                ? 'Se ve el texto del mensaje'
                : 'Solo "Nuevo mensaje"',
          ),
          value: value.preview,
          onChanged: (v) =>
              _saveNotifications(context, ref, value.copyWith(preview: v)),
        ),
      ],
      AsyncError() => const [
        ListTile(
          leading: Icon(Icons.error_outline_rounded, color: AppColors.danger),
          title: Text('No se pudieron cargar las notificaciones'),
        ),
      ],
      _ => const [
        ListTile(
          leading: Icon(Icons.notifications_outlined),
          title: Text('Notificaciones'),
          trailing: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ],
    };
  }
}

/// Informes de fallos (Crashlytics), activados por defecto.
class _CrashReportsTile extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(crashReportsProvider).value;
    return SwitchListTile(
      secondary: const Icon(Icons.bug_report_outlined),
      title: const Text('Enviar informes de fallos'),
      subtitle: const Text(
        'Dispositivo, versión y dónde falló la app. Nunca tus mensajes.',
      ),
      value: enabled ?? true,
      onChanged: enabled == null
          ? null
          : (v) => ref.read(crashReportsProvider.notifier).set(v),
    );
  }
}
