import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../auth/application/session.dart';
import '../data/firestore_settings_repository.dart';
import '../../notifications/domain/notification_settings.dart';
import '../domain/privacy_settings.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => FirestoreSettingsRepository(ref.watch(firestoreProvider)),
);

final privacySettingsProvider = StreamProvider<PrivacySettings>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watchPrivacy(ref.watch(currentUidProvider)),
);

final notificationSettingsProvider = StreamProvider<NotificationSettings>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watchNotifications(ref.watch(currentUidProvider)),
);
