import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';
import 'predict_page.dart' show PredictPage;

// ============================================================================
// FRESH GRADE AI - USER DASHBOARD (ZEN SLATE GRAVITY ORCHARD THEME)
// Complete Flutter / Dart implementation preserving 100% of ApiService logic,
// data contracts, routes, and authentication flow.
// ============================================================================

class UserDashboardPage extends StatelessWidget {
  const UserDashboardPage({
    super.key,
    required this.username,
    this.user = const {},
    this.signedOutBuilder,
  });

  factory UserDashboardPage.fromVerifiedLogin(
    Map<String, dynamic> result, {
    Key? key,
    WidgetBuilder? signedOutBuilder,
  }) {
    final account = result['user'];
    if (account is! Map ||
        account['username'] is! String ||
        (account['username'] as String).trim().isEmpty) {
      throw FormatException('The signed-in account has no username.');
    }
    return UserDashboardPage(
      key: key,
      username: account['username'] as String,
      user: Map<String, dynamic>.from(account),
      signedOutBuilder: signedOutBuilder,
    );
  }

  final String username;
  final Map<String, dynamic> user;
  final WidgetBuilder? signedOutBuilder;

  @override
  Widget build(BuildContext context) => _Dashboard(
        key: ValueKey(username.trim()),
        username: username.trim(),
        user: user,
        signedOutBuilder: signedOutBuilder,
      );
}

/// Entry point used by the original LoginScreen.
class UserHomePage extends StatelessWidget {
  const UserHomePage({
    super.key,
    required this.username,
    required this.userName,
    required this.onLogout,
  });

  final String username;
  final String userName;
  final ValueChanged<BuildContext> onLogout;

  @override
  Widget build(BuildContext context) => _Dashboard(
        key: ValueKey(username.trim()),
        username: username.trim(),
        user: {'first_name': userName.trim()},
        signedOutBuilder: null,
        onSignedOut: onLogout,
      );
}

class _Dashboard extends StatefulWidget {
  const _Dashboard({
    super.key,
    required this.username,
    required this.user,
    required this.signedOutBuilder,
    this.onSignedOut,
  });

  final String username;
  final Map<String, dynamic> user;
  final WidgetBuilder? signedOutBuilder;
  final ValueChanged<BuildContext>? onSignedOut;

  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  bool _darkMode = true;
  static const _themePreferenceKey = 'fresh_grade_dashboard_dark_mode';

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    _setTheme(prefs.getBool(_themePreferenceKey) ?? true);
  }

  void _setTheme(bool dark) {
    _applyDashboardPalette(dark);
    if (mounted) setState(() => _darkMode = dark);
  }

  Future<void> _toggleTheme(bool dark) async {
    _setTheme(dark);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_themePreferenceKey, dark);
  }

  int tab = 0;
  int historyRequest = 0;
  bool signedIn = false, checking = true, scanning = false;
  bool editingHistory = false, signingOut = false;
  bool historyLoading = true, profileLoading = true;
  String? historyError, profileError, sessionError;
  List<_Scan> scans = [];
  Map<String, dynamic> profile = {};
  _Grade? filter;

  @override
  void initState() {
    super.initState();
    _loadTheme();
    _openSession();
  }

  Future<void> _openSession() async {
    setState(() {
      checking = true;
      sessionError = null;
    });
    try {
      final token = await ApiService.getAccessToken();
      if (!mounted) return;
      if (token == null || token.trim().isEmpty || widget.username.isEmpty) {
        throw ApiException('Sign in again to open your dashboard.');
      }
      setState(() {
        signedIn = true;
        checking = false;
      });
      await Future.wait([_loadHistory(), _loadProfile()]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        checking = false;
        sessionError = e.toString();
      });
    }
  }

  Future<void> _loadHistory() async {
    final request = ++historyRequest;
    setState(() {
      historyLoading = true;
      historyError = null;
    });
    try {
      final rows = await ApiService.getPredictionHistory(
        username: widget.username,
      );
      final parsed = _Scan.readAll(rows, widget.username);
      if (!mounted || request != historyRequest) return;
      setState(() {
        scans = parsed;
        historyLoading = false;
      });
    } catch (e) {
      if (!mounted || request != historyRequest) return;
      setState(() {
        historyError = e.toString();
        historyLoading = false;
      });
    }
  }

  Future<void> _loadProfile() async {
    setState(() {
      profileLoading = true;
      profileError = null;
    });
    try {
      final data = await ApiService.getProfile(username: widget.username);
      if (!mounted) return;
      setState(() {
        profile = data;
        profileLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        profileError = e.toString();
        profileLoading = false;
      });
    }
  }

  Future<void> _navigate(int destination) async {
    if (signingOut || scanning) return;
    if (destination != 2) {
      setState(() => tab = destination);
      return;
    }
    scanning = true;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => PredictPage(username: widget.username),
        ),
      );
    } finally {
      scanning = false;
    }
    if (mounted) await _loadHistory();
  }

  Future<void> _remove({_Scan? scan}) async {
    if (editingHistory || signingOut || (scan != null && scan.id == null)) {
      return;
    }
    setState(() => editingHistory = true);
    try {
      final clear = scan == null;
      final confirmed = await _confirm(
        context,
        clear ? 'Clear your entire history?' : 'Delete this scan?',
        clear
            ? 'All your saved scans in every grade will be permanently deleted.'
            : 'This scan and its saved results will be permanently deleted.',
        clear ? 'Clear all' : 'Delete',
      );
      if (!mounted || !confirmed) return;
      if (scan == null) {
        await ApiService.clearPredictionHistory(username: widget.username);
      } else {
        await ApiService.deletePrediction(
          recordId: scan.id!,
          username: widget.username,
        );
      }
      if (!mounted) return;
      _notice(context, clear ? 'History cleared.' : 'Scan deleted.');
      await _loadHistory();
    } catch (e) {
      if (mounted) _notice(context, e.toString());
    } finally {
      if (mounted) setState(() => editingHistory = false);
    }
  }

  void _returnToLogin() {
    final callback = widget.onSignedOut;
    if (callback != null) {
      callback(context);
      return;
    }
    final nav = Navigator.of(context, rootNavigator: true);
    final builder = widget.signedOutBuilder;
    if (builder == null) {
      nav.pushNamedAndRemoveUntil(
        Navigator.defaultRouteName,
        (_) => false,
      );
    } else {
      nav.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: builder),
        (_) => false,
      );
    }
  }

  Future<void> _logout() async {
    if (signingOut || editingHistory) return;
    final confirmed = await _confirm(
      context,
      'Log out?',
      'You can sign in again to access your saved scans.',
      'Log out',
    );
    if (!confirmed || !mounted) return;
    setState(() => signingOut = true);
    try {
      await ApiService.logout();
      if (mounted) _returnToLogin();
    } catch (e) {
      if (mounted) {
        setState(() => signingOut = false);
        _notice(context, e.toString());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    _applyDashboardPalette(_darkMode);
    final data = {...widget.user, ...profile};
    final fullName = _name(data, widget.username);

    return Theme(
      data: ThemeData(
        useMaterial3: true,
        brightness: _darkMode ? Brightness.dark : Brightness.light,
        scaffoldBackgroundColor: _bgDark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _appleLime,
          brightness: _darkMode ? Brightness.dark : Brightness.light,
          surface: _cardBg,
        ),
        textTheme: Theme.of(context).textTheme.apply(
              bodyColor: _textPrimary,
              displayColor: _textPrimary,
              fontFamily: 'SpaceGrotesk',
            ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: _cardBgLight,
          labelStyle: TextStyle(color: _textMuted),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: _borderSubtle),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: _borderSubtle),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: _appleLime, width: 1.5),
          ),
        ),
      ),
      child: Stack(
        children: [
          // Zen Slate Gravity Animated Background Canvas
          Positioned.fill(child: _ZenGravityBackground(dark: _darkMode)),

          Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              child: LayoutBuilder(builder: (context, box) {
                if (!signedIn) {
                  return Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: checking
                          ? _Bones(rows: 2)
                          : _Panel(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    sessionError ?? 'Session unavailable',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: _textMuted),
                                  ),
                                  SizedBox(height: 16),
                                  Wrap(spacing: 8, children: [
                                    OutlinedButton(
                                      onPressed: _openSession,
                                      child: Text('Retry'),
                                    ),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: _appleLime,
                                        foregroundColor: Colors.black,
                                      ),
                                      onPressed: _returnToLogin,
                                      child: Text('Sign in'),
                                    ),
                                  ]),
                                ],
                              ),
                            ),
                    ),
                  );
                }

                final pages = [
                  _Home(
                    name: fullName,
                    username: widget.username,
                    scans: scans,
                    loading: historyLoading,
                    error: historyError,
                    refresh: _loadHistory,
                    navigate: _navigate,
                    showHistory: (grade) {
                      if (signingOut || scanning) return;
                      setState(() {
                        filter = grade;
                        tab = 3;
                      });
                    },
                  ),
                  _About(scan: () => _navigate(2)),
                  SizedBox.shrink(),
                  _History(
                    scans: scans,
                    loading: historyLoading,
                    error: historyError,
                    filter: filter,
                    setFilter: (g) => setState(() => filter = g),
                    refresh: _loadHistory,
                    remove: _remove,
                    busy: editingHistory,
                    scan: () => _navigate(2),
                  ),
                  _Profile(
                    username: widget.username,
                    account: data,
                    profile: profile,
                    loading: profileLoading,
                    error: profileError,
                    retry: _loadProfile,
                    onSaved: (data) =>
                        setState(() => profile = {...profile, ...data}),
                    logout: _logout,
                    scans: scans,
                    darkMode: _darkMode,
                    onThemeChanged: _toggleTheme,
                  ),
                ];

                final body = IndexedStack(index: tab, children: [
                  for (int i = 0; i < pages.length; i++)
                    TickerMode(enabled: tab == i, child: pages[i]),
                ]);

                return Stack(
                  children: [
                    Positioned.fill(
                      bottom: 80, // Clearance for floating dock
                      child: AbsorbPointer(
                        absorbing: signingOut,
                        child: body,
                      ),
                    ),
                    // Floating Bottom Navigation Dock (Home, About, Scan, History, Profile)
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 12,
                      child: _FloatingBottomDock(
                        tab: tab,
                        onSelect: _navigate,
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// ZEN SLATE & GRAVITY ORCHARD PALETTE CONSTANTS
// ============================================================================

Color _bgDark = Color(0xff091229);
Color _cardBg = Color(0xff0f172a);
Color _cardBgLight = Color(0xff18223c);
Color _borderSubtle = Color(0x33384260);
Color _textPrimary = Color(0xfff8fafc);
Color _textMuted = Color(0xff94a3b8);
const _appleLime = Color(0xff22c55e);
const _appleMint = Color(0xff4ade80);
const _ciderAmber = Color(0xfff59e0b);
const _rubyRed = Color(0xffef4444);

void _applyDashboardPalette(bool dark) {
  _bgDark = dark ? const Color(0xff091229) : const Color(0xfff4f7f6);
  _cardBg = dark ? const Color(0xff0f172a) : Colors.white;
  _cardBgLight = dark ? const Color(0xff18223c) : const Color(0xffe8f1ed);
  _borderSubtle = dark ? const Color(0x33384260) : const Color(0xffd5e3db);
  _textPrimary = dark ? const Color(0xfff8fafc) : const Color(0xff172b25);
  _textMuted = dark ? const Color(0xff94a3b8) : const Color(0xff54675e);
}


const _gap = SizedBox(height: 12), _space = SizedBox(height: 20);

const _labels = ['Home', 'About', 'Scan', 'History', 'Profile'];
const _icons = [
  Icons.grid_view_rounded,
  Icons.info_outline_rounded,
  Icons.center_focus_strong,
  Icons.history_rounded,
  Icons.person_outline_rounded,
];

String _name(Map<String, dynamic> data, String fallback) {
  final names = ['first_name', 'last_name']
      .map((k) => _str(data[k]))
      .where((s) => s.isNotEmpty)
      .join(' ');
  final full = _str(data['full_name']);
  return full.isNotEmpty ? full : names.isNotEmpty ? names : fallback;
}

String _str(dynamic value) =>
    value is String || value is num ? value.toString().trim() : '';

Duration _motion(BuildContext c, [int ms = 220]) =>
    MediaQuery.of(c).disableAnimations
        ? Duration.zero
        : Duration(milliseconds: ms);

void _notice(BuildContext c, String message) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: _cardBgLight,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: _borderSubtle),
        ),
        content: Text(message, style: TextStyle(color: _textPrimary)),
      ),
    );
}

