import 'package:flutter/material.dart';

const ink = Color(0xff191b21);
const cobalt = Color(0xff203fc1);
const paper = Color(0xfffffefa);
const muted = Color(0xff606168);
const linen = Color(0xfff1f0eb);

ThemeData studioTheme() {
  final colors = ColorScheme.fromSeed(seedColor: cobalt).copyWith(
    primary: cobalt,
    onPrimary: Colors.white,
    surface: paper,
    onSurface: ink,
    onSurfaceVariant: muted,
    surfaceContainerHighest: linen,
    secondaryContainer: const Color(0xffe6ecff),
    onSecondaryContainer: cobalt,
    primaryContainer: const Color(0xffe4f3e8),
    onPrimaryContainer: const Color(0xff215236),
    outlineVariant: const Color(0xffdadad6),
  );
  final base = ThemeData(colorScheme: colors);
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)),
  );
  const action = TextStyle(
    fontWeight: FontWeight.w600,
    fontSize: 15,
    letterSpacing: 0,
  );
  const heading = TextStyle(
    fontSize: 25,
    letterSpacing: -0.8,
    fontWeight: FontWeight.w700,
    color: ink,
  );
  return base.copyWith(
    scaffoldBackgroundColor: paper,
    textTheme: base.textTheme.copyWith(
      titleLarge: heading,
      titleMedium: heading.copyWith(fontSize: 18, letterSpacing: -0.35),
      titleSmall: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: ink,
      ),
      bodySmall: const TextStyle(fontSize: 13, height: 1.4, color: muted),
    ),
    appBarTheme: AppBarThemeData(
      backgroundColor: paper,
      foregroundColor: ink,
      scrolledUnderElevation: 0,
      toolbarHeight: 68,
      centerTitle: false,
      titleTextStyle: heading.copyWith(fontSize: 20, letterSpacing: -0.45),
      actionsPadding: const EdgeInsets.only(right: 8),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: shape,
        textStyle: action,
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        minimumSize: const Size.fromHeight(52),
        shape: shape,
        textStyle: action,
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: shape,
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    dialogTheme: const DialogThemeData(shape: shape, backgroundColor: paper),
    inputDecorationTheme: const InputDecorationThemeData(
      filled: true,
      fillColor: linen,
      border: OutlineInputBorder(
        borderSide: BorderSide.none,
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, thickness: 1),
  );
}
