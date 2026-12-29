import 'package:flutter/material.dart';

/// Central FINsight colour palette.
class AppColors {
  AppColors._();

  // Backgrounds & surfaces
  static const Color ivory = Color(0xFFF7F8F4);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color mint = Color(0xFFE1F3E9);
  static const Color mintDeep = Color(0xFFC4EAD7);

  // Brand greens
  static const Color forestDeep = Color(0xFF07372F);
  static const Color forest = Color(0xFF075640);
  static const Color forestMid = Color(0xFF127255);

  // Indicators
  static const Color positive = Color(0xFF146B37);
  static const Color positiveSoft = Color(0xFFDDF3E4);
  static const Color expense = Color(0xFFB42318);
  static const Color expenseSoft = Color(0xFFFDE8E6);

  // Accents
  static const Color gold = Color(0xFFC9A24B);
  static const Color warningText = Color(0xFF755200);
  static const Color goldSoft = Color(0xFFF6E8C3);

  // Text
  static const Color textPrimary = Color(0xFF102C26);
  static const Color textSecondary = Color(0xFF526761);
  static const Color textOnDark = Color(0xFFFFFFFF);
  static const Color textOnDarkMuted = Color(0xFFCFE3D8);

  // Lines
  static const Color border = Color(0xFFDEE6DF);

  // Gradients
  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xff073d34), Color(0xff09634f), Color(0xff03362f)],
    stops: [0, .65, 1],
  );
}