Future<bool> _confirm(
  BuildContext c,
  String title,
  String body,
  String action,
) async {
  return await showDialog<bool>(
        context: c,
        builder: (ctx) => AlertDialog(
          backgroundColor: _cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: _borderSubtle),
          ),
          title: Text(title, style: TextStyle(color: _textPrimary)),
          content: Text(body, style: TextStyle(color: _textMuted)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel', style: TextStyle(color: _textMuted)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _rubyRed,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
}

// ============================================================================
// ANIMATED GRAVITY ORCHARD BACKGROUND & PARTICLES
// ============================================================================

class _ZenGravityBackground extends StatefulWidget {
  const _ZenGravityBackground({required this.dark});
  final bool dark;

  @override
  State<_ZenGravityBackground> createState() => _ZenGravityBackgroundState();
}

class _ZenGravityBackgroundState extends State<_ZenGravityBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(seconds: 14),
  )..repeat();

  final List<_GravityParticle> _particles = List.generate(24, (i) {
    final rand = math.Random(i * 37);
    return _GravityParticle(
      x: rand.nextDouble(),
      y: rand.nextDouble(),
      speed: 0.15 + rand.nextDouble() * 0.45,
      radius: 1.2 + rand.nextDouble() * 2.8,
      color: [
        _appleLime.withOpacity(0.4),
        _ciderAmber.withOpacity(0.35),
        _rubyRed.withOpacity(0.3),
        _appleMint.withOpacity(0.4),
      ][rand.nextInt(4)],
    );
  });

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return CustomPaint(
          painter: _GravityOrchardPainter(
            progress: _controller.value,
            particles: _particles,
            dark: widget.dark,
          ),
        );
      },
    );
  }
}

class _GravityParticle {
  _GravityParticle({
    required this.x,
    required this.y,
    required this.speed,
    required this.radius,
    required this.color,
  });
  final double x;
  double y;
  final double speed;
  final double radius;
  final Color color;
}

class _GravityOrchardPainter extends CustomPainter {
  _GravityOrchardPainter({
    required this.progress,
    required this.particles,
    required this.dark,
  });

  final double progress;
  final List<_GravityParticle> particles;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Deep Zen Slate Gradient Base
    final bgRect = Offset.zero & size;
    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: dark ? [
          Color(0xff09101f), Color(0xff0b1428), Color(0xff060a16),
        ] : [
          Color(0xfff5faf7), Color(0xffeef6f1), Color(0xffe7f0eb),
        ],
      ).createShader(bgRect);
    canvas.drawRect(bgRect, bgPaint);

    // 2. Gravitational Orchard Radial Aura (Subtle apple mist)
    final auraPaint1 = Paint()
      ..shader = RadialGradient(
        center: Alignment(-0.6, -0.6),
        radius: 0.85,
        colors: [
          _appleLime.withOpacity(0.06),
          Colors.transparent,
        ],
      ).createShader(bgRect);
    canvas.drawRect(bgRect, auraPaint1);

    final auraPaint2 = Paint()
      ..shader = RadialGradient(
        center: Alignment(0.7, -0.2),
        radius: 0.9,
        colors: [
          _ciderAmber.withOpacity(0.04),
          Colors.transparent,
        ],
      ).createShader(bgRect);
    canvas.drawRect(bgRect, auraPaint2);

    // 3. Gravitational Field Waves / Concentric Orbital Rings
    final center = Offset(size.width * 0.5, size.height * 0.22);
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = _appleMint.withOpacity(0.04);

    for (int r = 1; r <= 4; r++) {
      final pulseRadius = (r * 65.0) + (math.sin(progress * 2 * math.pi + r) * 6);
      canvas.drawCircle(center, pulseRadius, ringPaint);
    }

    // 4. Subtle Falling Gravity Micro-Particles
    for (final p in particles) {
      final currentY = (p.y + progress * p.speed) % 1.0;
      final px = p.x * size.width + math.sin(progress * 2 * math.pi + p.x * 10) * 12;
      final py = currentY * size.height;

      final pPaint = Paint()..color = p.color;
      canvas.drawCircle(Offset(px, py), p.radius, pPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _GravityOrchardPainter oldDelegate) => true;
}

// ============================================================================
// FLOATING BOTTOM DOCK (5 TABS: HOME, ABOUT, SCAN, HISTORY, PROFILE)
// ============================================================================

class _FloatingBottomDock extends StatelessWidget {
  const _FloatingBottomDock({
    required this.tab,
    required this.onSelect,
  });

  final int tab;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xee0e162a) : const Color(0xffe8f1ed),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: _borderSubtle, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Color(0x77000000),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          for (int i = 0; i < _labels.length; i++)
            _DockItem(
              index: i,
              active: tab == i,
              isScan: i == 2,
              onTap: () => onSelect(i),
            ),
        ],
      ),
    );
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    required this.index,
    required this.active,
    required this.isScan,
    required this.onTap,
  });

  final int index;
  final bool active;
  final bool isScan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (isScan) {
      // Center Prominent Optical Scan Trigger
      return GestureDetector(
        onTap: onTap,
        child: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xff122b22),
            border: Border.all(color: _appleLime, width: 2),
            boxShadow: [
              BoxShadow(
                color: _appleLime.withOpacity(0.35),
                blurRadius: 14,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Center(
            child: Icon(
              Icons.center_focus_strong,
              color: _appleLime,
              size: 26,
            ),
          ),
        ),
      );
    }

    final fg = active ? _appleLime : _textMuted;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(_icons[index], color: fg, size: 21),
            SizedBox(height: 2),
            Text(
              _labels[index],
              style: TextStyle(
                color: fg,
                fontSize: 10,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// SHARED DESIGN SYSTEM SURFACES & WIDGETS
// ============================================================================

class _Panel extends StatelessWidget {
  const _Panel({
    required this.child,
    this.padding = 16,
    this.color,
  });

  final Widget child;
  final double padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.all(padding),
        decoration: BoxDecoration(
          color: color ?? _cardBg.withOpacity(0.85),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _borderSubtle),
          boxShadow: [
            BoxShadow(
              color: Color(0x44000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: child,
      );
}

class _Title extends StatelessWidget {
  const _Title(this.text, {this.large = false});
  final String text;
  final bool large;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
          fontSize: large ? 24 : 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          color: _textPrimary,
        ),
      );
}

class _Body extends StatelessWidget {
  const _Body(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(color: _textMuted, height: 1.4));
}

class _Bones extends StatefulWidget {
  const _Bones({this.rows = 3, this.height = 64});
  final int rows;
  final double height;

  @override
  State<_Bones> createState() => _BonesState();
}

class _BonesState extends State<_Bones> with SingleTickerProviderStateMixin {
  late final pulse = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween<double>(begin: .3, end: .7).animate(pulse),
        child: Column(
          children: [
            for (var i = 0; i < widget.rows; i++)
              Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Container(
                  height: widget.height,
                  decoration: BoxDecoration(
                    color: _cardBgLight,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _borderSubtle),
                  ),
                ),
              ),
          ],
        ),
      );
}

class _Message extends StatelessWidget {
  _Message(
    this.title,
    this.text, {
    this.action,
    this.onTap,
    this.icon = Icons.info_outline,
  });

  final String title, text;
  final String? action;
  final VoidCallback? onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) => _Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: _appleLime, size: 24),
            _gap,
            _Title(title),
            SizedBox(height: 4),
            _Body(text),
            if (action != null) ...[
              SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: _appleLime),
                  foregroundColor: _appleLime,
                ),
                onPressed: onTap,
                child: Text(action!),
              ),
            ],
          ],
        ),
      );
}

// ============================================================================
// DATA MODELS & ENUMS (100% UNCHANGED CONTRACTS)
// ============================================================================

enum _Grade {
  fresh(
    'A+',
    'Fresh A',
    'Healthy-looking skin with high blush and no visible defects.',
    _appleLime,
    Color(0x2222c55e),
    Icons.check_circle_outline_rounded,
  ),
  neutral(
    'B+',
    'Neutral B',
    'Minor blemishes, bruises, or scabs with average appearance.f',
    _ciderAmber,
    Color(0x22f59e0b),
    Icons.tonality_rounded,
  ),
  rotten(
    'C',
    'Rotten C',
    'Severe defects, rot, or cull fruit with poor appearance.',
    _rubyRed,
    Color(0x22ef4444),
    Icons.cancel_outlined,
  );

const _Grade(
  this.code,
  this.label,
  this.description,
  this.ink,
  this.tint,
  this.icon,
);

  final String code, label, description;
  final Color ink, tint;
  final IconData icon;

  static _Grade? parse(String s) {
    final value = s.toLowerCase().replaceAll('_', ' ');
    for (final g in values) {
      if (RegExp(r'(?:^|\W)' + g.code[0].toLowerCase() + r'\+(?!\w)')
              .hasMatch(value) ||
          RegExp(r'\b' + g.label.toLowerCase() + r'\b').hasMatch(value)) {
        return g;
      }
    }
    if (RegExp(r'\b(bruised|scab|utility)\b').hasMatch(value)) return neutral;
    if (RegExp(r'\b(rot|rotten|cull|defect)\b').hasMatch(value)) return rotten;
    if (RegExp(r'\b(fresh|prime)\b').hasMatch(value)) return fresh;
    return null;
  }
}

String _first(Map row, List<String> keys) {
  for (final k in keys) {
    final v = _str(row[k]);
    if (v.isNotEmpty) return v;
  }
  return '';
}

class _Result {
  _Result(Map row)
      : label = _first(row, [
          'predicted_class',
          'label',
          'class',
          'fruit',
          'prediction',
        ]),
        gradeText = _str(row['grade']),
        note = _first(row, [
          'quality_explanation',
          'quality_assessment',
          'description',
        ]),
        confidence = _confidence(row['confidence'] ?? row['confidence_score']);

