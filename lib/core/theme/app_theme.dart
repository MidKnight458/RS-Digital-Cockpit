import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../l10n/app_l10n.dart';

/// Estilos globales de interfaz disponibles en **RS Digital Cockpit**.
enum CockpitUiStyle {
  modern,
  rsMonitor;

  bool get isRetroRs => this != CockpitUiStyle.modern;

  List<Color> get swatchColors => switch (this) {
        CockpitUiStyle.modern => const <Color>[
            RenaultSportPalette.nightCarbonBg,
            RenaultSportPalette.sagemAmberOrange,
            RenaultSportPalette.siriusLiquidYellow,
          ],
        CockpitUiStyle.rsMonitor => const <Color>[
            Color(0xFF090604),
            Color(0xFFFF651A),
            Color(0xFFA53E12),
          ],
      };

  String localizedLabel(AppL10n l10n) => switch (this) {
        CockpitUiStyle.modern => l10n.pick('RS Moderno', 'RS Modern'),
        CockpitUiStyle.rsMonitor => 'R.S. Monitor',
      };

  String localizedDetail(AppL10n l10n) => switch (this) {
        CockpitUiStyle.modern => l10n.pick(
            'Tarjetas modernas claro/oscuro con tacómetro Sagem y mapa en vivo.',
            'Modern dark/light cards with Sagem tachometer and live track map.',
          ),
        CockpitUiStyle.rsMonitor => l10n.pick(
            'Matriz naranja/negro estilo R.S. Monitor con modo oscuro y modo claro naranja invertido.',
            'Orange/black dot-matrix R.S. Monitor style with dark mode and inverted orange light mode.',
          ),
      };

  static CockpitUiStyle fromName(String? raw) {
    if (raw == 'renaultLcd') return CockpitUiStyle.rsMonitor;
    return CockpitUiStyle.values.firstWhere(
      (s) => s.name == raw,
      orElse: () => CockpitUiStyle.modern,
    );
  }
}

/// Extensión de tema para el modo retro **R.S. Monitor** (oscuro e invertido claro).
@immutable
class RsRetroPalette extends ThemeExtension<RsRetroPalette> {
  final CockpitUiStyle style;
  final Color bg;
  final Color ink;
  final Color accent;
  final Color line;
  final Color panel;
  final Color muted;
  final Color chromeBg;
  final Color chromeInk;
  final Color chromeLine;
  final Color inverseBg;
  final Color inverseFg;
  final bool useBezel;

  const RsRetroPalette({
    required this.style,
    required this.bg,
    required this.ink,
    required this.accent,
    required this.line,
    required this.panel,
    required this.muted,
    required this.chromeBg,
    required this.chromeInk,
    required this.chromeLine,
    required this.inverseBg,
    required this.inverseFg,
    required this.useBezel,
  });

  static const RsRetroPalette rsMonitor = RsRetroPalette(
    style: CockpitUiStyle.rsMonitor,
    bg: Color(0xFF090604),
    ink: Color(0xFFFF651A),
    accent: Color(0xFFFF651A),
    line: Color(0xFFA53E12),
    panel: Color(0xFF090604),
    muted: Color(0xFFE75C18),
    chromeBg: Color(0xFF090604),
    chromeInk: Color(0xFFFF651A),
    chromeLine: Color(0xFFA53E12),
    inverseBg: Color(0xFFFF651A),
    inverseFg: Color(0xFF090604),
    useBezel: false,
  );

  static const RsRetroPalette rsMonitorLight = RsRetroPalette(
    style: CockpitUiStyle.rsMonitor,
    bg: Color(0xFFFF651A),
    ink: Color(0xFF090604),
    accent: Color(0xFF090604),
    line: Color(0xFFB3400B),
    panel: Color(0xFFFF651A),
    muted: Color(0xFF3A1404),
    chromeBg: Color(0xFFFF651A),
    chromeInk: Color(0xFF090604),
    chromeLine: Color(0xFFB3400B),
    inverseBg: Color(0xFF090604),
    inverseFg: Color(0xFFFF651A),
    useBezel: false,
  );

