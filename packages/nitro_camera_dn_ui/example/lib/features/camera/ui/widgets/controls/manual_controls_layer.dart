import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';
import '../../../state/camera_store.dart';
import '../../theme/app_theme.dart';

/// Compact manual exposure panel (EV -2..+2) shown when MANUAL is enabled.
class ManualControlsLayer extends StatelessWidget {
  const ManualControlsLayer({super.key});
  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      if (!cameraStore.manualPanelOpen.value || cameraStore.mode.value == 'SCANNER') return const SizedBox();
      return Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 480),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surfaceStrong,
              borderRadius: const BorderRadius.all(Radius.circular(18)),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('EXPOSURE', style: TextStyle(color: AppColors.onSurfaceMuted, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1)),
                const SizedBox(width: 10),
                _StepButton(label: '−', onTap: () => _bump(-0.5)),
                const SizedBox(width: 8),
                _StepButton(label: '+', onTap: () => _bump(0.5)),
              ],
            ),
          ),
        ),
      );
    });
  }

  void _bump(double delta) {
    final c = cameraStore.activeController.value;
    final d = cameraStore.currentDevice.value;
    if (c == null || d == null) return;
    try {
      final next = (c.exposure + delta).clamp(d.minExposure, d.maxExposure).toDouble();
      c.setExposure(next);
    } catch (_) {}
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 34,
      height: 30,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: AppColors.surfaceRaised, borderRadius: BorderRadius.all(Radius.circular(10))),
      child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
    ),
  );
}
