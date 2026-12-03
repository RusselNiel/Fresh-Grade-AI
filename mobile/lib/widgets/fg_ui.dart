import 'package:flutter/material.dart';

// File: mobile/lib/widgets/fg_ui.dart
// Shared UI kit for Fresh Grade AI (dark + neon green).
// Use it in user_home_page.dart AND predict_page.dart.

class C {
  static const accent = Color(0xFF25D162); // neon green
  static const onAccent = Color(0xFF06210F); // text on neon green
  static const bg = Color(0xFF121212);
  static const card = Color(0xFF1D1D1D);
  static const raised = Color(0xFF2B2B2B);
  static const line = Color(0xFF2B2B2B);
  static const muted = Color(0xFF9CA3AF);
}

enum Quality { fresh, neutral, rotten }

extension QualityX on Quality {
  String get label => ['FRESH', 'NEUTRAL', 'ROTTEN'][index];
  String get title => label[0] + label.substring(1).toLowerCase();
  String get meaning =>
      ['Good to eat or sell.', 'Use soon.', 'Do not use.'][index];
  Color get color =>
      const [Color(0xFF25D162), Color(0xFFF5B83D), Color(0xFFFF5A5F)][index];
  Color get bg => color.withOpacity(0.14);
}

// ---------------------------------------------------------------
// Skeleton (shimmer placeholder for loading states)
// ---------------------------------------------------------------
class Skeleton extends StatefulWidget {
  final double? width;
  final double height;
  final double radius;
  const Skeleton({super.key, this.width, this.height = 14, this.radius = 10});

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1300))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          gradient: LinearGradient(
            begin: Alignment(-1.6 + 3.2 * _c.value, 0),
            end: Alignment(-0.6 + 3.2 * _c.value, 0),
            colors: const [C.raised, Color(0xFF3A3A3A), C.raised],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------
// MorphButton: pill button with a morphing arrow.
//  - press  : arrow chip grows and the arrow turns to "up-right"
//  - busy   : the whole button morphs into a small spinner circle
// ---------------------------------------------------------------
class MorphButton extends StatefulWidget {
  final String label;
  final VoidCallback? onTap;
  final bool busy;
  final bool outlined;
  final Color? color;
  final double height;

  const MorphButton({
    super.key,
    required this.label,
    this.onTap,
    this.busy = false,
    this.outlined = false,
    this.color,
    this.height = 54,
  });

  @override
  State<MorphButton> createState() => _MorphButtonState();
}

class _MorphButtonState extends State<MorphButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final h = widget.height;
    final base = widget.color ?? C.accent;
    final fg = widget.outlined ? base : C.onAccent;
    final m = _down ? 2.0 : 5.0;

    return LayoutBuilder(builder: (context, cs) {
      final full = cs.maxWidth.isFinite ? cs.maxWidth : 240.0;
      return Align(
        alignment: Alignment.center,
        child: GestureDetector(
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          onTap: widget.busy ? null : widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            width: widget.busy ? h : full,
            height: h,
            decoration: BoxDecoration(
              color: widget.outlined ? Colors.transparent : base,
              borderRadius: BorderRadius.circular(h / 2),
              border: Border.all(color: base, width: 1.4),
              boxShadow: widget.outlined
                  ? null
                  : [
                      BoxShadow(
                          color: base.withOpacity(0.3),
                          blurRadius: 18,
                          offset: const Offset(0, 6))
                    ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(h / 2),
              child: Stack(alignment: Alignment.center, children: [
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: widget.busy ? 0 : 1,
                  child: OverflowBox(
                    minWidth: full,
                    maxWidth: full,
                    child: Row(children: [
                      Expanded(
                        child: Center(
                          child: Text(widget.label,
                              style: TextStyle(
                                  color: fg,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15)),
                        ),
                      ),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOut,
                        margin: EdgeInsets.all(m),
                        width: h - 2 * m,
                        height: h - 2 * m,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: widget.outlined
                              ? base.withOpacity(0.14)
                              : C.onAccent,
                        ),
                        child: AnimatedRotation(
                          turns: _down ? -0.125 : 0,
                          duration: const Duration(milliseconds: 220),
                          child: Icon(Icons.arrow_forward_rounded,
                              size: 20, color: base),
                        ),
                      ),
                    ]),
                  ),
                ),
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: widget.busy ? 1 : 0,
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: fg),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
    });
  }
}

// ---------------------------------------------------------------
// UploadProgressCard: progress bar + percent + time left.
// Pass progress 0..1 and the time the upload started.
// ---------------------------------------------------------------
class UploadProgressCard extends StatelessWidget {
  final double progress; // 0..1
  final DateTime startedAt;
  final String fileName;
  final VoidCallback? onCancel;

  const UploadProgressCard({
    super.key,
    required this.progress,
    required this.startedAt,
    this.fileName = 'apple.jpg',
    this.onCancel,
  });

  String get _timeLeft {
    if (progress >= 1) return 'Analyzing...';
    final elapsed = DateTime.now().difference(startedAt).inMilliseconds;
    if (progress < 0.03 || elapsed < 400) return 'Calculating...';
    final secs = (elapsed * (1 - progress) / progress / 1000).ceil();
    if (secs < 2) return 'Almost done';
    if (secs < 60) return '${secs}s left';
    return '${secs ~/ 60}m ${secs % 60}s left';
  }

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: C.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: C.line),
      ),
      child: Column(children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
                color: C.accent.withOpacity(0.14),
                borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.image_outlined, color: C.accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13)),
              Text(p >= 1 ? 'Detecting and classifying' : 'Uploading',
                  style: const TextStyle(color: C.muted, fontSize: 11)),
            ]),
          ),
          Text('${(p * 100).round()}%',
              style: const TextStyle(
                  fontWeight: FontWeight.w900, fontSize: 18, color: C.accent)),
          if (onCancel != null)
            IconButton(
              icon: const Icon(Icons.close_rounded, color: C.muted, size: 20),
              onPressed: onCancel,
            ),
        ]),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: p),
            duration: const Duration(milliseconds: 250),
            builder: (_, v, __) => LinearProgressIndicator(
              value: v,
              minHeight: 8,
              backgroundColor: C.raised,
              color: C.accent,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: Text(_timeLeft,
              style: const TextStyle(color: C.muted, fontSize: 11.5)),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------
// FloatingNavBar: floating pill with a raised center action button.
// ---------------------------------------------------------------
class FloatingNavBar extends StatelessWidget {
  final int index; // 0 home, 1 history (anything else = none selected)
  final ValueChanged<int> onTab;
  final VoidCallback onAction;

  const FloatingNavBar({
    super.key,
    required this.index,
    required this.onTab,
    required this.onAction,
  });

  Widget _item(IconData i, String l, int idx) {
    final sel = index == idx;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onTab(idx),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: sel ? C.accent.withOpacity(0.14) : Colors.transparent,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 22, color: sel ? C.accent : C.muted),
          const SizedBox(height: 2),
          Text(l,
              style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: sel ? FontWeight.w800 : FontWeight.w500,
                  color: sel ? C.accent : C.muted)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 14),
        child: SizedBox(
          height: 84,
          child: Stack(
            alignment: Alignment.bottomCenter,
            clipBehavior: Clip.none,
            children: [
              Container(
                height: 66,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: C.card,
                  borderRadius: BorderRadius.circular(33),
                  border: Border.all(color: C.raised),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withOpacity(0.5),
                        blurRadius: 24,
                        offset: const Offset(0, 10)),
                    BoxShadow(
                        color: C.accent.withOpacity(0.08),
                        blurRadius: 30,
                        spreadRadius: 1),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _item(Icons.grid_view_rounded, 'Home', 0),
                    const SizedBox(width: 64),
                    _item(Icons.history_rounded, 'History', 1),
                  ],
                ),
              ),
              Positioned(
                top: 0,
                child: GestureDetector(
                  onTap: onAction,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: C.accent,
                      border: Border.all(color: C.bg, width: 5),
                      boxShadow: [
                        BoxShadow(
                            color: C.accent.withOpacity(0.55),
                            blurRadius: 22,
                            offset: const Offset(0, 6)),
                      ],
                    ),
                    child: const Icon(Icons.apple_rounded,
                        color: C.onAccent, size: 30),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}