import 'package:dartnative/dartnative.dart';

/// Safe haptic helpers (no-op if the host has no haptics implementation).
void hapticSelection() {
  try {
    HapticFeedback.selectionClick();
  } catch (_) {}
}

void hapticLight() {
  try {
    HapticFeedback.lightImpact();
  } catch (_) {}
}

void hapticMedium() {
  try {
    HapticFeedback.mediumImpact();
  } catch (_) {}
}

void hapticVibrate() {
  try {
    HapticFeedback.vibrate();
  } catch (_) {}
}
