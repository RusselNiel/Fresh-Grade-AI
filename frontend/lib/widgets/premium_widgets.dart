import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../app_theme.dart';

/// Frosted-glass panel with organic AgriTech tinting.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius radius;
  final double blur;
  final Gradient? gradient;

  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(24),
    this.radius = const BorderRadius.all(Radius.circular(28)),
    this.blur = 24,
    this.gradient,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: AppTheme.glassTint(context),
            gradient: gradient,
            borderRadius: radius,
            border: Border.all(color: AppTheme.glassBorder(context)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Soft organic blobs — earthy greens and warm golds.
class GradientBlobs extends StatefulWidget {
  final List<Color> colors;

  const GradientBlobs({super.key, required this.colors});

  @override
  State<GradientBlobs> createState() => _GradientBlobsState();
}

class _GradientBlobsState extends State<GradientBlobs>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 20),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(_controller.value);
          return Stack(
            children: [
              _blob(widget.colors[0], const Offset(0.12, 0.18), 360, t),
              _blob(widget.colors[1], const Offset(0.85, 0.3), 440, 1 - t),
              if (widget.colors.length > 2)
                _blob(widget.colors[2], const Offset(0.5, 0.88), 380, t * 0.7),
            ],
          );
        },
      ),
    );
  }

  Widget _blob(Color color, Offset pos, double size, double t) {
    return Align(
      alignment: Alignment(
        pos.dx + (t - 0.5) * 0.05,
        pos.dy + (0.5 - t) * 0.04,
      ),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withValues(alpha: 0.45), Colors.transparent],
          ),
        ),
      ),
    );
  }
}

/// Wraps blobs behind page content.
class BlobBackground extends StatelessWidget {
  final Widget child;
  final List<Color> colors;

  const BlobBackground({
    super.key,
    required this.colors,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: GradientBlobs(colors: colors)),
        child,
      ],
    );
  }
}

/// Organic bento tile with soft accent glow — AgriTech style.
class BentoTile extends StatelessWidget {
  final Widget child;
  final Color accent;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool highlighted;

  const BentoTile({
    super.key,
    required this.child,
    required this.accent,
    this.padding = const EdgeInsets.all(24),
    this.onTap,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(28);

    final content = Container(
      width: double.infinity,
      height: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: highlighted ? accent : AppTheme.surface(context),
        borderRadius: radius,
        border: Border.all(
          color: highlighted ? accent : AppTheme.border(context),
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: highlighted ? 0.3 : 0.08),
            blurRadius: 36,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (!highlighted)
            Positioned(
              top: -36,
              right: -36,
              child: Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      accent.withValues(alpha: 0.18),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          child,
        ],
      ),
    );

    if (onTap == null) return content;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: content,
      ),
    );
  }
}

/// Organic eyebrow pill — leaf icon + earthy label.
class EyebrowPill extends StatelessWidget {
  final String text;
  final IconData icon;

  const EyebrowPill({super.key, required this.text, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.glassTint(context),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppTheme.glassBorder(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.green),
          const SizedBox(width: 7),
          Text(
            text,
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppTheme.text(context),
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}
