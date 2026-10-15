import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'home.dart';

void main() {
  runApp(const CognitrixMobile());
}

class CognitrixMobile extends StatelessWidget {
  const CognitrixMobile({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'COGNITRIX',
      theme: AppTheme.light,
      home: const HomePage(),
    );
  }
}
