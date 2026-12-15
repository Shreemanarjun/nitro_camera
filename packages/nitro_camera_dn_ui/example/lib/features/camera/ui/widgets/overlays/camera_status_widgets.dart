import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';
import '../../../state/camera_store.dart';
import '../../theme/app_theme.dart';

class VideoRecordingHUD extends StatelessWidget {
  const VideoRecordingHUD({super.key});
  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      if (!cameraStore.isRecording.value) return const SizedBox();
      final secs = cameraStore.recordingDuration.value;
      return Positioned(
        top: 96,
        left: 0,
        right: 0,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: AppColors.danger, borderRadius: const BorderRadius.all(Radius.circular(14))),
            child: Text('REC  ${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ),
      );
    });
  }
}

/// Renders the top-level dismissible error toast.
class CameraErrorToast extends StatelessWidget {
  const CameraErrorToast({super.key});
  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final msg = cameraStore.errorMessage.value;
      if (msg == null) return const SizedBox();
      return Positioned(
        left: 16,
        right: 16,
        top: 130,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: AppColors.surfaceStrong, borderRadius: const BorderRadius.all(Radius.circular(12)), border: Border.all(color: AppColors.danger)),
          child: Text(msg, style: const TextStyle(color: Colors.white, fontSize: 12)),
        ),
      );
    });
  }
}
