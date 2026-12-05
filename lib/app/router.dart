import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../domain/auth/session.dart';
import '../domain/auth/user_role.dart';
import '../presentation/ema/ema_flow_screen.dart';
import '../presentation/ema/ema_reference_selection_screen.dart';
import '../presentation/ema/ema_stale_reference_screen.dart';
import '../presentation/demo/demo_scenario_controls_screen.dart';
import '../presentation/caregiver/caregiver_home_screen.dart';
import '../presentation/caregiver_journeys/caregiver_journey_screens.dart';
import '../presentation/caring_messages/caring_compose_screen.dart';
import '../presentation/caring_messages/caring_inbox_screen.dart';
import '../presentation/caregiver/caregiver_views.dart';
import '../presentation/connection/connection_hub_screen.dart';
import '../presentation/connection/connection_person_screen.dart';
import '../presentation/connection/connection_selection.dart';
import '../presentation/help/help_hub_screen.dart';
import '../presentation/connection/pcs_connection_questions_screen.dart';
import '../presentation/crisis/breathing_screen.dart';
import '../presentation/crisis/crisis_mode_screen.dart';
import '../presentation/notifications/notifications_screen.dart';
import '../presentation/network/network_builder_screen.dart';
import '../presentation/network/network_map_screen.dart';
import '../presentation/pcs_home/pcs_home_screen.dart';
import '../presentation/relation_evaluation/relation_evaluation_screen.dart';
import '../presentation/onboarding/pcs_onboarding_screen.dart';
import '../presentation/safety_plan/safety_plan_editor_screen.dart';
import '../presentation/safety_plan/safety_plan_story_screen.dart';
import '../presentation/shell/activation_screen.dart';
import '../presentation/shell/component_gallery_screen.dart';
import '../presentation/shell/unsupported_role_screen.dart';
import 'di.dart';
import 'session_controller.dart';

/// Nombres de ruta de la app (rutas nombradas por pantalla).
///
/// No existe ninguna ruta para el panel del investigador/administrador: queda
/// excluido de la app móvil (Requirement 1.4).
abstract final class AppRoute {
  static const activation = 'activation';

  // Pantalla de desarrollo para revisar los componentes de la Etapa 1.
  static const componentGallery = 'ver-componentes';

  // Pantalla de desarrollo para alternar entre los escenarios demo (tarea 2.10).
  static const demoControls = 'demo-controls';
  static const unsupportedRole = 'unsupported-role';

  // Inicio por rol.
  static const pcsHome = 'pcs-home';
  static const caregiverHome = 'caregiver-home';

  // Entrada mínima a "Tu mapa de red" para confirmar la Referencia_EMA (PCS).
  static const networkMap = 'network-map';

  // Flujo EMA de extremo a extremo (registro diario) (PCS).
  static const ema = 'ema';

  // Selección de la Referencia_EMA antes del primer registro (PCS).
  static const emaReference = 'ema-reference';

  // Revisión de una Referencia_EMA obsoleta (PCS).
  static const emaStaleReference = 'ema-stale-reference';

  // Relato del plan de seguridad (PCS).
  static const safetyPlanStory = 'safety-plan-story';

  // Editor del plan de seguridad (PCS).
  static const safetyPlanEditor = 'safety-plan-editor';

  // Bienvenida del onboarding del PCS (tarea 3.3).
  static const pcsOnboarding = 'pcs-onboarding';

  // Hub de conexión "Tejiendo vínculos" del PCS (tarea 3.20).
  static const connectionHub = 'connection-hub';

  // Notificaciones simuladas, modo crisis y respiración (tarea 3.28).
  static const notifications = 'notifications';
  static const crisisMode = 'crisis-mode';
  static const breathing = 'breathing';

  // Centro "¿Qué necesitas ahora?" (M20, `HelpHubScreen`).
  static const helpHub = 'help-hub';

  // Vistas del cuidador de la navegación inferior (M22, M23, M24).
  static const caregiverLearning = 'caregiver-learning';
  static const caregiverConnections = 'caregiver-connections';
  static const caregiverProfile = 'caregiver-profile';

  // Conexión con una persona (M8) y selección de persona (M21) del PCS.
  static const connectionPerson = 'connection-person';

  // Mensajes de cuidado (tarea 3.18).
  static const caringInbox = 'caring-inbox';
  static const caringCompose = 'caring-compose';

  // Recorridos del cuidador dependientes de asociación (tarea 3.19).
  static const caregiverSupportPlan = 'caregiver-support-plan';
  static const caregiverLinkCheckIn = 'caregiver-link-checkin';
  static const caregiverEncounter = 'caregiver-encounter';
  static const caregiverConnectionQuestions = 'caregiver-connection-questions';
  static const caregiverIntimateMessage = 'caregiver-intimate-message';

  // Preguntas para conectar conversacionales del PCS (tarea 3.19, MobileScreen14).
  static const pcsConnectionQuestions = 'pcs-connection-questions';

  // Evaluación de relación de nueve preguntas (tarea 3.23).
  static const relationEvaluation = 'relation-evaluation';

