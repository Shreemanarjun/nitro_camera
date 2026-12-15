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
  static Color get accentSoft => accent.withValues(alpha: 0.12);
  static Color get accentBorder => accent.withValues(alpha: 0.5);
}

/// One family, four sizes, two weights (same as the Flutter example).
abstract final class AppText {
  static const String mono = 'monospace';

  static const TextStyle display = TextStyle(fontSize: 24, fontWeight: FontWeight.w600, fontFamily: mono, color: AppColors.onSurface, height: 1.1);
  static const TextStyle title = TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.onSurface, height: 1.25);
  static const TextStyle body = TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.onSurfaceMuted, height: 1.35);
  static const TextStyle bodyStrong = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.onSurface, height: 1.35);
  static const TextStyle label = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.8, color: AppColors.onSurface, height: 1.2);
  static const TextStyle labelMuted = TextStyle(fontSize: 11, fontWeight: FontWeight.w400, letterSpacing: 0.8, color: AppColors.onSurfaceMuted, height: 1.2);
  static const TextStyle monoVal = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, fontFamily: mono, color: AppColors.onSurface, height: 1.2);
  static const TextStyle monoLabel = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, fontFamily: mono, letterSpacing: 0.4, color: AppColors.onSurface, height: 1.2);
}

abstract final class AppShadow {
  static List<BoxShadow> get soft => [
    BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 4)),
  ];

  static List<BoxShadow> get raised => [
    BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 24, offset: const Offset(0, 8)),
  ];

  static List<BoxShadow> glow(Color color, {double alpha = 0.35}) => [
    BoxShadow(color: color.withValues(alpha: alpha), blurRadius: 20, spreadRadius: 1),
  ];
}

abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 220);
  static const Duration slow = Duration(milliseconds: 360);
  static const Curve curve = Curves.easeOutCubic;
  static const Curve pop = Curves.easeOutBack;
}
