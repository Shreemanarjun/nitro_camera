import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';
import '../../../processors/luminance_processor.dart';
import '../../../state/camera_store.dart';
import '../../theme/app_theme.dart';

/// Small glass badge showing the active custom [FrameProcessor]'s name and
/// its live output (demo LUMA processor) + live profiling stats.
class ProcessorBadge extends StatelessWidget {
  const ProcessorBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final processor = cameraStore.frameProcessor.value;
      if (processor == null) return const SizedBox();
      final value = processor is LuminanceFrameProcessor ? ' ${processor.percent.value}%' : '';
      final fps = cameraStore.processorFps.value;
      final ms = cameraStore.processorAvgMs.value;
      final stats = fps > 0 ? ' · ${fps.toStringAsFixed(0)}FPS ${ms.toStringAsFixed(1)}ms' : '';
      return Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.40),
              borderRadius: const BorderRadius.all(Radius.circular(12)),
              border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.memory_rounded, size: 12, color: AppColors.accent),
                const SizedBox(width: 6),
                Text(
                  '${processor.name}$value$stats',
                  style: const TextStyle(color: AppColors.accent, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.2),
                ),
              ],
            ),
          );
    });
  }
}
