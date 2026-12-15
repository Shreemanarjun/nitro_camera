import 'dart:io';

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../../state/camera_store.dart';
import '../common/feedback.dart';
import '../common/glass_tooltip.dart';
import '../common/upright.dart';
import '../../theme/app_theme.dart';

/// Bottom main controls: mode swiper, gallery thumb, ring shutter and flip
/// camera button (same as the Flutter example).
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

      return Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          padding: const EdgeInsets.only(bottom: 60),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                isRecording ? AppColors.danger.withValues(alpha: 0.1) : Colors.transparent,
                Colors.black.withValues(alpha: 0.6),
              ],
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),

              // MODE SWIPER — hidden while recording.
              if (!isRecording)
                SizedBox(
                  height: 46,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final m in const ['SCANNER', 'PHOTO', 'VIDEO'])
                        GestureDetector(
                          onTap: () {
                            hapticSelection();
                            cameraStore.setMode(m);
                          },
                          child: Container(
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 22),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  m,
                                  style: TextStyle(
                                    color: mode == m ? AppColors.accent : AppColors.onSurfaceMuted,
                                    fontWeight: mode == m ? FontWeight.w700 : FontWeight.w600,
                                    fontSize: 13,
                                    letterSpacing: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                AnimatedContainer(
                                  duration: AppMotion.normal,
                                  curve: AppMotion.curve,
                                  width: mode == m ? 18 : 0,
                                  height: 2,
                                  decoration: const BoxDecoration(
                                    color: AppColors.accent,
                                    borderRadius: BorderRadius.all(Radius.circular(2)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),

              // MAIN CONTROLS
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Gallery thumbnail.
                    GlassTooltip(
                      message: 'Gallery',
                      preferBelow: false,
                      child: GestureDetector(
                        onTap: () => cameraStore.galleryOpen.value = true,
                        child: Upright(
                          child: Container(
                            width: 52,
                            height: 52,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.border),
                              boxShadow: AppShadow.soft,
                            ),
                            child: lastCapturedPath != null && !isLastCapturedVideo && !lastCapturedPath.toLowerCase().endsWith('.mp4')
                                ? ClipRRect(
                                    borderRadius: const BorderRadius.all(Radius.circular(26)),
                                    child: Image.file(File(lastCapturedPath), width: 52, height: 52, fit: BoxFit.cover),
                                  )
                                : Icon(
                                    lastCapturedPath != null ? Icons.play_circle_rounded : Icons.photo_library_outlined,
                                    color: lastCapturedPath != null ? Colors.white : AppColors.onSurfaceMuted,
                                    size: lastCapturedPath != null ? 28 : 22,
                                  ),
                          ),
                        ),
                      ),
                    ),

                    // Shutter / record.
                    GlassTooltip(
                      message: mode == 'VIDEO'
                          ? (isRecording ? 'Stop recording' : 'Record video')
                          : 'Take photo',
                      preferBelow: false,
                      child: GestureDetector(
                        onTap: isRunning
                            ? () {
                                hapticMedium();
                                if (mode == 'PHOTO' || mode == 'SCANNER') {
                                  cameraStore.takePhoto();
                                } else if (mode == 'VIDEO') {
                                  cameraStore.toggleRecording();
                                }
                              }
                            : null,
                        child: AnimatedOpacity(
                          duration: AppMotion.fast,
                          opacity: isRunning ? 1 : 0.4,
                          child: Container(
                            width: 82,
                            height: 82,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isRecording ? AppColors.danger.withValues(alpha: 0.35) : Colors.white,
                                width: 4,
                              ),
                              boxShadow: isRecording
                                  ? AppShadow.glow(AppColors.danger, alpha: 0.45)
                                  : AppShadow.soft,
                            ),
                            child: Center(
                              child: AnimatedContainer(
                                duration: AppMotion.normal,
                                curve: AppMotion.curve,
                                width: isRecording ? 30 : 64,
                                height: isRecording ? 30 : 64,
                                decoration: BoxDecoration(
                                  color: (mode == 'VIDEO' || isRecording) ? AppColors.danger : Colors.white,
                                  shape: isRecording ? BoxShape.rectangle : BoxShape.circle,
                                  borderRadius: isRecording
                                      ? const BorderRadius.all(Radius.circular(8))
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    _FlipCameraButton(enabled: isRunning),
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

class _FlipCameraButton extends StatefulWidget {
  const _FlipCameraButton({required this.enabled});
  final bool enabled;

  @override
  State<_FlipCameraButton> createState() => _FlipCameraButtonState();
}

class _FlipCameraButtonState extends State<_FlipCameraButton> {
  double _turns = 0;

  @override
  Widget build(BuildContext context) {
    return GlassTooltip(
      message: 'Switch camera',
      preferBelow: false,
      child: GestureDetector(
        onTap: widget.enabled
            ? () {
                hapticLight();
                setState(() => _turns += 0.5);
                cameraStore.toggleCamera();
              }
            : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: widget.enabled ? 1.0 : 0.55,
          child: Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border),
            ),
            child: Upright(
              child: AnimatedRotation(
                turns: _turns,
                duration: const Duration(milliseconds: 550),
                curve: Curves.easeInOutCubic,
                child: const Icon(Icons.sync_rounded, color: Colors.white, size: 26),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
