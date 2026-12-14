import 'dart:async';

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:nitro_camera_flutter_ui/nitro_camera_flutter_ui.dart';
import 'package:signals/signals_flutter.dart';

import '../../../state/camera_store.dart';
import '../common/glass_tooltip.dart';
import '../../theme/app_theme.dart';

/// FRONT/BACK category selector + per-side lens circles (vision-camera-style
/// device categories with relative-zoom labels).
class SensorTray extends StatelessWidget {
  const SensorTray({super.key});

  void _selectCategory(List<CameraDeviceInfo> cams) {
    if (cams.isEmpty) return;
    // Prefer the 1.0× baseline lens of the chosen side.
    final baseline = cams.firstWhere(
      (d) => d.lensType == CameraLensType.wideAngle,
      orElse: () => cams.first,
    );
    cameraStore.selectDevice(baseline);
  }

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final devices = cameraStore.devices.value;
      final currentDevice = cameraStore.currentDevice.value;
      if (devices.isEmpty) return const SizedBox.shrink();

      final backCameras = devices.where((d) => d.isBackCamera).toList();
      final frontCameras = devices.where((d) => d.isFrontCamera).toList();
      final isFront = currentDevice?.isFrontCamera == true;
      final activeCameras = (isFront ? frontCameras : backCameras);

      final baselineLens = backCameras.firstWhere(
        (d) => d.lensType == CameraLensType.wideAngle,
        orElse: () =>
            backCameras.isNotEmpty ? backCameras.first : devices.first,
      );
      final baselineFocal = baselineLens.focalLength;

      // Stock cameras expose 2× as a main-sensor digital crop when there is no
      // dedicated telephoto: active when the wide back camera is selected with
      // zoom ≈ 2.0 (see the DIGITAL chip below).
      final zoom = cameraStore.currentZoom.value;
      final digital2xActive =
          !isFront &&
          currentDevice?.id == baselineLens.id &&
          (zoom - 2.0).abs() < 0.1;

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. FRONT / BACK category selector (only when both exist).
          if (backCameras.isNotEmpty && frontCameras.isNotEmpty)
            _CategoryTabs(
              isFront: isFront,
              onBack: () => _selectCategory(backCameras),
              onFront: () => _selectCategory(frontCameras),
            ),
          const SizedBox(height: 12),

          // 2. Lens / zoom options for the active category.
          SizedBox(
            height: 60,
            child: Center(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ...activeCameras.map((d) {
                      // The physical-lens chip yields "selected" to the 2×
                      // digital chip when the crop is active.
                      final isSelected =
                          currentDevice?.id == d.id &&
                          !(digital2xActive && d.id == baselineLens.id);

                      String label;
                      if (d.isFrontCamera) {
                        // Front side: distinguish multiple front lenses if present.
                        label = frontCameras.length > 1
                            ? "${(d.focalLength / (frontCameras.first.focalLength)).toStringAsFixed(1)}×"
                            : "SELF";
                      } else {
                        final relZoom = d.focalLength / baselineFocal;
                        label = relZoom > 0.9 && relZoom < 1.1
                            ? "1.0×"
                            : "${relZoom.toStringAsFixed(1)}×";
                      }

                      return _LensChip(
                        label: label,
                        tooltip: d.isFrontCamera
                            ? 'Selfie camera'
                            : 'Lens $label',
                        selected: isSelected,
                        onTap: () {
                          if (currentDevice?.id == d.id) {
                            // Re-tapping the active lens resets any digital
                            // crop back to the lens's neutral zoom.
                            cameraStore.setZoom(d.neutralZoom);
                          } else {
                            cameraStore.selectDevice(d);
                          }
                        },
                      );
                    }),

                    // 2× DIGITAL — main-sensor crop, like stock cameras that
                    // have no telephoto: select the wide back camera, then
                    // punch the zoom to 2.0.
                    if (!isFront && backCameras.isNotEmpty)
                      _LensChip(
                        label: "2.0×",
                        tooltip: '2× digital zoom',
                        selected: digital2xActive,
                        onTap: () => unawaited(
                          cameraStore
                              .selectDevice(baselineLens)
                              .then((_) => cameraStore.setZoom(2.0)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    });
  }
}

/// One circular lens/zoom chip (physical lens or digital crop).
class _LensChip extends StatelessWidget {
  final String label;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;
  const _LensChip({
    required this.label,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GlassTooltip(
      message: tooltip,
      preferBelow: false,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: selected ? 54 : 44,
          height: selected ? 54 : 44,
          margin: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            // iOS Camera zoom buttons: a dark disc always, the active factor
            // in yellow with a hairline yellow ring — not a solid fill.
            color: AppColors.surfaceStrong,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? AppColors.accent : AppColors.border,
              width: selected ? 1.5 : 1,
            ),
            boxShadow: selected
                ? AppShadow.glow(AppColors.accent, alpha: 0.28)
                : null,
          ),
          child: Center(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected ? AppColors.accent : AppColors.onSurfaceMuted,
                fontSize: selected ? 13 : 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// FRONT / BACK segmented selector.
class _CategoryTabs extends StatelessWidget {
  final bool isFront;
  final VoidCallback onBack;
  final VoidCallback onFront;
  const _CategoryTabs({
    required this.isFront,
    required this.onBack,
    required this.onFront,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.all(Radius.circular(20)),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            borderRadius: const BorderRadius.all(Radius.circular(20)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _tab('BACK', Icons.camera_rear, !isFront, onBack, 'Back cameras'),
              _tab(
                'FRONT',
                Icons.camera_front,
                isFront,
                onFront,
                'Front cameras',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(
    String label,
    IconData icon,
    bool selected,
    VoidCallback onTap,
    String tooltip,
  ) {
    return GlassTooltip(
      message: tooltip,
      preferBelow: false,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppColors.accent : Colors.transparent,
            borderRadius: const BorderRadius.all(Radius.circular(18)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 13,
                color: selected ? Colors.black : Colors.white60,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.black : Colors.white60,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
