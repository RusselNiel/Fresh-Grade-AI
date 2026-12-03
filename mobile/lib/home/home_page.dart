import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme_controller.dart';
import 'auth_dialog.dart';
import 'farm_background.dart';

/// Himoa nga false kung dili nimo gusto ang smooth mouse-wheel scrolling.
const kSmoothWheel = true;

// Paste your public Google Drive APK share link here.
const _apkDownloadUrl = 'https://drive.google.com/file/d/1EzQC0wKdJYCiHioxbAP050HMCCXwW1PN/view?usp=sharing';

const _lime = Color(0xFFB5E04B);
const _forest = Color(0xFF0E3B28);

// ---------- Palette (light/dark) ----------
class _Pal {
  final bool d;
  const _Pal(this.d);
  static _Pal of(BuildContext c) =>
      _Pal(Theme.of(c).brightness == Brightness.dark);

  Color get panel => d ? const Color(0xBD0B1610) : const Color(0xDBFFFFFF);
  Color get border => d ? const Color(0x1FFFFFFF) : const Color(0xB3FFFFFF);
  Color get text => d ? const Color(0xFFE9F1EB) : const Color(0xFF14231B);
  Color get sub => d ? const Color(0xFFA3B5A9) : const Color(0xFF51635A);
  Color get accent => d ? const Color(0xFF6FD08C) : const Color(0xFF2E7D32);
  Color get btn => d ? _lime : _forest;
  Color get btnFg => d ? _forest : Colors.white;
  Color get chip => d ? const Color(0xFF16241B) : const Color(0xFFEAF3E4);
}

Color _grade(String g) {
  switch (g) {
    case 'A+ Fresh':
      return const Color(0xFF3DBE6C);
    case 'B+ Neutral':
      return const Color(0xFFE0A81C);
    case 'C+ Rotten':
      return const Color(0xFFE5534B);
    default:
      return Colors.grey;
  }
}

// ---------- Small reusable widgets ----------
class _Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const _Panel({required this.child}) : padding = const EdgeInsets.all(28);

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: p.panel,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _Head extends StatelessWidget {
  final String kicker, title, subtitle;
  const _Head(this.kicker, this.title, this.subtitle);

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    final wide = MediaQuery.of(context).size.width >= 900;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          kicker,
          style: TextStyle(
            color: p.accent,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.4,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          title,
          style: TextStyle(
            color: p.text,
            fontSize: wide ? 34 : 26,
            fontWeight: FontWeight.w800,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: TextStyle(color: p.sub, fontSize: 15, height: 1.5),
        ),
      ],
    );
  }
}

class _Grid extends StatelessWidget {
  final List<Widget> children;
  final int maxCols;
  final double gap;
  const _Grid({required this.children, this.maxCols = 3}) : gap = 16;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final cols = box.maxWidth >= 860
            ? maxCols
            : (box.maxWidth >= 540 ? (maxCols < 2 ? maxCols : 2) : 1);
        final w = (box.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [for (final c in children) SizedBox(width: w, child: c)],
        );
      },
    );
  }
}

class _TwoCol extends StatelessWidget {
  final Widget left, right;
  final double gap;
  const _TwoCol({required this.left, required this.right}) : gap = 28;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= 760) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: left),
              SizedBox(width: gap),
              Expanded(child: right),
            ],
          );
        }
        return Column(
          children: [
            left,
            SizedBox(height: gap),
            right,
          ],
        );
      },
    );
  }
}