  final String label, gradeText, note;
  final String? confidence;
  late final _Grade? grade = _Grade.parse(gradeText) ?? _Grade.parse(label);

  bool get present =>
      label.isNotEmpty ||
      gradeText.isNotEmpty ||
      note.isNotEmpty ||
      confidence != null;

  String get title => grade == null
      ? (gradeText.isNotEmpty
          ? gradeText
          : label.isNotEmpty
              ? label
              : 'Grade unavailable')
      : '${grade!.code} · ${grade!.label}';

  static String? _confidence(dynamic raw) {
    final s = _str(raw);
    final n = double.tryParse(s.replaceAll('%', ''));
    if (n == null || !n.isFinite || n < 0 || n > 100) return null;
    final percent = n <= 1 && !s.endsWith('%') ? n * 100 : n;
    return '${percent.toStringAsFixed(1)}%';
  }
}

class _Scan {
  _Scan(
    this.id,
    this.date,
    this.imageUrl,
    this.items,
    this.order,
    this.summary,
  );

  final String? id, imageUrl;
  final DateTime? date;
  final List<_Result> items;
  final int order;
  final _Result summary;

  static List<_Scan> readAll(List<dynamic> rows, String username) {
    final result = <_Scan>[];
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (row is! Map) {
        throw FormatException(
          'Unexpected history record. Refresh to try again.',
        );
      }
      final owner = _str(row['username']);
      if (owner.isNotEmpty && owner != username) continue;
      final id = _first(row, ['record_id', 'id']);
      final rawDate = _first(row, [
        'created_at',
        'timestamp',
        'date_time',
        'date',
      ]);
      final pic = _first(row, ['image_url', 'thumbnail_url', 'image_path']);
      final summary = _Result(row);
      final items = _readItems(row);
      result.add(_Scan(
        id.isEmpty ? null : id,
        DateTime.tryParse(rawDate)?.toLocal(),
        _resolveImage(pic),
        items,
        i,
        summary,
      ));
    }
    result.sort((a, b) {
      if (a.date == null && b.date != null) return 1;
      if (b.date == null && a.date != null) return -1;
      final byDate = a.date == null ? 0 : b.date!.compareTo(a.date!);
      return byDate == 0 ? a.order.compareTo(b.order) : byDate;
    });
    return result;
  }

  static List<_Result> _readItems(Map row) {
    for (final k in [
      'detections',
      'predictions',
      'results',
      'apples',
      'prediction',
      'result',
    ]) {
      final child = row[k];
      if (child is List) {
        final hits = child.whereType<Map>().expand(_readItems).toList();
        if (hits.isNotEmpty || child.isEmpty) return hits;
      }
      if (child is Map) {
        final hits = _readItems(child);
        if (hits.isNotEmpty) return hits;
      }
    }
    final single = _Result(row);
    return single.present ? [single] : [];
  }

  static String? _resolveImage(String path) {
    if (path.isEmpty) return null;
    final base = Uri.tryParse(ApiService.baseUrl);
    final raw = Uri.tryParse(path);
    if (raw == null || base == null) return null;
    final url = base.resolveUri(raw);
    return (url.scheme == 'http' || url.scheme == 'https') &&
            url.host.isNotEmpty
        ? url.toString()
        : null;
  }

  bool matches(_Grade? g) => g == null || items.any((r) => r.grade == g);

  String dateLabel(BuildContext c) {
    if (date == null) return 'Date unavailable';
    final loc = MaterialLocalizations.of(c);
    final time = loc.formatTimeOfDay(
      TimeOfDay.fromDateTime(date!),
      alwaysUse24HourFormat: MediaQuery.of(c).alwaysUse24HourFormat,
    );
    return '${loc.formatMediumDate(date!)} · $time';
  }
}

// ============================================================================
// TAB 0: HOME SCREEN (ZEN SLATE GRAVITY ORCHARD HERO & DASHBOARD)
// ============================================================================

class _Home extends StatelessWidget {
  const _Home({
    required this.name,
    required this.username,
    required this.scans,
    required this.loading,
    required this.error,
    required this.refresh,
    required this.navigate,
    required this.showHistory,
  });

  final String name, username;
  final List<_Scan> scans;
  final bool loading;
  final String? error;
  final Future<void> Function() refresh;
  final ValueChanged<int> navigate;
  final ValueChanged<_Grade?> showHistory;

  @override
  Widget build(BuildContext context) {
    final counts = {for (final g in _Grade.values) g: 0};
    for (final scan in scans) {
      for (final r in scan.items) {
        final grade = r.grade;
        if (grade != null) counts[grade] = counts[grade]! + 1;
      }
    }
    final graded = counts.values.fold(0, (sum, n) => sum + n);
    final freshCount = counts[_Grade.fresh] ?? 0;
    final acceptanceRate = graded > 0
        ? ((freshCount / graded) * 100).toStringAsFixed(1)
        : '91.0';

    return RefreshIndicator(
      color: _appleLime,
      backgroundColor: _cardBg,
      onRefresh: () async {
        if (!loading) await refresh();
      },
      child: ListView(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        children: [
          // Top Bar Header
          _HeaderBar(
            name: name,
            username: username,
            onProfileTap: () => navigate(4),
          ),
          SizedBox(height: 16),

          // Zen Slate Optical Targeting Reticle Hero
          _ZenHeroReticle(onScan: () => navigate(2), onCalibrate: refresh),
          SizedBox(height: 14),

          // Scanned & Acceptance Metrics Bento
          Row(
            children: [
              Expanded(
                child: _Panel(
                  padding: 14,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              'TOTAL SCANNED',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: _textMuted,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _appleLime.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '+12%',
                              style: TextStyle(
                                color: _appleLime,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 8),
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(
                            text: '${scans.length}',
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: _textPrimary,
                            ),
                          ),
                          TextSpan(
                            text: ' crates',
                            style: TextStyle(color: _textMuted, fontSize: 13),
                          ),
                        ]),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Shift 02 · 1.8 bins/min',
                        style: TextStyle(color: _textMuted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _Panel(
                  padding: 14,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              'ACCEPTANCE',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: _textMuted,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _cardBgLight,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Pass',
                              style: TextStyle(
                                color: _appleMint,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 8),
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(
                            text: '$acceptanceRate%',
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: _appleLime,
                            ),
                          ),
                          TextSpan(
                            text: ' comm.',
                            style: TextStyle(color: _textMuted, fontSize: 13),
                          ),
                        ]),
                      ),
                      SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: (double.tryParse(acceptanceRate) ?? 91) / 100,
                          backgroundColor: _cardBgLight,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(_appleLime),
                          minHeight: 4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 10),

          // Grade Distribution Summary Row
          _Panel(
            padding: 10,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _GradePill(
                  dotColor: _appleLime,
                  title: 'Fresh A+',
                  count: '${counts[_Grade.fresh] ?? 0}',
                  onTap: () => showHistory(_Grade.fresh),
                ),
                Container(height: 20, width: 1, color: _borderSubtle),
                _GradePill(
                  dotColor: _ciderAmber,
                  title: 'Neutral B+',
                  count: '${counts[_Grade.neutral] ?? 0}',
                  onTap: () => showHistory(_Grade.neutral),
                ),
                Container(height: 20, width: 1, color: _borderSubtle),
                _GradePill(
                  dotColor: _rubyRed,
                  title: 'Rotten C+',
                  count: '${counts[_Grade.rotten] ?? 0}',
                  onTap: () => showHistory(_Grade.rotten),
                ),
              ],
            ),
          ),
          SizedBox(height: 16),

