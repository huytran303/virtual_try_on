import 'package:flutter/material.dart';

const ink = Color(0xff16171b);
const accent = Color(0xff284acb);
const paper = Colors.white;
const muted = Color(0xff636670);
const linen = Color(0xfff4f5f7);
const card = Colors.white;
const rule = Color(0xffe2e4e9);
const displayFont = 'Playfair Display';

TextStyle display(double size, {FontWeight weight = FontWeight.w600}) =>
    TextStyle(
      fontFamily: 'Be Vietnam Pro',
      fontSize: size,
      fontWeight: weight,
      letterSpacing: -size * .035,
      height: 1.28,
      color: ink,
    );

ThemeData studioTheme() {
  final colors = ColorScheme.fromSeed(seedColor: accent).copyWith(
    primary: ink,
    onPrimary: Colors.white,
    tertiary: accent,
    onTertiary: Colors.white,
    surface: paper,
    onSurface: ink,
    onSurfaceVariant: muted,
    surfaceContainerLowest: card,
    surfaceContainerLow: card,
    surfaceContainer: card,
    surfaceContainerHigh: card,
    surfaceContainerHighest: linen,
    secondaryContainer: const Color(0xffedf1ff),
    onSecondaryContainer: const Color(0xff1b348d),
    primaryContainer: const Color(0xffe2f0e5),
    onPrimaryContainer: const Color(0xff215236),
    tertiaryContainer: const Color(0xfff3e9d7),
    onTertiaryContainer: const Color(0xff5c4521),
    outline: const Color(0xff868994),
    outlineVariant: rule,
  );
  final base = ThemeData(colorScheme: colors, fontFamily: 'Be Vietnam Pro');
  const rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(10)),
  );
  const action = TextStyle(
    fontFamily: 'Be Vietnam Pro',
    fontWeight: FontWeight.w600,
    fontSize: 15,
    letterSpacing: 0.1,
  );
  OutlineInputBorder field(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderSide: BorderSide(color: color, width: width),
        borderRadius: const BorderRadius.all(Radius.circular(10)),
      );
  return base.copyWith(
    scaffoldBackgroundColor: paper,
    textTheme: base.textTheme.copyWith(
      titleLarge: display(23),
      titleMedium: display(19, weight: FontWeight.w600),
      // copyWith keeps the body font family; a fresh TextStyle would fall back to the system font.
      titleSmall: base.textTheme.titleSmall?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: ink,
      ),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(
        fontSize: 16,
        height: 1.55,
        letterSpacing: 0,
        color: ink,
      ),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(
        fontSize: 14,
        height: 1.5,
        letterSpacing: 0,
        color: ink,
      ),
      bodySmall: base.textTheme.bodySmall?.copyWith(
        fontSize: 13,
        height: 1.45,
        letterSpacing: 0,
        color: muted,
      ),
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: paper,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      toolbarHeight: 60,
      centerTitle: true,
      titleTextStyle: display(18),
      actionsPadding: const EdgeInsets.only(right: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: rounded,
        textStyle: action,
        padding: const EdgeInsets.symmetric(horizontal: 20),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        backgroundColor: card,
        minimumSize: const Size.fromHeight(52),
        shape: rounded,
        side: BorderSide(color: colors.outlineVariant),
        textStyle: action,
        padding: const EdgeInsets.symmetric(horizontal: 16),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: accent, textStyle: action),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: ink),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: rounded,
        backgroundColor: card,
        selectedBackgroundColor: ink,
        selectedForegroundColor: Colors.white,
        side: BorderSide(color: colors.outlineVariant),
        minimumSize: const Size.fromHeight(48),
        textStyle: action.copyWith(fontSize: 14),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: accent,
      strokeCap: StrokeCap.round,
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: accent,
      thumbColor: accent,
      inactiveTrackColor: linen,
    ),
    dialogTheme: const DialogThemeData(shape: rounded, backgroundColor: paper),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ink,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(10)),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      border: field(colors.outlineVariant),
      enabledBorder: field(colors.outlineVariant),
      focusedBorder: field(ink, 1.5),
      errorBorder: field(colors.error),
      focusedErrorBorder: field(colors.error, 1.5),
      floatingLabelStyle: const TextStyle(color: ink),
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, thickness: 1),
  );
}
