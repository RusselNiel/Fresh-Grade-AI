import 'package:flutter/material.dart';

import '../core/theme_controller.dart';
import '../home/home_page.dart';
import 'animated_background.dart';
import 'glass_card.dart';

class DashTab {
  final String label;
  final IconData icon;
  final Widget page;
  const DashTab(this.label, this.icon, this.page);
}

class DashboardShell extends StatefulWidget {
  final String title;
  final List<DashTab> tabs;
  const DashboardShell({super.key, required this.title, required this.tabs});

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: AnimatedBackground()),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
                      child: Row(
                        children: [
                          const Icon(Icons.eco_rounded, color: Colors.white),
                          const SizedBox(width: 8),
                          Text(
                            widget.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: dark ? 'Light mode' : 'Dark mode',
                            icon: Icon(
                              dark
                                  ? Icons.light_mode_rounded
                                  : Icons.dark_mode_rounded,
                              color: Colors.white,
                            ),
                            onPressed: ThemeController.toggle,
                          ),
                          IconButton(
                            tooltip: 'Logout',
                            icon: const Icon(Icons.logout, color: Colors.white),
                            onPressed: () => Navigator.pushAndRemoveUntil(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const HomePage(),
                              ),
                              (_) => false,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: IndexedStack(
                        index: _index,
                        children: [for (final t in widget.tabs) t.page],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      child: GlassCard(
                        padding: const EdgeInsets.all(6),
                        radius: 24,
                        child: Row(
                          children: [
                            for (var i = 0; i < widget.tabs.length; i++)
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() => _index = i),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 250),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _index == i
                                          ? Colors.white.withValues(alpha: 0.25)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          widget.tabs[i].icon,
                                          color: Colors.white,
                                          size: 22,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          widget.tabs[i].label,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
