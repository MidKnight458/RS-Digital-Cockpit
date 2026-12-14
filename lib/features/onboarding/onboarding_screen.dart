import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../auth_profile/providers/auth_profile_providers.dart';
import '../auth_profile/screens/auth_screen.dart';
import '../rs_monitor/services/tactile_sound_service.dart';
import 'onboarding_provider.dart';

/// Secuencia de Onboarding limpia y responsiva (4 pasos) para RS Digital Cockpit.
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  static List<({String badge, String title, String subtitle, IconData icon})>
      _localizedSlides(AppL10n l10n) => [
            (
              badge: '01 // OBD-II KWP2000',
              title: l10n.pick(
                'CONEXIÓN ECU SIRIUS 34',
                'SIRIUS 34 ECU CONNECTION',
              ),
              subtitle: l10n.pick(
                'Enlace Bluetooth directo con tu adaptador ELM327 para lectura en tiempo real del motor F4R 2.0 16v.',
                'Direct Bluetooth link with your ELM327 adapter for live telemetry of the F4R 2.0 16v engine.',
              ),
              icon: Icons.settings_input_component_rounded,
            ),
            (
              badge: '02 // SHIFT-LIGHT OEM',
              title: l10n.pick(
                'INSTRUMENTACIÓN DE PRECISIÓN',
                'PRECISION INSTRUMENTATION',
              ),
              subtitle: l10n.pick(
                'Protección automática en frío (5,000 RPM < 75°C) y testigo verde de cambio óptimo a 6,750 RPM en temperatura operativa.',
                'Automatic cold-engine protection (5,000 RPM < 75°C) and green optimal shift light at 6,750 RPM once warmed up.',
              ),
              icon: Icons.speed_rounded,
            ),
            (
              badge: l10n.pick('03 // BLACKBOX', '03 // BLACKBOX'),
              title: l10n.pick(
                'SINCRONIZACIÓN EN LA NUBE',
                'CLOUD SYNCHRONIZATION',
              ),
              subtitle: l10n.pick(
                'Guarda tus sesiones de pista, récords 0-100 km/h, perfil de piloto y alertas de mantenimiento en Firebase.',
                'Save track sessions, 0-100 km/h records, driver profile, and maintenance reminders in Firebase.',
              ),
              icon: Icons.cloud_sync_rounded,
            ),
            (
              badge: '04 // COCKPIT & LAUNCHER',
              title: l10n.pick(
                'FUERZAS G, GPS & GARAGE',
                'G-FORCE, GPS & GARAGE',
              ),
              subtitle: l10n.pick(
                'Medidor inercial G-Force, mapa de circuito, garaje personalizable y lanzador rápido de cabina.',
                'Inertial G-Force meter, circuit GPS map, customizable garage, and quick cabin launcher.',
              ),
              icon: Icons.dashboard_customize_rounded,
            ),
          ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final slides = _localizedSlides(l10n);
    final onboardingState = ref.watch(onboardingProvider);
    final notifier = ref.read(onboardingProvider.notifier);
    final pilotProfile = ref.watch(pilotAuthProvider);
    final slide = slides[onboardingState.currentPageIndex];
    final primary = Theme.of(context).colorScheme.primary;
    final shiftGreen = RenaultSportPalette.shiftGreen(context);
    final accentGold = RenaultSportPalette.accentGold(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'RS DIGITAL COCKPIT',
                          style: AppTheme.renaultSportHeaderStyle(
                            fontSize: 16,
                            color: primary,
                          ),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (pilotProfile == null)
                            TextButton.icon(
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const AuthScreen(
                                    launchedFromAccount: true,
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.login_rounded, size: 17),
                              label: Text(
                                l10n.pick('INICIAR SESIÓN', 'SIGN IN'),
                              ),
                            ),
                          TextButton(
                            onPressed: notifier.completeOnboarding,
                            child: Text(l10n.pick('SALTAR', 'SKIP')),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: primary.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: primary, width: 1.4),
                            ),
                            child: Icon(slide.icon, size: 36, color: primary),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            slide.badge,
                            style: AppTheme.telemetryNumericStyle(
                              fontSize: 12,
                              color: accentGold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            slide.title,
                            style: AppTheme.renaultSportHeaderStyle(
                              fontSize: 22,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            slide.subtitle,
                            style: Theme.of(context)
                                .textTheme
                                .bodyLarge
                                ?.copyWith(fontSize: 15.5, height: 1.4),
                          ),
                          if (onboardingState.currentPageIndex == 3) ...[
                            const SizedBox(height: 18),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: RenaultSportPalette.cardInsetBg(context),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: pilotProfile != null
                                      ? shiftGreen.withValues(alpha: 0.6)
                                      : primary.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Wrap(
                                spacing: 12,
                                runSpacing: 10,
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        pilotProfile != null
                                            ? Icons.verified_user_rounded
                                            : Icons.cloud_sync_rounded,
                                        color: pilotProfile != null
                                            ? shiftGreen
                                            : primary,
                                      ),
                                      const SizedBox(width: 10),
                                      Flexible(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              pilotProfile != null
                                                  ? l10n.pick(
                                                      'Sesión activa: ${pilotProfile.email}',
                                                      'Signed in: ${pilotProfile.email}',
                                                    )
                                                  : l10n.pick(
                                                      'Cuenta y respaldo en la nube (opcional)',
                                                      'Account & cloud backup (optional)',
                                                    ),
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: pilotProfile != null
                                                    ? shiftGreen
                                                    : Theme.of(context)
                                                        .colorScheme
                                                        .onSurface,
                                              ),
                                            ),
                                            if (pilotProfile == null)
                                              Text(
                                                l10n.pick(
                                                  'Inicia sesión para sincronizar sesiones Blackbox y vueltas GPS, o continúa en modo local.',
                                                  'Sign in to sync Blackbox sessions and GPS laps, or continue in local mode.',
                                                ),
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: RenaultSportPalette
                                                      .subtleText(context),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (pilotProfile == null)
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => const AuthScreen(
                                            launchedFromAccount: true,
                                          ),
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.login_rounded,
                                        size: 17,
                                      ),
                                      label: Text(
                                        l10n.pick(
                                          'INICIAR SESIÓN / CREAR CUENTA',
                                          'SIGN IN / CREATE ACCOUNT',
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List<Widget>.generate(slides.length, (idx) {
                          final active =
                              idx == onboardingState.currentPageIndex;
                          return GestureDetector(
                            onTap: () {
                              TactileSoundHook.playTap();
                              notifier.setPageIndex(idx);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              margin: const EdgeInsets.only(right: 8),
                              width: active ? 32 : 10,
                              height: 9,
                              decoration: BoxDecoration(
                                color: active
                                    ? primary
                                    : RenaultSportPalette.cardInsetBorder(
                                        context,
                                      ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          );
                        }),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (onboardingState.currentPageIndex > 0) ...[
                            OutlinedButton(
                              onPressed: notifier.previousPage,
                              child: Text(l10n.pick('ATRÁS', 'BACK')),
                            ),
                            const SizedBox(width: 10),
                          ],
                          ElevatedButton.icon(
                            onPressed: notifier.nextPage,
                            icon: Icon(
                              onboardingState.currentPageIndex == 3
                                  ? Icons.sports_motorsports_rounded
                                  : Icons.arrow_forward_rounded,
                              size: 18,
                            ),
                            label: Text(
                              onboardingState.currentPageIndex == 3
                                  ? l10n.pick('ENTRAR', 'ENTER')
                                  : l10n.pick('SIGUIENTE', 'NEXT'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
