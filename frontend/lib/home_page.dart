import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_theme.dart';
import 'login.dart';
import 'register.dart';
import 'services/theme_controller.dart';
import 'widgets/nav_bar.dart';
import 'widgets/premium_widgets.dart';
import 'widgets/theme_ref.dart';

class HomePage extends StatelessWidget {
  final ThemeController themeController;

  const HomePage({super.key, required this.themeController});

  @override
  Widget build(BuildContext context) {
    final theme = ThemeControllerRef(themeController);
    final wide = MediaQuery.of(context).size.width >= 800;

    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(
            child: BlobBackground(
              colors: [AppColors.green, AppColors.amber, AppColors.terracotta],
              child: SizedBox.expand(),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                NavBar(theme: theme, active: 0),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: wide ? 48 : 22,
                      vertical: 40,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _Hero(wide: wide, theme: theme),
                            const SizedBox(height: 28),
                            const _StatsBento(),
                            const SizedBox(height: 28),
                            _Features(wide: wide),
                            const SizedBox(height: 28),
                            const _Footer(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final bool wide;
  final ThemeControllerRef theme;

  const _Hero({required this.wide, required this.theme});

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: wide
            ? Row(
                children: [
                  Expanded(flex: 6, child: _copy(context)),
                  const Expanded(flex: 5, child: _Preview()),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _copy(context),
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: _Preview(),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _copy(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(wide ? 48 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const EyebrowPill(
            text: 'AI-powered crop grading',
            icon: Icons.eco_outlined,
          ),
          const SizedBox(height: 24),
          Text(
            'Grade every harvest\nwith confidence.',
            style: AppTheme.display(context, size: wide ? 58 : 40),
          ),
          const SizedBox(height: 20),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Text(
              'Cognitrix reads each fruit and vegetable for ripeness, defects '
              'and size — so every batch meets one trusted standard.',
              style: AppTheme.body(context, size: 16),
            ),
          ),
          const SizedBox(height: 32),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              ElevatedButton(
                style: AppTheme.primaryButton(context),
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        RegisterPage(themeController: theme.controller),
                  ),
                ),
                child: const Text('Start grading free'),
              ),
              TextButton.icon(
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => LoginPage(themeController: theme.controller),
                  ),
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('I already have an account'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.green, AppColors.greenDark],
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppColors.green.withValues(alpha: 0.3),
            blurRadius: 50,
            offset: const Offset(0, 20),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 54,
                height: 54,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Text('🍅', style: TextStyle(fontSize: 28)),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tomato',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Fruit · scanned just now',
                      style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'Grade A',
                  style: TextStyle(
                    color: AppColors.greenDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text(
            'Confidence 96.4%',
            style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 13),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: 0.964,
              minHeight: 9,
              color: Colors.white,
              backgroundColor: Colors.white.withValues(alpha: 0.25),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _stat('Ripeness', 'Ripe'),
              const SizedBox(width: 10),
              _stat('Defects', 'None'),
              const SizedBox(width: 10),
              _stat('Size', 'Medium'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 11.5),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatsBento extends StatelessWidget {
  const _StatsBento();

  static const stats = <(String, String, IconData)>[
    ('96.4%', 'Avg. confidence', Icons.center_focus_strong_rounded),
    ('<1s', 'Grading speed', Icons.bolt_outlined),
    ('3', 'Quality grades', Icons.verified_outlined),
    ('24/7', 'Always on', Icons.schedule_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 760 ? 4 : 2;
        final gap = 16.0;
        final width = ((constraints.maxWidth - gap * (cols - 1)) / cols);

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (value, label, icon) in stats)
              SizedBox(
                width: width,
                child: GlassPanel(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 20, color: AppColors.green),
                      const SizedBox(height: 14),
                      Text(
                        value,
                        style: GoogleFonts.playfairDisplay(
                          fontSize: 34,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.text(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        label,
                        style: AppTheme.body(context, size: 13),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Features extends StatelessWidget {
  final bool wide;

  const _Features({required this.wide});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Why Cognitrix', style: AppTheme.display(context, size: 40)),
        const SizedBox(height: 6),
        Text(
          'Three things the model does on every single scan.',
          style: AppTheme.body(context, size: 16),
        ),
        const SizedBox(height: 22),
        LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 720;
            final tile = (child, flex) => Expanded(
                  flex: flex,
                  child: SizedBox(height: narrow ? null : 260, child: child),
                );

            return Column(
              children: [
                if (narrow) ...[
                  const _FeatureTile(
                    icon: Icons.bolt_outlined,
                    accent: AppColors.green,
                    title: 'Instant grading',
                    body: 'Snap a photo and receive a verdict in under a second.',
                    highlight: true,
                  ),
                  const SizedBox(height: 16),
                  const _FeatureTile(
                    icon: Icons.insights_outlined,
                    accent: AppColors.amber,
                    title: 'Consistent judgement',
                    body: 'One set of criteria applied to every item.',
                  ),
                  const SizedBox(height: 16),
                  const _FeatureTile(
                    icon: Icons.analytics_outlined,
                    accent: AppColors.terracotta,
                    title: 'Track every scan',
                    body: 'A running history helps you spot trends.',
                  ),
                ] else
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        tile(
                          const _FeatureTile(
                            icon: Icons.bolt_outlined,
                            accent: AppColors.green,
                            title: 'Instant grading',
                            body: 'Snap a photo and receive a verdict in under a second, right on your device.',
                            highlight: true,
                          ),
                          3,
                        ),
                        const SizedBox(width: 16),
                        tile(
                          const _FeatureTile(
                            icon: Icons.insights_outlined,
                            accent: AppColors.amber,
                            title: 'Consistent judgement',
                            body: 'One set of criteria applied to every item.',
                          ),
                          2,
                        ),
                      ],
                    ),
                  ),
                if (!narrow) ...[
                  const SizedBox(height: 16),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        tile(
                          const _FeatureTile(
                            icon: Icons.analytics_outlined,
                            accent: AppColors.terracotta,
                            title: 'Track every scan',
                            body: 'A running history helps you spot trends and reduce waste over the season.',
                          ),
                          2,
                        ),
                        const SizedBox(width: 16),
                        tile(
                          const _FeatureTile(
                            icon: Icons.eco_outlined,
                            accent: AppColors.greenDark,
                            title: 'Reduce waste',
                            body: 'Catch defects early and route produce to the right grade.',
                          ),
                          3,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FeatureTile extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String title;
  final String body;
  final bool highlight;

  const _FeatureTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.body,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = highlight ? Colors.white : AppTheme.text(context);
    final sub = highlight ? const Color(0xD9FFFFFF) : AppTheme.muted(context);

    return BentoTile(
      accent: accent,
      highlighted: highlight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: highlight
                  ? Colors.white.withValues(alpha: 0.2)
                  : accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(icon,
                color: highlight ? Colors.white : accent, size: 24),
          ),
          const SizedBox(height: 20),
          Text(
            title,
            style: GoogleFonts.inter(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: fg,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style:
                GoogleFonts.inter(fontSize: 14, height: 1.55, color: sub),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 20),
      child: Text(
        '© 2026 Cognitrix · AI-based fruit and vegetable quality grading',
        textAlign: TextAlign.center,
        style: AppTheme.body(context, size: 13),
      ),
    );
  }
}