  /// Construye una paleta R.S. Monitor coherente a partir de dos colores RGB (fondo y tinta).
  factory RsRetroPalette.fromCustomColors({
    required Color bg,
    required Color ink,
  }) {
    final safeBg = Color.fromARGB(
      255,
      (bg.r * 255).round().clamp(0, 255),
      (bg.g * 255).round().clamp(0, 255),
      (bg.b * 255).round().clamp(0, 255),
    );
    final safeInk = Color.fromARGB(
      255,
      (ink.r * 255).round().clamp(0, 255),
      (ink.g * 255).round().clamp(0, 255),
      (ink.b * 255).round().clamp(0, 255),
    );
    return RsRetroPalette(
      style: CockpitUiStyle.rsMonitor,
      bg: safeBg,
      ink: safeInk,
      accent: safeInk,
      line: Color.lerp(safeBg, safeInk, 0.52) ?? safeInk,
      panel: safeBg,
      muted: Color.lerp(safeBg, safeInk, 0.78) ?? safeInk,
      chromeBg: safeBg,
      chromeInk: safeInk,
      chromeLine: Color.lerp(safeBg, safeInk, 0.58) ?? safeInk,
      inverseBg: safeInk,
      inverseFg: safeBg,
      useBezel: false,
    );
  }

  static RsRetroPalette? maybeOf(BuildContext context) =>
      Theme.of(context).extension<RsRetroPalette>();

  @override
  RsRetroPalette copyWith({
    CockpitUiStyle? style,
    Color? bg,
    Color? ink,
    Color? accent,
    Color? line,
    Color? panel,
    Color? muted,
    Color? chromeBg,
    Color? chromeInk,
    Color? chromeLine,
    Color? inverseBg,
    Color? inverseFg,
    bool? useBezel,
  }) {
    return RsRetroPalette(
      style: style ?? this.style,
      bg: bg ?? this.bg,
      ink: ink ?? this.ink,
      accent: accent ?? this.accent,
      line: line ?? this.line,
      panel: panel ?? this.panel,
      muted: muted ?? this.muted,
      chromeBg: chromeBg ?? this.chromeBg,
      chromeInk: chromeInk ?? this.chromeInk,
      chromeLine: chromeLine ?? this.chromeLine,
      inverseBg: inverseBg ?? this.inverseBg,
      inverseFg: inverseFg ?? this.inverseFg,
      useBezel: useBezel ?? this.useBezel,
    );
  }

  @override
  RsRetroPalette lerp(
      covariant ThemeExtension<RsRetroPalette>? other, double t) {
    if (other is! RsRetroPalette) return this;
    return t < 0.5 ? this : other;
  }
}

/// Configuración RGB persistente para **R.S. Monitor** (modo oscuro y modo claro).
@immutable
class RsMonitorCustomColors {
  final Color darkBg;
  final Color darkInk;
  final Color lightBg;
  final Color lightInk;

  const RsMonitorCustomColors({
    this.darkBg = const Color(0xFF090604),
    this.darkInk = const Color(0xFFFF651A),
    this.lightBg = const Color(0xFFFF651A),
    this.lightInk = const Color(0xFF090604),
  });

  static const RsMonitorCustomColors defaults = RsMonitorCustomColors();

  bool get isDefault => this == defaults;

  RsRetroPalette toDarkPalette() {
    if (darkBg.toARGB32() == defaults.darkBg.toARGB32() &&
        darkInk.toARGB32() == defaults.darkInk.toARGB32()) {
      return RsRetroPalette.rsMonitor;
    }
    return RsRetroPalette.fromCustomColors(bg: darkBg, ink: darkInk);
  }

  RsRetroPalette toLightPalette() {
    if (lightBg.toARGB32() == defaults.lightBg.toARGB32() &&
        lightInk.toARGB32() == defaults.lightInk.toARGB32()) {
      return RsRetroPalette.rsMonitorLight;
    }
    return RsRetroPalette.fromCustomColors(bg: lightBg, ink: lightInk);
  }

  static String toHexRgb(Color c) {
    String two(int v) =>
        v.clamp(0, 255).toRadixString(16).padLeft(2, '0').toUpperCase();
    return '#${two((c.r * 255).round())}${two((c.g * 255).round())}${two((c.b * 255).round())}';
  }

