import 'package:flutter/material.dart';

/// Corner radii: panels use [panelRadius], controls inside them [controlRadius].
const panelRadius = 16.0;
const controlRadius = 10.0;

/// Accents. Each is at least 3:1 against white so icons and charts stay visible.
const income = Color(0xFF00A67A);
const expense = Color(0xFFF0592B);
const accentPurple = Color(0xFF8B3DEB);
const accentAmber = Color(0xFFF5A937);

/// Icon or initials color that stays readable on [background].
Color onAccent(Color background) =>
    background.computeLuminance() > 0.35 ? const Color(0xFF14171F) : Colors.white;

ThemeData buildTheme(Brightness b) {
  final light = b == Brightness.light;
  final scheme = ColorScheme.fromSeed(seedColor: income, brightness: b).copyWith(
    primary: light ? const Color(0xFF00795A) : const Color(0xFF3FDDB0),
    primaryContainer: light ? const Color(0xFF00795A) : const Color(0xFF006B50),
    onPrimaryContainer: Colors.white,
    secondaryContainer: light ? const Color(0xFFD5F5EA) : const Color(0xFF17443A),
    onSecondaryContainer: light ? const Color(0xFF004D39) : const Color(0xFFD5F5EA),
    // Page background, panels on it, and quiet fills such as fields and section bands.
    surface: light ? Colors.white : const Color(0xFF101316),
    surfaceContainerLow: light ? Colors.white : const Color(0xFF181C20),
    surfaceContainerHigh: light ? const Color(0xFFF3F4F7) : const Color(0xFF22272C),
    onSurface: light ? const Color(0xFF14171F) : const Color(0xFFECEEF1),
    onSurfaceVariant: light ? const Color(0xFF5F6470) : const Color(0xFFA9AFB9),
    outlineVariant: light ? const Color(0xFFE4E6EB) : const Color(0xFF30363C),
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
      backgroundColor: scheme.surfaceContainerHigh,
      selectedColor: scheme.primary,
      side: BorderSide.none,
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
