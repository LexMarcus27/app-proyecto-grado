import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/auth/simulated_auth_service.dart';
import '../data/caring_messages/in_memory_caring_message_repository.dart';
import '../data/contacts/simulated_contacts_service.dart';
import '../data/ema/in_memory_ema_draft_store.dart';
import '../data/safety_plan/in_memory_safety_plan_store.dart';
import '../data/ema/local_ema_reference_store.dart';
import '../data/journey/local_journey_repository.dart';
import '../domain/auth/auth_service.dart';
import '../domain/safety_plan/safety_plan_draft.dart';
import '../domain/auth/session.dart';
import '../domain/auth/user_role.dart';
import '../domain/journey/journey.dart';
import 'session_controller.dart';
import '../domain/repositories/repositories.dart';

/// Inyección de dependencias de la app (composición en `lib/app`).
///
/// Cada interfaz del dominio se expone mediante un provider declarado con
/// `throw UnimplementedError('override en ProviderScope')`. La implementación
/// activa (simulada/local ahora, Firebase después) se inyecta mediante un
/// `override` en el `ProviderScope` de la composición de la app, sin tocar las
/// pantallas (ver design.md).
///
/// ```dart
/// ProviderScope(
///   overrides: [
///     caringMessageRepositoryProvider.overrideWithValue(
///       SimulatedCaringMessageRepository(),
///     ),
///   ],
///   child: const ContigoApp(),
/// );
/// ```

const String _overrideMessage = 'override en ProviderScope';

/// Las compilaciones para participantes son el valor por defecto.
const bool demoBuild = bool.fromEnvironment('CONTIGO_DEMO');
final demoModeProvider = Provider<bool>((ref) => demoBuild);

typedef ParticipantAccount = ({String uid, UserRole role});

/// Clave reactiva de vida de los datos y de la navegación. La demo conserva
/// su recorrido ficticio compartido entre roles.
final participantAccountProvider = Provider<ParticipantAccount?>((ref) {
  if (ref.watch(demoModeProvider)) return null;
  final session = ref.watch(sessionControllerProvider);
  final role = session?.role;
  if (session == null || role == null || session.userId.trim().isEmpty) {
    return null;
  }
  return (uid: session.userId, role: role);
});

final currentCaregiverIdProvider = Provider<String?>((ref) {
  final session = ref.watch(sessionControllerProvider);
  if (ref.watch(demoModeProvider)) {
    if (session == null) return DemoCaregiver.id;
    if (session.role != UserRole.cuidador) return null;
    return session.userId == 'demo-cuidador'
        ? DemoCaregiver.id
        : session.userId;
  }
  final account = ref.watch(participantAccountProvider);
  return account?.role == UserRole.cuidador ? account?.uid : null;
});

final currentDisplayNameProvider = Provider<String?>((ref) {
  final session = ref.watch(sessionControllerProvider);
  final name = session?.displayName?.trim();
  if (name != null && name.isNotEmpty) return name;
  if (!ref.watch(demoModeProvider)) return null;
  return session?.role == UserRole.cuidador ? DemoCaregiver.name : demoPcsName;
});

final signOutProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    final auth = ref.read(authServiceProvider);
    ref.read(sessionControllerProvider.notifier).clear();
    try {
      await auth.signOut();
    } catch (_) {
      // El estado y la navegación locales ya se cerraron.
    }
  };
});

String _accountStorageKey(String base, ParticipantAccount account) =>
    '$base.participant.${account.role.name}.${base64Url.encode(utf8.encode(account.uid))}';

class _UnavailableContactsService implements ContactsService {
  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<List<SafetyPlanContact>> importContacts() async => const [];
}

class _UnavailableAuthService implements AuthService {
  @override
  Future<Session> activate(String code) async =>
      throw const ActivationException(
        'La activación para participantes aún no está disponible.',
      );

  @override
  Future<void> signOut() async {}
}

/// Instancia de `SharedPreferences` para las implementaciones locales.
///
/// Se declara lanzando por defecto y se sobreescribe en el `ProviderScope` de
/// la composición de la app con la instancia resuelta de forma asíncrona en
/// `main()` (ver `lib/main.dart`). Al promover a Capa_Firebase se retira este
/// override junto con las implementaciones locales que lo consumen.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError(_overrideMessage),
);

/// Solo la demo activa la implementación simulada. Para participantes se
/// inyecta el servicio autorizado y, si falta, la activación falla.
final authServiceProvider = Provider<AuthService>(
  (ref) => ref.watch(demoModeProvider)
      ? SimulatedAuthService()
      : _UnavailableAuthService(),
);

