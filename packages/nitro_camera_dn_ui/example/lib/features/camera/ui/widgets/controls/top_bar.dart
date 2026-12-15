import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera/nitro_camera.dart';
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../../processors/luminance_processor.dart';
import '../../../state/camera_store.dart';
import '../common/feedback.dart';
import '../common/glass_tooltip.dart';
import '../common/upright.dart';
import 'quick_panel.dart';
import '../../theme/app_theme.dart';

/// Top control strip — a single compact row of icon toggles (flash · filters ·
/// RAW · frame processor · quick settings), the stream caption and QuickPanel.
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
            _configCaption(context),
            const QuickPanel(),
          ],
        ),
      ),
    );
  }

  Widget _iconStrip() {
    return ClipRRect(
      borderRadius: const BorderRadius.all(Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: const BorderRadius.all(Radius.circular(24)),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // FLASH — off → on → auto.
              SignalBuilder(builder: (context) {
                final flash = cameraStore.flashMode.value;
                final icon = switch (flash) {
                  FlashMode.off => Icons.flash_off_rounded,
                  FlashMode.on => Icons.flash_on_rounded,
                  FlashMode.auto => Icons.flash_auto_rounded,
                };
                final color = switch (flash) {
                  FlashMode.off => Colors.white70,
                  FlashMode.on => AppColors.accent,
                  FlashMode.auto => AppColors.accent,
                };
                return _StripIcon(
                  icon: icon,
                  color: color,
                  active: flash != FlashMode.off,
                  activeColor: color,
                  tooltip: 'Flash: ${flash.name}',
                  onTap: () {
                    const modes = FlashMode.values;
                    cameraStore.setFlash(modes[(flash.index + 1) % modes.length]);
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

              // RAW (DNG) — only when the sensor supports it.
              SignalBuilder(builder: (context) {
                final dev = cameraStore.currentDevice.value;
                if (dev == null || !dev.supportsRawCapture) return const SizedBox();
                final raw = cameraStore.rawPhoto.value;
                return _StripBadge(
                  label: 'RAW',
                  active: raw,
                  tooltip: 'RAW capture (DNG)',
                  onTap: () => cameraStore.rawPhoto.value = !raw,
                );
              }),

              // CUSTOM FRAME PROCESSOR — demo LUMA processor.
              SignalBuilder(builder: (context) {
                final on = cameraStore.frameProcessor.value != null;
                return _StripIcon(
                  icon: Icons.memory_rounded,
                  active: on,
                  tooltip: 'Frame processor (demo)',
                  onTap: () => cameraStore.setFrameProcessor(on ? null : luminanceProcessor),
                );
              }),

              // Hairline divider before quick settings.
              Container(
                width: 1,
                height: 18,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                color: Colors.white.withValues(alpha: 0.12),
              ),

              // QUICK SETTINGS dropdown.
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
  Widget _configCaption(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final res = cameraStore.resolutionLabel.value;
      final fps = cameraStore.fps.value;
      final open = cameraStore.quickSettingsOpen.value;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => cameraStore.quickSettingsOpen.value = !open,
        child: GlassTooltip(
          message: 'Stream configuration',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.42),
              borderRadius: const BorderRadius.all(Radius.circular(12)),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$res · $fps',
                  style: const TextStyle(
                    color: AppColors.onSurfaceMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(width: 2),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  child: Icon(
                    Icons.expand_more_rounded,
                    size: 14,
                    color: AppColors.onSurfaceMuted,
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

class _StripIcon extends StatelessWidget {
  const _StripIcon({
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.active = false,
    this.color,
    this.activeColor,
  });
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final bool active;
  final Color? color;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final accent = activeColor ?? AppColors.accent;
    return GlassTooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () {
          hapticSelection();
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
          alignment: Alignment.center,
          child: Upright(
            child: Icon(icon, size: 20, color: active ? accent : (color ?? Colors.white70)),
          ),
        ),
      ),
    );
  }
}

class _StripBadge extends StatelessWidget {
  const _StripBadge({
    required this.label,
    required this.active,
    required this.onTap,
    required this.tooltip,
  });
  final String label;
  final bool active;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return GlassTooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: () {
          hapticSelection();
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
                  color: active ? AppColors.accent.withValues(alpha: 0.16) : Colors.transparent,
                  borderRadius: const BorderRadius.all(Radius.circular(6)),
                  border: Border.all(
                    color: active ? AppColors.accent : Colors.white.withValues(alpha: 0.45),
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
