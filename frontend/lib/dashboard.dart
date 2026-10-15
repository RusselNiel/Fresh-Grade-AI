import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'common.dart';
import 'login.dart';
import 'services/theme_controller.dart';
import 'widgets/theme_ref.dart';

class DashboardPage extends StatefulWidget {
  final String username;
  final ThemeController themeController;

  const DashboardPage({
    super.key,
    this.username = 'User',
    required this.themeController,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _NavItem {
  final String label;
  final IconData icon;

  const _NavItem(this.label, this.icon);
}

class _DashboardPageState extends State<DashboardPage> {
  int selected = 0;

  ThemeController get theme => widget.themeController;

  static const items = <_NavItem>[
    _NavItem('Overview', Icons.dashboard_rounded),
    _NavItem('Classify', Icons.center_focus_strong_rounded),
    _NavItem('History', Icons.history_rounded),
    _NavItem('Reports', Icons.bar_chart_rounded),
    _NavItem('Model', Icons.psychology_rounded),
    _NavItem('Settings', Icons.settings_rounded),
  ];

  void _logout() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (context) => LoginPage(themeController: theme),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;

    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            _Sidebar(
              items: items,
              selected: selected,
              expanded: wide,
              theme: ThemeControllerRef(theme),
              onSelect: (i) => setState(() => selected = i),
              onLogout: _logout,
            ),
            Expanded(
              child: Column(
                children: [
                  _TopBar(
                    title: items[selected].label,
                    username: widget.username,
                    wide: wide,
                    theme: ThemeControllerRef(theme),
                  ),
                  Expanded(
                    child: selected == 0
                        ? const _Overview()
                        : _ComingSoon(label: items[selected].label),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sidebar + top bar
// ---------------------------------------------------------------------------

class _Sidebar extends StatelessWidget {
  final List<_NavItem> items;
  final int selected;
  final bool expanded;
  final ThemeControllerRef theme;
  final ValueChanged<int> onSelect;
  final VoidCallback onLogout;

  const _Sidebar({
    required this.items,
    required this.selected,
    required this.expanded,
    required this.theme,
    required this.onSelect,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: expanded ? 232 : 76,
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 16),
      decoration: BoxDecoration(
        color: AppTheme.surface(context),
        border: Border(right: BorderSide(color: AppTheme.border(context))),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Align(
              alignment:
                  expanded ? Alignment.centerLeft : Alignment.center,
              child: Padding(
                padding: EdgeInsets.only(left: expanded ? 8 : 0),
                child: BrandLogo(showName: expanded),
              ),
            ),
          ),
          for (var i = 0; i < items.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _SideTile(
                label: items[i].label,
                icon: items[i].icon,
                selected: i == selected,
                expanded: expanded,
                onTap: () => onSelect(i),
              ),
            ),
          const Spacer(),
          _SideTile(
            label: 'Log out',
            icon: Icons.logout_rounded,
            selected: false,
            expanded: expanded,
            onTap: onLogout,
          ),
        ],
      ),
    );
  }
}

class _SideTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final bool expanded;
  final VoidCallback onTap;

  const _SideTile({
    required this.label,
    required this.icon,
    required this.selected,
    required this.expanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? AppColors.green
        : AppTheme.muted(context);

    return Tooltip(
      message: label,
      child: Material(
        color: selected ? AppColors.greenLight : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: expanded ? 14 : 0,
              vertical: 12,
            ),
            child: Row(
              mainAxisAlignment: expanded
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                Icon(icon, color: color, size: 22),
                if (expanded) ...[
                  const SizedBox(width: 12),
                  Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final String title;
  final String username;
  final bool wide;
  final ThemeControllerRef theme;

  const _TopBar({
    required this.title,
    required this.username,
    required this.wide,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final initial = username.isEmpty ? 'U' : username[0].toUpperCase();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppTheme.text(context),
              ),
            ),
          ),
          if (wide)
            SizedBox(
              width: 260,
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'Search scans',
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                ),
              ),
            ),
          const SizedBox(width: 12),
          IconButton(
            tooltip: isDark ? 'Light mode' : 'Dark mode',
            onPressed: theme.toggle,
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, anim) =>
                  RotationTransition(turns: anim, child: child),
              child: Icon(
                isDark
                    ? Icons.light_mode_rounded
                    : Icons.dark_mode_rounded,
                key: ValueKey(isDark),
                color: isDark ? AppColors.amber : AppTheme.muted(context),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Stack(
            children: [
              IconButton(
                onPressed: () {},
                icon: Icon(
                  Icons.notifications_none_rounded,
                  color: AppTheme.text(context),
                ),
              ),
              Positioned(
                right: 11,
                top: 11,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.danger,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
          CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.green,
            child: Text(
              initial,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (wide) ...[
            const SizedBox(width: 10),
            Text(
              username,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppTheme.text(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ComingSoon extends StatelessWidget {
  final String label;

  const _ComingSoon({required this.label});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.construction_rounded,
              size: 40, color: AppColors.greenSoft),
          const SizedBox(height: 12),
          Text(
            '$label is not built yet',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppTheme.text(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Add this page in dashboard.dart or its own file.',
            style: TextStyle(color: AppTheme.muted(context)),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Overview page
// ---------------------------------------------------------------------------

class _Scan {
  final String emoji;
  final String name;
  final String kind;
  final String grade;
  final String confidence;
  final String time;

  const _Scan(
    this.emoji,
    this.name,
    this.kind,
    this.grade,
    this.confidence,
    this.time,
  );
}

class _Overview extends StatelessWidget {
  const _Overview();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
      child: Column(
        children: [
          const _StatGrid(),
          const SizedBox(height: 16),
          _TwoCol(
            leftFlex: 3,
            rightFlex: 2,
            left: const _ClassifyCard(),
            right: const _LatestResultCard(),
          ),
          const SizedBox(height: 16),
          _TwoCol(
            leftFlex: 3,
            rightFlex: 2,
            left: const _WeeklyChartCard(),
            right: const _ModelCard(),
          ),
          const SizedBox(height: 16),
          const _RecentCard(),
        ],
      ),
    );
  }
}

/// Two cards side by side on wide screens, stacked on narrow ones.
class _TwoCol extends StatelessWidget {
  final Widget left;
  final Widget right;
  final int leftFlex;
  final int rightFlex;

  const _TwoCol({
    required this.left,
    required this.right,
    this.leftFlex = 1,
    this.rightFlex = 1,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 900) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: leftFlex, child: left),
                const SizedBox(width: 16),
                Expanded(flex: rightFlex, child: right),
              ],
            ),
          );
        }
        return Column(
          children: [
            left,
            const SizedBox(height: 16),
            right,
          ],
        );
      },
    );
  }
}

class _Card extends StatelessWidget {
  final String? title;
  final String? subtitle;
  final Widget child;

  const _Card({this.title, this.subtitle, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surface(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Text(
              title!,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.text(context),
              ),
            ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: TextStyle(
                color: AppTheme.muted(context),
                fontSize: 13,
              ),
            ),
          ],
          if (title != null) const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

// ----- Stat cards ----------------------------------------------------------

class _StatGrid extends StatelessWidget {
  const _StatGrid();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 1000
            ? 4
            : constraints.maxWidth >= 560
                ? 2
                : 1;
        const gap = 16.0;
        final width =
            ((constraints.maxWidth - gap * (cols - 1)) / cols).floorToDouble();

        final cards = const [
          _StatCard(
            label: 'Scanned this week',
            value: '952',
            note: 'Fruits and vegetables',
            icon: Icons.center_focus_strong_rounded,
            highlighted: true,
          ),
          _StatCard(
            label: 'Grade A',
            value: '611',
            note: '64% of all scans',
            icon: Icons.verified_rounded,
          ),
          _StatCard(
            label: 'Grade B',
            value: '248',
            note: '26% of all scans',
            icon: Icons.thumbs_up_down_rounded,
          ),
          _StatCard(
            label: 'Rejected',
            value: '93',
            note: '10% of all scans',
            icon: Icons.block_rounded,
          ),
        ];

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final c in cards) SizedBox(width: width, child: c),
          ],
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final String note;
  final IconData icon;
  final bool highlighted;

  const _StatCard({
    required this.label,
    required this.value,
    required this.note,
    required this.icon,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final highlightedBg = highlighted
        ? AppColors.green
        : AppTheme.surface(context);
    final fg = highlighted ? Colors.white : AppTheme.text(context);
    final sub = highlighted ? const Color(0xCCFFFFFF) : AppTheme.muted(context);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: highlightedBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlighted ? AppColors.green : AppTheme.border(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: sub, fontWeight: FontWeight.w600),
                ),
              ),
              Icon(icon, size: 20, color: sub),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            value,
            style: TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w700,
              color: fg,
              height: 1,
            ),
          ),
          const SizedBox(height: 8),
          Text(note, style: TextStyle(color: sub, fontSize: 13)),
        ],
      ),
    );
  }
}

// ----- Classify + latest result ---------------------------------------------

class _ClassifyCard extends StatelessWidget {
  const _ClassifyCard();

  @override
  Widget build(BuildContext context) {
    return _Card(
      title: 'Classify produce',
      subtitle: 'Upload a photo and the CNN model will grade it.',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        decoration: BoxDecoration(
          color: AppTheme.surfaceAlt(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.greenSoft),
        ),
        child: Column(
          children: [
            const Text('🍎', style: TextStyle(fontSize: 44)),
            const SizedBox(height: 10),
            Text(
              'Add a fruit or vegetable image',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppTheme.text(context),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'JPG or PNG, up to 10 MB',
              style: TextStyle(
                color: AppTheme.muted(context),
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () => showMessage(
                    context,
                    'Connect an image picker and your /predict endpoint here.',
                  ),
                  icon: const Icon(Icons.upload_rounded, size: 18),
                  label: const Text('Upload image'),
                ),
                OutlinedButton.icon(
                  onPressed: () => showMessage(
                    context,
                    'Camera capture is not connected yet.',
                  ),
                  icon: const Icon(Icons.photo_camera_outlined, size: 18),
                  label: const Text('Use camera'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LatestResultCard extends StatelessWidget {
  const _LatestResultCard();

  Widget _row(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: AppTheme.muted(context)),
            ),
          ),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _Card(
      title: 'Latest result',
      subtitle: 'Sample data',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.greenLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text('🍅', style: TextStyle(fontSize: 28)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tomato',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.text(context),
                      ),
                    ),
                    Text(
                      'Fruit',
                      style: TextStyle(color: AppTheme.muted(context)),
                    ),
                  ],
                ),
              ),
              const GradeChip('A'),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Confidence',
                  style: TextStyle(color: AppTheme.muted(context)),
                ),
              ),
              const Text('96.4%', style: TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: const LinearProgressIndicator(
              value: 0.964,
              minHeight: 8,
              color: AppColors.green,
              backgroundColor: AppColors.greenLight,
            ),
          ),
          const SizedBox(height: 6),
          _row(context, 'Ripeness', 'Ripe'),
          _row(context, 'Defects', 'None'),
          _row(context, 'Size', 'Medium'),
        ],
      ),
    );
  }
}

