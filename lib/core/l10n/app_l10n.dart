import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Ligero sistema multi-idioma (Español / Inglés) ligado al idioma del dispositivo.
class AppL10n {
  final Locale locale;

  const AppL10n(this.locale);

  static const List<Locale> supportedLocales = <Locale>[
    Locale('es'),
    Locale('en'),
  ];

  static const LocalizationsDelegate<AppL10n> delegate = _AppL10nDelegate();

  static Locale resolveLocale(Locale? deviceLocale) {
    if (deviceLocale != null &&
        deviceLocale.languageCode.toLowerCase() == 'es') {
      return const Locale('es');
    }
    return const Locale('en');
  }

  static bool get systemIsSpanish {
    final code =
        ui.PlatformDispatcher.instance.locale.languageCode.toLowerCase();
    return code == 'es';
  }

  static String pickSystem(String es, String en) => systemIsSpanish ? es : en;

  static AppL10n of(BuildContext context) {
    final bound = Localizations.of<AppL10n>(context, AppL10n);
    if (bound != null) return bound;
    return AppL10n(resolveLocale(ui.PlatformDispatcher.instance.locale));
  }

  bool get isEs => locale.languageCode.toLowerCase() == 'es';

  String pick(String es, String en) => isEs ? es : en;
}

class _AppL10nDelegate extends LocalizationsDelegate<AppL10n> {
  const _AppL10nDelegate();

  @override
  bool isSupported(Locale locale) {
    final code = locale.languageCode.toLowerCase();
    return code == 'es' || code == 'en';
  }

  @override
  Future<AppL10n> load(Locale locale) {
    return SynchronousFuture<AppL10n>(
      AppL10n(AppL10n.resolveLocale(locale)),
    );
  }

  @override
  bool shouldReload(covariant _AppL10nDelegate old) => false;
}

extension AppL10nContext on BuildContext {
  AppL10n get l10n => AppL10n.of(this);
}
