import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../data/realtime_presence_repository.dart';
import '../domain/presence_repository.dart';
import '../domain/user_presence.dart';

final presenceRepositoryProvider = Provider<PresenceRepository>(
  (ref) => RealtimePresenceRepository(
    ref.watch(realtimeDatabaseProvider),
    ref.watch(firestoreProvider),
  ),
);

final presenceProvider = StreamProvider.family<UserPresence, String>(
  (ref, uid) => ref.watch(presenceRepositoryProvider).watchPresence(uid),
);
