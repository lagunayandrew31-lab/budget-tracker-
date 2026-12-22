import 'package:flutter/material.dart';

/// Corner radii: panels use [panelRadius], controls inside them [controlRadius].
const panelRadius = 16.0;
const controlRadius = 10.0;

ThemeData buildTheme(Brightness b) {
  final light = b == Brightness.light;
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF1B7F4B), brightness: b).copyWith(
    primary: light ? const Color(0xFF14693D) : const Color(0xFF7FD6A2),
    // The deep green behind the balance and the add button.
    primaryContainer: light ? const Color(0xFF123F2B) : const Color(0xFF1D4D36),
    onPrimaryContainer: Colors.white,
    secondaryContainer: light ? const Color(0xFFD9EBE0) : const Color(0xFF2A3F34),
    onSecondaryContainer: light ? const Color(0xFF123F2B) : const Color(0xFFD9EBE0),
    // Page background, and the panels that sit on it.
    surface: light ? const Color(0xFFF3F6F4) : const Color(0xFF0E1311),
    surfaceContainerLow: light ? Colors.white : const Color(0xFF181F1C),
    onSurface: light ? const Color(0xFF15201A) : const Color(0xFFE6ECE8),
    onSurfaceVariant: light ? const Color(0xFF53605A) : const Color(0xFFA5B2AB),
    outlineVariant: light ? const Color(0xFFDCE3DF) : const Color(0xFF2C3631),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(controlRadius));
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final text = base.textTheme;
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(controlRadius), borderSide: BorderSide(color: c, width: w));

  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: text.copyWith(
      headlineLarge: text.headlineLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.5),
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      titleSmall: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      scrolledUnderElevation: 0,
      backgroundColor: scheme.surface,
      titleTextStyle: text.titleLarge?.copyWith(fontSize: 22, fontWeight: FontWeight.w700, color: scheme.onSurface),
    ),
    filledButtonTheme:
        FilledButtonThemeData(style: FilledButton.styleFrom(shape: shape, minimumSize: const Size(64, 48))),
    textButtonTheme:
        TextButtonThemeData(style: TextButton.styleFrom(shape: shape, minimumSize: const Size(48, 48))),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(shape),
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(panelRadius)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      indicatorColor: scheme.secondaryContainer,
      indicatorShape: shape,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      indicatorColor: scheme.secondaryContainer,
      indicatorShape: shape,
    ),
    chipTheme: ChipThemeData(
      shape: shape,
      backgroundColor: scheme.surfaceContainerLow,
      selectedColor: scheme.primary,
      side: BorderSide(color: scheme.outlineVariant),
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: scheme.surface, showDragHandle: true),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(panelRadius)),
    ),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: shape),
    progressIndicatorTheme: ProgressIndicatorThemeData(linearTrackColor: scheme.outlineVariant),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: border(scheme.outline),
      enabledBorder: border(scheme.outline),
      focusedBorder: border(scheme.primary, 2),
      errorBorder: border(scheme.error),
      focusedErrorBorder: border(scheme.error, 2),
    ),
  );
}