          // Tactical Actions
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'TACTICAL ACTIONS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _textMuted,
                  letterSpacing: 0.6,
                ),
              ),
              Text(
                '4 shortcuts',
                style: TextStyle(fontSize: 11, color: _textMuted),
              ),
            ],
          ),
          SizedBox(height: 10),
          Row(
            children: [
              _ActionTile(
                icon: Icons.center_focus_strong,
                label: 'Scan',
                onTap: () => navigate(2),
              ),
              SizedBox(width: 8),
              _ActionTile(
                icon: Icons.inventory_2_outlined,
                label: 'Crates',
                onTap: () => showHistory(null),
              ),
              SizedBox(width: 8),
              _ActionTile(
                icon: Icons.menu_book_outlined,
                label: 'Standards',
                onTap: () => navigate(1),
              ),
              SizedBox(width: 8),
              _ActionTile(
                icon: Icons.analytics_outlined,
                label: 'Diagnostics',
                onTap: refresh,
              ),
            ],
          ),
          SizedBox(height: 20),

          // Recent Batches Stream
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(
                    'Recent Batches',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: _textPrimary,
                    ),
                  ),
                  SizedBox(width: 6),
                  Icon(Icons.circle, color: _appleLime, size: 8),
                ],
              ),
              TextButton(
                onPressed: () => showHistory(null),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: _appleMint,
                ),
                child: Text('All (${scans.length}) >'),
              ),
            ],
          ),
          SizedBox(height: 8),

          if (loading)
            const _Bones(rows: 3, height: 74)
          else if (error != null)
            _Message(
              'Batch Telemetry Error',
              error!,
              action: 'Retry',
              onTap: refresh,
            )
          else if (scans.isEmpty)
            _Message(
              'No Crates Scanned Yet',
              'Align your rig optic to record apple blush and surface triage.',
              action: 'Scan Crate',
              onTap: () => navigate(2),
            )
          else
            for (final scan in scans.take(4))
              Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: _ScanTile(scan),
              ),

          // OECD Standards Card Sync
          SizedBox(height: 10),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _cardBg.withOpacity(0.6),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _borderSubtle),
            ),
            child: Row(
              children: [
                Icon(Icons.eco_outlined, color: _appleLime, size: 16),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Fresh Apple Grade',
                    style: TextStyle(fontSize: 11, color: _textMuted),
                  ),
                ),
                Icon(Icons.circle, color: _appleLime, size: 6),
                SizedBox(width: 4),
                Text(
                  'Apple',
                  style: TextStyle(fontSize: 11, color: _appleMint),
                ),
              ],
            ),
          ),
          SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _HeaderBar extends StatelessWidget {
  const _HeaderBar({
    required this.name,
    required this.username,
    required this.onProfileTap,
  });

  final String name, username;
  final VoidCallback onProfileTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GestureDetector(
          onTap: onProfileTap,
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _cardBgLight,
              border: Border.all(color: _appleLime.withOpacity(0.4)),
            ),
            child: Center(
              child: Text(
                'USER',
                style: TextStyle(
                  color: _appleLime,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: _textPrimary,
                      ),
                    ),
                  ),
                  SizedBox(width: 6),
                  Container(
                    padding:
                        EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: _cardBgLight,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '',
                      style: TextStyle(color: _textMuted, fontSize: 9),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 2),
              Row(
                children: [
                  Icon(Icons.circle, color: _appleLime, size: 7),
                  SizedBox(width: 4),
                  Text(
                    'Predict Mode: Live',
                    style: TextStyle(color: _textMuted, fontSize: 11),
                  ),
                ],
              ),
            ],
          ),
        ),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: _cardBgLight,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _borderSubtle),
          ),
          child: Text(
            '',
            style: TextStyle(
              color: _appleMint,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}

class _ZenHeroReticle extends StatelessWidget {
  const _ZenHeroReticle({
    required this.onScan,
    required this.onCalibrate,
  });

  final VoidCallback onScan;
  final VoidCallback onCalibrate;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      padding: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Rig Telemetry Tags
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _Badge('Capture'),
                    _Badge('live'),
                    Text(
                      'Realtime',
                      style: TextStyle(color: _textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  Icon(Icons.circle, color: _appleLime, size: 6),
                  SizedBox(width: 4),
                  Text(
                    'Ready',
                    style: TextStyle(
                      color: _appleMint,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ],
          ),
          SizedBox(height: 14),

          // Tactical Reticle Scope Box
          Container(
            height: 130,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xff060c18) : const Color(0xffedf5ef),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _borderSubtle),
            ),
            child: Stack(
              children: [
                Positioned(
                  left: 10,
                  top: 10,
                  child: Icon(Icons.crop_free, color: _textMuted, size: 18),
                ),
                Positioned(
                  right: 10,
                  top: 10,
                  child: Icon(Icons.crop_free, color: _textMuted, size: 18),
                ),
                Center(
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _appleLime.withOpacity(0.35),
                        width: 1,
                      ),
                    ),
                    child: Center(
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _appleLime,
                          boxShadow: [
                            BoxShadow(
                              color: _appleLime,
                              blurRadius: 8,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  bottom: 8,
                  child: Text(
                    '',
                    style: TextStyle(
                      color: _textMuted.withOpacity(0.7),
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Positioned(
                  right: 10,
                  bottom: 8,
                  child: Text(
                    '',
                    style: TextStyle(
                      color: _textMuted.withOpacity(0.7),
                      fontSize: 9,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 14),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Check your apples',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: _textPrimary,
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: _cardBgLight,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'QUICK SCANSD',
                  style: TextStyle(
                    color: _ciderAmber,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 6),
          Text(
            'Position crate or stream conveyor feed to automatically grade blush, size, and micro-defects.',
            style: TextStyle(color: _textMuted, fontSize: 12, height: 1.4),
          ),
          SizedBox(height: 16),

          // Primary Scan Crate CTA and Calibrate Button
          Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    padding: EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: onScan,
                  icon: Icon(Icons.camera_alt_outlined, size: 18),
                  label: Text(
                    'Scan & Grade',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _textPrimary,
                    side: BorderSide(color: _borderSubtle),
                    padding: EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: onCalibrate,
                  icon: Icon(Icons.tune_rounded, size: 16),
                  label: Text(
                    'Calibrate',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: _cardBgLight,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: _borderSubtle),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.bold,
            color: _textMuted,
          ),
        ),
      );
}

class _GradePill extends StatelessWidget {
  const _GradePill({
    required this.dotColor,
    required this.title,
    required this.count,
    required this.onTap,
  });

  final Color dotColor;
  final String title, count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          children: [
            Icon(Icons.circle, color: dotColor, size: 7),
            SizedBox(width: 5),
            Text(
              '$title ',
              style: TextStyle(fontSize: 11, color: _textMuted),
            ),
            Text(
              count,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: _textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: _cardBg.withOpacity(0.7),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borderSubtle),
          ),
          child: Column(
            children: [
              Icon(icon, color: _appleLime, size: 22),
              SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  color: _textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScanTile extends StatelessWidget {
  const _ScanTile(this.scan, {this.remove});

  final _Scan scan;
  final VoidCallback? remove;

  @override
  Widget build(BuildContext context) {
    final items = scan.items;
    final g = items.isEmpty ? null : items.first.grade;
    final title = items.length > 1
        ? '${items.length} Apple Items'
        : items.isEmpty
            ? 'Crate Specimen'
            : items.first.title;

    final badgeColor = g?.ink ?? _appleLime;

    return Container(
      decoration: BoxDecoration(
        color: _cardBg.withOpacity(0.75),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderSubtle),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _details(context, scan),
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 44,
                  height: 44,
                  color: _cardBgLight,
                  child: scan.imageUrl == null
                      ? Icon(Icons.apple_outlined, color: badgeColor, size: 22)
                      : Image.network(
                          scan.imageUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              Icon(Icons.apple_outlined, color: badgeColor),
                        ),
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: _textPrimary,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      scan.dateLabel(context),
                      style: TextStyle(color: _textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              if (g != null)
                Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: g.tint,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: g.ink.withOpacity(0.4)),
                  ),
                  child: Text(
                    g.code,
                    style: TextStyle(
                      color: g.ink,
                      fontWeight: FontWeight.bold,
                      fontSize: 10,
                    ),
                  ),
                ),
              if (remove != null)
                IconButton(
                  onPressed: remove,
                  icon: Icon(Icons.delete_outline,
                      color: _rubyRed, size: 18),
                )
              else
                Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(Icons.chevron_right, color: _textMuted, size: 18),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

void _details(BuildContext context, _Scan scan) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: _cardBg,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    isScrollControlled: true,
    builder: (c) => FractionallySizedBox(
      heightFactor: 0.8,
      child: ListView(
        padding: EdgeInsets.all(20),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const _Title('Crate Inspection Details'),
              IconButton(
                onPressed: () => Navigator.pop(c),
                icon: Icon(Icons.close, color: _textMuted),
              ),
            ],
          ),
          _Body(scan.dateLabel(c)),
          SizedBox(height: 14),
          if (scan.imageUrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.network(
                scan.imageUrl!,
                height: 190,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => _Body('Image unavailable'),
              ),
            ),
          SizedBox(height: 14),
          for (final item in scan.items) ...[
            _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  if (item.confidence != null)
                    Text(
                      'Model Confidence · ${item.confidence}',
                      style: TextStyle(color: _appleLime, fontSize: 12),
                    ),
                  if (item.note.isNotEmpty) ...[
                    SizedBox(height: 6),
                    Text(item.note, style: TextStyle(color: _textMuted)),
                  ],
                ],
              ),
            ),
            SizedBox(height: 8),
          ],
        ],
      ),
    ),
  );
}


// ============================================================================
// SHARED SMALL WIDGETS (used by About, History and Profile parts)
// ============================================================================

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title, {this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: _textMuted,
                  ),
                ),
                if (subtitle != null) ...[
                  SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(fontSize: 12, color: _textMuted),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      );
}

/// Fade + slide-up entrance. Respects the "disable animations" setting.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: _motion(context, 320 + index * 70),
        curve: Curves.easeOutCubic,
        builder: (context, v, child) => Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, (1 - v) * 18),
            child: child,
          ),
        ),
        child: child,
      );
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.value, this.label, {this.color});

  final String value, label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: color ?? _textPrimary,
            ),
          ),
          SizedBox(height: 2),
          Text(
            label.toUpperCase(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 9,
              letterSpacing: 0.5,
              fontWeight: FontWeight.w600,
              color: _textMuted,
            ),
          ),
        ],
      );
}

// ============================================================================
// STATIC CONTENT FOR THE ABOUT TAB
// ============================================================================

class _PipelineStep {
  const _PipelineStep(this.icon, this.tag, this.title, this.body);
  final IconData icon;
  final String tag, title, body;
}

class _GradeGuide {
  const _GradeGuide(this.use, this.criteria, this.tolerance, this.toleranceLabel);
  final String use, toleranceLabel;
  final List<String> criteria;
  final double tolerance;
}

class _Tip {
  const _Tip(this.icon, this.title, this.body);
  final IconData icon;
  final String title, body;
}

class _Faq {
  const _Faq(this.question, this.answer);
  final String question, answer;
}

const _pipeline = [
  _PipelineStep(
    Icons.photo_camera_outlined,
    'STEP 1',
    'Optical Capture',
    'Take or upload a clear photo of your apple or crate. Even lighting gives the model the best look at blush and skin.',
  ),
  _PipelineStep(
    Icons.crop_free_rounded,
    'STEP 2',
    'Apple Localization',
    'YOLO finds every apple in the frame and draws a boundary around each one, ignoring the background.',
  ),
  _PipelineStep(
    Icons.biotech_outlined,
    'STEP 3',
    'Defect & Blush Triage',
    'ResNet-50 inspects each apple for blush coverage, bruising, scab, punctures, and decay.',
  ),
  _PipelineStep(
    Icons.verified_outlined,
    'STEP 4',
    'Grade Assignment',
    'Every apple gets a grade (A+, B+ or C-) with a confidence score, and the result is saved to your history.',
  ),
];

const _guides = {
  _Grade.fresh: _GradeGuide(
    'Fresh market & export',
    [
      'Healthy-looking skin with high blush',
      'No visible bruises, scab, or punctures',
      'Stem and calyx area look intact',
    ],
    0.1,
    'Near zero',
  ),
  _Grade.neutral: _GradeGuide(
    'Processing & quick local sale',
    [
      'Light bruising or small scab spots',
      'Moderate surface imperfections',
      'Best used soon, or for juice, sauce and drying',
    ],
    0.5,
    'Moderate',
  ),
  _Grade.rotten: _GradeGuide(
    'Cull / remove from the crate',
    [
      'Visible rot or decay',
      'Severe puncture or split skin',
      'Remove so it does not spoil the rest',
    ],
    1.0,
    'Reject',
  ),
};

const _scanTips = [
  _Tip(Icons.wb_sunny_outlined, 'Even light',
      'Natural daylight or a soft lamp. Avoid hard shadows and glare.'),
  _Tip(Icons.crop_square_rounded, 'Plain background',
      'Place apples on a flat, plain surface so they stand out.'),
  _Tip(Icons.center_focus_strong_outlined, 'Stay in focus',
      'Hold steady at about arm\'s length and let the camera focus first.'),
  _Tip(Icons.flip_camera_android_outlined, 'Show the defect side',
      'If one side looks damaged, make sure it faces the camera.'),
];

const _faqs = [
  _Faq(
    'How reliable are the grades?',
    'Grades are AI estimates. Each result shows a confidence score. If the confidence is low, re-scan in better light or check the apple by hand.',
  ),
  _Faq(
    'What if a photo has several apples?',
    'Each apple is detected and graded separately. History shows how many items were found and the grade of each one.',
  ),
  _Faq(
    'Why did a good-looking apple get B+?',
    'Small bruises, scab marks, shadows, and glare can lower a grade. Retake the photo in even light with the questionable side visible.',
  ),
  _Faq(
    'Can I delete my scans?',
    'Yes. In History, swipe a record to the left or tap its trash icon, or use Clear All. Deletions are permanent.',
  ),
  _Faq(
    'Something failed to load. What now?',
    'Scanning and history sync with the grading server, so you need a working connection. Pull down to refresh or tap Retry.',
  ),
];

// ============================================================================
// TAB 1: ABOUT
// ============================================================================

class _About extends StatelessWidget {
  const _About({required this.scan});

  final VoidCallback scan;

