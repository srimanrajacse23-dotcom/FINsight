import 'package:flutter/material.dart';

ThemeData nightTheme(ThemeData base) {
  const surface = Color(0xff142c29),
      canvas = Color(0xff091c1a),
      line = Color(0xff34534b);
  const ink = Color(0xfff1f8f5),
      muted = Color(0xffbed2ca),
      mint = Color(0xff99edc5),
      accent = Color(0xff234c40);
  final colors =
      ColorScheme.fromSeed(
        seedColor: mint,
        brightness: Brightness.dark,
      ).copyWith(
        primary: mint,
        onPrimary: canvas,
        surface: surface,
        onSurface: ink,
        onSurfaceVariant: muted,
        secondaryContainer: accent,
        onSecondaryContainer: ink,
        outlineVariant: line,
      );
  final text = base.textTheme.apply(bodyColor: ink, displayColor: ink);
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(18),
    borderSide: const BorderSide(color: line),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colors,
    pageTransitionsTheme: base.pageTransitionsTheme,
    textTheme: text,
    scaffoldBackgroundColor: canvas,
    filledButtonTheme: base.filledButtonTheme,
    outlinedButtonTheme: base.outlinedButtonTheme,
    textButtonTheme: base.textButtonTheme,
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: canvas,
      foregroundColor: ink,
      iconTheme: const IconThemeData(color: mint),
      titleTextStyle: text.titleLarge,
    ),
    dialogTheme: base.dialogTheme.copyWith(backgroundColor: surface),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
      backgroundColor: surface,
      modalBackgroundColor: surface,
    ),
    cardTheme: CardThemeData(
      color: surface,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: line),
        borderRadius: BorderRadius.circular(20),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surface,
      selectedColor: accent,
      labelStyle: const TextStyle(color: ink),
      side: const BorderSide(color: line),
    ),
    listTileTheme: base.listTileTheme.copyWith(
      iconColor: mint,
      titleTextStyle: text.titleMedium,
      subtitleTextStyle: text.bodySmall?.copyWith(color: muted),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      fillColor: surface,
      hintStyle: TextStyle(color: muted),
      enabledBorder: field,
      focusedBorder: field.copyWith(borderSide: const BorderSide(color: mint)),
      floatingLabelStyle: const TextStyle(color: mint),
      prefixIconColor: mint,
      errorStyle: TextStyle(color: colors.error),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: accent,
      labelTextStyle: WidgetStatePropertyAll(
        text.labelSmall?.copyWith(color: ink),
      ),
      iconTheme: const WidgetStatePropertyAll(IconThemeData(color: mint)),
    ),
    navigationRailTheme: base.navigationRailTheme.copyWith(
      backgroundColor: surface,
      indicatorColor: accent,
      selectedLabelTextStyle: const TextStyle(color: mint),
      unselectedLabelTextStyle: const TextStyle(color: muted),
      unselectedIconTheme: const IconThemeData(color: muted),
    ),
    dividerTheme: base.dividerTheme.copyWith(color: line),
    progressIndicatorTheme: base.progressIndicatorTheme.copyWith(
      linearTrackColor: line,
    ),
  );
}
