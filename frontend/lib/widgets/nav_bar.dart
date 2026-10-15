import 'dart:ui';

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../common.dart';
import '../home_page.dart';
import '../login.dart';
import '../register.dart';
import 'theme_ref.dart';

/// The top navigation bar shown on the public pages (home, login, register).
///
/// It holds the brand logo on the left, page links in the middle and the
/// light/dark toggle plus a "Get started" CTA on the right. Pass [themeController]
/// so the dark-mode switch updates the whole app.
class NavBar extends StatelessWidget {
  final ThemeControllerRef theme;
  final int active; // 0 = home, 1 = login, 2 = register

  const NavBar({super.key, required this.theme, required this.active});

  void _go(BuildContext context, int target) {
    if (target == active) return;
    Widget page;
    switch (target) {
      case 1:
        page = LoginPage(themeController: theme.controller);
        break;
      case 2:
        page = RegisterPage(themeController: theme.controller);
        break;
      default:
        page = HomePage(themeController: theme.controller);
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 800;

    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          decoration: BoxDecoration(
            color: AppTheme.glassTint(context),
            border: Border(
              bottom: BorderSide(color: AppTheme.glassBorder(context)),
            ),
          ),
          child: Row(
            children: [
              GestureDetector(
                onTap: () => _go(context, 0),
                child: const BrandLogo(),
              ),
              const Spacer(),
              if (wide)
                Row(
                  children: [
                    _NavLink(
                      label: 'Home',
                      selected: active == 0,
                      onTap: () => _go(context, 0),
                    ),
                    _NavLink(
                      label: 'Log in',
                      selected: active == 1,
                      onTap: () => _go(context, 1),
                    ),
                    _NavLink(
                      label: 'Register',
                      selected: active == 2,
                      onTap: () => _go(context, 2),
                    ),
                  ],
                ),
              const SizedBox(width: 12),
              _ThemeToggle(controller: theme),
              const SizedBox(width: 12),
              if (wide)
                ElevatedButton(
                  style: AppTheme.primaryButton(context),
                  onPressed: () => _go(context, active == 2 ? 1 : 2),
                  child: Text(active == 2 ? 'Log in' : 'Get started'),
                )
              else
                IconButton(
                  icon: const Icon(Icons.menu_rounded),
                  onPressed: () => _MenuSheet(
                    controller: theme,
                    active: active,
                    onNavigate: (t) => _go(context, t),
                  ).show(context),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavLink extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavLink({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.green : AppTheme.muted(context),
          ),
        ),
      ),
    );
  }
}

class _ThemeToggle extends StatelessWidget {
  final ThemeControllerRef controller;

  const _ThemeToggle({required this.controller});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: isDark ? 'Light mode' : 'Dark mode',
      onPressed: controller.toggle,
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        transitionBuilder: (child, anim) =>
            RotationTransition(turns: anim, child: child),
        child: Icon(
          isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
          key: ValueKey(isDark),
          color: isDark ? AppColors.amber : AppTheme.muted(context),
        ),
      ),
    );
  }
}

class _MenuSheet {
  final ThemeControllerRef controller;
  final int active;
  final ValueChanged<int> onNavigate;

  const _MenuSheet({
    required this.controller,
    required this.active,
    required this.onNavigate,
  });

  void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            _sheetTile(context, 'Home', Icons.home_rounded, 0),
            _sheetTile(context, 'Log in', Icons.login_rounded, 1),
            _sheetTile(context, 'Register', Icons.person_add_rounded, 2),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.brightness_6_rounded),
              title: const Text('Toggle dark mode'),
              trailing: Switch(
                value: controller.isDark,
                onChanged: (_) => controller.toggle(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sheetTile(BuildContext context, String label, IconData icon, int t) {
    return ListTile(
      leading: Icon(icon, color: active == t ? AppColors.green : null),
      title: Text(
        label,
        style: TextStyle(
          fontWeight: active == t ? FontWeight.w700 : FontWeight.w500,
          color: active == t ? AppColors.green : AppTheme.text(context),
        ),
      ),
      onTap: () {
        Navigator.pop(context);
        onNavigate(t);
      },
    );
  }
}