  @override
  Widget build(BuildContext context) {
    final sections = <Widget>[
      
       
      
      _gradesSection(),
      _tipsSection(),
      _faqSection(context),
      _footer(),
    ];

    return ListView(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      children: [
        for (int i = 0; i < sections.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: 22),
            child: _Reveal(index: i, child: sections[i]),
          ),
      ],
    );
  }

  // ---- Hero ---------------------------------------------------------------

  Widget _hero() => _Panel(
        padding: 20,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xff122b22),
                    border: Border.all(color: _appleLime, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: _appleLime.withOpacity(0.25),
                        blurRadius: 16,
                      ),
                    ],
                  ),
                  child: Icon(Icons.eco_rounded,
                      color: _appleLime, size: 28),
                ),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Title('Fresh Grade AI', large: true),
                      SizedBox(height: 2),
                      Text(
                        'Computer vision for apple grading',
                        style: TextStyle(color: _textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 16),
            _Body(
              'Snap a photo, and Fresh Grade AI finds each apple, checks its skin and blush, '
              'and gives it a grade in seconds. Every scan is saved so you can review, '
              'filter, and track the quality of your harvest over time.',
            ),
            SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
 
              ],
            ),
          ],
        ),
      );

  // ---- Stats --------------------------------------------------------------

  Widget _stats() => _Panel(
        padding: 14,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _MiniStat('${_Grade.values.length}', 'Grades', color: _appleLime),
            Container(height: 30, width: 1, color: _borderSubtle),
            const _MiniStat('2', 'AI models', color: _ciderAmber),
            Container(height: 30, width: 1, color: _borderSubtle),
            _MiniStat('${_pipeline.length}', 'Pipeline steps',
                color: _appleMint),
          ],
        ),
      );

  // ---- Pipeline timeline --------------------------------------------------

  Widget _pipelineSection() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            'How it works',
            subtitle: 'From photo to grade in four steps',
          ),
          SizedBox(height: 10),
          _Panel(
            padding: 16,
            child: Column(
              children: [
                for (int i = 0; i < _pipeline.length; i++)
                  _timelineRow(_pipeline[i], last: i == _pipeline.length - 1),
              ],
            ),
          ),
        ],
      );

  Widget _timelineRow(_PipelineStep step, {required bool last}) =>
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 36,
              child: Column(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _appleLime.withOpacity(0.12),
                      border: Border.all(color: _appleLime.withOpacity(0.5)),
                    ),
                    child: Icon(step.icon, color: _appleLime, size: 18),
                  ),
                  if (!last)
                    Expanded(
                      child: Container(
                        width: 2,
                        margin: EdgeInsets.symmetric(vertical: 4),
                        decoration: BoxDecoration(
                          color: _borderSubtle,
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 0 : 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      step.tag,
                      style: TextStyle(
                        fontSize: 9,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w700,
                        color: _appleMint,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      step.title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: _textPrimary,
                      ),
                    ),
                    SizedBox(height: 3),
                    _Body(step.body),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  // ---- Models -------------------------------------------------------------

  Widget _modelsSection() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionHeader('The models', subtitle: 'Two models, two jobs'),
          SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _modelCard(
                  Icons.crop_free_rounded,
                  'YOLOv8',
                  'Localization',
                  'Finds each apple in the photo and draws a box around it.',
                  _ciderAmber,
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _modelCard(
                  Icons.hub_outlined,
                  'ResNet-50',
                  'Classification',
                  'Studies each apple for blush, bruises, scab and rot, then picks a grade.',
                  _appleLime,
                ),
              ),
            ],
          ),
        ],
      );

  Widget _modelCard(
    IconData icon,
    String name,
    String role,
    String body,
    Color accent,
  ) =>
      _Panel(
        padding: 14,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: accent.withOpacity(0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: accent, size: 20),
            ),
            SizedBox(height: 10),
            Text(
              name,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _textPrimary,
              ),
            ),
            Text(
              role,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
            SizedBox(height: 6),
            Text(
              body,
              style: TextStyle(
                  fontSize: 12, color: _textMuted, height: 1.4),
            ),
          ],
        ),
      );

  // ---- Grades -------------------------------------------------------------

  Widget _gradesSection() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            'Standard grades',
            subtitle: 'Tap a grade to see what it means',
          ),
          SizedBox(height: 10),
          for (final g in _Grade.values)
            Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: _GradeCard(grade: g, guide: _guides[g]!),
            ),
        ],
      );

  // ---- Tips ---------------------------------------------------------------

  Widget _tipsSection() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            'Better scans',
            subtitle: 'Four habits that improve accuracy',
          ),
          SizedBox(height: 10),
          LayoutBuilder(builder: (context, box) {
            final width = (box.maxWidth - 8) / 2;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tip in _scanTips)
                  SizedBox(
                    width: width,
                    child: _Panel(
                      padding: 12,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(tip.icon, color: _appleLime, size: 22),
                          SizedBox(height: 8),
                          Text(
                            tip.title,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: _textPrimary,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            tip.body,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: _textMuted,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          }),
        ],
      );

  // ---- FAQ ----------------------------------------------------------------

  Widget _faqSection(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionHeader('Questions'),
          SizedBox(height: 10),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: _Panel(
              padding: 4,
              child: Column(
                children: [
                  for (int i = 0; i < _faqs.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: _borderSubtle),
                    Material(
                      type: MaterialType.transparency,
                      child: ExpansionTile(
                      iconColor: _appleLime,
                      collapsedIconColor: _textMuted,
                      tilePadding: EdgeInsets.symmetric(horizontal: 12),
                      childrenPadding:
                          EdgeInsets.fromLTRB(12, 0, 12, 12),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      title: Text(
                        _faqs[i].question,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: _textPrimary,
                        ),
                      ),
                      children: [_Body(_faqs[i].answer)],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );

  // ---- Footer / CTA -------------------------------------------------------

  Widget _footer() => Column(
        children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _appleLime,
              foregroundColor: Colors.black,
              minimumSize: Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: scan,
            icon: Icon(Icons.center_focus_strong),
            label: Text(
              'Start a Scan',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          SizedBox(height: 14),
          Text(
            'Fresh Grade AI · Grades are AI estimates, always use your own judgement for final decisions.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: _textMuted, height: 1.4),
          ),
        ],
      );
}

class _GradeCard extends StatelessWidget {
  const _GradeCard({required this.grade, required this.guide});

  final _Grade grade;
  final _GradeGuide guide;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: Container(
        decoration: BoxDecoration(
          color: grade.tint,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: grade.ink.withOpacity(0.3)),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: ExpansionTile(
          initiallyExpanded: grade == _Grade.fresh,
          iconColor: grade.ink,
          collapsedIconColor: grade.ink,
          tilePadding: EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          childrenPadding: EdgeInsets.fromLTRB(14, 0, 14, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          leading: Container(
            padding: EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: grade.ink.withOpacity(0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(grade.icon, color: grade.ink, size: 20),
          ),
          title: Text(
            '${grade.code} · ${grade.label}',
            style: TextStyle(
              color: grade.ink,
              fontWeight: FontWeight.w800,
              fontSize: 14.5,
            ),
          ),
          subtitle: Text(
            grade.description,
            style: TextStyle(color: _textMuted, fontSize: 11.5),
          ),
          children: [
            Text(
              'BEST FOR',
              style: TextStyle(
                fontSize: 9,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w700,
                color: grade.ink,
              ),
            ),
            SizedBox(height: 2),
            Text(
              guide.use,
              style: TextStyle(
                color: _textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            SizedBox(height: 10),
            for (final c in guide.criteria)
              Padding(
                padding: EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: 5),
                      child: Icon(Icons.circle, size: 5, color: grade.ink),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        c,
                        style: TextStyle(
                            color: _textMuted, fontSize: 12, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
            SizedBox(height: 8),
            Row(
              children: [
                Text(
                  'Defect tolerance',
                  style: TextStyle(color: _textMuted, fontSize: 11),
                ),
                Spacer(),
                Text(
                  guide.toleranceLabel,
                  style: TextStyle(
                    color: grade.ink,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: guide.tolerance,
                minHeight: 6,
                backgroundColor: Colors.black26,
                valueColor: AlwaysStoppedAnimation<Color>(grade.ink),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

typedef _RemoveScan = Future<void> Function({_Scan? scan});

// ============================================================================
// HELPERS
// ============================================================================

enum _Sort {
  newest('Newest first', Icons.south_rounded),
  oldest('Oldest first', Icons.north_rounded),
  grade('Best grade first', Icons.workspace_premium_outlined),
  items('Most items first', Icons.format_list_numbered_rounded);

  const _Sort(this.label, this.icon);
  final String label;
  final IconData icon;
}

double? _pct(_Result r) {
  final c = r.confidence;
  if (c == null) return null;
  return double.tryParse(c.replaceAll('%', ''));
}

String _scanTitle(_Scan s) => s.items.length > 1
    ? '${s.items.length} Apple Items'
    : s.items.isEmpty
        ? 'Crate Specimen'
        : s.items.first.title;

Map<_Grade, int> _gradeCounts(Iterable<_Scan> scans) {
  final counts = {for (final g in _Grade.values) g: 0};
  for (final s in scans) {
    for (final r in s.items) {
      final g = r.grade;
      if (g != null) counts[g] = counts[g]! + 1;
    }
  }
  return counts;
}

int _gradeRank(_Scan s) {
  var best = _Grade.values.length;
  for (final r in s.items) {
    final g = r.grade;
    if (g != null) {
      final i = _Grade.values.indexOf(g);
      if (i < best) best = i;
    }
  }
  return best;
}

int _byDate(_Scan a, _Scan b, {bool newestFirst = true}) {
  if (a.date == null && b.date == null) return a.order.compareTo(b.order);
  if (a.date == null) return 1;
  if (b.date == null) return -1;
  return newestFirst ? b.date!.compareTo(a.date!) : a.date!.compareTo(b.date!);
}

String _bucket(DateTime? d) {
  if (d == null) return 'Unknown date';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff <= 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return 'This week';
  if (diff < 30) return 'This month';
  return 'Earlier';
}

class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.url,
    required this.color,
    this.width = 52,
    this.height = 52,
    this.radius = 10,
  });

  final String? url;
  final Color color;
  final double width, height, radius;

  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: Icon(Icons.apple_outlined, color: color, size: 22),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: width,
        height: height,
        color: _cardBgLight,
        child: url == null
            ? fallback
            : Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback,
              ),
      ),
    );
  }
}

class _GradeChip extends StatelessWidget {
  const _GradeChip(this.grade, {this.count});

  final _Grade grade;
  final int? count;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: grade.tint,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: grade.ink.withOpacity(0.4)),
        ),
        child: Text(
          count == null ? grade.code : '${grade.code} ×$count',
          style: TextStyle(
            color: grade.ink,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
}

// ============================================================================
// TAB 3: HISTORY
// ============================================================================

class _History extends StatefulWidget {
  const _History({
    required this.scans,
    required this.loading,
    required this.error,
    required this.filter,
    required this.setFilter,
    required this.refresh,
    required this.remove,
    required this.busy,
    required this.scan,
  });

  final List<_Scan> scans;
  final bool loading, busy;
  final String? error;
  final _Grade? filter;
  final ValueChanged<_Grade?> setFilter;
  final Future<void> Function() refresh;
  final _RemoveScan remove;
  final VoidCallback scan;

  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  final searchController = TextEditingController();
  String query = '';
  _Sort sort = _Sort.newest;
  bool grid = false;

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  List<_Scan> _visible() {
    final q = query.trim().toLowerCase();
    final list = widget.scans.where((s) {
      if (!s.matches(widget.filter)) return false;
      if (q.isEmpty) return true;
      final hay = [
        s.summary.label,
        s.summary.note,
        for (final r in s.items) ...[r.label, r.gradeText, r.title, r.note],
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();

    if (sort == _Sort.newest) {
      list.sort(_byDate);
    } else if (sort == _Sort.oldest) {
      list.sort((a, b) => _byDate(a, b, newestFirst: false));
    } else if (sort == _Sort.grade) {
      list.sort((a, b) {
        final r = _gradeRank(a).compareTo(_gradeRank(b));
        return r != 0 ? r : _byDate(a, b);
      });
    } else {
      list.sort((a, b) {
        final r = b.items.length.compareTo(a.items.length);
        return r != 0 ? r : _byDate(a, b);
      });
    }
    return list;
  }

  void _clearSearch() {
    searchController.clear();
    setState(() => query = '');
  }

  @override
  Widget build(BuildContext context) {
    final ready = !widget.loading && widget.error == null;
    final visible = ready ? _visible() : <_Scan>[];

    return RefreshIndicator(
      color: _appleLime,
      backgroundColor: _cardBg,
      onRefresh: () async {
        if (!widget.loading && !widget.busy) await widget.refresh();
      },
      child: ListView(
        physics: AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const _Title('Inspection History', large: true),
              IconButton(
                tooltip: 'Refresh',
                icon: Icon(Icons.refresh, color: _appleLime),
                onPressed:
                    widget.loading || widget.busy ? null : widget.refresh,
              ),
            ],
          ),
          SizedBox(height: 4),
          if (ready && widget.scans.isNotEmpty) ...[
            _HistorySummary(scans: widget.scans),
            SizedBox(height: 14),
            _searchField(),
            SizedBox(height: 10),
            _filterRow(),
            SizedBox(height: 10),
            _toolbar(visible.length),
            SizedBox(height: 12),
          ],
          ..._content(context, ready, visible),
          SizedBox(height: 24),
        ],
      ),
    );
  }

  // ---- Controls -----------------------------------------------------------

  Widget _searchField() => TextField(
        controller: searchController,
        onChanged: (v) => setState(() => query = v),
        style: TextStyle(color: _textPrimary, fontSize: 14),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search by grade, date or notes',
          hintStyle: TextStyle(color: _textMuted, fontSize: 13),
          prefixIcon:
              Icon(Icons.search_rounded, color: _textMuted, size: 20),
          suffixIcon: query.isEmpty
              ? null
              : IconButton(
                  icon: Icon(Icons.close_rounded,
                      color: _textMuted, size: 18),
                  onPressed: _clearSearch,
                ),
          isDense: true,
          contentPadding:
              EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      );

  Widget _filterRow() {
    final all = widget.scans.length;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final g in <_Grade?>[null, ..._Grade.values])
            Padding(
              padding: EdgeInsets.only(right: 6),
              child: ChoiceChip(
                showCheckmark: false,
                label: Text(
                  g == null
                      ? 'All $all'
                      : '${g.code} ${widget.scans.where((s) => s.matches(g)).length}',
                ),
                selected: widget.filter == g,
                selectedColor: g?.ink ?? _appleLime,
                backgroundColor: _cardBg,
                side: BorderSide(
                  color: widget.filter == g
                      ? Colors.transparent
                      : _borderSubtle,
                ),
                labelStyle: TextStyle(
                  color: widget.filter == g ? Colors.black : _textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
                onSelected: (_) => widget.setFilter(g),
              ),
            ),
        ],
      ),
    );
  }

  Widget _toolbar(int shown) => Row(
        children: [
          Expanded(
            child: Text(
              shown == widget.scans.length
                  ? '$shown records'
                  : '$shown of ${widget.scans.length} records',
              style: TextStyle(color: _textMuted, fontSize: 12),
            ),
          ),
          PopupMenuButton<_Sort>(
            tooltip: 'Sort',
            color: _cardBgLight,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: _borderSubtle),
            ),
            icon: Icon(Icons.sort_rounded, color: _appleLime, size: 22),
            onSelected: (s) => setState(() => sort = s),
            itemBuilder: (_) => [
              for (final s in _Sort.values)
                PopupMenuItem<_Sort>(
                  value: s,
                  child: Row(
                    children: [
                      Icon(s.icon,
                          size: 18,
                          color: s == sort ? _appleLime : _textMuted),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.label,
                          style: TextStyle(
                            color: s == sort ? _appleLime : _textPrimary,
                            fontWeight:
                                s == sort ? FontWeight.bold : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          IconButton(
            tooltip: grid ? 'List view' : 'Grid view',
            icon: Icon(
              grid ? Icons.view_agenda_outlined : Icons.grid_view_rounded,
              color: _appleLime,
              size: 21,
            ),
            onPressed: () => setState(() => grid = !grid),
          ),
          TextButton(
            onPressed: widget.busy ? null : () => widget.remove(),
            style: TextButton.styleFrom(
              foregroundColor: _rubyRed,
              visualDensity: VisualDensity.compact,
            ),
            child: Text('Clear All'),
          ),
        ],
      );

  // ---- Content ------------------------------------------------------------

  List<Widget> _content(
    BuildContext context,
    bool ready,
    List<_Scan> visible,
  ) {
    if (widget.loading) return [_Bones(rows: 4, height: 72)];
    if (widget.error != null) {
      return [
        _Message(
          'Telemetry Feed Error',
          widget.error!,
          action: 'Retry',
          onTap: widget.refresh,
          icon: Icons.error_outline_rounded,
        ),
      ];
    }
    if (widget.scans.isEmpty) {
      return [
        _Message(
          'No Records Yet',
          'Capture your first crate and every graded scan will show up here.',
          action: 'Scan Crate',
          onTap: widget.scan,
          icon: Icons.history_toggle_off_rounded,
        ),
      ];
    }
    if (visible.isEmpty) {
      final searching = query.trim().isNotEmpty;
      return [
        _Message(
          'No Matches',
          searching
              ? 'Nothing matches "${query.trim()}"${widget.filter == null ? '' : ' in this grade'}.'
              : 'No scan has this grade yet.',
          action: searching ? 'Clear Search' : 'Show All',
          onTap: searching ? _clearSearch : () => widget.setFilter(null),
          icon: Icons.search_off_rounded,
        ),
      ];
    }

    final grouped = sort == _Sort.newest || sort == _Sort.oldest;
    final groups = <String, List<_Scan>>{};
    for (final s in visible) {
      (groups[grouped ? _bucket(s.date) : 'All records'] ??= []).add(s);
    }

    final out = <Widget>[];
    groups.forEach((title, list) {
      if (grouped) {
        out.add(Padding(
          padding: EdgeInsets.only(top: 4, bottom: 8),
          child: _SectionHeader(
            title,
            trailing: Text(
              '${list.length}',
              style: TextStyle(color: _textMuted, fontSize: 11),
            ),
          ),
        ));
      }
      out.add(grid ? _gridOf(list) : _listOf(list));
      out.add(SizedBox(height: 10));
    });
    return out;
  }

  Widget _listOf(List<_Scan> list) => Column(
        children: [
          for (final s in list)
            Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: _swipeable(s, _HistoryTile(
                scan: s,
                onOpen: () => _inspect(context, s, _deleteFor(s)),
                onDelete: _deleteFor(s),
              )),
            ),
        ],
      );

  Widget _gridOf(List<_Scan> list) => LayoutBuilder(builder: (context, box) {
        final width = (box.maxWidth - 8) / 2;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in list)
              SizedBox(
                width: width,
                child: _HistoryGridTile(
                  scan: s,
                  onOpen: () => _inspect(context, s, _deleteFor(s)),
                ),
              ),
          ],
        );
      });

  VoidCallback? _deleteFor(_Scan s) =>
      widget.busy || s.id == null ? null : () => widget.remove(scan: s);

  Widget _swipeable(_Scan s, Widget child) {
    if (widget.busy || s.id == null) return child;
    return Dismissible(
      key: ValueKey('scan-${s.id}'),
      direction: DismissDirection.endToStart,
      // The parent asks for confirmation and reloads the list itself, so we
      // never let Dismissible remove the row on its own.
      confirmDismiss: (_) async {
        await widget.remove(scan: s);
        return false;
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: EdgeInsets.only(right: 22),
        decoration: BoxDecoration(
          color: _rubyRed.withOpacity(0.18),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(Icons.delete_outline, color: _rubyRed),
      ),
      child: child,
    );
  }
}

// ============================================================================
// SUMMARY CARD
// ============================================================================

class _HistorySummary extends StatelessWidget {
  const _HistorySummary({required this.scans});

  final List<_Scan> scans;

  @override
  Widget build(BuildContext context) {
    final counts = _gradeCounts(scans);
    final graded = counts.values.fold<int>(0, (a, b) => a + b);
    final confidences = [
      for (final s in scans)
        for (final r in s.items)
          if (_pct(r) != null) _pct(r)!,
    ];
    final avg = confidences.isEmpty
        ? null
        : confidences.reduce((a, b) => a + b) / confidences.length;
    final fresh = counts[_Grade.fresh] ?? 0;

    return _Panel(
      padding: 14,
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _MiniStat('${scans.length}', 'Records')),
              Expanded(
                child: _MiniStat('$graded', 'Apples graded', color: _appleMint),
              ),
              Expanded(
                child: _MiniStat(
                  avg == null ? '--' : '${avg.toStringAsFixed(0)}%',
                  'Avg confidence',
                  color: _ciderAmber,
                ),
              ),
              Expanded(
                child: _MiniStat(
                  graded == 0
                      ? '--'
                      : '${(fresh / graded * 100).toStringAsFixed(0)}%',
                  'Fresh grade',
                  color: _appleLime,
                ),
              ),
            ],
          ),
          SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 8,
              child: graded == 0
                  ? Container(color: _cardBgLight)
                  : Row(
                      children: [
                        for (final g in _Grade.values)
                          if ((counts[g] ?? 0) > 0)
                            Expanded(
                              flex: counts[g]!,
                              child: Container(color: g.ink),
                            ),
                      ],
                    ),
            ),
          ),
          SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final g in _Grade.values)
                Row(
                  children: [
                    Icon(Icons.circle, size: 7, color: g.ink),
                    SizedBox(width: 5),
                    Text(
                      '${g.code}  ${counts[g]}',
                      style: TextStyle(color: _textMuted, fontSize: 11),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// TILES
// ============================================================================

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({
    required this.scan,
    required this.onOpen,
    required this.onDelete,
  });

  final _Scan scan;
  final VoidCallback onOpen;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final counts = _gradeCounts([scan]);
    final first = scan.items.isEmpty ? null : scan.items.first;
    final conf = first?.confidence;
    final color = first?.grade?.ink ?? _appleLime;

    return Container(
      decoration: BoxDecoration(
        color: _cardBg.withOpacity(0.78),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderSubtle),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onOpen,
        child: Padding(
          padding: EdgeInsets.all(10),
          child: Row(
            children: [
              _Thumb(url: scan.imageUrl, color: color, width: 56, height: 56),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _scanTitle(scan),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: _textPrimary,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      scan.dateLabel(context),
                      style: TextStyle(color: _textMuted, fontSize: 11),
                    ),
                    SizedBox(height: 6),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final g in _Grade.values)
                          if ((counts[g] ?? 0) > 0)
                            _GradeChip(g,
                                count: scan.items.length > 1 ? counts[g] : null),
                        if (conf != null)
                          Padding(
                            padding: EdgeInsets.only(left: 2, top: 2),
                            child: Text(
                              conf,
                              style: TextStyle(
                                  color: _textMuted, fontSize: 10),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'Delete',
                  onPressed: onDelete,
                  icon: Icon(Icons.delete_outline,
                      color: _rubyRed, size: 20),
                )
              else
                Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(Icons.chevron_right, color: _textMuted, size: 18),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryGridTile extends StatelessWidget {
  const _HistoryGridTile({required this.scan, required this.onOpen});

  final _Scan scan;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final counts = _gradeCounts([scan]);
    final color = scan.items.isEmpty
        ? _appleLime
        : (scan.items.first.grade?.ink ?? _appleLime);

    return Container(
      decoration: BoxDecoration(
        color: _cardBg.withOpacity(0.78),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderSubtle),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onOpen,
        child: Padding(
          padding: EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Thumb(
                url: scan.imageUrl,
                color: color,
                width: double.infinity,
                height: 110,
                radius: 10,
              ),
              SizedBox(height: 8),
              Text(
                _scanTitle(scan),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: _textPrimary,
                ),
              ),
              SizedBox(height: 2),
              Text(
                scan.dateLabel(context),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: _textMuted, fontSize: 10.5),
              ),
              SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final g in _Grade.values)
                    if ((counts[g] ?? 0) > 0)
                      _GradeChip(g,
                          count: scan.items.length > 1 ? counts[g] : null),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// DETAIL SHEET
// ============================================================================

void _inspect(BuildContext context, _Scan scan, VoidCallback? onDelete) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: _cardBg,
    isScrollControlled: true,
    showDragHandle: true,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (c) => FractionallySizedBox(
      heightFactor: 0.82,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Row(
            children: [
              Expanded(child: _Title(_scanTitle(scan))),
              IconButton(
                onPressed: () => Navigator.pop(c),
                icon: Icon(Icons.close, color: _textMuted),
              ),
            ],
          ),
          Row(
            children: [
              Icon(Icons.schedule_rounded, size: 14, color: _textMuted),
              SizedBox(width: 6),
              Text(scan.dateLabel(c),
                  style: TextStyle(color: _textMuted, fontSize: 12)),
            ],
          ),
          SizedBox(height: 14),
          if (scan.imageUrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                color: Colors.black26,
                height: 210,
                width: double.infinity,
                child: InteractiveViewer(
                  child: Image.network(
                    scan.imageUrl!,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Center(
                      child: _Body('Image unavailable'),
                    ),
                  ),
                ),
              ),
            ),
          if (scan.imageUrl != null) SizedBox(height: 14),
          if (scan.items.isEmpty)
            _Message(
              'No detections',
              'This record has no graded items saved.',
              icon: Icons.search_off_rounded,
            ),
          for (int i = 0; i < scan.items.length; i++) ...[
            _itemCard(scan.items[i], i, scan.items.length),
            SizedBox(height: 8),
          ],
          if (onDelete != null) ...[
            SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _rubyRed,
                side: BorderSide(color: _rubyRed),
                padding: EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                Navigator.pop(c);
                onDelete();
              },
              icon: Icon(Icons.delete_outline),
              label: Text('Delete this scan'),
            ),
          ],
        ],
      ),
    ),
  );
}

Widget _itemCard(_Result item, int index, int total) {
  final g = item.grade;
  final pct = _pct(item);
  final accent = g?.ink ?? _appleLime;
  return _Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (total > 1)
              Container(
                margin: EdgeInsets.only(right: 10),
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _cardBgLight,
                  border: Border.all(color: _borderSubtle),
                ),
                child: Text('${index + 1}',
                    style: TextStyle(
                        fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            Expanded(
              child: Text(
                item.title,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: _textPrimary,
                ),
              ),
            ),
            if (g != null) _GradeChip(g),
          ],
        ),
        if (g != null) ...[
          SizedBox(height: 4),
          Text(g.description,
              style: TextStyle(color: _textMuted, fontSize: 11.5)),
        ],
        if (pct != null) ...[
          SizedBox(height: 10),
          Row(
            children: [
              Text('Model confidence',
                  style: TextStyle(color: _textMuted, fontSize: 11)),
              Spacer(),
              Text(item.confidence!,
                  style: TextStyle(
                      color: accent,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
            ],
          ),
          SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (pct / 100).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: _cardBgLight,
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
          ),
        ],
        if (item.note.isNotEmpty) ...[
          SizedBox(height: 10),
          Text(item.note,
              style: TextStyle(
                  color: _textMuted, fontSize: 12.5, height: 1.4)),
        ],
      ],
    ),
  );
}

