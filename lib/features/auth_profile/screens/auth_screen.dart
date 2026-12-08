import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../models/pilot_profile.dart';
import '../providers/auth_profile_providers.dart';
import 'password_recovery_screen.dart';

/// Pantalla de Inicio de Sesión de RS Digital Cockpit (Email, Google, GitHub).
class AuthScreen extends ConsumerWidget {
  final bool launchedFromAccount;

  const AuthScreen({
    super.key,
    this.launchedFromAccount = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    if (launchedFromAccount) {
      ref.listen<PilotProfile?>(pilotAuthProvider, (previous, next) {
        if (next != null && context.mounted) {
          Navigator.of(context).maybePop();
        }
      });
    }

    final formState = ref.watch(authUiFormProvider);
    final formNotifier = ref.read(authUiFormProvider.notifier);
    final authNotifier = ref.read(pilotAuthProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: launchedFromAccount
          ? AppBar(
              title: Text(
                l10n.pick('CUENTA Y NUBE FIREBASE', 'ACCOUNT & FIREBASE CLOUD'),
              ),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.sports_motorsports_rounded,
                            color: primary,
                            size: 30,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'RS DIGITAL COCKPIT',
                                  style: AppTheme.renaultSportHeaderStyle(
                                    fontSize: 20,
                                    color: primary,
                                  ),
                                ),
                                Text(
                                  l10n.pick(
                                    'Inicia sesión con tu cuenta de piloto',
                                    'Sign in with your driver account',
                                  ),
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      if (formState.isRegisterMode) ...[
                        TextFormField(
                          initialValue: formState.pilotName,
                          onChanged: formNotifier.updatePilotName,
                          decoration: InputDecoration(
                            labelText: l10n.pick(
                              'Nombre o Apodo',
                              'Name or Nickname',
                            ),
                            prefixIcon:
                                const Icon(Icons.person_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        initialValue: formState.email,
                        onChanged: formNotifier.updateEmail,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: l10n.pick(
                            'Correo electrónico',
                            'Email address',
                          ),
                          prefixIcon: const Icon(Icons.alternate_email_rounded),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: formState.password,
                        onChanged: formNotifier.updatePassword,
                        obscureText: formState.obscurePassword,
                        decoration: InputDecoration(
                          labelText: l10n.pick('Contraseña', 'Password'),
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            onPressed: formNotifier.togglePasswordVisibility,
                            icon: Icon(
                              formState.obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const PasswordRecoveryScreen(),
                              ),
                            );
                          },
                          child: Text(
                            l10n.pick(
                              '¿Olvidaste tu contraseña?',
                              'Forgot your password?',
                            ),
                          ),
                        ),
                      ),
                      if (formState.feedbackMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: (formState.isError
                                    ? RenaultSportPalette.revLimiterRed
                                    : RenaultSportPalette.oemShiftGreen)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            formState.feedbackMessage!,
                            style: TextStyle(
                              fontSize: 12,
                              color: formState.isError
                                  ? RenaultSportPalette.revLimiterRed
                                  : RenaultSportPalette.oemShiftGreen,
                            ),
                          ),
                        ),
                      ],
                      ElevatedButton(
                        onPressed: formState.isSubmitting
                            ? null
                            : () => authNotifier.signInOrRegisterWithEmail(
                                  email: formState.email,
                                  password: formState.password,
                                  displayName: formState.pilotName,
                                  isRegister: formState.isRegisterMode,
                                ),
                        child: Text(
                          formState.isRegisterMode
                              ? l10n.pick('CREAR CUENTA', 'CREATE ACCOUNT')
                              : l10n.pick('INICIAR SESIÓN', 'SIGN IN'),
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: formNotifier.toggleRegisterMode,
                        child: Text(
                          formState.isRegisterMode
                              ? l10n.pick(
                                  '¿Ya tienes cuenta? Inicia sesión',
                                  'Already have an account? Sign in',
                                )
                              : l10n.pick(
                                  '¿No tienes cuenta? Regístrate con correo',
                                  "Don't have an account? Sign up with email",
                                ),
                        ),
                      ),
                      const Divider(height: 24),
                      Text(
                        l10n.pick('O CONTINÚA CON', 'OR CONTINUE WITH'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: formState.isSubmitting
                                  ? null
                                  : authNotifier.signInWithGoogle,
                              icon: const Icon(Icons.g_mobiledata_rounded,
                                  size: 24),
                              label: const Text('GOOGLE'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: formState.isSubmitting
                                  ? null
                                  : authNotifier.signInWithGitHub,
                              icon: const Icon(Icons.code_rounded, size: 18),
                              label: const Text('GITHUB'),
                            ),
                          ),
                        ],
                      ),
                      if (launchedFromAccount) ...[
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          child: Text(
                            l10n.pick(
                              'Seguir en modo local sin cuenta',
                              'Continue in local mode without account',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
