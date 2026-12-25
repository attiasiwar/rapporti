import 'package:flutter/material.dart';

const indigo = Color(0xFF4F46E5);
const orange = Color(0xFFF97316);
const green = Color(0xFF16A34A);
const red = Color(0xFFDC2626);
const ink = Color(0xFF0F172A);
const grey = Color(0xFF64748B);
const bg = Color(0xFFF8FAFC);
const line = Color(0xFFE2E8F0);
const soft = Color(0xFFEEF2FF);

final appTheme = ThemeData(
  colorScheme: ColorScheme.fromSeed(seedColor: indigo, primary: indigo, surface: bg),
  scaffoldBackgroundColor: bg,
  appBarTheme: const AppBarTheme(backgroundColor: bg, centerTitle: true),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(54),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  ),
  inputDecorationTheme: const InputDecorationTheme(
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(),
  ),
);