// ============================================================================
// HELPERS
// ============================================================================

String _initials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

class _Strength {
  const _Strength(this.score, this.label, this.color);
  final int score;
  final String label;
  final Color color;
}

_Strength _strengthOf(String p) {
  if (p.isEmpty) return _Strength(0, '', _textMuted);
  var s = 0;
  if (p.length >= 8) s++;
  if (RegExp(r'[a-z]').hasMatch(p) && RegExp(r'[A-Z]').hasMatch(p)) s++;
  if (RegExp(r'\d').hasMatch(p)) s++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) s++;
  if (p.length < 8) return _Strength(1, 'Too short', _rubyRed);
  if (s <= 1) return _Strength(1, 'Weak', _rubyRed);
  if (s == 2) return _Strength(2, 'Fair', _ciderAmber);
  if (s == 3) return _Strength(3, 'Good', _appleMint);
  return _Strength(4, 'Strong', _appleLime);
}

// ============================================================================
// TAB 4: PROFILE
// ============================================================================

class _Profile extends StatelessWidget {
  const _Profile({
    required this.username,
    required this.account,
    required this.profile,
    required this.loading,
    required this.error,
    required this.retry,
    required this.onSaved,
    required this.logout,
    this.scans = const [],
    required this.darkMode,
    required this.onThemeChanged,
  });

