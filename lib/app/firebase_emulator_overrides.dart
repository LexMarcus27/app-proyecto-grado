import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/firebase_emulator/emulator_auth.dart';
import '../data/firebase_emulator/emulator_client.dart';
import '../data/firebase_emulator/emulator_journey_repository.dart';
import 'di.dart';
import 'session_controller.dart';

final _emulatorClientProvider = Provider<EmulatorClient>((ref) {
  final client = EmulatorClient();
  ref.onDispose(client.close);
  return client;
});

final _emulatorAuthProvider = Provider<EmulatorAuth>((ref) {
  final auth = EmulatorAuth(
    ref.watch(_emulatorClientProvider),
    onInvalidated: (uid) {
      if (ref.mounted && ref.read(sessionControllerProvider)?.userId == uid) {
        ref.read(sessionControllerProvider.notifier).clear();
      }
    },
  );
  ref.onDispose(auth.dispose);
  return auth;
});

/// The regular demo and release builds never initialize any Firebase client.
/// With neither flag set, participant activation remains unavailable.
final firebaseEmulatorOverrides = [
  if (kDebugMode &&
      !demoBuild &&
      const bool.fromEnvironment('CONTIGO_FIREBASE_EMULATOR')) ...[
    authServiceProvider.overrideWith((ref) => ref.watch(_emulatorAuthProvider)),
    journeyRepositoryProvider.overrideWith((ref) {
      final account = ref.watch(participantAccountProvider);
      final local = ref.watch(localJourneyRepositoryProvider);
      if (account == null) return local;
      final repository = EmulatorJourneyRepository(
        local,
        ref.watch(_emulatorClientProvider),
        ref.watch(_emulatorAuthProvider),
        uid: account.uid,
        role: account.role,
      );
      ref.onDispose(repository.dispose);
      return repository;
    }),
  ],
];
