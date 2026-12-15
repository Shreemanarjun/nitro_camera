import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera/nitro_camera.dart';
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../../state/camera_store.dart';
import '../common/glass_tooltip.dart';
import '../../theme/app_theme.dart';

/// Compact lens / zoom dock for the active camera side. Front/back switching
/// lives in the bottom flip button, so the camera screen keeps one compact
/// segmented control above the PRO strip instead of two stacked rows.
class SensorTray extends StatelessWidget {
  const SensorTray({super.key});

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final devices = cameraStore.devices.value;
      final currentDevice = cameraStore.currentDevice.value;
      if (devices.isEmpty) return const SizedBox();

      final backCameras = devices.where((d) => d.isBackCamera).toList();
      final frontCameras = devices.where((d) => d.isFrontCamera).toList();
      final isFront = currentDevice?.isFrontCamera == true;
      final activeCameras = isFront ? frontCameras : backCameras;

      final baselineLens = backCameras.firstWhere(
        (d) => d.lensType == CameraLensType.wideAngle,
        orElse: () => backCameras.isNotEmpty ? backCameras.first : devices.first,
      );
      final baselineFocal = baselineLens.focalLength;

      final zoom = cameraStore.currentZoom.value;
      final digital2xActive = !isFront && currentDevice?.id == baselineLens.id && (zoom - 2.0).abs() < 0.1;

      return Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: const BorderRadius.all(Radius.circular(22)),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final d in activeCameras)
                  _buildLensChip(d, frontCameras, baselineFocal, baselineLens, isFront, digital2xActive, currentDevice),
                if (!isFront && backCameras.isNotEmpty)
                  _LensChip(
                    label: '2.0×',
                    tooltip: '2× digital zoom',
                    selected: digital2xActive,
                    onTap: () {
                      cameraStore.selectDevice(baselineLens).then((_) => cameraStore.setZoom(2.0));
                    },
                  ),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _buildLensChip(
    CameraDeviceInfo d,
    List<CameraDeviceInfo> frontCameras,
    double baselineFocal,
    CameraDeviceInfo baselineLens,
    bool isFront,
    bool digital2xActive,
    CameraDeviceInfo? currentDevice,
  ) {
    final isSelected = currentDevice?.id == d.id && !(digital2xActive && d.id == baselineLens.id);
    String label;
    if (d.isFrontCamera) {
      label = frontCameras.length > 1 ? '${(d.focalLength / frontCameras.first.focalLength).toStringAsFixed(1)}×' : 'SELF';
    } else {
      final relZoom = d.focalLength / baselineFocal;
      label = relZoom > 0.9 && relZoom < 1.1 ? '1.0×' : '${relZoom.toStringAsFixed(1)}×';
    }
    return _LensChip(
      label: label,
      tooltip: d.isFrontCamera ? 'Selfie camera' : 'Lens $label',
      selected: isSelected,
      onTap: () {
        if (currentDevice?.id == d.id) {
          cameraStore.setZoom(d.neutralZoom);
        } else {
          cameraStore.selectDevice(d);
        }
      },
    );
  }
}

class _LensChip extends StatelessWidget {
  const _LensChip({required this.label, required this.tooltip, required this.selected, required this.onTap});
  final String label;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassTooltip(
      message: tooltip,
      preferBelow: false,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: AppMotion.fast,
          curve: AppMotion.curve,
          height: 34,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.accent : Colors.transparent,
            borderRadius: const BorderRadius.all(Radius.circular(17)),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? AppColors.onAccent : AppColors.onSurfaceMuted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ),
    );
  }
}