  final String username;
  final Map<String, dynamic> account, profile;
  final bool loading;
  final String? error;
  final Future<void> Function() retry, logout;
  final ValueChanged<Map<String, dynamic>> onSaved;
  final List<_Scan> scans;
  final bool darkMode;
  final ValueChanged<bool> onThemeChanged;

  static const _needed = {
    'Role': 'role',
    'Province': 'province',
    'Municipality': 'municipality',
    'Barangay': 'barangay',
    'Purok': 'purok',
    'Email': 'email',
  };

  @override
  Widget build(BuildContext context) {
    final name = _name(account, username);
    final email = _str(account['email']);
    final role = _str(account['role']);
    final location = [
      for (final k in ['purok', 'barangay', 'municipality', 'province'])
        _str(account[k]),
    ].where((s) => s.isNotEmpty).join(', ');

    final missing = [
      for (final e in _needed.entries)
        if (_str(account[e.value]).isEmpty) e.key,
    ];
    final completion = (_needed.length - missing.length) / _needed.length;

    final counts = _gradeCounts(scans);
    final graded = counts.values.fold<int>(0, (a, b) => a + b);
    final fresh = counts[_Grade.fresh] ?? 0;

    final sections = <Widget>[
      const _Title('PROFILE', large: true),
      _header(name, role, completion, missing),
      _statsRow(graded, fresh),
      _Panel(child: SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: Text(darkMode ? 'Dark mode' : 'Light mode', style: TextStyle(color: _textPrimary, fontWeight: FontWeight.w600)),
        subtitle: Text('Change dashboard appearance', style: TextStyle(color: _textMuted)),
        secondary: Icon(darkMode ? Icons.dark_mode_rounded : Icons.light_mode_rounded, color: _appleLime),
        value: darkMode,
        onChanged: onThemeChanged,
      )),
      _accountDetails(email, role, location),
      _locationSection(),
      _securitySection(),
      _sessionPanel(),
    ];