/// Fade + slide kung makita na sa screen (smooth reveal while scrolling)
class _Reveal extends StatefulWidget {
  final ScrollController controller;
  final Widget child;
  const _Reveal({required this.controller, required this.child});

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (_shown || !mounted) return;
    final ro = context.findRenderObject();
    if (ro is! RenderBox || !ro.attached) return;
    final top = ro.localToGlobal(Offset.zero).dy;
    if (top < MediaQuery.of(context).size.height * 0.92) {
      widget.controller.removeListener(_check);
      setState(() => _shown = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _shown ? 1 : 0,
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: _shown ? Offset.zero : const Offset(0, 0.06),
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

class _FadeIn extends StatefulWidget {
  final int delay;
  final Widget child;
  const _FadeIn({required this.delay, required this.child});

  @override
  State<_FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<_FadeIn> {
  bool _on = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) setState(() => _on = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _on ? 1 : 0,
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: _on ? Offset.zero : const Offset(0, 0.12),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

class _Bounce extends StatefulWidget {
  final Widget child;
  const _Bounce({required this.child});

  @override
  State<_Bounce> createState() => _BounceState();
}

class _BounceState extends State<_Bounce> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Transform.translate(
        offset: Offset(0, 8 * _c.value),
        child: child,
      ),
      child: widget.child,
    );
  }
}

class _GradeBadge extends StatelessWidget {
  final String grade;
  const _GradeBadge(this.grade);

  @override
  Widget build(BuildContext context) {
    final c = _grade(grade);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        grade,
        style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w800),
      ),
    );
  }
}

