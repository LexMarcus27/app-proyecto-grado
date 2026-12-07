import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:contigo/app/di.dart';
import 'package:contigo/app/firebase_emulator_overrides.dart';
import 'package:contigo/app/session_controller.dart';
import 'package:contigo/data/firebase_emulator/emulator_auth.dart';
import 'package:contigo/data/firebase_emulator/emulator_client.dart';
import 'package:contigo/data/firebase_emulator/emulator_journey_repository.dart';
import 'package:contigo/domain/auth/auth_service.dart';
import 'package:contigo/domain/auth/user_role.dart';
import 'package:contigo/domain/journey/journey.dart';
import 'package:contigo/domain/repositories/repositories.dart';
import 'package:contigo/presentation/caregiver/caregiver_home_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test/test.dart';

const _password = 'Solo-Emulador-2026';

class _PrivateMap implements JourneyRepository {
  _PrivateMap(this.value);
  JourneyState value;

  @override
  JourneyState get currentOrNull => value;

  @override
  Future<JourneyState> loadJourney() async => value;

  @override
  Future<void> save(JourneyState journey) async {
    value = journey;
  }

  @override
  Stream<JourneyState> watchJourney() => Stream.value(value);

  @override
  Future<void> updateAssociations(List<CareAssociation> associations) =>
      throw UnsupportedError('Ficha local de prueba');

  @override
  Future<void> updateInvitationStatus(
    String personId,
    InvitationStatus status,
  ) => throw UnsupportedError('Ficha local de prueba');

  @override
  Future<void> resetDemo() => throw UnsupportedError('Ficha local de prueba');
}

Future<void> _setFixtureActive(
  String collection,
  String id,
  bool active,
) async {
  final http = HttpClient()..findProxy = (_) => 'DIRECT';
  try {
    final request = await http.patchUrl(
      Uri.http(
        '127.0.0.1:8080',
        '/v1/projects/$emulatorProjectId/databases/(default)/documents/$collection/$id',
        {'updateMask.fieldPaths': 'active'},
      ),
    );
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer owner');
    request.write(
      jsonEncode({
        'fields': {
          'active': {'booleanValue': active},
        },
      }),
    );
    final response = await request.close();
    await response.drain<void>();
    expect(response.statusCode, 200);
  } finally {
    http.close(force: true);
  }
}

