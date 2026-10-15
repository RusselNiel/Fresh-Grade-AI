import 'package:flutter/material.dart';

import '../services/theme_controller.dart';
import '../widgets/nav_bar.dart';
import '../widgets/premium_widgets.dart';
import '../widgets/theme_ref.dart';
import 'app_theme.dart';

/// Top navigation bar + a centered glass auth card floating over animated
/// gradient blobs. Used by both login and register.
class AuthLayout extends StatelessWidget {
  final Widget form;
  final ThemeController themeController;
  final int active; // 1 = login, 2 = register

  const AuthLayout({
    super.key,
    required this.form,
    required this.themeController,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ThemeControllerRef(themeController);

    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(
            child: BlobBackground(
              colors: [AppColors.green, AppColors.greenBright, AppColors.amber],
              child: SizedBox.expand(),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                NavBar(theme: theme, active: active),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(28),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: GlassPanel(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 34,
                            vertical: 40,
                          ),
                          child: form,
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
