import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';
import '../../../processors/luminance_processor.dart';
import '../../theme/app_theme.dart';

class ProcessorBadge extends StatelessWidget {
  const ProcessorBadge({super.key});
  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final luma = luminanceProcessor.luma.value;
      return Positioned(
        left: 16,
        top: 150,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: AppColors.surfaceStrong, borderRadius: const BorderRadius.all(Radius.circular(12)), border: Border.all(color: AppColors.border)),
          child: Text('LUMA · ${(luma * 100).round()}%', style: const TextStyle(color: AppColors.accent, fontSize: 11, fontWeight: FontWeight.w700)),
        ),
      );
    });
  }
}
