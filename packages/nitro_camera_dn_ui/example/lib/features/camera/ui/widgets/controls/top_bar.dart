import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_ui/nitro_camera_dn_ui.dart';
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../../processors/luminance_processor.dart';
import '../../../state/camera_store.dart';
import '../common/glass_tooltip.dart';
import '../../theme/app_theme.dart';
import 'quick_panel.dart';

/// Top control strip — a single compact glass pill of icon toggles
/// (flash · filters · RAW · frame processor · quick settings), the active
/// resolution caption, and the collapsible [QuickPanel].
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
            SignalBuilder(builder: (context) {
              final w = cameraStore.width.value;
              final h = cameraStore.height.value;
              final fps = cameraStore.fps.value;
              final label = w == 3840 ? '4K · $fps' : '${h}P · $fps';
              return GestureDetector(
                onTap: () => cameraStore.quickSettingsOpen.value = !cameraStore.quickSettingsOpen.value,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: const TextStyle(color: AppColors.onSurfaceMuted, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 1.2, shadows: [Shadow(color: Color(0xAA000000), blurRadius: 6, offset: Offset(0, 1))])),
                    const SizedBox(width: 2),
                    const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.onSurfaceMuted, size: 16),
                  ],
                ),
              );
            }),
            const QuickPanel(),
          ],
        ),
      ),
    );
  }

  Widget _iconStrip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.all(Radius.circular(24)),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SignalBuilder(builder: (context) {
            final flash = cameraStore.flashMode.value;
            final (icon, color) = switch (flash) {
              FlashMode.off => (Icons.flash_off_rounded, AppColors.onSurfaceMuted),
              FlashMode.on => (Icons.flash_on_rounded, AppColors.accent),
              FlashMode.auto => (Icons.flash_auto_rounded, AppColors.accent),
            };
            return _StripIcon(
              icon: icon,
              color: color,
              active: flash != FlashMode.off,
              tooltip: 'Flash: ${flash.name}',
              onTap: () {
                final modes = [FlashMode.off, FlashMode.on, FlashMode.auto];
                cameraStore.setFlash(modes[(modes.indexOf(flash) + 1) % modes.length]);
              },
            );
          }),
          SignalBuilder(builder: (context) {
            final show = cameraStore.showFilters.value;
            return _StripIcon(icon: Icons.auto_awesome, active: show, tooltip: 'Filters', onTap: () => cameraStore.showFilters.value = !show);
          }),
          SignalBuilder(builder: (context) {
            final dev = cameraStore.currentDevice.value;
            if (dev == null || !dev.supportsRawCapture) return const SizedBox();
            final raw = cameraStore.rawPhoto.value;
            return _StripBadge(label: 'RAW', active: raw, tooltip: 'RAW capture (DNG)', onTap: () => cameraStore.rawPhoto.value = !raw);
          }),
          SignalBuilder(builder: (context) {
            final on = cameraStore.frameProcessor.value != null;
            return _StripIcon(
              icon: Icons.memory_rounded,
              active: on,
              tooltip: 'Frame processor (demo)',
              onTap: () => cameraStore.setFrameProcessor(on ? null : luminanceProcessor),
            );
          }),
          SignalBuilder(builder: (context) {
            final open = cameraStore.quickSettingsOpen.value;
            return _StripIcon(icon: Icons.tune_rounded, active: open, tooltip: 'Quick settings', onTap: () => cameraStore.quickSettingsOpen.value = !open);
          }),
        ],
      ),
    );
  }
}

class _StripIcon extends StatelessWidget {
  const _StripIcon({required this.icon, required this.tooltip, required this.onTap, this.color = AppColors.onSurface, this.active = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color color;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return GlassTooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? AppColors.surfaceRaised : null,
          ),
          alignment: Alignment.center,
          child: Icon(icon, color: color, size: 19),
        ),
      ),
    );
  }
}

class _StripBadge extends StatelessWidget {
  const _StripBadge({required this.label, required this.active, required this.tooltip, required this.onTap});
  final String label;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassTooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(Radius.circular(4)),
              border: Border.all(color: active ? AppColors.accent : AppColors.onSurfaceMuted),
            ),
            child: Text(label, style: TextStyle(color: active ? AppColors.accent : AppColors.onSurfaceMuted, fontSize: 9, fontWeight: FontWeight.w800)),
          ),
        ),
      ),
    );
  }
}
