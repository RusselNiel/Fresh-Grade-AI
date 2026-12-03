import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Professional background: farm photo + slow zoom + dark green overlay +
/// soft light glow + gagmay nga abog. Butangi og litrato sa:
///   assets/images/farm_bg.jpg
/// Kung wala pay litrato, gradient nga dark green ang makita (limpyo gihapon).
class FarmBackground extends StatefulWidget {
  const FarmBackground({super.key});

  @override
  State<FarmBackground> createState() => _FarmBackgroundState();
}

class _FarmBackgroundState extends State<FarmBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 60),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    final base = dark
        ? const [Color(0xFF04100A), Color(0xFF0A2216), Color(0xFF123626)]
        : const [Color(0xFF0B2A18), Color(0xFF14432A), Color(0xFF1F6B3F)];

    final overlay = dark
        ? const [Color(0xCC04100A), Color(0x99071A10), Color(0xE604100A)]
        : const [Color(0x990B2A18), Color(0x4D0B2A18), Color(0xB3082012)];

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. gradient base (makita kung wala pay litrato)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: base,
              ),
            ),
          ),

          // 2. litrato + hinay nga zoom
          AnimatedBuilder(
            animation: _c,
            builder: (context, child) {
              final k = 0.5 - 0.5 * math.cos(_c.value * 2 * math.pi);
              return Transform.scale(
                scale: 1.0 + 0.08 * k,
                alignment: Alignment(0.2 * math.sin(_c.value * 2 * math.pi), 0),
                child: child,
              );
            },
            child: Image.asset(
              'assets/images/farm_bg3.jpg',
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),

          // 3. dark green overlay para klaro ang text
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: overlay,
                stops: const [0, 0.5, 1],
              ),
            ),
          ),

          // 4. light glow + abog
          CustomPaint(painter: _AmbientPainter(_c, dark)),
        ],
      ),
    );
  }
}

class _Mote {
  final double x, y, size, phase;
  final int cycles;
  const _Mote(this.x, this.y, this.size, this.phase, this.cycles);
}

class _AmbientPainter extends CustomPainter {
  final Animation<double> anim;
  final bool dark;
  _AmbientPainter(this.anim, this.dark) : super(repaint: anim);

  static const tau = math.pi * 2;

  static final _motes = List.generate(28, (i) {
    final r = math.Random(i * 31 + 7);
    return _Mote(
      r.nextDouble(),
      r.nextDouble(),
      1.2 + r.nextDouble() * 2.2,
      r.nextDouble() * tau,
      1 + r.nextInt(2),
    );
  });

  void _glow(Canvas canvas, Offset c, double radius, Color color) {
    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: c, radius: radius)),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final t = anim.value;
    final big = math.max(w, h);

    _glow(
      canvas,
      Offset(
        w * (0.18 + 0.05 * math.sin(t * tau)),
        h * (0.30 + 0.04 * math.cos(t * tau)),
      ),
      big * 0.45,
      const Color(0xFF9BE15D).withValues(alpha: dark ? 0.08 : 0.12),
    );
    _glow(
      canvas,
      Offset(
        w * (0.85 + 0.04 * math.cos(t * tau)),
        h * (0.18 + 0.05 * math.sin(t * tau)),
      ),
      big * 0.40,
      const Color(0xFFE9B35A).withValues(alpha: dark ? 0.07 : 0.11),
    );

    final p = Paint();
    for (final m in _motes) {
      final y = (m.y - t * m.cycles) % 1.0;
      final x = m.x + math.sin(t * tau * 3 + m.phase) * 0.012;
      final fade = math.sin(y * math.pi);
      p.color = Colors.white.withValues(alpha: (dark ? 0.18 : 0.26) * fade);
      canvas.drawCircle(Offset(x * w, y * h), m.size, p);
    }
  }

  @override
  bool shouldRepaint(covariant _AmbientPainter old) => old.dark != dark;
}