void main() {
  group(
    'Flutter/Dart con Auth y Firestore reales del emulador',
    () {
      late EmulatorClient client;
      late EmulatorAuth auth;
      late List<String> invalidated;

      setUp(() {
        client = EmulatorClient();
        invalidated = [];
        auth = EmulatorAuth(client, onInvalidated: invalidated.add);
      });

      tearDown(() {
        auth.dispose();
        client.close();
      });

      EmulatorJourneyRepository repository(
        String uid,
        UserRole role,
        _PrivateMap local,
      ) {
        final repository = EmulatorJourneyRepository(
          local,
          client,
          auth,
          uid: uid,
          role: role,
          refreshInterval: const Duration(milliseconds: 100),
        );
        addTearDown(repository.dispose);
        return repository;
      }

      test(
        'UID, perfil, roles y consultas reales con cuatro cuentas ficticias',
        () async {
          final accounts = {
            'pcs-a@example.test': (UserRole.pcs, 'active-a'),
            'pcs-b@example.test': (UserRole.pcs, 'active-b'),
            'cuidador-a@example.test': (UserRole.cuidador, 'active-a'),
            'cuidador-b@example.test': (UserRole.cuidador, 'active-b'),
          };
          final uids = <String>{};
          for (final entry in accounts.entries) {
            final (role, associationId) = entry.value;
            final session = await auth.signIn(entry.key, _password);
            expect(session.role, role);
            expect(session.displayName, contains('fictici'));
            expect(session.userId, isNot(entry.key));
            expect(uids.add(session.userId), isTrue);
            final repo = repository(
              session.userId,
              role,
              _PrivateMap(
                emptyJourney.copyWith(
                  pcsId: session.userId,
                  clearPcsName: true,
                ),
              ),
            );
            final journey = await repo.loadJourney();
            expect(journey.associations.map((link) => link.id), [
              associationId,
            ]);
            expect(journey.people, hasLength(1));
            if (role == UserRole.cuidador) {
              expect(caregiverContext(journey, session.userId), isNotNull);
            }
            expect(
              auth.identityFor(
                session.userId,
                role == UserRole.pcs ? UserRole.cuidador : UserRole.pcs,
              ),
              isNull,
            );
            await auth.signOut();
            expect(repo.currentOrNull, isNull);
            expect((await repo.loadJourney()).people, isEmpty);
          }
        },
      );

      test('revocación con una suscripción abierta retira la proyección y la autorización', () async {
        final session = await auth.signIn('cuidador-a@example.test', _password);
        final repo = repository(
          session.userId,
          session.role!,
          _PrivateMap(emptyJourney),
        );
        expect((await repo.loadJourney()).associations.single.id, 'active-a');
        addTearDown(() => _setFixtureActive('associations', 'active-a', true));
        final detached = repo.watchJourney().firstWhere(
          (value) => value.associations.isEmpty,
        );
        await _setFixtureActive('associations', 'active-a', false);
        final after = await detached.timeout(const Duration(seconds: 10));
        expect(after.people, isEmpty);
        expect(caregiverContext(after, session.userId), isNull);
        expect((await repo.loadJourney()).associations, isEmpty);
      });

      test(
        'desactivar el perfil retira la sesión de la app y sus datos',
        () async {
          final session = await auth.signIn(
            'cuidador-b@example.test',
            _password,
          );
          final repo = repository(
            session.userId,
            session.role!,
            _PrivateMap(emptyJourney),
          );
          expect((await repo.loadJourney()).people, isNotEmpty);
          addTearDown(
            () => _setFixtureActive('profiles', session.userId, true),
          );
          await _setFixtureActive('profiles', session.userId, false);
          expect((await repo.loadJourney()).people, isEmpty);
          expect(invalidated, [session.userId]);
          expect(auth.identityFor(session.userId, session.role!), isNull);
        },
      );

      test('Riverpod retira el contexto del cuidador y separa un nuevo inicio de sesión', () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            ...firebaseEmulatorOverrides,
          ],
        );
        addTearDown(container.dispose);
        final auth =
            container.read(authServiceProvider) as EmulatorPasswordAuth;
        final sessionController = container.read(
          sessionControllerProvider.notifier,
        );
        final first = await auth.signIn('cuidador-a@example.test', _password);
        sessionController.setSession(first);
        final attached = Completer<void>();
        final detached = Completer<void>();
        final otherAccount = Completer<void>();
        final subscription = container.listen(caregiverContextProvider, (
          _,
          next,
        ) {
          final context = next.asData?.value;
          if (context?.associationId == 'active-a' && !attached.isCompleted) {
            attached.complete();
          } else if (next.hasValue &&
              context == null &&
              attached.isCompleted &&
              !detached.isCompleted) {
            detached.complete();
          } else if (context?.associationId == 'active-b' &&
              !otherAccount.isCompleted) {
            otherAccount.complete();
          }
        }, fireImmediately: true);
        addTearDown(subscription.close);
        await attached.future.timeout(const Duration(seconds: 10));

        addTearDown(() => _setFixtureActive('associations', 'active-a', true));
        await _setFixtureActive('associations', 'active-a', false);
        await detached.future.timeout(const Duration(seconds: 10));
        expect(container.read(sessionControllerProvider), first);
        expect(subscription.read().asData?.value, isNull);

        await container.read(signOutProvider)();
        expect(container.read(sessionControllerProvider), isNull);
        expect(
          (await container.read(journeyRepositoryProvider).loadJourney())
              .people,
          isEmpty,
        );
        final next = await auth.signIn('cuidador-b@example.test', _password);
        sessionController.setSession(next);
        await otherAccount.future.timeout(const Duration(seconds: 10));
        expect(
          subscription.read().asData?.value?.caregiverId,
          next.userId,
        );
        expect(prefs.getKeys(), isEmpty);
      });

      test(
        'sin red retira la proyección y conserva únicamente el mapa local',
        () async {
          final session = await auth.signIn('pcs-a@example.test', _password);
          final private = _PrivateMap(
            emptyJourney.copyWith(
              pcsId: session.userId,
              clearPcsName: true,
              people: [
                demoPeople.first.copyWith(
                  id: 'persona-local',
                  name: 'Nombre local ficticio',
                ),
              ],
            ),
          );
          final repo = repository(session.userId, session.role!, private);
          final hybrid = await repo.loadJourney();
          expect(hybrid.people, hasLength(2));
          await repo.save(hybrid.copyWith(mapStarted: true));
          expect(private.value.people.map((person) => person.id), [
            'persona-local',
          ]);
          expect(private.value.associations, isEmpty);
          client.close();
          final withoutTransport = await repo.loadJourney();
          expect(withoutTransport.people.map((person) => person.id), [
            'persona-local',
          ]);
          expect(withoutTransport.associations, isEmpty);
          await auth.signOut();
          expect((await repo.loadJourney()).people, isEmpty);
        },
      );
    },
    skip: Platform.environment['CONTIGO_TEST_EMULATOR'] != '1'
        ? 'Requiere los emuladores locales y cuentas ficticias sembradas'
        : false,
  );
}