  RsMonitorCustomColors copyWith({
    Color? darkBg,
    Color? darkInk,
    Color? lightBg,
    Color? lightInk,
  }) {
    return RsMonitorCustomColors(
      darkBg: darkBg ?? this.darkBg,
      darkInk: darkInk ?? this.darkInk,
      lightBg: lightBg ?? this.lightBg,
      lightInk: lightInk ?? this.lightInk,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'darkBg': darkBg.toARGB32(),
        'darkInk': darkInk.toARGB32(),
        'lightBg': lightBg.toARGB32(),
        'lightInk': lightInk.toARGB32(),
      };

  factory RsMonitorCustomColors.fromJson(Map<String, dynamic> json) {
    Color parseColor(Object? raw, Color fallback) {
      if (raw is int) return Color(0xFF000000 | raw);
      if (raw is num) return Color(0xFF000000 | raw.toInt());
      return fallback;
    }

    return RsMonitorCustomColors(
      darkBg: parseColor(json['darkBg'], defaults.darkBg),
      darkInk: parseColor(json['darkInk'], defaults.darkInk),
      lightBg: parseColor(json['lightBg'], defaults.lightBg),
      lightInk: parseColor(json['lightInk'], defaults.lightInk),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RsMonitorCustomColors &&
        other.darkBg.toARGB32() == darkBg.toARGB32() &&
        other.darkInk.toARGB32() == darkInk.toARGB32() &&
        other.lightBg.toARGB32() == lightBg.toARGB32() &&
        other.lightInk.toARGB32() == lightInk.toARGB32();
  }

  @override
  int get hashCode => Object.hash(
        darkBg.toARGB32(),
        darkInk.toARGB32(),
        lightBg.toARGB32(),
        lightInk.toARGB32(),
      );
}

/// Paleta cromática y tipográfica oficial:
/// "RENAULT SPORT 2004 PHASE 2 REFORGED"
/// Inspirada en los instrumentos analógicos Sagem del Clio II RS 172 (2004).
class RenaultSportPalette {
  const RenaultSportPalette._();

  // ===========================================================================
  // MODO OSCURO: "Night Stage / Sagem Amber & Anthracite"
  // ===========================================================================
  static const Color nightCarbonBg = Color(0xFF0F1115);
  static const Color speedlineTuriniAnthracite = Color(0xFF1C2026);
  static const Color speedlineCardBorder = Color(0xFF2D333F);
  static const Color sagemAmberOrange = Color(0xFFFF6B00);
  static const Color siriusLiquidYellow = Color(0xFFFFD100);
  static const Color oemShiftGreen = Color(0xFF00FF66);
  static const Color revLimiterRed = Color(0xFFFF1E42);
  static const Color coldEngineAmber = Color(0xFFFFB000);

  // ===========================================================================
  // MODO CLARO: "Daylight Cup / Iceberg Silver & Mondial Blue"
  // ===========================================================================
  static const Color icebergSilverBg = Color(0xFFE8ECEF);
  static const Color pureCabinWhite = Color(0xFFFFFFFF);
  static const Color daylightBorder = Color(0xFFCBD5E1);
  static const Color mondialBlue = Color(0xFF0038A8);
  static const Color cupNeedleRed = Color(0xFFE11D48);
  static const Color daylightShiftGreen = Color(0xFF047857);

  // ===========================================================================
  // ADAPTADORES DE ALTO CONTRASTE SEGÚN TEMA (Oscuro / Claro)
  // ===========================================================================
  static bool _isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  /// Verde de cambio y estado OK: neón en oscuro, esmeralda profundo en claro.
  static Color shiftGreen(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context);
    if (retro != null) return retro.ink;
    return _isDark(context) ? oemShiftGreen : const Color(0xFF047857);
  }

  /// Amarillo/Ámbar de acento: Sirius Liquid Yellow en oscuro, ámbar cálido oscuro en claro.
  static Color accentGold(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context);
    if (retro != null) return retro.accent;
    return _isDark(context) ? siriusLiquidYellow : const Color(0xFFB45309);
  }

