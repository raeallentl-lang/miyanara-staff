import 'package:flutter/material.dart';

const espresso = Color(0xFF3E2A1F);
const brown = Color(0xFF6F4E37);
const caramel = Color(0xFFA9744F);
const tan = Color(0xFFCDBDB2);
const cream = Color(0xFFFAF6F2);
const muted = Color(0xFF7A6A60);

ThemeData appTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: brown).copyWith(
    primary: brown,
    onPrimary: Colors.white,
    secondary: caramel,
    surface: cream,
    onSurface: espresso,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: cream,
    appBarTheme: const AppBarTheme(
      backgroundColor: espresso,
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFEADFD7)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: tan,
    ),
  );
}

InputDecoration field(String label, [IconData? icon]) => InputDecoration(
      labelText: label,
      prefixIcon: icon == null ? null : Icon(icon),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    );

/// Keeps content readable on wide screens.
Widget centered(Widget child) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640), child: child),
    );