  // Construcción del mapa de red (tarea 3.11).
  static const networkBuilder = 'network-builder';
}

/// Paths asociados a cada ruta nombrada.
abstract final class AppPath {
  static const activation = '/';
  static const componentGallery = '/ver-componentes';
  static const demoControls = '/demo';
  static const unsupportedRole = '/unsupported-role';
  static const pcsHome = '/pcs';
  static const caregiverHome = '/cuidador';
  static const networkMap = '/mapa-red';
  static const ema = '/ema';
  static const emaReference = '/ema/referencia';
  static const emaStaleReference = '/ema/revisar-referencia';
  static const safetyPlanStory = '/plan-seguridad/relato';
  static const safetyPlanEditor = '/plan-seguridad';
  static const pcsOnboarding = '/pcs/onboarding';
  static const connectionHub = '/tejiendo-vinculos';
  static const notifications = '/notificaciones';
  static const crisisMode = '/necesito-ayuda';
  static const breathing = '/respiracion';
  static const helpHub = '/ayuda';
  static const caregiverLearning = '/cuidador/aprender';
  static const caregiverConnections = '/cuidador/vinculos';
  static const caregiverProfile = '/cuidador/perfil';
  static const connectionPerson = '/tejiendo-vinculos/persona';
  static const caringInbox = '/mensajes-de-cuidado';
  static const caringCompose = '/mensajes-de-cuidado/redactar';
  static const caregiverSupportPlan = '/cuidador/plan-acompanamiento';
  static const caregiverLinkCheckIn = '/cuidador/registro-vinculo';
  static const caregiverEncounter = '/cuidador/encuentro';
  static const caregiverConnectionQuestions = '/cuidador/preguntas-conectar';
  static const caregiverIntimateMessage = '/cuidador/mensaje-intimo';
  static const pcsConnectionQuestions = '/preguntas-conectar';
  static const relationEvaluation = '/evaluar-relacion';
  static const networkBuilder = '/mapa-red/construir';
}

/// Acceso declarado en la misma entrada que registra cada ruta.
enum RouteAccess { public, pcs, caregiver, bothRoles, demo, unsupported }

class _AccessRoute extends GoRoute {
  _AccessRoute({
    required this.access,
    required super.name,
    required super.path,
    required super.builder,
  });

  final RouteAccess access;
}

@visibleForTesting
RouteAccess? declaredRouteAccess(RouteBase? route) =>
    route is _AccessRoute ? route.access : null;

List<RouteBase> _appRoutes(bool demoMode) => [
  _AccessRoute(
    access: RouteAccess.public,
    name: AppRoute.activation,
    path: AppPath.activation,
    builder: (context, state) => const ActivationScreen(),
  ),
  if (demoMode)
    _AccessRoute(
      access: RouteAccess.demo,
      name: AppRoute.componentGallery,
      path: AppPath.componentGallery,
      builder: (context, state) => const ComponentGalleryScreen(),
    ),
  if (demoMode)
    _AccessRoute(
      access: RouteAccess.demo,
      name: AppRoute.demoControls,
      path: AppPath.demoControls,
      builder: (context, state) => const DemoScenarioControlsScreen(),
    ),
  _AccessRoute(
    access: RouteAccess.unsupported,
    name: AppRoute.unsupportedRole,
    path: AppPath.unsupportedRole,
    builder: (context, state) => const UnsupportedRoleScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.pcsHome,
    path: AppPath.pcsHome,
    builder: (context, state) => const PcsHomeScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.caregiver,
    name: AppRoute.caregiverHome,
    path: AppPath.caregiverHome,
    builder: (context, state) => const CaregiverHomeScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.networkBuilder,
    path: AppPath.networkBuilder,
    builder: (context, state) =>
        NetworkBuilderScreen(editPersonId: state.uri.queryParameters['edit']),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.networkMap,
    path: AppPath.networkMap,
    builder: (context, state) => const NetworkMapScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.ema,
    path: AppPath.ema,
    builder: (context, state) => const EmaFlowScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.emaReference,
    path: AppPath.emaReference,
    builder: (context, state) => const EmaReferenceSelectionScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.emaStaleReference,
    path: AppPath.emaStaleReference,
    builder: (context, state) => const EmaStaleReferenceScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.safetyPlanStory,
    path: AppPath.safetyPlanStory,
    builder: (context, state) => const SafetyPlanStoryScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.safetyPlanEditor,
    path: AppPath.safetyPlanEditor,
    builder: (context, state) => const SafetyPlanEditorScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.pcsOnboarding,
    path: AppPath.pcsOnboarding,
    builder: (context, state) => const PcsOnboardingScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.connectionHub,
    path: AppPath.connectionHub,
    builder: (context, state) => ConnectionHubScreen(
      initialStep: connectionStepFromQuery(state.uri.queryParameters['s']),
    ),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.notifications,
    path: AppPath.notifications,
    builder: (context, state) => const NotificationsScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.crisisMode,
    path: AppPath.crisisMode,
    builder: (context, state) => const CrisisModeScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.helpHub,
    path: AppPath.helpHub,
    builder: (context, state) => const HelpHubScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.connectionPerson,
    path: AppPath.connectionPerson,
    builder: (context, state) => ConnectionPersonScreen(
      personId: state.uri.queryParameters['p'],
      initialAction: connectionActionFromQuery(state.uri.queryParameters['a']),
    ),
  ),
  _AccessRoute(
    access: RouteAccess.caregiver,
    name: AppRoute.caregiverLearning,
    path: AppPath.caregiverLearning,
    builder: (context, state) => const CaregiverLearningScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.caregiver,
    name: AppRoute.caregiverConnections,
    path: AppPath.caregiverConnections,
    builder: (context, state) => const CaregiverConnectionsScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.caregiver,
    name: AppRoute.caregiverProfile,
    path: AppPath.caregiverProfile,
    builder: (context, state) => const CaregiverProfileScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.breathing,
    path: AppPath.breathing,
    builder: (context, state) => const BreathingScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.caringInbox,
    path: AppPath.caringInbox,
    builder: (context, state) => const CaringInboxScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.caregiver,
    name: AppRoute.caringCompose,
    path: AppPath.caringCompose,
    builder: (context, state) => const CaringComposeScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.pcsConnectionQuestions,
    path: AppPath.pcsConnectionQuestions,
    builder: (context, state) => PcsConnectionQuestionsScreen(
      initialQuestion: state.uri.queryParameters['q'],
    ),
  ),
  _AccessRoute(
    access: RouteAccess.pcs,
    name: AppRoute.relationEvaluation,
    path: AppPath.relationEvaluation,
    builder: (context, state) => const RelationEvaluationScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.caregiver,
    name: AppRoute.caregiverSupportPlan,
    path: AppPath.caregiverSupportPlan,
    builder: (context, state) => const CaregiverSupportPlanScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.caregiver,
    name: AppRoute.caregiverLinkCheckIn,
    path: AppPath.caregiverLinkCheckIn,
    builder: (context, state) => const CaregiverLinkCheckInScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.caregiver,
    name: AppRoute.caregiverEncounter,
    path: AppPath.caregiverEncounter,
    builder: (context, state) => const CaregiverEncounterScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.caregiver,
    name: AppRoute.caregiverConnectionQuestions,
    path: AppPath.caregiverConnectionQuestions,
    builder: (context, state) => const CaregiverConnectionQuestionsScreen(),
  ),
  _AccessRoute(
    access: RouteAccess.caregiver,
    name: AppRoute.caregiverIntimateMessage,
    path: AppPath.caregiverIntimateMessage,
    builder: (context, state) => const CaregiverIntimateMessageScreen(),
  ),
];