  /// Cian de métrica secundaria: CyanAccent en oscuro, azul petróleo oscuro en claro.
  static Color accentCyan(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context);
    if (retro != null) return retro.ink;
    return _isDark(context) ? const Color(0xFF22D3EE) : const Color(0xFF0369A1);
  }

  /// Azul de acento/iconos: azul cielo brillante en oscuro (no se pierde), Mondial Blue en claro.
  static Color accentBlue(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context);
    if (retro != null) return retro.accent;
    return _isDark(context) ? const Color(0xFF38BDF8) : mondialBlue;
  }

  /// Fondo interior secundario dentro de tarjetas.
  static Color cardInsetBg(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context);
    if (retro != null) return retro.panel;
    return _isDark(context) ? Colors.black26 : const Color(0xFFF1F5F9);
  }

  /// Borde interior sutil para sub-paneles.
  static Color cardInsetBorder(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context);
    if (retro != null) return retro.line;
    return _isDark(context) ? Colors.white12 : const Color(0xFFCBD5E1);
  }

  /// Texto secundario legible en cualquier fondo de tarjeta.
  static Color subtleText(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context);
    if (retro != null) return retro.muted;
    return _isDark(context) ? Colors.white60 : const Color(0xFF475569);
  }

  /// Fondo de controles flotantes sobre Google Maps (chips, botones de mapa).
  static Color mapOverlayBg(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context);
    if (retro != null) return retro.bg.withValues(alpha: 0.94);
    return _isDark(context) ? const Color(0xEB141820) : const Color(0xF5FFFFFF);
  }

  /// Color de texto/iconos en controles flotantes sobre Google Maps.
  static Color mapOverlayFg(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context);
    if (retro != null) return retro.ink;
    return _isDark(context) ? Colors.white : const Color(0xFF0F172A);
  }

  /// Borde de controles flotantes sobre Google Maps.
  static Color mapOverlayBorder(BuildContext context) {
    final retro = RsRetroPalette.maybeOf(context);
    if (retro != null) return retro.ink;
    return _isDark(context) ? Colors.white24 : const Color(0xFFCBD5E1);
  }
}

/// Skins de instrumentos disponibles (100% libres)
enum ClusterSkinEdition {
  sagem2004Phase2(
      'Sagem OEM 2004 Phase 2', Color(0xFFFF6B00), Color(0xFFFFD100)),
  jeanRagnottiCup(
      '172 Cup / Jean Ragnotti Edition', Color(0xFF0055FF), Color(0xFFFF1E42)),
  clioV6Trophy(
      'Clio V6 255 Phase 2 Titanium', Color(0xFFFFD100), Color(0xFF00E5FF));

  final String label;
  final Color primaryDialColor;
  final Color needleColor;
  const ClusterSkinEdition(this.label, this.primaryDialColor, this.needleColor);
}

class AppTheme {
  const AppTheme._();

  /// Estilo activo sincronizado por `RsDigitalCockpitApp.build` para que los helpers
  /// estáticos de tipografía adopten la fuente matricial en modo R.S. Monitor / LCD.
  static CockpitUiStyle activeUiStyle = CockpitUiStyle.modern;

  static bool get isRetroActive => activeUiStyle != CockpitUiStyle.modern;

  /// Estilo numérico tabular obligatorio (`FontFeature.tabularFigures()`)
  /// Evita que los dígitos del tacómetro y telemetría tiemblen a 120 FPS.
  static TextStyle telemetryNumericStyle({
    required double fontSize,
    required Color color,
    FontWeight fontWeight = FontWeight.w700,
    double letterSpacing = 0.8,
  }) {
    if (isRetroActive) {
      return rsMatrixStyle(
        fontSize: fontSize,
        color: color,
        letterSpacing: letterSpacing,
        fontWeight: fontWeight,
      );
    }
    return GoogleFonts.chakraPetch(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      fontFeatures: const <FontFeature>[
        FontFeature.tabularFigures(),
      ],
    );
  }

