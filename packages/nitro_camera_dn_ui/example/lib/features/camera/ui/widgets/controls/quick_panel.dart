import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';
import '../../../state/camera_store.dart';
import '../../theme/app_theme.dart';

/// Resolution / FPS dropdown anchored under the top icon strip.
class QuickPanel extends StatelessWidget {
  const QuickPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      if (!cameraStore.quickSettingsOpen.value) return const SizedBox();
      final w = cameraStore.width.value;
      final fps = cameraStore.fps.value;
      final showFps = cameraStore.showFpsGraph.value;
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceStrong,
          borderRadius: const BorderRadius.all(Radius.circular(18)),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _seg('720P', w == 1280, () => cameraStore.setResolution(1280, 720, fps)),
                const SizedBox(width: 6),
                _seg('1080P', w == 1920, () => cameraStore.setResolution(1920, 1080, fps)),
                const SizedBox(width: 6),
                _seg('4K', w == 3840, () => cameraStore.setResolution(3840, 2160, fps)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _seg('30 FPS', fps == 30, () => cameraStore.setResolution(w, w == 3840 ? 2160 : (w == 1280 ? 720 : 1080), 30)),
                const SizedBox(width: 6),
                _seg('60 FPS', fps == 60, () => cameraStore.setResolution(w, w == 3840 ? 2160 : (w == 1280 ? 720 : 1080), 60)),
                const SizedBox(width: 6),
                _seg('FPS GRAPH', showFps, () => cameraStore.showFpsGraph.value = !showFps),
              ],
            ),
          ],
        ),
      );
    });
  }

  Widget _seg(String label, bool active, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: active ? AppColors.accent : AppColors.surfaceRaised,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Text(label, style: TextStyle(color: active ? AppColors.onAccent : AppColors.onSurfaceMuted, fontSize: 10, fontWeight: FontWeight.w700)),
    ),
  );
}
