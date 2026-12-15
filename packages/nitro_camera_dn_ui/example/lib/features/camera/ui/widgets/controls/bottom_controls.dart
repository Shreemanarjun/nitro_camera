import 'dart:io';

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_ui/nitro_camera_dn_ui.dart';
import 'package:signals_core/signals_core.dart';
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';
import 'dart:async';

import '../../../state/camera_store.dart';
import '../common/glass_tooltip.dart';
import '../../theme/app_theme.dart';

class BottomControls extends StatelessWidget {
  const BottomControls({super.key});

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final mode = cameraStore.mode.value;
      final lastCapturedPath = cameraStore.lastCapturedPath.value;
      final isLastCapturedVideo = cameraStore.isLastCapturedVideo.value;
      final isRunning = cameraStore.status.value == CameraStatus.running;
      final isRecording = cameraStore.isRecording.value;
      final device = cameraStore.currentDevice.value;
      final isFront = device?.position == CameraPosition.front;

      return Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          padding: const EdgeInsets.only(bottom: 18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                isRecording ? AppColors.danger.withValues(alpha: 0.1) : Colors.transparent,
                Colors.black.withValues(alpha: 0.72),
              ],
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // LENS SWITCH (BACK / FRONT)
              if (!isRecording)
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: const BorderRadius.all(Radius.circular(22)),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _LensTab(label: 'BACK', icon: Icons.camera_rear_rounded, selected: !isFront, onTap: () => cameraStore.selectLens(CameraPosition.back)),
                      _LensTab(label: 'FRONT', icon: Icons.camera_front_rounded, selected: isFront, onTap: () => cameraStore.selectLens(CameraPosition.front)),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              // ZOOM CHIPS
              if (!isRecording)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final z in const [1.0, 0.5, 2.0])
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: _ZoomChip(zoom: z, onTap: isRunning ? () => cameraStore.setZoom(z) : null),
                      ),
                  ],
                ),
              const SizedBox(height: 12),
              // PRO STRIP — contextual quick controls
              if (!isRecording)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ProPill(icon: Icons.tune_rounded, label: 'MANUAL', signalValue: cameraStore.manualPanelOpen, onTap: () => cameraStore.manualPanelOpen.value = !cameraStore.manualPanelOpen.value),
                    const SizedBox(width: 8),
                    _ProPill(icon: Icons.auto_awesome, label: 'BALANCED', signalValue: null, activeOverride: !cameraStore.hdrEnabled.value && !cameraStore.lowLightBoost.value, onTap: cameraStore.setBalanced),
                    const SizedBox(width: 8),
                    _ProPill(icon: Icons.hdr_on, label: 'HDR', signalValue: cameraStore.hdrEnabled, onTap: () => cameraStore.setHdr(!cameraStore.hdrEnabled.value)),
                    const SizedBox(width: 8),
                    _ProPill(icon: Icons.nights_stay, label: 'LOW LIGHT', signalValue: cameraStore.lowLightBoost, onTap: () => cameraStore.setLowLightBoost(!cameraStore.lowLightBoost.value)),
                  ],
                ),
              const SizedBox(height: 10),
              // MODE TABS
              if (!isRecording)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final m in const ['SCANNER', 'PHOTO', 'VIDEO'])
                      _ModeTab(label: m, selected: mode == m, onTap: () => cameraStore.setMode(m)),
                  ],
                ),
              const SizedBox(height: 12),
              // SHUTTER ROW
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GlassTooltip(
                      message: 'Gallery',
                      child: GestureDetector(
                        onTap: () => cameraStore.galleryOpen.value = true,
                        child: Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceRaised,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.border, width: 2),
                          ),
                          child: lastCapturedPath != null && !isLastCapturedVideo && !lastCapturedPath.toLowerCase().endsWith('.mp4')
                              ? ClipRRect(
                                  borderRadius: const BorderRadius.all(Radius.circular(25)),
                                  child: Image.file(File(lastCapturedPath), width: 50, height: 50, fit: BoxFit.cover),
                                )
                              : Icon(lastCapturedPath != null ? Icons.play_circle_rounded : Icons.photo_library_outlined, color: lastCapturedPath != null ? Colors.white : Colors.white24, size: 24),
                        ),
                      ),
                    ),
                    GlassTooltip(
                      message: mode == 'VIDEO' && isRecording ? 'Stop recording' : (mode == 'VIDEO' ? 'Record video' : 'Take photo'),
                      child: GestureDetector(
                        onTap: isRunning ? () => unawaited(cameraStore.capture()) : null,
                        child: Container(
                          width: 82,
                          height: 82,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isRecording ? AppColors.danger.withValues(alpha: 0.35) : Colors.white,
                              width: 4,
                            ),
                            boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 16, offset: Offset(0, 6))],
                          ),
                          child: Center(
                            child: Container(
                              width: isRecording ? 30 : 64,
                              height: isRecording ? 30 : 64,
                              decoration: BoxDecoration(
                                color: (mode == 'VIDEO' || isRecording) ? AppColors.danger : Colors.white,
                                shape: isRecording ? BoxShape.rectangle : BoxShape.circle,
                                borderRadius: isRecording ? const BorderRadius.all(Radius.circular(8)) : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    GlassTooltip(
                      message: 'Switch camera',
                      child: GestureDetector(
                        onTap: isRunning && cameraStore.devices.value.length > 1 ? cameraStore.toggleCamera : null,
                        child: Container(
                          width: 50,
                          height: 50,
                          decoration: const BoxDecoration(color: AppColors.surfaceRaised, shape: BoxShape.circle),
                          alignment: Alignment.center,
                          child: Icon(Icons.cameraswitch_rounded, color: isRunning && cameraStore.devices.value.length > 1 ? Colors.white : AppColors.onSurfaceDim, size: 24),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}

class _LensTab extends StatelessWidget {
  const _LensTab({required this.label, required this.icon, required this.selected, required this.onTap});
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.onAccent : AppColors.onSurfaceMuted;
    return GestureDetector(
      onTap: selected ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : null,
          borderRadius: const BorderRadius.all(Radius.circular(19)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1)),
          ],
        ),
      ),
    );
  }
}