  /// Estilo alternativo Orbitron con dígitos tabulares para cronómetros GPS y velocímetro digital
  static TextStyle digitalDisplayStyle({
    required double fontSize,
    required Color color,
    FontWeight fontWeight = FontWeight.w800,
  }) {
    if (isRetroActive) {
      return rsMatrixStyle(
        fontSize: fontSize,
        color: color,
        fontWeight: fontWeight,
      );
    }
    return GoogleFonts.orbitron(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      fontFeatures: const <FontFeature>[
        FontFeature.tabularFigures(),
      ],
    );
  }

  /// Tipografía matriz 5x7 offline del modo R.S. Monitor / Renault LCD.
  static TextStyle rsMatrixStyle({
    required double fontSize,
    required Color color,
    double letterSpacing = 0.6,
    FontWeight fontWeight = FontWeight.w400,
    double? height,
  }) {
    return TextStyle(
      fontFamily: 'VehicleLcdMatrix',
      fontFamilyFallback: const <String>['monospace'],
      fontSize: fontSize,
      color: color,
      letterSpacing: letterSpacing,
      fontWeight: fontWeight,
      height: height,
      fontFeatures: const <FontFeature>[
        FontFeature.tabularFigures(),
      ],
    );
  }

  /// Tipografía de 7 segmentos offline para lecturas grandes de Renault LCD.
  static TextStyle rsSegmentStyle({
    required double fontSize,
    required Color color,
    double letterSpacing = 1.4,
    double? height,
  }) {
    return TextStyle(
      fontFamily: 'VehicleLcdSegments',
      fontFamilyFallback: const <String>['VehicleLcdMatrix', 'monospace'],
      fontSize: fontSize,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
      fontFeatures: const <FontFeature>[
        FontFeature.tabularFigures(),
      ],
    );
  }

  /// Cabeceras inspiradas en el emblema clásico "RENAULT SPORT" (Exo 2 Bold Italic)
  static TextStyle renaultSportHeaderStyle({
    required double fontSize,
    required Color color,
  }) {
    if (isRetroActive) {
      return rsMatrixStyle(
        fontSize: fontSize,
        color: color,
        letterSpacing: 1.0,
      );
    }
    return GoogleFonts.exo2(
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      fontStyle: FontStyle.italic,
      letterSpacing: 1.1,
      color: color,
    );
  }