/// Al cambiar de cuenta de participante se descarta el navegador completo:
/// también se cierran hojas y rutas con estado local de la cuenta anterior.
final routerProvider = Provider<GoRouter>((ref) {
  ref.watch(participantAccountProvider);
  final demoMode = ref.watch(demoModeProvider);
  final refreshListenable = _SessionRefreshListenable(ref);
  ref.onDispose(refreshListenable.dispose);

  final router = GoRouter(
    initialLocation: AppPath.activation,
    refreshListenable: refreshListenable,
    redirect: (context, state) => _guard(
      ref.read(sessionControllerProvider),
      declaredRouteAccess(state.topRoute),
    ),
    routes: _appRoutes(demoMode),
  );
  ref.onDispose(router.dispose);
  return router;
});

String? _guard(Session? session, RouteAccess? access) {
  if (access == RouteAccess.demo) return null;
  if (session == null) {
    return access == RouteAccess.public ? null : AppPath.activation;
  }
  if (!session.hasSupportedRole) {
    return access == RouteAccess.unsupported ? null : AppPath.unsupportedRole;
  }
  final role = session.role!;
  final allowed = switch (access) {
    RouteAccess.pcs => role == UserRole.pcs,
    RouteAccess.caregiver => role == UserRole.cuidador,
    RouteAccess.bothRoles => true,
    _ => false,
  };
  return allowed ? null : homePathForRole(role);
}

String homePathForRole(UserRole role) =>
    role == UserRole.pcs ? AppPath.pcsHome : AppPath.caregiverHome;

@visibleForTesting
String? guardForTest(
  Session? session,
  String location, {
  bool demoMode = demoBuild,
}) {
  final path = Uri.parse(location).path;
  final route = _appRoutes(demoMode)
      .whereType<GoRoute>()
      .where((route) => route.path == path)
      .firstOrNull;
  return _guard(session, declaredRouteAccess(route));
}

/// Puente entre el estado de sesión de Riverpod y `refreshListenable` de
/// `go_router`: notifica al router cuando cambia la sesión para re-evaluar las
/// guardas.
class _SessionRefreshListenable extends ChangeNotifier {
  _SessionRefreshListenable(Ref ref) {
    _removeListener = ref
        .listen<Session?>(
          sessionControllerProvider,
          (previous, next) => notifyListeners(),
        )
        .close;
  }

  late final void Function() _removeListener;

  @override
  void dispose() {
    _removeListener();
    super.dispose();
  }
}
