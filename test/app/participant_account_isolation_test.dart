import 'package:contigo/app/app.dart';
import 'package:contigo/app/di.dart';
import 'package:contigo/app/router.dart';
import 'package:contigo/app/session_controller.dart';
import 'package:contigo/data/journey/demo_seeder.dart';
import 'package:contigo/domain/auth/auth_service.dart';
import 'package:contigo/domain/auth/session.dart';
import 'package:contigo/domain/auth/user_role.dart';
import 'package:contigo/domain/caring_messages/caring_messages.dart';
import 'package:contigo/domain/ema/ema.dart';
import 'package:contigo/domain/journey/journey.dart';
import 'package:contigo/presentation/caring_messages/caring_messages_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

const pcsA = Session(
  userId: 'pcs-A',
  role: UserRole.pcs,
  displayName: 'Alicia',
);
const pcsB = Session(userId: 'pcs-B', role: UserRole.pcs, displayName: 'Bea');
const careA = Session(
  userId: 'care-A',
  role: UserRole.cuidador,
  displayName: 'Celia',
);
const careB = Session(
  userId: 'care-B',
  role: UserRole.cuidador,
  displayName: 'Diana',
);

Future<ProviderContainer> container({
  bool demo = false,
  AuthService? auth,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(
    overrides: [
      demoModeProvider.overrideWithValue(demo),
      sharedPreferencesProvider.overrideWithValue(prefs),
      if (auth != null) authServiceProvider.overrideWithValue(auth),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

JourneyState journey(Session pcs, Session caregiver) => emptyJourney.copyWith(
  pcsId: pcs.userId,
  pcsName: pcs.displayName,
  people: [
    demoPeople.first.copyWith(
      id: 'person',
      name: caregiver.displayName,
      caregiverId: caregiver.userId,
      invitationStatus: InvitationStatus.accepted,
    ),
  ],
  associations: [
    CareAssociation(
      id: 'association',
      pcsId: pcs.userId,
      caregiverId: caregiver.userId,
      personId: 'person',
      active: true,
    ),
  ],
);

Future<void> mount(WidgetTester t, ProviderContainer c) async {
  t.view.physicalSize = const Size(750, 1500);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    UncontrolledProviderScope(container: c, child: const ContigoApp()),
  );
  await t.pumpAndSettle();
}

void setSession(ProviderContainer c, Session session) =>
    c.read(sessionControllerProvider.notifier).setSession(session);
String path(ProviderContainer c) => c.read(routerProvider).state.uri.path;

class _OfflineAuth implements AuthService {
  @override
  Future<Session> activate(String code) async => throw StateError('Offline');
  @override
  Future<void> signOut() async {}
}

void main() {
  test('Todas las rutas registradas declaran quién puede abrirlas', () async {
    final c = await container(demo: true);
    final registered = c.read(routerProvider).configuration.routes;
    final routes = registered.whereType<GoRoute>();
    expect(routes.length, registered.length);
    for (final route in routes) {
      final access = declaredRouteAccess(route);
      expect(access, isNotNull, reason: route.path);
      for (final session in <Session?>[null, pcsA, careA]) {
        final allowed =
            access == RouteAccess.demo ||
            (session == null && access == RouteAccess.public) ||
            (session != null && access == RouteAccess.bothRoles) ||
            (session == pcsA && access == RouteAccess.pcs) ||
            (session == careA && access == RouteAccess.caregiver);
        final fallback = session == null
            ? AppPath.activation
            : homePathForRole(session.role!);
        expect(
          guardForTest(session, route.path, demoMode: true),
          allowed ? null : fallback,
          reason: route.path,
        );
      }
    }
    expect(guardForTest(pcsA, '/sin-clasificar'), AppPath.pcsHome);
    expect(guardForTest(null, '/sin-clasificar'), AppPath.activation);
  });

  testWidgets(
    'Rutas directas sin sesión y con rol incorrecto en participantes',
    (t) async {
      final c = await container();
      await mount(t, c);
      for (final route in [
        AppPath.demoControls,
        AppPath.componentGallery,
        AppPath.networkMap,
      ]) {
        c.read(routerProvider).go('$route?directo=1');
        await t.pumpAndSettle();
        expect(path(c), AppPath.activation, reason: route);
      }
      final routes = c
          .read(routerProvider)
          .configuration
          .routes
          .whereType<GoRoute>()
          .map((r) => r.path);
      expect(routes, isNot(contains(AppPath.demoControls)));
      expect(routes, isNot(contains(AppPath.componentGallery)));
      setSession(c, careA);
      await t.pumpAndSettle();
      for (final route in [
        AppPath.networkMap,
        AppPath.ema,
        AppPath.demoControls,
        AppPath.componentGallery,
      ]) {
        c.read(routerProvider).go(route);
        await t.pumpAndSettle();
        expect(path(c), AppPath.caregiverHome, reason: route);
      }
      expect(find.text('Herramientas de demostración'), findsNothing);
    },
  );

  for (final error in [false, true]) {
    testWidgets(
      'Activación sin respaldo simulado (falla el servicio: $error)',
      (t) async {
        final c = await container(auth: error ? _OfflineAuth() : null);
        await mount(t, c);
        await t.enterText(find.byType(EditableText), 'C12345');
        await t.ensureVisible(find.text('Continuar'));
        await t.tap(find.text('Continuar'));
        await t.pumpAndSettle();
        expect(c.read(sessionControllerProvider), isNull);
        expect(path(c), AppPath.activation);
        expect(find.text('Herramientas de demostración'), findsNothing);
      },
    );
  }

  test(
    'Participantes no puede sobrescribir el mapa con un escenario demo',
    () async {
      final c = await container();
      setSession(c, pcsA);
      final repo = c.read(journeyRepositoryProvider);
      final own = journey(pcsA, careA);
      await repo.save(own);
      await c
          .read(demoScenarioControllerProvider.notifier)
          .select(DemoScenario.freshPcsOnboarding);
      expect(await repo.loadJourney(), own);
      expect(
        await c.read(contactsServiceProvider).requestPermission(),
        isFalse,
      );
      expect(await c.read(contactsServiceProvider).importContacts(), isEmpty);
    },
  );

  testWidgets('Demo explícita conserva el cambio de rol', (t) async {
    final c = await container(demo: true);
    await mount(t, c);
    c.read(routerProvider).go(AppPath.demoControls);
    await t.pumpAndSettle();
    final enter = find.textContaining('Entrar como Cuidador');
    await t.ensureVisible(enter);
    await t.tap(enter);
    await t.pumpAndSettle();
    expect(c.read(sessionControllerProvider)?.role, UserRole.cuidador);
    expect(c.read(sessionControllerProvider)?.userId, DemoCaregiver.id);
    expect(path(c), AppPath.demoControls);
    c.read(routerProvider).go(AppPath.activation);
    await t.pumpAndSettle();
    expect(path(c), AppPath.caregiverHome);
  });

  testWidgets(
    'Dos PCS aíslan mapa, referencia, EMA y bandeja en el mismo proceso',
    (t) async {
      final c = await container();
      setSession(c, pcsA);
      final own = journey(pcsA, careA);
      final repoA = c.read(journeyRepositoryProvider);
      await repoA.save(own);
      final reference = emaReferenceForPerson(own, 'person')!;
      await c.read(emaReferenceStoreProvider).saveReference(reference);
      await c
          .read(emaDraftStoreProvider)
          .saveDraft(setEmaAnswer(createEmaDraft(reference), 0, false));
      await c
          .read(caringMessageRepositoryProvider)
          .addMessage(
            createSimulatedCaringMessage(
              own,
              careA.userId,
              'Solo Alicia',
              'm-a',
            )!,
          );
      await mount(t, c);
      expect(find.textContaining('Alicia'), findsOneWidget);
      c.read(routerProvider).push(AppPath.caringInbox);
      await t.pumpAndSettle();
      expect(find.text('Solo Alicia'), findsOneWidget);

      var oldStreamClosed = false;
      final oldStream = repoA.watchJourney().listen(
        (_) {},
        onDone: () => oldStreamClosed = true,
      );
      addTearDown(oldStream.cancel);
      await t.pump();

      setSession(c, pcsB);
      await t.pumpAndSettle();
      expect(path(c), AppPath.pcsHome);
      expect(find.textContaining('Bea'), findsOneWidget);
      expect(find.text('Solo Alicia'), findsNothing);
      expect(oldStreamClosed, isTrue);
      final repoB = c.read(journeyRepositoryProvider);
      expect(repoB, isNot(same(repoA)));
      expect((await repoB.loadJourney()).people, isEmpty);
      await repoB.save(journey(pcsB, careB));
      await c.read(emaReferenceStoreProvider).saveReference(reference);
      expect(await c.read(emaReferenceStoreProvider).loadReference(), isNull);
      expect(await c.read(emaDraftStoreProvider).loadTodayDraft(), isNull);
      expect(
        await c.read(caringMessageRepositoryProvider).loadMessages(),
        isEmpty,
      );
      expect(
        canStrengthenRelationship(own, 'person', pcsId: pcsB.userId),
        isFalse,
      );

      setSession(c, pcsA);
      await t.pumpAndSettle();
      expect(await c.read(journeyRepositoryProvider).loadJourney(), own);
      expect(
        await c.read(emaReferenceStoreProvider).loadReference(),
        reference,
      );
      expect(await c.read(emaDraftStoreProvider).loadTodayDraft(), isNull);
      await c.read(signOutProvider)();
      await t.pumpAndSettle();
      expect(path(c), AppPath.activation);
      expect(
        (await c.read(journeyRepositoryProvider).loadJourney()).people,
        isEmpty,
      );
    },
  );

  testWidgets('Dos cuidadores aíslan contexto, nombre y borrador por vínculo', (
    t,
  ) async {
    final c = await container();
    setSession(c, careA);
    final a = journey(pcsA, careA);
    await c.read(journeyRepositoryProvider).save(a);
    await mount(t, c);
    c.read(routerProvider).push(AppPath.caringCompose);
    await t.pumpAndSettle();
    expect(c.read(currentCaringContextProvider)?.pcsId, pcsA.userId);
    final record = createSimulatedCaringMessage(
      a,
      careA.userId,
      'Borrador A',
      'a',
    );
    expect(record?.caregiverName, careA.displayName);
    expect(record?.pcsName, pcsA.displayName);
    c.read(caringDraftControllerProvider.notifier).setText('Borrador A');
    expect(c.read(currentCaringDraftProvider)?.text, 'Borrador A');

    setSession(c, careB);
    await t.pumpAndSettle();
    expect(c.read(currentCaringContextProvider), isNull);
    expect(find.textContaining('Diana'), findsOneWidget);
    final repoB = c.read(journeyRepositoryProvider);
    await repoB.save(a);
    await t.pumpAndSettle();
    expect(c.read(currentCaringContextProvider), isNull);
    await repoB.save(journey(pcsB, careB));
    await t.pumpAndSettle();
    final context = c.read(currentCaringContextProvider);
    expect(context?.caregiverId, careB.userId);
    expect(context?.pcsId, pcsB.userId);
    expect(c.read(currentCaringDraftProvider)?.text, '');
    expect(c.read(caringDraftControllerProvider), isEmpty);
  });
}