class _ZoomChip extends StatelessWidget {
  const _ZoomChip({required this.zoom, required this.onTap});
  final double zoom;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final selected = (cameraStore.currentZoom.value - zoom).abs() < 0.06;
      return GestureDetector(
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: AppColors.surface,
            shape: BoxShape.circle,
            border: Border.all(color: selected ? AppColors.accent : AppColors.border, width: selected ? 2 : 1),
          ),
          alignment: Alignment.center,
          child: Text('${zoom.toStringAsFixed(1)}×', style: TextStyle(color: selected ? AppColors.accent : AppColors.onSurfaceMuted, fontSize: 12, fontWeight: FontWeight.w700)),
        ),
      );
    });
  }
}

class _ProPill extends StatelessWidget {
  const _ProPill({required this.icon, required this.label, this.signalValue, this.activeOverride, required this.onTap});
  final IconData icon;
  final String label;
  final Signal<bool>? signalValue;
  final bool? activeOverride;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final active = activeOverride ?? signalValue?.value ?? false;
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.all(Radius.circular(16)),
            border: Border.all(color: active ? AppColors.accentBorder : AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: active ? AppColors.accent : AppColors.onSurfaceMuted),
              const SizedBox(width: 5),
              Text(label, style: TextStyle(color: active ? AppColors.accent : AppColors.onSurfaceMuted, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
            ],
          ),
        ),
      );
    });
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: TextStyle(color: selected ? AppColors.accent : AppColors.onSurfaceMuted, fontWeight: FontWeight.w600, fontSize: 13, letterSpacing: 1.2)),
            const SizedBox(height: 4),
            Container(width: selected ? 16 : 0, height: 2, color: AppColors.accent),
          ],
        ),
      ),
    );
  }
}
