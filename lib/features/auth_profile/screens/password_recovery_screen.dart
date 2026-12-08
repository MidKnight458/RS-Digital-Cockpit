import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../providers/auth_profile_providers.dart';

/// Pantalla completa de Recuperación de Contraseña (`sendPasswordResetEmail`)
class PasswordRecoveryScreen extends ConsumerWidget {
  const PasswordRecoveryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final formState = ref.watch(authUiFormProvider);
    final formNotifier = ref.read(authUiFormProvider.notifier);
    final authNotifier = ref.read(pilotAuthProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.pick(
            'RECUPERACIÓN DE CREDENCIALES RS',
            'RS CREDENTIAL RECOVERY',
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(Icons.lock_reset_rounded, size: 48, color: primary),
                    const SizedBox(height: 12),
                    Text(
                      l10n.pick('RESTABLECER CONTRASEÑA', 'RESET PASSWORD'),
                      textAlign: TextAlign.center,
                      style: AppTheme.renaultSportHeaderStyle(
                        fontSize: 18,
                        color: primary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.pick(
                        'Ingresa tu correo registrado para recibir un enlace de restablecimiento.',
                        'Enter your registered email to receive a password reset link.',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 18),
                    TextFormField(
                      initialValue: formState.email,
                      onChanged: formNotifier.updateEmail,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText:
                            l10n.pick('Correo del Piloto', 'Driver Email'),
                        prefixIcon: const Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (formState.feedbackMessage != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text(
                          formState.feedbackMessage!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: RenaultSportPalette.oemShiftGreen,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ElevatedButton.icon(
                      onPressed: () =>
                          authNotifier.sendPasswordReset(formState.email),
                      icon: const Icon(Icons.send_rounded),
                      label: Text(
                        l10n.pick(
                          'ENVIAR CORREO DE RECUPERACIÓN',
                          'SEND RECOVERY EMAIL',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
