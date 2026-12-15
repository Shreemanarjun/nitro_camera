import 'package:dartnative/dartnative.dart';

/// Design tokens for the camera UI (same palette as the Flutter example).
abstract final class AppColors {
  static const Color accent = Color(0xFFFFD60A);
  static const Color onAccent = Color(0xFF141414);
  static const Color danger = Color(0xFFFF453A);
  static const Color success = Color(0xFF30D158);
  static const Color surface = Color(0xB30E1114);
  static const Color surfaceStrong = Color(0xE60B0E11);
  static const Color surfaceRaised = Color(0x1AFFFFFF);
  static const Color border = Color(0x26FFFFFF);
  static const Color onSurface = Color(0xFFFFFFFF);
  static const Color onSurfaceMuted = Color(0xB3FFFFFF);
  static const Color onSurfaceDim = Color(0x80FFFFFF);
  static Color accentSoft = accent.withValues(alpha: 0.12);
  static Color accentBorder = accent.withValues(alpha: 0.5);
}

abstract final class AppMotion {
  static const Duration normal = Duration(milliseconds: 220);
  static const Curve curve = Curves.easeOutCubic;
}