  /// Tema Oscuro: "Night Stage / Sagem Amber & Anthracite"
  static ThemeData get nightStageTheme {
    final baseTextTheme =
        GoogleFonts.rajdhaniTextTheme(ThemeData.dark().textTheme);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: RenaultSportPalette.nightCarbonBg,
      colorScheme: const ColorScheme.dark(
        primary: RenaultSportPalette.sagemAmberOrange,
        secondary: RenaultSportPalette.siriusLiquidYellow,
        tertiary: RenaultSportPalette.oemShiftGreen,
        surface: RenaultSportPalette.speedlineTuriniAnthracite,
        error: RenaultSportPalette.revLimiterRed,
        onPrimary: Colors.black,
        onSecondary: Colors.black,
        onSurface: Color(0xFFF3F4F6),
      ),
      cardTheme: CardThemeData(
        color: RenaultSportPalette.speedlineTuriniAnthracite,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(
            color: RenaultSportPalette.speedlineCardBorder,
            width: 1.2,
          ),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: RenaultSportPalette.nightCarbonBg,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: renaultSportHeaderStyle(
          fontSize: 20,
          color: Colors.white,
        ),
      ),
      textTheme: baseTextTheme.copyWith(
        displayLarge: telemetryNumericStyle(
          fontSize: 54,
          color: RenaultSportPalette.sagemAmberOrange,
        ),
        headlineMedium: renaultSportHeaderStyle(
          fontSize: 24,
          color: Colors.white,
        ),
        titleLarge: renaultSportHeaderStyle(
          fontSize: 18,
          color: Colors.white,
        ),
        bodyLarge: GoogleFonts.inter(
          fontSize: 15,
          color: const Color(0xFFE5E7EB),
          fontWeight: FontWeight.w500,
        ),
        bodyMedium: GoogleFonts.inter(
          fontSize: 13,
          color: const Color(0xFF9CA3AF),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: RenaultSportPalette.sagemAmberOrange,
          foregroundColor: Colors.black,
          textStyle: GoogleFonts.exo2(
            fontWeight: FontWeight.w800,
            fontStyle: FontStyle.italic,
            fontSize: 15,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF14171D),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: RenaultSportPalette.speedlineCardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: RenaultSportPalette.speedlineCardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: RenaultSportPalette.sagemAmberOrange,
            width: 2,
          ),
        ),
      ),
    );
  }

  /// Tema Claro: "Daylight Cup / Iceberg Silver & Mondial Blue"
  static ThemeData get daylightCupTheme {
    final baseTextTheme =
        GoogleFonts.rajdhaniTextTheme(ThemeData.light().textTheme);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: RenaultSportPalette.icebergSilverBg,
      colorScheme: const ColorScheme.light(
        primary: RenaultSportPalette.mondialBlue,
        secondary: RenaultSportPalette.cupNeedleRed,
        tertiary: RenaultSportPalette.daylightShiftGreen,
        surface: RenaultSportPalette.pureCabinWhite,
        error: RenaultSportPalette.cupNeedleRed,
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: Color(0xFF0F172A),
      ),
      cardTheme: CardThemeData(
        color: RenaultSportPalette.pureCabinWhite,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(
            color: RenaultSportPalette.daylightBorder,
            width: 1.2,
          ),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: RenaultSportPalette.icebergSilverBg,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: renaultSportHeaderStyle(
          fontSize: 20,
          color: RenaultSportPalette.mondialBlue,
        ),
      ),
      textTheme: baseTextTheme.copyWith(
        displayLarge: telemetryNumericStyle(
          fontSize: 54,
          color: RenaultSportPalette.mondialBlue,
        ),
        headlineMedium: renaultSportHeaderStyle(
          fontSize: 24,
          color: RenaultSportPalette.mondialBlue,
        ),
        titleLarge: renaultSportHeaderStyle(
          fontSize: 18,
          color: const Color(0xFF0F172A),
        ),
        bodyLarge: GoogleFonts.inter(
          fontSize: 15,
          color: const Color(0xFF1E293B),
          fontWeight: FontWeight.w500,
        ),
        bodyMedium: GoogleFonts.inter(
          fontSize: 13,
          color: const Color(0xFF475569),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: RenaultSportPalette.mondialBlue,
          foregroundColor: Colors.white,
          textStyle: GoogleFonts.exo2(
            fontWeight: FontWeight.w800,
            fontStyle: FontStyle.italic,
            fontSize: 15,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: RenaultSportPalette.pureCabinWhite,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: RenaultSportPalette.daylightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: RenaultSportPalette.daylightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: RenaultSportPalette.mondialBlue,
            width: 2,
          ),
        ),
      ),
    );
  }

  /// Tema clásico **R.S. Monitor** Oscuro (naranja matriz sobre negro, 0 px, inversión sólida).
  static ThemeData get rsMonitorTheme =>
      _buildRetroTheme(RsRetroPalette.rsMonitor, Brightness.dark);

  /// Tema diurno **R.S. Monitor Claro** (negro sobre naranja `#FF651A` invertido, 0 px).
  static ThemeData get rsMonitorLightTheme =>
      _buildRetroTheme(RsRetroPalette.rsMonitorLight, Brightness.light);

  /// Construye un tema **R.S. Monitor** con paleta RGB personalizada (oscuro o claro).
  static ThemeData buildRsMonitorTheme(
    RsRetroPalette palette,
    Brightness brightness,
  ) =>
      _buildRetroTheme(palette, brightness);

  static ThemeData _buildRetroTheme(
    RsRetroPalette p,
    Brightness brightness,
  ) {
    final baseTheme =
        brightness == Brightness.dark ? ThemeData.dark() : ThemeData.light();
    final borderColor = p.ink;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'VehicleLcdMatrix',
      fontFamilyFallback: const <String>['monospace'],
      scaffoldBackgroundColor: p.chromeBg,
      extensions: <ThemeExtension<dynamic>>[p],
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: p.ink,
        onPrimary: p.bg,
        secondary: p.accent,
        onSecondary: p.bg,
        tertiary: p.ink,
        onTertiary: p.bg,
        error: p.ink,
        onError: p.bg,
        surface: p.panel,
        onSurface: p.ink,
      ),
      cardTheme: CardThemeData(
        color: p.panel,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: borderColor, width: 1.5),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.bg,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: p.ink, width: 2.0),
        ),
      ),
      dividerColor: p.line,
      dividerTheme: DividerThemeData(color: p.line, thickness: 1.0),
      textTheme: baseTheme.textTheme
          .apply(
            fontFamily: 'VehicleLcdMatrix',
            fontFamilyFallback: const <String>['monospace'],
            bodyColor: p.ink,
            displayColor: p.ink,
          )
          .copyWith(
            displayLarge: rsMatrixStyle(fontSize: 52, color: p.ink),
            headlineMedium: rsMatrixStyle(fontSize: 22, color: p.ink),
            headlineSmall: rsMatrixStyle(fontSize: 18, color: p.ink),
            titleLarge: rsMatrixStyle(fontSize: 18, color: p.ink),
            titleMedium: rsMatrixStyle(fontSize: 15, color: p.ink),
            titleSmall: rsMatrixStyle(fontSize: 13.5, color: p.ink),
            bodyLarge: rsMatrixStyle(
              fontSize: 14,
              color: p.ink,
              letterSpacing: 0.4,
            ),
            bodyMedium: rsMatrixStyle(
              fontSize: 12.5,
              color: p.muted,
              letterSpacing: 0.4,
            ),
            bodySmall: rsMatrixStyle(
              fontSize: 11,
              color: p.muted,
              letterSpacing: 0.3,
            ),
            labelLarge: rsMatrixStyle(fontSize: 14, color: p.ink),
            labelMedium: rsMatrixStyle(fontSize: 12, color: p.ink),
            labelSmall: rsMatrixStyle(fontSize: 10.5, color: p.muted),
          ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.panel,
          foregroundColor: p.ink,
          elevation: 0,
          textStyle: rsMatrixStyle(fontSize: 15, color: p.ink),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
            side: BorderSide(color: p.ink, width: 2.0),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.ink,
          backgroundColor: p.panel,
          textStyle: rsMatrixStyle(fontSize: 14, color: p.ink),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          side: BorderSide(color: borderColor, width: 1.5),
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.ink,
          textStyle: rsMatrixStyle(fontSize: 14, color: p.ink),
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.panel,
        selectedColor: p.inverseBg,
        labelStyle: WidgetStateTextStyle.resolveWith(
          (states) => rsMatrixStyle(
            fontSize: 11.5,
            color: states.contains(WidgetState.selected) ? p.inverseFg : p.ink,
            letterSpacing: 0.4,
          ),
        ),
        secondaryLabelStyle: rsMatrixStyle(
          fontSize: 11.5,
          color: p.inverseFg,
          letterSpacing: 0.4,
        ),
        side: BorderSide(color: borderColor, width: 1.2),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color>(
          (states) {
            if (states.contains(WidgetState.selected)) return p.bg;
            if (states.contains(WidgetState.disabled)) return p.line;
            return p.ink;
          },
        ),
        trackColor: WidgetStateProperty.resolveWith<Color>(
          (states) {
            if (states.contains(WidgetState.selected)) {
              return states.contains(WidgetState.disabled) ? p.line : p.ink;
            }
            return p.panel;
          },
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled) ? p.line : p.ink,
        ),
        trackOutlineWidth: const WidgetStatePropertyAll<double>(2.0),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled) ? p.line : p.ink,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.selected)
              ? p.ink
              : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll<Color>(p.bg),
        side: BorderSide(color: p.ink, width: 1.8),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: p.ink,
        inactiveTrackColor: p.line,
        thumbColor: p.accent,
        overlayColor: p.ink.withValues(alpha: 0.16),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.inverseBg,
        contentTextStyle: rsMatrixStyle(fontSize: 14, color: p.inverseFg),
        actionTextColor: p.inverseFg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: p.bg, width: 2.0),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.bg,
        labelStyle: rsMatrixStyle(fontSize: 13, color: p.muted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: borderColor, width: 1.4),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: borderColor, width: 1.4),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: p.ink, width: 2.0),
        ),
      ),
    );
  }
}
