import '../../app/di.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../app/session_controller.dart';
import '../../data/journey/demo_seeder.dart';
import '../../data/auth/simulated_auth_service.dart';
import '../../domain/auth/user_role.dart';
import '../../domain/journey/demo_scenario.dart';
import '../network/network_map_screen.dart';
import '../widgets/widgets.dart';

/// Pantalla de desarrollo "Controles de demostración" (Etapa 2).
///
/// No forma parte del producto: es una ayuda de revisión que permite alternar,
/// desde el emulador, entre los dos escenarios demo de la tarea 2.10
/// ([DemoScenario.withActiveLink] y [DemoScenario.withoutActiveLink]) sin tener
/// que reinstalar la app ni limpiar el almacenamiento a mano.
///
/// Reusa por completo el control de la tarea 2.10: lee
/// [demoScenarioControllerProvider] para reflejar el escenario activo y, al
/// elegir una opción, llama a `select(scenario)`, que persiste la semilla
/// correspondiente a través del `journeyRepositoryProvider`. No reimplementa la
/// lógica de escenarios ni toca el dominio EMA.
///
/// Opera en la Capa_Simulada: los datos que alterna son ficticios, por lo que
/// muestra el indicador de simulación persistente (Requirement 3.4).
class DemoScenarioControlsScreen extends ConsumerWidget {
  const DemoScenarioControlsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(demoModeProvider)) return const SizedBox.shrink();
    final textTheme = Theme.of(context).textTheme;
    final current = ref.watch(demoScenarioControllerProvider);

    return Scaffold(
      backgroundColor: ContigoColors.canvas,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const StatusBar(),
            // Indicador de simulación persistente: estos datos son ficticios.
            const SimulationIndicator(
              layer: FeatureLayer.simulada,
              label: 'Datos de demostración ficticios: aquí cambias el '
                  'escenario con el que se ejercita el recorrido.',
            ),
            _Header(onBack: () => _handleBack(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: [
                  Text(
                    'Cambia los datos ficticios de demostración para probar el '
                    'recorrido en cada situación. No afecta a ninguna persona '
                    'real.',
                    style: (textTheme.bodyMedium ?? const TextStyle()).copyWith(
                      color: ContigoColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 20),
                  _ScenarioChoice(
                    title: 'Con persona vinculada',
                    description:
                        'Existe una persona vinculada activa (M.). Ejercita la '
                        'selección de referencia y el bloque de relación.',
                    selected: current == DemoScenario.withActiveLink,
                    onSelect: () => _confirmAndSelect(
                      context,
                      ref,
                      DemoScenario.withActiveLink,
                      'Con persona vinculada',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _ScenarioChoice(
                    title: 'Sin persona vinculada',
                    description:
                        'No hay ninguna persona vinculada activa. Ejercita la '
                        'omisión del bloque de relación (camino de 6 ítems).',
                    selected: current == DemoScenario.withoutActiveLink,
                    onSelect: () => _confirmAndSelect(
                      context,
                      ref,
                      DemoScenario.withoutActiveLink,
                      'Sin persona vinculada',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _ScenarioChoice(
                    title: 'PCS nueva (onboarding no iniciado)',
                    description:
                        'Prepara una PCS sin mapa y con el onboarding sin '
                        'iniciar para probar la bienvenida: "Construir mi mapa", '
                        '"Hacerlo después" y la persistencia de la decisión.',
                    selected: current == DemoScenario.freshPcsOnboarding,
                    onSelect: () => _selectAndOpenOnboarding(context, ref),
                  ),
                  const SizedBox(height: 24),
                  _RoleSwitch(
                    current: ref.watch(sessionControllerProvider)?.role,
                    onSelect: (role) => _selectRole(ref, role),
                  ),
                  const SizedBox(height: 24),
                  _Hint(
                    child: Text.rich(
                      TextSpan(
                        style:
                            (textTheme.bodySmall ?? const TextStyle()).copyWith(
                          color: ContigoColors.inkMuted,
                        ),
                        children: const [
                          TextSpan(
                            text: 'Tras cambiar, abrir ',
                          ),
                          TextSpan(
                            text: '"Mi registro EMA"',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(
                            text: ' gatea distinto: con persona vinculada lleva '
                                'a la selección y al cuestionario de 9 ítems; '
                                'sin persona vinculada lleva al camino sin '
                                'vínculo de 6 ítems.',
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Pide confirmación antes de aplicar un escenario: aplicarlo **reemplaza**
  /// el mapa de red y los datos guardados en el teléfono por la semilla del
  /// escenario, sin posibilidad de deshacer (auditoría H-02). Devuelve `true`
  /// si se confirmó.
  Future<bool> _confirmReplace(BuildContext context, String title) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('¿Cambiar el escenario de demostración?'),
        content: Text(
          'Se reemplazarán el mapa de red y los datos guardados en este '
          'teléfono por los del escenario «$title». Esta acción no se puede '
          'deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cambiar escenario'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _confirmAndSelect(
    BuildContext context,
    WidgetRef ref,
    DemoScenario scenario,
    String title,
  ) async {
    if (!await _confirmReplace(context, title)) return;
    if (!context.mounted) return;
    await _select(ref, scenario);
  }

  /// Aplica el escenario reusando el controlador de 2.10 y refresca la
  /// referencia EMA mostrada en el mapa de red, ya que cambiar de escenario
  /// puede dejar obsoleta la selección guardada.
  Future<void> _select(WidgetRef ref, DemoScenario scenario) async {
    await ref.read(demoScenarioControllerProvider.notifier).select(scenario);
    if (ref.context.mounted) ref.invalidate(savedEmaReferenceProvider);
  }

  /// Cambia el rol de la sesión demo sin reiniciar la app, para poder recorrer
  /// Cuidador -> envío simulado -> PCS -> bandeja. El router re-enruta al inicio
  /// del rol elegido al observar el cambio de sesión. Los mensajes simulados no
  /// se persisten (viven en la sesión del repositorio en memoria).
  void _selectRole(WidgetRef ref, UserRole role) {
    if (!ref.read(demoModeProvider)) return;
    ref.read(sessionControllerProvider.notifier).setSession(demoSession(role));
  }

  /// Prepara el escenario de PCS nueva (onboarding no iniciado) y abre la
  /// bienvenida del PCS para poder comprobar "Construir mi mapa"/"Hacerlo
  /// después" y la persistencia de la decisión (tarea 3.3). La construcción
  /// completa del mapa sigue siendo de la Wave 12.
  Future<void> _selectAndOpenOnboarding(
    BuildContext context,
    WidgetRef ref,
  ) async {
    if (!await _confirmReplace(context, 'PCS nueva (onboarding no iniciado)')) {
      return;
    }
    if (!context.mounted) return;
    await _select(ref, DemoScenario.freshPcsOnboarding);
    if (!context.mounted) return;
    context.goNamed(AppRoute.pcsOnboarding);
  }

  /// Vuelve a la pantalla anterior; si no hay nada que desapilar, va a la
  /// activación (origen natural del enlace a esta pantalla de desarrollo).
  void _handleBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRoute.activation);
    }
  }
}

/// Cabecera con afordancia de volver y título.
class _Header extends StatelessWidget {
  const _Header({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 18, 11),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            tooltip: 'Volver',
            icon: const Icon(Icons.arrow_back),
            color: ContigoColors.terracotta,
          ),
          const SizedBox(width: 3),
          Expanded(
            child: Text(
              'Controles de demostración',
              style: (textTheme.headlineSmall ?? const TextStyle()).copyWith(
                color: ContigoColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opción de escenario como [ContigoActionCard] seleccionable: muestra un
/// distintivo cuando es el escenario activo y, al tocarla, aplica el escenario.
class _ScenarioChoice extends StatelessWidget {
  const _ScenarioChoice({
    required this.title,
    required this.description,
    required this.selected,
    required this.onSelect,
  });

  final String title;
  final String description;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final semanticLabel = selected
        ? '$title. Escenario activo.'
        : '$title. Tocar para activar.';

    return ContigoActionCard(
      semanticLabel: semanticLabel,
      onPressed: onSelect,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style:
                      (textTheme.titleMedium ?? const TextStyle()).copyWith(
                    color: ContigoColors.ink,
                  ),
                ),
              ),
              if (selected) const _ActiveBadge(),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            description,
            style: (textTheme.bodySmall ?? const TextStyle()).copyWith(
              color: ContigoColors.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Distintivo que marca el escenario demo activo.
class _ActiveBadge extends StatelessWidget {
  const _ActiveBadge();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: ContigoColors.notifReminderBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'Activo',
        style: (textTheme.labelSmall ?? const TextStyle()).copyWith(
          color: ContigoColors.notifReminderAccent,
        ),
      ),
    );
  }
}

/// Recuadro suave para la pista de navegación al final de la pantalla.
class _Hint extends StatelessWidget {
  const _Hint({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ContigoColors.notifQuestionsBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: child,
    );
  }
}


/// Conmutador de rol de la sesión demo (PCS / Cuidador) sin reiniciar la app.
class _RoleSwitch extends StatelessWidget {
  const _RoleSwitch({required this.current, required this.onSelect});

  final UserRole? current;
  final ValueChanged<UserRole> onSelect;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Cambiar de rol (demo)', style: textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Cambia entre PCS y Cuidador sin reiniciar la app para recorrer '
          'Cuidador → envío simulado → PCS → bandeja. Los mensajes simulados no '
          'se guardan.',
          style: (textTheme.bodySmall ?? const TextStyle()).copyWith(
            color: ContigoColors.inkMuted,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: ContigoButton(
                label: 'Entrar como PCS',
                variant: current == UserRole.pcs
                    ? ContigoButtonVariant.primary
                    : ContigoButtonVariant.secondary,
                fullWidth: true,
                onPressed: () => onSelect(UserRole.pcs),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ContigoButton(
                label: 'Entrar como Cuidador',
                variant: current == UserRole.cuidador
                    ? ContigoButtonVariant.primary
                    : ContigoButtonVariant.secondary,
                fullWidth: true,
                onPressed: () => onSelect(UserRole.cuidador),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
