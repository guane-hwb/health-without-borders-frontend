import 'package:flutter/material.dart';

/// Color tokens extracted from Figma (frame `1:2 Colors`).
abstract final class AppColors {
  static const Color background = Color(0xFFFFFFFF);
  static const Color backgroundDark = Color(0xFF272727);
  static const Color backgroundLight = Color(0xFFF4F4F4);

  static const Color navigationBackgroundLight = Color(0xFFE8EAF6);
  static const Color navigationBackgroundDark = Color(0xFF272B36);

  static const Color textPrimary = Color(0xFF212121);
  // Darkened from #757575 (4.19:1 on backgroundLight) to #616161 (5.22:1).
  static const Color textSecondary = Color(0xFF616161);
  static const Color iconOnPrimary = Color(0xFFFFFFFF);

  static const Color primary = Color(0xFF17A3E0);
  // Accessible primary for surfaces carrying white text/icons (5.49:1).
  static const Color primaryStrong = Color(0xFF0B6FA4);
  static const Color lightPrimary = Color(0xFF8BD4F0);
  static const Color secondary = Color(0xFF004C99);
  static const Color accent = Color(0xFFFFCE34);

  static const Color error = Color(0xFFEF5350);
  static const Color success = Color(0xFF4CAF50);
  static const Color disabled = Color(0xFFBCBCBC);
  static const Color divider = Color(0xFFBDBDBD);
  static const Color white = Color(0xFFFFFFFF);

  // High-contrast warning tokens for badges and text (≥ 5.3:1).
  static const Color warningStrong = Color(0xFFB34700);
  static const Color warningText = Color(0xFF8A6100);

  // Arm circumference risk levels (ROJO / AMARILLO / VERDE). Darker than
  // `error` and `success` so white text stays readable (≥ 4.5:1); yellow
  // carries dark text instead.
  static const Color riskRed = Color(0xFFC62828);
  static const Color riskYellow = Color(0xFFFFC107);
  static const Color riskGreen = Color(0xFF2E7D32);
}