// ----- Weekly chart + model card --------------------------------------------

class _WeeklyChartCard extends StatelessWidget {
  const _WeeklyChartCard();

  static const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const counts = [142, 168, 121, 196, 174, 88, 63];

  @override
  Widget build(BuildContext context) {
    final maxCount = counts.reduce((a, b) => a > b ? a : b);
    final labelColor = Theme.of(context).brightness == Brightness.dark
        ? AppColors.darkMuted
        : AppColors.muted;

    return _Card(
      title: 'Scans per day',
      subtitle: 'Sample data for this week',
      child: SizedBox(
        height: 190,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < days.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        '${counts[i]}',
                        style: TextStyle(fontSize: 12, color: labelColor),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        height: counts[i] / maxCount * 120,
                        decoration: BoxDecoration(
                          color: counts[i] == maxCount
                              ? AppColors.greenDark
                              : AppColors.greenSoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        days[i],
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ModelCard extends StatelessWidget {
  const _ModelCard();

  Widget _metric(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: AppTheme.muted(context)),
            ),
          ),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _Card(
      title: 'CNN model',
      subtitle: 'Sample values',
      child: Column(
        children: [
          SizedBox(
            width: 120,
            height: 120,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: 0.942,
                    strokeWidth: 10,
                    color: AppColors.green,
                    backgroundColor: AppColors.greenLight,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '94.2%',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.text(context),
                      ),
                    ),
                    Text(
                      'Accuracy',
                      style: TextStyle(
                        color: AppTheme.muted(context),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _metric(context, 'Precision', '93.8%'),
          _metric(context, 'Recall', '94.5%'),
          _metric(context, 'F1-score', '94.1%'),
        ],
      ),
    );
  }
}

// ----- Recent scans -----------------------------------------------------------

class _RecentCard extends StatelessWidget {
  const _RecentCard();

  static const scans = <_Scan>[
    _Scan('🍅', 'Tomato', 'Fruit', 'A', '96.4', '2 min ago'),
    _Scan('🥕', 'Carrot', 'Vegetable', 'A', '93.1', '6 min ago'),
    _Scan('🍌', 'Banana', 'Fruit', 'B', '88.7', '14 min ago'),
    _Scan('🥬', 'Cabbage', 'Vegetable', 'A', '91.9', '21 min ago'),
    _Scan('🍎', 'Apple', 'Fruit', 'Reject', '90.2', '35 min ago'),
  ];

  @override
  Widget build(BuildContext context) {
    return _Card(
      title: 'Recent classifications',
      subtitle: 'Sample data',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showTime = constraints.maxWidth >= 480;

          return Column(
            children: [
              for (var i = 0; i < scans.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, color: AppTheme.border(context)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.greenLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          scans[i].emoji,
                          style: const TextStyle(fontSize: 20),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              scans[i].name,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: AppTheme.text(context),
                              ),
                            ),
                            Text(
                              scans[i].kind,
                              style: TextStyle(
                                color: AppTheme.muted(context),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      GradeChip(scans[i].grade),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: 56,
                        child: Text(
                          '${scans[i].confidence}%',
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (showTime)
                        SizedBox(
                          width: 90,
                          child: Text(
                            scans[i].time,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: AppTheme.muted(context),
                              fontSize: 13,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}