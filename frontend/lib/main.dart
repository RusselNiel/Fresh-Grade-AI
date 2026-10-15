import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'home_page.dart';
import 'services/theme_controller.dart';

void main() {
  runApp(const CognitrixApp());
}

class CognitrixApp extends StatefulWidget {
  const CognitrixApp({super.key});

  @override
  State<CognitrixApp> createState() => _CognitrixAppState();
}

class _CognitrixAppState extends State<CognitrixApp> {
  final ThemeController _themeController = ThemeController();

  @override
  void dispose() {
    _themeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _themeController,
      builder: (context, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Cognitrix',
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          // Dark-first: default to dark unless the user picked light before.
          themeMode: _themeController.mode == ThemeMode.light
              ? ThemeMode.light
              : ThemeMode.dark,
          home: HomePage(themeController: _themeController),
        );
      },
    );
  }
}
