// Material remains available through the Flutter SDK for older toolchains.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

/// Unified color palette for Konni Mart Cam Ranh (pure white canvas + single
/// Konni Crimson brand accent + neutral gray scale).
abstract final class KonniColors {
  static const brand = Color(0xffc8102e);
  static const brandPressed = Color(0xffa60d26);
  static const brandHero = Color(0xff8b0d22);
  static const brandHeroDark = Color(0xff6b0a1a);
  static const brandSoft = Color(0xfffff1f2);
  static const brandBorder = Color(0xfffecdd3);

  static const canvas = Color(0xffffffff);
  static const surfaceStage = Color(0xfff6f7f8);
  static const surfaceSubtle = Color(0xfff9fafb);
  static const surfaceMuted = Color(0xfff3f4f6);

  static const border = Color(0xffe5e7eb);
  static const borderStrong = Color(0xffd1d5db);

  static const ink = Color(0xff111827);
  static const inkSecondary = Color(0xff374151);
  static const inkMuted = Color(0xff6b7280);
  static const inkSubtle = Color(0xff9ca3af);

  static const danger = Color(0xffb91c1c);
  static const dangerSoft = Color(0xfffef2f2);
  static const dangerBorder = Color(0xfffecaca);

  static const success = Color(0xff15803d);
  static const successSoft = Color(0xfff0fdf4);

  static const gold = Color(0xffd97706);
}

/// Consistent corner-radius scale across the entire Mini App.
abstract final class KonniRadius {
  static const double tag = 6.0;
  static const double chip = 8.0;
  static const double control = 10.0;
  static const double card = 12.0;
  static const double productImage = 14.0;
  static const double banner = 20.0;
  static const double sheet = 20.0;
  static const double sheetLarge = 24.0;
}

/// Shared motion durations and curve (respect MediaQuery.disableAnimationsOf).
abstract final class KonniMotion {
  static const fast = Duration(milliseconds: 160);
  static const normal = Duration(milliseconds: 260);
  static const sheet = Duration(milliseconds: 320);
  static const curve = Curves.easeOutCubic;
}

/// Typography helpers using native platform system fonts (SF Pro / Roboto),
/// capped at [FontWeight.w700] with tabular figures for VND prices.
abstract final class KonniText {
  static TextStyle price({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w700,
    Color color = KonniColors.brand,
    TextDecoration? decoration,
  }) =>
      TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        decoration: decoration,
        fontFeatures: const [FontFeature.tabularFigures()],
        height: 1.25,
      );

  static const title = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: KonniColors.ink,
    letterSpacing: -0.2,
    height: 1.3,
  );

  static const section = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    color: KonniColors.ink,
    letterSpacing: -0.1,
    height: 1.35,
  );

  static const body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: KonniColors.inkSecondary,
    height: 1.45,
  );

  static const caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: KonniColors.inkMuted,
    height: 1.4,
  );

  static const label = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
    color: KonniColors.ink,
    height: 1.3,
  );
}

/// Builds the unified Material 3 theme for Konni Mart Mini App.
ThemeData buildKonniTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: KonniColors.brand,
    primary: KonniColors.brand,
    onPrimary: Colors.white,
    surface: KonniColors.canvas,
    onSurface: KonniColors.ink,
    error: KonniColors.danger,
  ).copyWith(
    surfaceContainerLowest: KonniColors.canvas,
    surfaceContainerLow: KonniColors.surfaceSubtle,
    surfaceContainer: KonniColors.surfaceMuted,
    outline: KonniColors.border,
    outlineVariant: KonniColors.border,
  );

  const controlBorder = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(KonniRadius.control)),
  );

  final inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(KonniRadius.control),
    borderSide: const BorderSide(color: KonniColors.border),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: KonniColors.canvas,
    textTheme: const TextTheme(
      titleLarge: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: KonniColors.ink,
        letterSpacing: -0.25,
        height: 1.3,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: KonniColors.ink,
        letterSpacing: -0.1,
        height: 1.35,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: KonniColors.ink,
        height: 1.35,
      ),
      bodyLarge: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        color: KonniColors.ink,
        height: 1.45,
      ),
      bodyMedium: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        color: KonniColors.inkSecondary,
        height: 1.45,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: KonniColors.inkMuted,
        height: 1.4,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: KonniColors.ink,
        height: 1.3,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: KonniColors.inkSecondary,
        height: 1.3,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: KonniColors.inkMuted,
        height: 1.25,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: KonniColors.canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: KonniColors.ink,
      titleTextStyle: TextStyle(
        color: KonniColors.ink,
        fontSize: 17,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.15,
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: KonniColors.border,
      thickness: 1,
      space: 1,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected)
              ? KonniColors.brand
              : KonniColors.borderStrong),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: KonniColors.canvas,
      selectedColor: KonniColors.brandSoft,
      side: const BorderSide(color: KonniColors.border),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KonniRadius.chip),
      ),
      labelStyle: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: KonniColors.ink,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected)
              ? KonniColors.brand
              : Colors.transparent),
      checkColor: const WidgetStatePropertyAll(Colors.white),
      side: const BorderSide(color: KonniColors.inkSubtle, width: 1.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(5),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: KonniColors.canvas,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: KonniColors.canvas,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: KonniColors.borderStrong,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KonniRadius.sheet),
        ),
      ),
      constraints: BoxConstraints(maxWidth: 600),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: KonniColors.ink,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KonniRadius.card),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: KonniColors.surfaceSubtle,
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: inputBorder.copyWith(
        borderSide: const BorderSide(color: KonniColors.ink, width: 1.4),
      ),
      errorBorder: inputBorder.copyWith(
        borderSide: const BorderSide(color: KonniColors.danger),
      ),
      focusedErrorBorder: inputBorder.copyWith(
        borderSide: const BorderSide(color: KonniColors.danger, width: 1.4),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      hintStyle: const TextStyle(
        color: KonniColors.inkSubtle,
        fontSize: 13.5,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: KonniColors.brand,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        shape: controlBorder,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: KonniColors.ink,
        side: const BorderSide(color: KonniColors.borderStrong),
        minimumSize: const Size(0, 48),
        shape: controlBorder,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
