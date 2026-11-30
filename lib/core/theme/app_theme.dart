import 'package:flutter/material.dart';
class Palette {
  static const Color surface = Color(0xFF1E1E2C);
  static const Color violet = Color(0xFF7C4DFF);
  static const Color bg = Color(0xFF12121A);
}
ThemeData buildTheme() => ThemeData.dark(useMaterial3: true);
