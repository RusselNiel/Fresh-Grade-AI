import 'dart:math' as math;

import 'package:flutter/material.dart';

class AnimatedBackground extends StatefulWidget {
  const AnimatedBackground({super.key});

  @override
  State<AnimatedBackground> createState() => _AnimatedBackgroundState();
}

class _FloatIcon {
  final IconData icon;
  final double x, size, phase;
  final int cycles;
  const _FloatIcon(this.icon, this.x, this.size, this.phase, this.cycles);
}

class _AnimatedBackgroundState extends State<AnimatedBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  )..repeat();

  static const _icons = [
    _FloatIcon(Icons.eco_rounded, 0.10, 44, 0.00, 1),
    _FloatIcon(Icons.spa_rounded, 0.30, 34, 0.35, 2),
    _FloatIcon(Icons.local_florist_rounded, 0.55, 40, 0.70, 1),
    _FloatIcon(Icons.grass_rounded, 0.75, 46, 0.20, 2),
    _FloatIcon(Icons.eco_rounded, 0.90, 30, 0.55, 1),
    _FloatIcon(Icons.spa_rounded, 0.45, 50, 0.90, 1),
  ];

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _blob(
    double w,
    double h,
    double fx,
    double fy,
    double size,
    Color color,
    double t,
    double speed,
    double phase,
    double opacity,
  ) {
    final dx = math.sin(t * speed + phase) * 70;
    final dy = math.cos(t * speed + phase) * 60;
    return Positioned(
      left: w * fx + dx - size / 2,
      top: h * fy + dy - size / 2,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withValues(alpha: opacity), color.withValues(alpha: 0.0)],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final o = dark ? 0.26 : 0.55;
    final bg = dark
        ? const [Color(0xFF050A07), Color(0xFF0A1710), Color(0xFF10261A)]
        : const [Color(0xFF0B3D1E), Color(0xFF1B5E20), Color(0xFF2E7D32)];

    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        return AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value * 2 * math.pi;
            return Stack(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: bg,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                ),
                _blob(
                  w,
                  h,
                  0.15,
                  0.20,
                  420,
                  const Color(0xFF7CD67C),
                  t,
                  1,
                  0,
                  o,
                ),
                _blob(
                  w,
                  h,
                  0.85,
                  0.30,
                  380,
                  const Color(0xFFFF9F1C),
                  t,
                  2,
                  2,
                  o,
                ),
                _blob(
                  w,
                  h,
                  0.50,
                  0.90,
                  460,
                  const Color(0xFFB6F27A),
                  t,
                  1,
                  4,
                  o,
                ),
                _blob(
                  w,
                  h,
                  0.90,
                  0.85,
                  320,
                  const Color(0xFF3FA34D),
                  t,
                  2,
                  1,
                  o,
                ),
                for (final i in _icons)
                  Builder(
                    builder: (_) {
                      final p = (_c.value * i.cycles + i.phase) % 1.0;
                      return Positioned(
                        left: w * i.x + math.sin(p * 2 * math.pi * 2) * 24,
                        top: h * (1.1 - 1.25 * p),
                        child: Transform.rotate(
                          angle: p * 2 * math.pi,
                          child: Icon(
                            i.icon,
                            size: i.size,
                            color: Colors.white.withValues(alpha: dark ? 0.08 : 0.16),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
