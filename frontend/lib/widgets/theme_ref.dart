import 'package:flutter/material.dart';

import '../services/theme_controller.dart';

/// A tiny holder that lets child widgets reach the app-wide [ThemeController]
/// without using a package like provider. Pages keep their own instance and
/// pass it down so the dark-mode toggle stays in sync everywhere.
class ThemeControllerRef {
  final ThemeController controller;

  const ThemeControllerRef(this.controller);

  bool get isDark => controller.isDark;

  void toggle() => controller.toggle();

  void setMode(ThemeMode mode) => controller.setMode(mode);
}
