import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nitro_camera_flutter_ui/nitro_camera_flutter_ui.dart';
import 'package:signals/signals_flutter.dart';

import '../../../processors/luminance_processor.dart';
import '../../../state/camera_store.dart';
import '../common/glass_tooltip.dart';
import '../common/upright.dart';
import 'quick_panel.dart';
import '../../theme/app_theme.dart';

/// Top control strip — a single compact, non-scrolling row of icon toggles
/// (stock-camera style): flash · filters · preview path · RAW · frame
/// processor · quick settings. Below it, a tiny "1080P · 60" caption reflects the active
/// stream config; tapping either the tune icon or the caption drops down the
/// [QuickPanel] with the resolution / fps / aspect segments and the SETTINGS
/// entry point.
class TopBar extends StatelessWidget {
  const TopBar({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _iconStrip(),
            const SizedBox(height: 6),
            _configCaption(),
            const QuickPanel(),
          ],
        ),
      ),
    );
  }

  /// The frosted-glass icon strip. Every target is 40×40.
  Widget _iconStrip() {
    return ClipRRect(
      borderRadius: const BorderRadius.all(Radius.circular(24)),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.40),
            borderRadius: const BorderRadius.all(Radius.circular(24)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // FLASH — off → on → auto (always reachable; the native setter
              // is capability-guarded on devices without a flash unit).
              SignalBuilder(builder: (context) {
                final flash = cameraStore.flashMode.value;
                final (icon, color) = switch (flash) {
                  FlashMode.off => (Icons.flash_off_rounded, Colors.white70),
                  FlashMode.on => (Icons.flash_on_rounded, AppColors.accent),
                  FlashMode.auto => (
                    Icons.flash_auto_rounded,
                    AppColors.accent,
                  ),
                };
                return _StripIcon(
                  icon: icon,
                  color: color,
                  active: flash != FlashMode.off,
                  activeColor: color,
                  tooltip: 'Flash: ${flash.name}',
                  onTap: () {
                    final modes = FlashMode.values;
                    cameraStore.setFlash(
                      modes[(flash.index + 1) % modes.length],
                    );
                  },
                );
              }),

              // FILTERS tray toggle.
              SignalBuilder(builder: (context) {
                final show = cameraStore.showFilters.value;
                return _StripIcon(
                  icon: Icons.auto_awesome,
                  active: show,
                  tooltip: 'Filters',
                  onTap: () => cameraStore.showFilters.value = !show,
                );
              }),

              // PREVIEW PATH — Texture ↔ platform view (active = PV).
              SignalBuilder(builder: (context) {
                final mode = cameraStore.previewMode.value;
                final isPv = mode == PreviewMode.platformView;
                return _StripIcon(
                  icon: Icons.layers_rounded,
                  active: isPv,
                  tooltip: 'Preview engine',
                  onTap: () => cameraStore.setPreviewMode(
                    isPv ? PreviewMode.texture : PreviewMode.platformView,
                  ),
                );
              }),

              // RAW (DNG) — mini text badge, only when the sensor supports it.
              SignalBuilder(builder: (context) {
                final dev = cameraStore.currentDevice.value;
                if (dev == null || !dev.supportsRawCapture) {
                  return const SizedBox.shrink();
                }
                final raw = cameraStore.rawPhoto.value;
                return _StripBadge(
                  label: 'RAW',
                  active: raw,
                  tooltip: 'RAW capture (DNG)',
                  onTap: () => cameraStore.rawPhoto.value = !raw,
                );
              }),

              // CUSTOM FRAME PROCESSOR — toggles the demo LUMA processor, the
              // reference implementation of the user-pluggable
              // [FrameProcessor] interface (bring your own pipeline).
              SignalBuilder(builder: (context) {
                final on = cameraStore.frameProcessor.value != null;
                return _StripIcon(
                  icon: Icons.memory_rounded,
                  active: on,
                  tooltip: 'Frame processor (demo)',
                  onTap: () => cameraStore.setFrameProcessor(
                    on ? null : luminanceProcessor,
                  ),
                );
              }),

              // Hairline divider before the quick-settings entry.
              Container(
                width: 1,
                height: 18,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                color: Colors.white.withValues(alpha: 0.12),
              ),

              // QUICK SETTINGS dropdown (resolution / fps / aspect / settings).
              SignalBuilder(builder: (context) {
                final open = cameraStore.quickSettingsOpen.value;
                return _StripIcon(
                  icon: Icons.tune_rounded,
                  active: open,
                  tooltip: 'Quick settings',
                  onTap: () => cameraStore.quickSettingsOpen.value = !open,
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  /// "1080P · 60" caption under the strip — tap opens the quick panel.
  Widget _configCaption() {
    return SignalBuilder(builder: (context) {
      final res = cameraStore.resolutionLabel.value;
      final fps = cameraStore.fps.value;
      final open = cameraStore.quickSettingsOpen.value;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => cameraStore.quickSettingsOpen.value = !open,
        child: GlassTooltip(
          message: 'Stream configuration',
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$res · $fps',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.62),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.6,
                  ),
                ),
                const SizedBox(width: 2),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  child: Icon(
                    Icons.expand_more_rounded,
                    size: 13,
                    color: Colors.white.withValues(alpha: 0.45),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

/// One 40×40 icon target in the strip; active state glows cyan (or a custom
/// accent, e.g. amber for flash-on).
class _StripIcon extends StatelessWidget {
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  final String tooltip;
  final Color? color;
  final Color? activeColor;
  const _StripIcon({
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.active = false,
    this.color,
    this.activeColor,
  });

  @override
  Widget build(BuildContext context) {
    final accent = activeColor ?? AppColors.accent;
    return GlassTooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? accent.withValues(alpha: 0.16) : Colors.transparent,
          ),
          child: Upright(
            child: Icon(
              icon,
              size: 20,
              color: active ? accent : (color ?? Colors.white70),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tiny text badge (RAW) with the same 40×40 hit target as [_StripIcon].
class _StripBadge extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  final String tooltip;
  const _StripBadge({
    required this.label,
    required this.active,
    required this.onTap,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return GlassTooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: Upright(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: active
                      ? AppColors.accent.withValues(alpha: 0.16)
                      : Colors.transparent,
                  borderRadius: const BorderRadius.all(Radius.circular(6)),
                  border: Border.all(
                    color: active
                        ? AppColors.accent
                        : Colors.white.withValues(alpha: 0.45),
                    width: 1,
                  ),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: active ? AppColors.accent : Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
