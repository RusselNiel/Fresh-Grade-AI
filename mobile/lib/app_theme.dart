import 'package:flutter/material.dart';

/// Colours shared by the mobile app. They mirror the web frontend so both
/// sides of COGNITRIX look like one product.
class AppColors {
  static const green = Color(0xFF3E9E0B);
  static const greenDark = Color(0xFF2B7A06);
  static const greenLight = Color(0xFFE8F4DF);
  static const greenSoft = Color(0xFFA9D783);

  static const bg = Color(0xFFF3F4F2);
  static const border = Color(0xFFE5E8E1);
  static const text = Color(0xFF1C1F1A);
  static const muted = Color(0xFF7A8076);
  static const dark = Color(0xFF1E211C);

  static const amber = Color(0xFFF2B01E);
  static const amberLight = Color(0xFFFFF4D6);
  static const danger = Color(0xFFE5484D);
  static const dangerLight = Color(0xFFFDE8E8);
}

class AppTheme {
  static OutlineInputBorder _border(Color color, [double width = 1]) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.green,
      ).copyWith(primary: AppColors.green),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF6F7F5),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: _border(AppColors.border),
        enabledBorder: _border(AppColors.border),
        focusedBorder: _border(AppColors.green, 1.6),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.green,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.text,
          minimumSize: const Size(0, 48),
          side: const BorderSide(color: AppColors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppColors.green),
      ),
    );
  }
}