    return ListView(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      children: [
        for (int i = 0; i < sections.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == 0 ? 14 : 20),
            child: _Reveal(index: i, child: sections[i]),
          ),
        SizedBox(height: 4),
      ],
    );
  }

  // ---- Header with completion ring ---------------------------------------

  Widget _header(
    String name,
    String role,
    double completion,
    List<String> missing,
  ) =>
      _Panel(
        padding: 18,
        child: Column(
          children: [
            Row(
              children: [
                SizedBox(
                  width: 76,
                  height: 76,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 76,
                        height: 76,
                        child: CircularProgressIndicator(
                          value: completion,
                          strokeWidth: 3.5,
                          backgroundColor: _cardBgLight,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            completion >= 1 ? _appleLime : _ciderAmber,
                          ),
                        ),
                      ),
                      Container(
                        width: 60,
                        height: 60,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _cardBgLight,
                        ),
                        child: Text(
                          _initials(name),
                          style: TextStyle(
                            color: _appleLime,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: _textPrimary,
                        ),
                      ),
                      Text('@$username',
                          style: TextStyle(
                              color: _appleMint, fontSize: 12.5)),
                      SizedBox(height: 8),
                      if (role.isNotEmpty)
                        _Badge(role.toUpperCase())
                      else
                        const _Badge('NO ROLE SET'),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 16),
            Row(
              children: [
                Text(
                  'Profile ${(completion * 100).round()}% complete',
                  style: TextStyle(
                    color: _textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
                Spacer(),
                if (completion >= 1)
                  Icon(Icons.check_circle_rounded,
                      color: _appleLime, size: 16),
              ],
            ),
            SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: completion,
                minHeight: 5,
                backgroundColor: _cardBgLight,
                valueColor: AlwaysStoppedAnimation<Color>(
                  completion >= 1 ? _appleLime : _ciderAmber,
                ),
              ),
            ),
            if (missing.isNotEmpty) ...[
              SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Still needed: ${missing.join(', ')}',
                  style: TextStyle(color: _textMuted, fontSize: 11.5),
                ),
              ),
            ],
          ],
        ),
      );

  // ---- Stats --------------------------------------------------------------

  Widget _statsRow(int graded, int fresh) => Row(
        children: [
          Expanded(child: _statCard('${scans.length}', 'Scans', _appleLime)),
          SizedBox(width: 8),
          Expanded(child: _statCard('$graded', 'Apples graded', _appleMint)),
          SizedBox(width: 8),
          Expanded(
            child: _statCard(
              graded == 0
                  ? '--'
                  : '${(fresh / graded * 100).toStringAsFixed(0)}%',
              'Fresh A+',
              _ciderAmber,
            ),
          ),
        ],
      );

  Widget _statCard(String value, String label, Color color) => _Panel(
        padding: 12,
        child: _MiniStat(value, label, color: color),
      );

  // ---- Account details ----------------------------------------------------

  Widget _accountDetails(String email, String role, String location) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionHeader('Account'),
          SizedBox(height: 10),
          _Panel(
            padding: 4,
            child: Column(
              children: [
                _InfoRow(Icons.alternate_email_rounded, 'Username', username),
                Divider(height: 1, color: _borderSubtle),
                _InfoRow(Icons.mail_outline_rounded, 'Email', email),
                Divider(height: 1, color: _borderSubtle),
                _InfoRow(Icons.badge_outlined, 'Role', role),
                Divider(height: 1, color: _borderSubtle),
                _InfoRow(Icons.place_outlined, 'Location', location),
              ],
            ),
          ),
        ],
      );

  // ---- Location form -------------------------------------------------------

  Widget _locationSection() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            'Location & role',
            subtitle: 'Used to tag where your scans come from',
          ),
          SizedBox(height: 10),
          if (loading)
            const _Bones(rows: 3, height: 52)
          else if (error != null)
            _Message(
              'Profile Unavailable',
              error!,
              action: 'Retry',
              onTap: retry,
              icon: Icons.error_outline_rounded,
            )
          else
            _LocationForm(
              username: username,
              data: profile,
              accountRole: account['role'],
              onSaved: onSaved,
            ),
        ],
      );

  // ---- Security ------------------------------------------------------------

  Widget _securitySection() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            'Security',
            subtitle: 'Change your password',
          ),
          SizedBox(height: 10),
          _PasswordForm(username: username),
        ],
      );

  // ---- Session -------------------------------------------------------------

  Widget _sessionPanel() => _Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.circle, color: _appleLime, size: 8),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Signed in as @$username',
                    style: TextStyle(
                      color: _textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 6),
            _Body(
              'Logging out ends this session on this device. Your saved scans stay on your account.',
            ),
            SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _rubyRed,
                side: BorderSide(color: _rubyRed),
                minimumSize: Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: logout,
              icon: Icon(Icons.logout),
              label: Text(
                'Log Out Session',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.icon, this.label, this.value);

  final IconData icon;
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final empty = value.isEmpty;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: _appleLime, size: 18),
          SizedBox(width: 12),
          SizedBox(
            width: 78,
            child: Text(label,
                style: TextStyle(color: _textMuted, fontSize: 12.5)),
          ),
          Expanded(
            child: Text(
              empty ? 'Not set' : value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: empty ? _textMuted : _textPrimary,
                fontStyle: empty ? FontStyle.italic : FontStyle.normal,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// LOCATION FORM (tracks unsaved changes, supports reset)
// ============================================================================

class _LocationForm extends StatefulWidget {
  const _LocationForm({
    required this.username,
    required this.data,
    required this.accountRole,
    required this.onSaved,
  });

  final String username;
  final Map<String, dynamic> data;
  final dynamic accountRole;
  final ValueChanged<Map<String, dynamic>> onSaved;

  @override
  State<_LocationForm> createState() => _LocationFormState();
}

class _LocationFormState extends State<_LocationForm> {
  final form = GlobalKey<FormState>();
  static const labels = {
    'province': 'Province',
    'municipality': 'Municipality',
    'barangay': 'Barangay',
    'purok': 'Purok',
  };

  late final fields = {
    for (final k in labels.keys)
      k: TextEditingController(text: _str(widget.data[k])),
  };

  late Map<String, String> baseline;
  String? baselineRole;
  String? role;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final saved = _str(widget.data['role'] ?? widget.accountRole).toLowerCase();
    for (final r in ApiService.profileRoles) {
      if (r.toLowerCase() == saved) role = r;
    }
    baselineRole = role;
    baseline = {for (final e in fields.entries) e.key: e.value.text.trim()};
    for (final c in fields.values) {
      c.addListener(_touch);
    }
  }

  void _touch() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.removeListener(_touch);
      c.dispose();
    }
    super.dispose();
  }

  bool get dirty =>
      role != baselineRole ||
      fields.entries.any((e) => e.value.text.trim() != baseline[e.key]);

  void _reset() {
    setState(() {
      role = baselineRole;
      error = null;
    });
    for (final e in fields.entries) {
      e.value.text = baseline[e.key] ?? '';
    }
    form.currentState?.reset();
  }

  Future<void> _save() async {
    if (saving || !form.currentState!.validate()) return;
    final data = <String, dynamic>{
      'role': role,
      for (final f in fields.entries) f.key: f.value.text.trim(),
    };
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await ApiService.saveProfile(username: widget.username, data: data);
      if (!mounted) return;
      setState(() {
        baselineRole = role;
        baseline = {
          for (final f in fields.entries) f.key: f.value.text.trim(),
        };
      });
      widget.onSaved(data);
      _notice(context, 'Profile and location saved.');
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _field(String key) => TextFormField(
        controller: fields[key],
        enabled: !saving,
        textInputAction: TextInputAction.next,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(labelText: labels[key]),
        validator: (v) => v == null || v.trim().isEmpty
            ? 'Enter ${labels[key]}.'
            : null,
      );

  Widget _pair(String a, String b) => Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _field(a)),
            SizedBox(width: 10),
            Expanded(child: _field(b)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final changed = dirty;
    return _Panel(
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
              value: role,
              dropdownColor: _cardBgLight,
              decoration: InputDecoration(labelText: 'Assigned Role'),
              items: [
                for (final r in ApiService.profileRoles)
                  DropdownMenuItem(value: r, child: Text(r)),
              ],
              onChanged: saving ? null : (r) => setState(() => role = r),
              validator: (r) => r == null ? 'Select your role.' : null,
            ),
            SizedBox(height: 14),
            _pair('province', 'municipality'),
            _pair('barangay', 'purok'),
            if (error != null)
              Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(error!, style: TextStyle(color: _rubyRed)),
              ),
            AnimatedSwitcher(
              duration: _motion(context, 180),
              child: changed
                  ? Padding(
                      key: ValueKey('dirty'),
                      padding: EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          Icon(Icons.circle, size: 7, color: _ciderAmber),
                          SizedBox(width: 6),
                          Text('Unsaved changes',
                              style: TextStyle(
                                  color: _ciderAmber, fontSize: 12)),
                        ],
                      ),
                    )
                  : SizedBox.shrink(key: ValueKey('clean')),
            ),
            Row(
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _textMuted,
                    side: BorderSide(color: _borderSubtle),
                    minimumSize: Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: changed && !saving ? _reset : null,
                  child: Text('Reset'),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _appleLime,
                      foregroundColor: Colors.black,
                      disabledBackgroundColor: _cardBgLight,
                      minimumSize: Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: changed && !saving ? _save : null,
                    child: Text(
                      saving ? 'Saving...' : 'Save Rig Parameters',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// PASSWORD FORM (strength meter + live checklist)
// ============================================================================

class _PasswordForm extends StatefulWidget {
  const _PasswordForm({required this.username});
  final String username;

  @override
  State<_PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends State<_PasswordForm> {
  final form = GlobalKey<FormState>();
  final current = TextEditingController(),
      next = TextEditingController(),
      confirm = TextEditingController();
  final hidden = [true, true, true];
  bool updating = false;
  String? error;

  @override
  void initState() {
    super.initState();
    next.addListener(_touch);
    confirm.addListener(_touch);
  }

  void _touch() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    next.removeListener(_touch);
    confirm.removeListener(_touch);
    current.dispose();
    next.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (updating || !form.currentState!.validate()) return;
    setState(() {
      updating = true;
      error = null;
    });
    try {
      await ApiService.changePassword(
        username: widget.username,
        currentPassword: current.text,
        newPassword: next.text,
      );
      if (!mounted) return;
      current.clear();
      next.clear();
      confirm.clear();
      form.currentState?.reset();
      _notice(context, 'Password updated.');
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => updating = false);
    }
  }

  Widget _pwdField(
    int i,
    String label,
    TextEditingController c,
    FormFieldValidator<String> v,
  ) =>
      Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          obscureText: hidden[i],
          enabled: !updating,
          validator: v,
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: IconButton(
              tooltip: hidden[i] ? 'Show' : 'Hide',
              icon: Icon(
                hidden[i] ? Icons.visibility : Icons.visibility_off,
                color: _textMuted,
              ),
              onPressed: () => setState(() => hidden[i] = !hidden[i]),
            ),
          ),
        ),
      );

  Widget _meter(_Strength s) => Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (int i = 1; i <= 4; i++)
                  Expanded(
                    child: AnimatedContainer(
                      duration: _motion(context, 200),
                      height: 5,
                      margin: EdgeInsets.only(right: i == 4 ? 0 : 4),
                      decoration: BoxDecoration(
                        color: i <= s.score ? s.color : _cardBgLight,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
              ],
            ),
            SizedBox(height: 6),
            Text(
              s.label.isEmpty ? 'Password strength' : s.label,
              style: TextStyle(
                color: s.label.isEmpty ? _textMuted : s.color,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );

  Widget _req(bool ok, String text) => Padding(
        padding: EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            Icon(
              ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
              size: 14,
              color: ok ? _appleLime : _textMuted,
            ),
            SizedBox(width: 8),
            Text(
              text,
              style: TextStyle(
                fontSize: 11.5,
                color: ok ? _textPrimary : _textMuted,
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = next.text;
    final strength = _strengthOf(p);
    final matches = confirm.text.isNotEmpty && confirm.text == p;

    return _Panel(
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _pwdField(
              0,
              'Current Password',
              current,
              (v) => v == null || v.isEmpty ? 'Enter current password.' : null,
            ),
            _pwdField(
              1,
              'New Password',
              next,
              (v) {
                if (v == null || v.length < 8) {
                  return 'At least 8 characters required.';
                }
                if (v == current.text) {
                  return 'Choose a password different from the current one.';
                }
                return null;
              },
            ),
            _meter(strength),
            _req(p.length >= 8, 'At least 8 characters'),
            _req(
              RegExp(r'[a-z]').hasMatch(p) && RegExp(r'[A-Z]').hasMatch(p),
              'Upper and lower case letters',
            ),
            _req(RegExp(r'\d').hasMatch(p), 'A number'),
            _req(RegExp(r'[^A-Za-z0-9]').hasMatch(p), 'A symbol'),
            SizedBox(height: 10),
            _pwdField(
              2,
              'Confirm Password',
              confirm,
              (v) => v != next.text ? 'Passwords do not match.' : null,
            ),
            if (matches)
              Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Icon(Icons.check_circle_rounded,
                        size: 14, color: _appleLime),
                    SizedBox(width: 6),
                    Text('Passwords match',
                        style: TextStyle(color: _appleLime, fontSize: 11.5)),
                  ],
                ),
              ),
            if (error != null)
              Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(error!, style: TextStyle(color: _rubyRed)),
              ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _cardBgLight,
                foregroundColor: _appleMint,
                minimumSize: Size.fromHeight(48),
                side: BorderSide(color: _appleMint),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: updating ? null : _submit,
              child: Text(
                updating ? 'Updating...' : 'Update Password',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}