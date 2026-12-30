import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Quick to start, gentle to settle. Used for every movement in the app.
const easeOut = Cubic(0.23, 1, 0.32, 1);
const quick = Duration(milliseconds: 200);

/// The app's colours. Blue belongs to the app itself; the [people] colours are
/// only ever used to mean a particular person.
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.page,
    required this.card,
    required this.ink,
    required this.muted,
    required this.line,
    required this.accent,
    required this.button,
    required this.tint,
    required this.thumb,
    required this.barDim,
    required this.night,
    required this.danger,
    required this.people,
  });

  final Color page;
  final Color card;
  final Color ink;
  final Color muted;
  final Color line;

  /// Blue for text, icons and chart bars.
  final Color accent;

  /// Blue behind white text.
  final Color button;
  final Color tint;

  /// Behind the selected choice in a row of choices.
  final Color thumb;
  final Color barDim;

  /// The evening sky behind the house.
  final Color night;
  final Color danger;

  /// Checked for colour-blind safety in this order.
  final List<Color> people;

  static const nightText = Color(0xFFFFFFFF);
  static const nightMuted = Color(0xFFB4C0EC);
  static const nightWall = Color(0xFF2A3C86);
  static const nightRoof = Color(0xFF3B50A6);
  static const nightDark = Color(0xFF1D2B66);

  static const light = Palette(
    page: Color(0xFFF3F4F8),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF141A2E),
    muted: Color(0xFF5B6378),
    line: Color(0xFFE3E6EE),
    accent: Color(0xFF2F55D4),
    button: Color(0xFF2F55D4),
    tint: Color(0xFFE6EBFB),
    thumb: Color(0xFFFFFFFF),
    barDim: Color(0xFFBECAF3),
    night: Color(0xFF17255A),
    danger: Color(0xFFC4302B),
    people: [
      Color(0xFFF47230),
      Color(0xFF00B894),
      Color(0xFFF2A600),
      Color(0xFFEE7FAC),
      Color(0xFF008A17),
      Color(0xFF6A4CE2),
      Color(0xFFEC4647),
    ],
  );

  static const dark = Palette(
    page: Color(0xFF0D1120),
    card: Color(0xFF161C30),
    ink: Color(0xFFECEFF8),
    muted: Color(0xFF9AA3BA),
    line: Color(0xFF262E47),
    accent: Color(0xFF8FA8FF),
    button: Color(0xFF4A68E0),
    tint: Color(0xFF222C4F),
    thumb: Color(0xFF38446D),
    barDim: Color(0xFF34426F),
    night: Color(0xFF17255A),
    danger: Color(0xFFFF8A80),
    people: [
      Color(0xFFE76624),
      Color(0xFF00A888),
      Color(0xFFD28E05),
      Color(0xFFE24D8B),
      Color(0xFF0AAC23),
      Color(0xFF9887EF),
      Color(0xFFEB6263),
    ],
  );

  /// The colour for someone's place in the house; grey past the seventh person,
  /// because more hues than that stop being tellable apart.
  Color person(int index) => index >= 0 && index < people.length ? people[index] : muted;

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension PaletteOf on BuildContext {
  Palette get colors => Theme.of(this).extension<Palette>()!;
  TextTheme get text => Theme.of(this).textTheme;
}

/// Whichever of black or white reads better on [background].
Color inkOn(Color background) =>
    background.computeLuminance() > 0.24 ? const Color(0xFF0B0B0B) : const Color(0xFFFFFFFF);

/// Keeps the clock and battery readable over [top], the colour at the top of the
/// screen. Browsers paint that strip themselves, so they are told the colour.
SystemUiOverlayStyle statusBarOver(Color top) {
  final style = ThemeData.estimateBrightnessForColor(top) == Brightness.dark
      ? SystemUiOverlayStyle.light
      : SystemUiOverlayStyle.dark;
  return kIsWeb ? style.copyWith(statusBarColor: top) : style;
}

/// Phones supply a font. A website has to bring its own.
const _font = kIsWeb ? 'HouseTab' : null;

ThemeData buildTheme(Brightness brightness) {
  final p = brightness == Brightness.light ? Palette.light : Palette.dark;
  final scheme = ColorScheme.fromSeed(seedColor: Palette.light.accent, brightness: brightness).copyWith(
    primary: p.button,
    onPrimary: Colors.white,
    surface: p.card,
    onSurface: p.ink,
    onSurfaceVariant: p.muted,
    outlineVariant: p.line,
    error: p.danger,
  );
  final base = ThemeData(brightness: brightness, colorScheme: scheme, fontFamily: _font);
  final text = base.textTheme
      .copyWith(
        displaySmall: const TextStyle(
          fontSize: 44,
          height: 1.1,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.4,
        ),
        headlineSmall: const TextStyle(
          fontSize: 26,
          height: 1.2,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
        ),
        titleMedium: const TextStyle(
          fontSize: 17,
          height: 1.3,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        bodyLarge: const TextStyle(
          fontSize: 16,
          height: 1.35,
          fontWeight: FontWeight.w500,
          letterSpacing: -0.1,
        ),
        bodyMedium: const TextStyle(fontSize: 15, height: 1.4, letterSpacing: 0),
        bodySmall: const TextStyle(fontSize: 13, height: 1.35, letterSpacing: 0),
        labelLarge: const TextStyle(
          fontSize: 16,
          height: 1.2,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
      )
      .apply(bodyColor: p.ink, displayColor: p.ink, fontFamily: _font);
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color, width: width),
  );

  return base.copyWith(
    extensions: [p],
    scaffoldBackgroundColor: p.page,
    textTheme: text,
    splashFactory: InkSparkle.splashFactory,
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: rounded,
        textStyle: text.labelLarge,
        backgroundColor: p.button,
        foregroundColor: Colors.white,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: rounded,
        side: BorderSide(color: p.line),
        textStyle: text.labelLarge,
        foregroundColor: p.accent,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.accent,
        textStyle: text.labelLarge,
        minimumSize: const Size(48, 48),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: TextStyle(color: p.muted),
      hintStyle: TextStyle(color: p.muted, fontWeight: FontWeight.w400),
      border: border(p.line),
      enabledBorder: border(p.line),
      focusedBorder: border(p.accent, 2),
      errorBorder: border(p.danger),
      focusedErrorBorder: border(p.danger, 2),
      errorMaxLines: 2,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.page,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: text.titleMedium?.copyWith(fontSize: 19),
      contentTextStyle: text.bodyMedium?.copyWith(color: p.muted),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (on) => on.contains(WidgetState.selected) ? Colors.white : p.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (on) => on.contains(WidgetState.selected) ? p.button : p.page,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (on) => on.contains(WidgetState.selected) ? Colors.transparent : p.muted,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: brightness == Brightness.light ? p.ink : const Color(0xFF2B3452),
      contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white),
      actionTextColor: const Color(0xFFA9BBFF),
      shape: rounded,
    ),
  );
}