// ======================= HOME PAGE =======================
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _sc = ScrollController();
  final _keys = <String, GlobalKey>{
    for (final k in ['features', 'how', 'demo', 'about', 'faq', 'contact'])
      k: GlobalKey(),
  };
  bool _guest = false, _scrolled = false, _mouse = false;
  double _target = 0;
  DateTime _lastWheel = DateTime(2000);

  @override
  void initState() {
    super.initState();
    _sc.addListener(() {
      final s = _sc.offset > 24;
      if (s != _scrolled) setState(() => _scrolled = s);
    });
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  Future<void> _downloadApp() async {
    final uri = Uri.tryParse(_apkDownloadUrl);
    if (uri != null && uri.scheme == 'https' && uri.host == 'drive.google.com') {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank')) return;
      } catch (_) {
        // Show a friendly message if the browser cannot open the link.
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('APK download is currently unavailable.')),
    );
  }

  void _go(String id) {
    if (id == 'download') {
      _downloadApp();
      return;
    }
    if (!_sc.hasClients) return;
    if (id == 'home') {
      _sc.animateTo(
        0,
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeInOutCubic,
      );
      return;
    }
    final ro = _keys[id]?.currentContext?.findRenderObject();
    if (ro == null) return;
    final vp = RenderAbstractViewport.of(ro);
    final off = vp.getOffsetToReveal(ro, 0.0).offset - 96;
    _sc.animateTo(
      off.clamp(0.0, _sc.position.maxScrollExtent).toDouble(),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeInOutCubic,
    );
  }

  void _openAuth({bool register = false}) {
    showAuthDialog(
      context,
      register: register,
      onGuest: _enterGuest,
    );
  }

  void _enterGuest() {
    setState(() => _guest = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Guest mode: explore apple grading features and sample results. Create an account to access scanning and history.',
        ),
      ),
    );
    _go('features');
  }

  void _onPointer(PointerSignalEvent e) {
    if (!kSmoothWheel ||
        !_mouse ||
        e is! PointerScrollEvent ||
        !_sc.hasClients) {
      return;
    }
    final max = _sc.position.maxScrollExtent;
    final now = DateTime.now();
    final base = now.difference(_lastWheel).inMilliseconds > 300
        ? _sc.offset
        : _target;
    _target = (base + e.scrollDelta.dy).clamp(0.0, max).toDouble();
    _lastWheel = now;
    _sc.animateTo(
      _target,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  void _menu() {
    final p = _Pal.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.d ? const Color(0xFF0B1610) : Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          child: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final it in _NavBar.items)
                ListTile(
                  title: Text(
                    it[1],
                    style: TextStyle(
                      color: p.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    if (it[0] == 'download') {
                      _go('download');
                      return;
                    }
                    Future.delayed(
                      const Duration(milliseconds: 250),
                      () { if (mounted) _go(it[0]); },
                    );
                  },
                ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openAuth();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: p.btn,
                    foregroundColor: p.btnFg,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('Log In'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openAuth(register: true);
                  },
                  child: const Text('Register'),
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _enterGuest();
                },
                child: Text(
                  'Continue as guest',
                  style: TextStyle(color: p.sub),
                ),
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    final wide = MediaQuery.of(context).size.width >= 900;
    final pad = wide ? 32.0 : 14.0;

    Widget wrap(Widget child, {String? id}) => Padding(
          padding: EdgeInsets.fromLTRB(pad, 0, pad, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: KeyedSubtree(
                key: id == null ? null : _keys[id],
                child: _Reveal(controller: _sc, child: child),
              ),
            ),
          ),
        );

    return Scaffold(
      backgroundColor: p.d ? const Color(0xFF050A16) : const Color(0xFF5FA8E6),
      body: Stack(
        children: [
          const Positioned.fill(child: FarmBackground()),
          Listener(
            onPointerHover: (e) {
              if (e.kind == PointerDeviceKind.mouse && !_mouse) {
                setState(() => _mouse = true);
              }
            },
            onPointerDown: (e) {
              final m = e.kind == PointerDeviceKind.mouse;
              if (m != _mouse) setState(() => _mouse = m);
            },
            onPointerSignal: _onPointer,
            child: Scrollbar(
              controller: _sc,
              child: SingleChildScrollView(
                controller: _sc,
                physics: (kSmoothWheel && _mouse)
                    ? const NeverScrollableScrollPhysics()
                    : null,
                child: Column(
                  children: [
                    _Hero(
                      wide: wide,
                      onStart: () => _openAuth(),
                      onGuest: _enterGuest,
                    ),
                    wrap(const _FeaturesSection(), id: 'features'),
                    wrap(const _HowSection(), id: 'how'),
                    wrap(_DemoSection(onScan: () => _openAuth()), id: 'demo'),
                    wrap(const _AboutSection(), id: 'about'),
                    wrap(const _FaqSection(), id: 'faq'),
                    wrap(const _ContactSection(), id: 'contact'),
                    wrap(
                      _CtaBand(
                        wide: wide,
                        onStart: () => _openAuth(register: true),
                      ),
                    ),
                    wrap(_Footer(onGo: _go)),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _NavBar(
              wide: wide,
              scrolled: _scrolled,
              guest: _guest,
              onGo: _go,
              onStart: () => _openAuth(),
              onRegister: () => _openAuth(register: true),
              onMenu: _menu,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- Navbar ----------
class _NavBar extends StatelessWidget {
  final bool wide, scrolled, guest;
  final ValueChanged<String> onGo;
  final VoidCallback onStart, onRegister, onMenu;
  const _NavBar({
    required this.wide,
    required this.scrolled,
    required this.guest,
    required this.onGo,
    required this.onStart,
    required this.onRegister,
    required this.onMenu,
  });

  static const items = [
    ['home', 'Home'],
    ['features', 'Features'],
    ['how', 'How it works'],
    ['demo', 'Demo'],
    ['about', 'About'],
    ['contact', 'Contact'],
    ['download', 'Download App'],
  ];

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(wide ? 32 : 12, 10, wide ? 32 : 12, 0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1400),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: scrolled
                        ? p.panel
                        : p.panel.withValues(alpha: p.d ? 0.45 : 0.62),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: p.border),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
                      final desktop = constraints.maxWidth >= 1320 * scale;
                      return Row(
                    children: [
                      Expanded(
                        child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => onGo('home'),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: _lime,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.eco_rounded,
                                color: _forest,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                              'Fresh Grade AI',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.text,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            ),
                          ],
                        ),
                        ),
                      ),
                      if (desktop) ...[
                        for (final it in items)
                          TextButton(
                            onPressed: () => onGo(it[0]),
                            child: Text(
                              it[1],
                              style: TextStyle(
                                color: p.sub,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        if (guest)
                          Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: _lime.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Guest mode',
                              style: TextStyle(
                                color: p.text,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                      IconButton(
                        tooltip: p.d ? 'Light mode' : 'Dark mode',
                        icon: Icon(
                          p.d
                              ? Icons.light_mode_rounded
                              : Icons.dark_mode_rounded,
                          color: p.text,
                        ),
                        onPressed: ThemeController.toggle,
                      ),
                      const SizedBox(width: 4),
                      if (desktop) Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: onStart,
                            child: Text(
                              'Log In',
                              style: TextStyle(
                                color: p.text,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: onRegister,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: p.btn,
                              foregroundColor: p.btnFg,
                              elevation: 0,
                              shape: const StadiumBorder(),
                              padding: EdgeInsets.symmetric(
                                horizontal: wide ? 22 : 14,
                                vertical: 12,
                              ),
                            ),
                            child: const Text(
                              'Register',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      if (!desktop)
                        IconButton(
                          tooltip: 'Menu',
                          icon: Icon(Icons.menu_rounded, color: p.text),
                          onPressed: onMenu,
                        ),
                    ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------- Hero ----------
class _Hero extends StatelessWidget {
  final bool wide;
  final VoidCallback onStart, onGuest;
  const _Hero({
    required this.wide,
    required this.onStart,
    required this.onGuest,
  });

  Widget _badge(IconData i, String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0x40000000),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(i, color: _lime, size: 16),
            const SizedBox(width: 8),
            Text(
              t,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    return Container(
      constraints: BoxConstraints(minHeight: h),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x66000000), Color(0x14000000), Color(0x59000000)],
          stops: [0, 0.5, 1],
        ),
      ),
      padding: EdgeInsets.fromLTRB(wide ? 32 : 20, 110, wide ? 32 : 20, 50),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _FadeIn(
                delay: 0,
                child: _badge(Icons.eco_rounded, 'AI-powered apple quality grading'),
              ),
              const SizedBox(height: 22),
              _FadeIn(
                delay: 120,
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(
                      fontSize: wide ? 64 : 38,
                      fontWeight: FontWeight.w800,
                      height: 1.08,
                      color: Colors.white,
                      shadows: const [
                        Shadow(blurRadius: 18, color: Color(0x59000000)),
                      ],
                    ),
                    children: const [
                      TextSpan(text: 'Discover the quality of your apples\n'),
                      TextSpan(
                        text: 'with AI.',
                        style: TextStyle(color: _lime),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 18),
              _FadeIn(
                delay: 240,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: const Text(
                    'Fresh Grade AI uses artificial intelligence to detect apples and classify their visible quality as Fresh, Neutral, or Rotten. Designed for farmers, vendors, and consumers.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xEBFFFFFF),
                      fontSize: 17,
                      height: 1.55,
                      shadows: [
                        Shadow(blurRadius: 12, color: Color(0x66000000)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 30),
              _FadeIn(
                delay: 360,
                child: Wrap(
                  spacing: 14,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    ElevatedButton(
                      onPressed: onStart,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _lime,
                        foregroundColor: _forest,
                        elevation: 0,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 30,
                          vertical: 18,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Get Started',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(Icons.arrow_forward_rounded, size: 20),
                        ],
                      ),
                    ),
                    OutlinedButton(
                      onPressed: onGuest,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: const Color(0xFF0B1F14),
                        side: const BorderSide(color: Colors.white70),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 30,
                          vertical: 18,
                        ),
                      ),
                      child: const Text(
                        'Continue as guest',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const _FadeIn(
                delay: 460,
                child: Text(
                  'Create an account to scan apples and review your inspection history.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
              const SizedBox(height: 34),
              _FadeIn(
                delay: 560,
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    _badge(Icons.grade_rounded, '3 quality grades'),
                    _badge(Icons.bolt_rounded, 'AI classification'),
                    _badge(Icons.devices_rounded, 'Web & mobile'),
                  ],
                ),
              ),
              const SizedBox(height: 40),
              const _Bounce(
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: Colors.white70,
                  size: 36,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- Features ----------
class _FeaturesSection extends StatelessWidget {
  const _FeaturesSection();

  static const _items = [
    [
      Icons.document_scanner_rounded,
      'AI apple scanning',
      'Use your camera or upload an apple image for inspection.',
    ],
    [
      Icons.grade_rounded,
      'Three quality grades',
      'A+ Fresh, B+ Neutral, and C+ Rotten based on visible apple quality.',
    ],
    [
      Icons.center_focus_strong_rounded,
      'Apple detection',
      'YOLO26n identifies apples and locates them with bounding boxes.',
    ],
    [
      Icons.psychology_rounded,
      'Quality classification',
      'MobileNetV2 analyzes detected apple images for visible quality indicators.',
    ],
    [
      Icons.history_rounded,
      'Scan history',
      'Review previous apple inspections grouped by quality grade.',
    ],
    [
      Icons.insights_rounded,
      'Admin analytics',
      'Administrative monitoring of users, apple scans, and grade distribution.',
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Head(
            'FEATURES',
            'Tools for smarter apple quality inspection',
            'Explore AI-assisted tools for assessing the visible condition of apples.',
          ),
          const SizedBox(height: 24),
          _Grid(
            children: [
              for (final f in _items)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: p.chip,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: p.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(f[0] as IconData, color: p.accent),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        f[1] as String,
                        style: TextStyle(
                          color: p.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        f[2] as String,
                        style: TextStyle(color: p.sub, height: 1.45),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------- How It Works ----------
class _HowSection extends StatelessWidget {
  const _HowSection();

  static const _steps = [
    [
      '01',
      'Take or upload a photo',
      'Capture a clear apple image using your camera or upload an image file.',
    ],
    [
      '02',
      'AI detects and classifies apples',
      'YOLO26n detects apples, then MobileNetV2 classifies each detected apple based on visible quality features.',
    ],
    [
      '03',
      'Review your quality results',
      'View the predicted quality grade and review your saved inspection history.',
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Head(
            'HOW IT WORKS',
            'Three steps to inspect apple quality',
            'A simple workflow for farmers, vendors, and consumers.',
          ),
          const SizedBox(height: 24),
          _Grid(
            maxCols: 3,
            children: [
              for (final s in _steps)
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: p.chip,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s[0],
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        s[1],
                        style: TextStyle(
                          color: p.text,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        s[2],
                        style: TextStyle(color: p.sub, height: 1.45),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------- Demo ----------
class _DemoSection extends StatelessWidget {
  final VoidCallback onScan;
  const _DemoSection({required this.onScan});

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return _Panel(
      child: _TwoCol(
        left: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Head(
              'SAMPLE RESULT',
              'Explore an example apple inspection',
              'This illustrative result shows how an apple quality prediction may appear. It is not a live scan.',
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: onScan,
              style: ElevatedButton.styleFrom(
                backgroundColor: p.btn,
                foregroundColor: p.btnFg,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                shape: const StadiumBorder(),
              ),
              icon: const Icon(Icons.camera_alt_rounded),
              label: const Text(
                'Log In to Scan',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        right: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: p.chip,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Sample: Apple',
                    style: TextStyle(
                      color: p.text,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  const _GradeBadge('A+ Fresh'),
                ],
              ),
              const SizedBox(height: 16),
              LinearProgressIndicator(
                value: 0.92,
                backgroundColor: p.border,
                color: _grade('A+ Fresh'),
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Example confidence',
                    style: TextStyle(color: p.sub, fontSize: 13),
                  ),
                  Text(
                    '92%',
                    style: TextStyle(
                      color: p.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              Row(
                children: [
                  Icon(Icons.center_focus_strong_rounded, color: p.accent, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Detected object: Apple',
                    style: TextStyle(color: p.text, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.check_circle_outline_rounded, color: p.accent, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Predicted grade: A+ Fresh',
                    style: TextStyle(color: p.text, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- About ----------
class _AboutSection extends StatelessWidget {
  const _AboutSection();

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Head(
            'ABOUT US',
            'Making apple quality inspection accessible',
            'Supporting farmers, vendors, and consumers through AI-assisted visual inspection.',
          ),
          const SizedBox(height: 16),
          Text(
            'Fresh Grade AI is an apple quality inspection system that combines YOLO26n object detection with MobileNetV2 image classification. It aims to support quality assessment by identifying apples and categorizing their visible condition as A+ Fresh, B+ Neutral, or C+ Rotten. Results are AI predictions, not guarantees of food safety or internal quality.',
            style: TextStyle(color: p.sub, fontSize: 16, height: 1.6),
          ),
        ],
      ),
    );
  }
}

// ---------- FAQ ----------
class _FaqSection extends StatelessWidget {
  const _FaqSection();

  static const _faqs = [
    [
      'What can Fresh Grade AI scan?',
      'The current system is designed specifically for apples. Other fruits are outside its supported scope.',
    ],
    [
      'Do I need special hardware?',
      'No specialized camera is required. Use a supported device with a camera or upload a clear apple image.',
    ],
    [
      'What do the three quality grades mean?',
      'A+ Fresh indicates visually fresh apples. B+ Neutral indicates visible defects such as bruises or scabs. C+ Rotten indicates visible signs of decay.',
    ],
    [
      'Can the system guarantee that an apple is safe to eat?',
      'No. Predictions are based on visible image features and cannot confirm internal quality or food safety.',
    ],
    [
      'Can I use the app without creating an account?',
      'Yes. Guest mode lets you explore the features and sample results. Sign in to access apple scanning and saved history.',
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Head(
            'FAQ',
            'Frequently asked questions',
            'Everything you need to know about getting started.',
          ),
          const SizedBox(height: 20),
          for (final item in _faqs) ...[
            Text(
              item[0],
              style: TextStyle(
                color: p.text,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              item[1],
              style: TextStyle(color: p.sub, height: 1.5),
            ),
            if (item != _faqs.last) const Divider(height: 28),
          ],
        ],
      ),
    );
  }
}

// ---------- Contact ----------
class _ContactSection extends StatelessWidget {
  const _ContactSection();

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return _Panel(
      child: _TwoCol(
        left: const _Head(
          'CONTACT',
          'Get in touch with our team',
          'For questions, feedback, or project inquiries, contact the Fresh Grade AI team.',
        ),
        right: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.email_outlined, color: p.accent),
              title: Text('Project Inquiries', style: TextStyle(color: p.text)),
              subtitle: Text('Contact the project team', style: TextStyle(color: p.sub)),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.location_on_outlined, color: p.accent),
              title: Text('Institution', style: TextStyle(color: p.text)),
              subtitle: Text('Caraga State University - Cabadbaran Campus', style: TextStyle(color: p.sub)),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- CTA Band ----------
class _CtaBand extends StatelessWidget {
  final bool wide;
  final VoidCallback onStart;
  const _CtaBand({required this.wide, required this.onStart});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(wide ? 40 : 24),
      decoration: BoxDecoration(
        color: _forest,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        children: [
          Text(
            'Ready to inspect your apples?',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: wide ? 28 : 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Create an account to access AI-powered apple inspection and scan history.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xD0FFFFFF), fontSize: 15),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: onStart,
            style: ElevatedButton.styleFrom(
              backgroundColor: _lime,
              foregroundColor: _forest,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              shape: const StadiumBorder(),
            ),
            child: const Text(
              'Create Account',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- Footer ----------
class _Footer extends StatelessWidget {
  final ValueChanged<String> onGo;
  const _Footer({required this.onGo});

  Future<void> _openLegal(BuildContext context, String path) async {
    final uri = Uri.https('fresh-grade-ai.pages.dev', path);
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication,
          webOnlyWindowName: '_blank')) return;
    } catch (_) {
      // Display a message if the link cannot be opened.
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Unable to open the legal page.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _Pal.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              for (final item in _NavBar.items)
                TextButton(
                  onPressed: () => onGo(item[0]),
                  child: Text(
                    item[1],
                    style: TextStyle(color: p.sub, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: () => _openLegal(context, '/privacy'),
                child: Text('Privacy Policy', style: TextStyle(color: p.sub,
                    decoration: TextDecoration.underline)),
              ),
              TextButton(
                onPressed: () => _openLegal(context, '/terms'),
                child: Text('Terms of Service', style: TextStyle(color: p.sub,
                    decoration: TextDecoration.underline)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '© ${DateTime.now().year} Fresh Grade AI. All rights reserved.',
            style: TextStyle(color: p.sub, fontSize: 13),
          ),
        ],
      ),
    );
  }
}