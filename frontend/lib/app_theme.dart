import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// AgriTech organic palette — earthy greens, warm creams, nature tones.
class AppColors {
  // Brand — organic sage/forest green (not techy emerald)
  static const green = Color(0xFF4A7C3F);        // forest green
  static const greenBright = Color(0xFF6BAF5B);   // fresh leaf
  static const greenDark = Color(0xFF2D5027);     // deep forest
  static const greenLight = Color(0xFFE8F0E4);    // soft sage tint
  static const greenSoft = Color(0xFFA8CBA0);      // muted sage

  // Warm earthy tones
  static const cream = Color(0xFFFAF7F0);         // warm cream bg
  static const sand = Color(0xFFF0EBDD);          // sand surface
  static const terracotta = Color(0xFFC67B5C);     // terracotta accent
  static const earth = Color(0xFF8B6F47);         // earthy brown
  static const bark = Color(0xFF5C4A3A);          // bark brown

  // Accents
  static const amber = Color(0xFFD4A853);         // harvest gold
  static const amberLight = Color(0xFFFDF3DC);
  static const amberDark = Color(0xFF8A6D1D);
  static const danger = Color(0xFFC44536);         // terracotta red
  static const dangerLight = Color(0xFFFBE9E7);
  static const dangerDark = Color(0xFF8B2D20);

  // Light surfaces — warm editorial cream
  static const bg = Color(0xFFFAF8F3);
  static const surface = Color(0xFFFFFEFC);
  static const surfaceAlt = Color(0xFFF5F1E8);
  static const border = Color(0xFFE8E2D4);
  static const text = Color(0xFF2A2E24);
  static const muted = Color(0xFF7A7568);

  // Dark surfaces — deep forest dark
  static const darkBg = Color(0xFF141811);
  static const darkSurfaceSolid = Color(0xFF1C221A);
  static const darkBorder = Color(0xFF2E382C);
  static const darkText = Color(0xFFECF0E6);
  static const darkMuted = Color(0xFF9CA895);

  // Glass tints
  static const glassLight = Color(0x10000000);
  static const glassDark = Color(0x1AFFFFFF);
  static const glassBorderLight = Color(0x10000000);
  static const glassBorderDark = Color(0x24FFFFFF);
}

/// AgriTech design system — organic, earthy, nature-inspired.
class AppTheme {
  static OutlineInputBorder _border(Color color, [double width = 1]) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  // ---- Typography — editorial serif headlines + clean sans body ---------

  static TextStyle display(BuildContext context, {double size = 56}) {
    return GoogleFonts.playfairDisplay(
      fontSize: size,
      height: 1.08,
      fontWeight: FontWeight.w600,
      color: AppTheme.text(context),
      letterSpacing: -0.5,
    );
  }

  static TextStyle heading(BuildContext context, {double size = 24}) {
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: AppTheme.text(context),
      letterSpacing: -0.3,
    );
  }

  static TextStyle body(BuildContext context, {double size = 15}) {
    return GoogleFonts.inter(
      fontSize: size,
      height: 1.6,
      color: AppTheme.muted(context),
    );
  }

  static TextStyle label(BuildContext context, {double size = 13}) {
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: FontWeight.w600,
      color: AppTheme.text(context),
      letterSpacing: 0.2,
    );
  }

  // ---- Surfaces ---------------------------------------------------------

  static Color text(BuildContext context) =>
      isDark(context) ? AppColors.darkText : AppColors.text;

  static Color muted(BuildContext context) =>
      isDark(context) ? AppColors.darkMuted : AppColors.muted;

  static Color border(BuildContext context) =>
      isDark(context) ? AppColors.darkBorder : AppColors.border;

  static Color surface(BuildContext context) =>
      isDark(context) ? AppColors.darkSurfaceSolid : AppColors.surface;

  static Color surfaceAlt(BuildContext context) =>
      isDark(context) ? const Color(0xFF222A20) : AppColors.surfaceAlt;

  static Color glassTint(BuildContext context) =>
      isDark(context) ? AppColors.glassDark : AppColors.glassLight;

  static Color glassBorder(BuildContext context) =>
      isDark(context) ? AppColors.glassBorderDark : AppColors.glassBorderLight;

  // ---- Theme ------------------------------------------------------------

  static ThemeData build({required bool isDarkMode}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.green,
      brightness: isDarkMode ? Brightness.dark : Brightness.light,
    ).copyWith(
      primary: AppColors.green,
      secondary: AppColors.amber,
      surface: isDarkMode ? AppColors.darkSurfaceSolid : AppColors.surface,
    );

    final bg = isDarkMode ? AppColors.darkBg : AppColors.bg;
    final txt = isDarkMode ? AppColors.darkText : AppColors.text;
    final mutedC = isDarkMode ? AppColors.darkMuted : AppColors.muted;
    final borderC = isDarkMode ? AppColors.darkBorder : AppColors.border;
    final fieldFill = isDarkMode ? const Color(0xFF1F261C) : const Color(0xFFF5F1E8);

    return ThemeData(
      useMaterial3: true,
      brightness: isDarkMode ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: bg,
      colorScheme: scheme,
      textTheme: GoogleFonts.interTextTheme(
        isDarkMode ? ThemeData.dark().textTheme : ThemeData.light().textTheme,
      ).apply(bodyColor: txt, displayColor: txt),
      splashFactory: InkRipple.splashFactory,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fieldFill,
        labelStyle: TextStyle(color: mutedC),
        hintStyle: TextStyle(color: mutedC),
        prefixIconColor: mutedC,
        suffixIconColor: mutedC,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        border: _border(borderC),
        enabledBorder: _border(borderC),
        focusedBorder: _border(AppColors.green, 1.6),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.green,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: txt,
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          side: BorderSide(color: borderC),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.green,
          textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600),
        ),
      ),
      dividerTheme: DividerThemeData(color: borderC, space: 1, thickness: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDarkMode ? const Color(0xFF2A3326) : const Color(0xFF2A2E24),
        contentTextStyle: GoogleFonts.inter(color: Colors.white, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      cardTheme: CardThemeData(
        color: isDarkMode ? AppColors.darkSurfaceSolid : AppColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: borderC),
        ),
      ),
    );
  }

  static ThemeData get light => build(isDarkMode: false);
  static ThemeData get dark => build(isDarkMode: true);

  /// Organic green CTA button.
  static ButtonStyle primaryButton(BuildContext context) {
    return ElevatedButton.styleFrom(
      backgroundColor: AppColors.green,
      foregroundColor: Colors.white,
      elevation: 0,
      minimumSize: const Size(0, 54),
      padding: const EdgeInsets.symmetric(horizontal: 30),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 15),
    );
  }

  /// Dark contrast button (bark brown in light mode).
  static ButtonStyle darkButton(BuildContext context) {
    final dark = isDark(context);
    return ElevatedButton.styleFrom(
      backgroundColor: dark ? AppColors.greenBright : AppColors.bark,
      foregroundColor: Colors.white,
      elevation: 0,
      minimumSize: const Size(0, 54),
      padding: const EdgeInsets.symmetric(horizontal: 30),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 15),
    );
  }
}