/// Lectura/escritura del `JourneyState` (mapa de red, asociaciones).
///
/// Por defecto construye la implementación local
/// ([LocalJourneyRepository]) sobre [sharedPreferencesProvider]. La etapa
/// Firebase sustituye solo este provider con un override, sin tocar pantallas.
final journeyRepositoryProvider = Provider<JourneyRepository>(
  (ref) => ref.watch(localJourneyRepositoryProvider),
);

final localJourneyRepositoryProvider = Provider<JourneyRepository>((ref) {
  final demo = ref.watch(demoModeProvider);
  final account = ref.watch(participantAccountProvider);
  final repository = LocalJourneyRepository(
    ref.watch(sharedPreferencesProvider),
    storageKey: demo
        ? LocalJourneyRepository.defaultStorageKey
        : account == null
        ? null
        : _accountStorageKey(LocalJourneyRepository.defaultStorageKey, account),
    initial: demo ? null : emptyJourney.copyWith(pcsId: '', clearPcsName: true),
    pcsOwner: account?.role == UserRole.pcs ? account?.uid : null,
  );
  ref.onDispose(repository.dispose);
  return repository;
});

/// Lectura/escritura de la `Referencia_EMA` (solo identificadores).
///
/// Por defecto construye la implementación local ([LocalEmaReferenceStore])
/// sobre [sharedPreferencesProvider], que persiste únicamente los cuatro IDs.
/// La etapa Firebase sustituye solo este provider con un override.
final emaReferenceStoreProvider = Provider<EmaReferenceStore>((ref) {
  final demo = ref.watch(demoModeProvider);
  final account = ref.watch(participantAccountProvider);
  final pcsId = account?.role == UserRole.pcs ? account?.uid : null;
  return LocalEmaReferenceStore(
    ref.watch(sharedPreferencesProvider),
    storageKey: demo
        ? LocalEmaReferenceStore.defaultStorageKey
        : pcsId == null
        ? null
        : _accountStorageKey(
            LocalEmaReferenceStore.defaultStorageKey,
            account!,
          ),
    pcsId: demo ? currentPcsId : (pcsId ?? ''),
  );
});

/// Borrador EMA diario (sesión).
///
/// Implementación en memoria ([InMemoryEmaDraftStore]): el borrador y su avance
/// viven solo en la sesión; las respuestas clínicas no se persisten en disco.
final emaDraftStoreProvider = Provider<EmaDraftStore>((ref) {
  ref.watch(participantAccountProvider);
  return InMemoryEmaDraftStore();
});

/// Borrador del plan de seguridad (sesión).
///
/// Por defecto construye la implementación en memoria
/// ([InMemorySafetyPlanStore]): el borrador no se persiste y cada escenario
/// demo mantiene el suyo de forma aislada (Requirement 7.1, 7.3, 7.5).
final safetyPlanStoreProvider = Provider<SafetyPlanStore>((ref) {
  ref.watch(participantAccountProvider);
  return InMemorySafetyPlanStore();
});

/// Registro/bandeja de mensajes de cuidado.
///
/// Por defecto construye la implementación en memoria
/// ([InMemoryCaringMessageRepository]): los mensajes simulados viven solo en la
/// sesión. La etapa Firebase sustituye solo este provider con un override.
final caringMessageRepositoryProvider = Provider<CaringMessageRepository>((
  ref,
) {
  ref.watch(participantAccountProvider);
  final repository = InMemoryCaringMessageRepository();
  ref.onDispose(repository.dispose);
  return repository;
});

/// Envío de mensajes/invitaciones (simulado).
final messageSenderProvider = Provider<MessageSender>(
  (ref) => throw UnimplementedError(_overrideMessage),
);

/// Generación/entrega de notificaciones (simulado/local).
final notificationServiceProvider = Provider<NotificationService>(
  (ref) => throw UnimplementedError(_overrideMessage),
);

/// Importación de contactos del SO (simulado).
///
/// Por defecto construye la implementación simulada
/// ([SimulatedContactsService]): permisos fingidos y contacto ficticio, sin
/// acceder a contactos reales (Requirement 7.4).
final contactsServiceProvider = Provider<ContactsService>(
  (ref) => ref.watch(demoModeProvider)
      ? SimulatedContactsService()
      : _UnavailableContactsService(),
);
