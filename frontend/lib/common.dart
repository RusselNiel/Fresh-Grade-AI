import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_theme.dart';

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

class BrandLogo extends StatelessWidget {
  final bool showName;
  final double size;

  const BrandLogo({super.key, this.showName = true, this.size = 36});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.greenBright, AppColors.greenDark],
            ),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppColors.green.withValues(alpha: 0.35),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(Icons.eco_outlined, color: Colors.white, size: size * 0.55),
        ),
        if (showName) ...[
          const SizedBox(width: 11),
          Text(
            'Cognitrix',
            style: GoogleFonts.playfairDisplay(
              fontSize: size * 0.62,
              fontWeight: FontWeight.w600,
              color: AppTheme.text(context),
              letterSpacing: 0,
            ),
          ),
        ],
      ],
    );
  }
}

/// [grade] is 'A', 'B' or 'Reject'.
class GradeChip extends StatelessWidget {
  final String grade;

  const GradeChip(this.grade, {super.key});

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    String label;

    switch (grade) {
      case 'A':
        bg = AppColors.greenLight;
        fg = AppColors.greenDark;
        label = 'Grade A';
        break;
      case 'B':
        bg = AppColors.amberLight;
        fg = AppColors.amberDark;
        label = 'Grade B';
        break;
      default:
        bg = AppColors.dangerLight;
        fg = AppColors.dangerDark;
        label = 'Reject';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          color: fg,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// A rounded, border card that adapts to the current brightness.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(24),
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: AppTheme.surface(context),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppTheme.border(context)),
      ),
      child: child,
    );
  }
}
