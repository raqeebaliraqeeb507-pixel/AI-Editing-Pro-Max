import 'package:flutter/material.dart';
class Palette {
  static const line = Color(0xFF2A2A35);
  static const Color surface = Color(0xFF1E1E2C);
  static const Color violet = Color(0xFF7C4DFF);
  static const Color bg = Color(0xFF12121A);
  static const Color muted = Color(0xFF9E9EB0);
  static const Color amber = Color(0xFFFFB300);
}
ThemeData buildTheme() => ThemeData.dark(useMaterial3: true);
