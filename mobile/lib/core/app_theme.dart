import 'package:flutter/material.dart';
import 'app_colors.dart';

// ======================================================================
// App Theme Configuration (100% BULLETPROOF ZERO RED SCREEN & ZERO ASSERTION)
// File: mobile/lib/core/app_theme.dart
//
// Ang hinungdan sa assertion failed sa material.dart:209:15:
// !(shape != null && borderRadius != null)
//
// Mahitabo kini kung ang CardTheme o ThemeData dunay CardTheme nga
// nagkasumpaki ang Material properties. Ang labing luwas ug 100%
// standard sa Material 3 mao ang pagtangtang sa cardTheme sa ThemeData
// ug paggamit sa default Material 3 tokens, o cardColor ra ang i-specify!
// ======================================================================

class AppTheme {
  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.bgSurface,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.accent,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: AppColors.textHeadline),
        titleTextStyle: TextStyle(
          color: AppColors.textHeadline,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
      cardColor: Colors.white,
    );
  }
}
