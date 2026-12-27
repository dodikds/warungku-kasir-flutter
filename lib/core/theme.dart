import 'package:flutter/material.dart';

abstract final class C {
  static const teal = Color(0xFF00695C);
  static const tealDark = Color(0xFF00544B);
  static const tealLight = Color(0xFF0B8A7D);
  static const tint = Color(0xFFE4F2F0);
  static const ink = Color(0xFF14211F);
  static const sub = Color(0xFF4B5E5A);
  static const bg = Color(0xFFEDF3F3);
  static const line = Color(0xFFE0E7E6);
  static const amber = Color(0xFFFEF0C3);
  static const amberInk = Color(0xFF78350F);
}

final appTheme = ThemeData(
  useMaterial3: true,
  fontFamily: 'Figtree',
  colorScheme: ColorScheme.fromSeed(seedColor: C.teal, primary: C.teal),
);
