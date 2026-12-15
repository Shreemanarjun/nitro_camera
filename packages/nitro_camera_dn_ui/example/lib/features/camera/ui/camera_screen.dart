import 'dart:io';

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera/native.dart';
import 'package:nitro_camera_dn_ui/nitro_camera_dn_ui.dart';
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../gallery/ui/gallery_screen.dart';
import '../state/camera_store.dart';
import 'theme/app_theme.dart';
import 'widgets/controls/bottom_controls.dart';
import 'widgets/controls/manual_controls_layer.dart';
import 'widgets/controls/top_bar.dart';
import 'widgets/controls/tray_layer.dart';
import 'widgets/overlays/camera_status_widgets.dart';
import 'widgets/overlays/capture_overlays.dart';
import 'widgets/overlays/frame_overlay.dart';
import 'widgets/overlays/processor_badge.dart';

/// The camera screen: preview + gestures (tap-to-focus, pinch-zoom, mode
/// swipe), control trays, scanner overlay, capture overlays and gallery.
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  double _baseScale = 1.0;

  @override
  void initState() {
    super.initState();
    try {
      NitroCamera.instance.setKeepScreenOn(1);
    } catch (_) {}
    cameraStore.init();
  }

  @override
  void dispose() {
    try {
      NitroCamera.instance.setKeepScreenOn(0);
    } catch (_) {}
    super.dispose();
  }

  void _handleTapToFocus(TapUpDetails details, BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || box.size.width == 0 || box.size.height == 0) return;
    final local = details.localPosition;
    final x = (local.dx / box.size.width).clamp(0.0, 1.0).toDouble();
    final y = (local.dy / box.size.height).clamp(0.0, 1.0).toDouble();
    cameraStore.setFocusPoint(x, y);
    cameraStore.focusIndicatorTrigger.value = local;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SignalBuilder(builder: (context) {
        final permission = cameraStore.cameraPermission.value;
        if (permission != 1) {
          return _PermissionGuard(
            status: permission,
            onGrant: () => cameraStore.grantPermission(),
          );
        }
        final loading = cameraStore.loading.value;
        if (loading) {
          return const Center(child: CircularProgressIndicator(color: AppColors.accent));
        }
        final controller = cameraStore.activeController.value;
        return Stack(
          fit: StackFit.expand,
          children: [
            // Camera preview + gestures.
            Positioned.fill(
              child: controller == null
                  ? const Center(child: Text('SELECT A CAMERA', style: TextStyle(color: Colors.white24, fontSize: 13)))
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) => _handleTapToFocus(d, context),
                      onScaleStart: (_) => _baseScale = cameraStore.currentZoom.value,
                      onScaleUpdate: (d) => cameraStore.setZoom(_baseScale * d.scale),
                      child: CameraPreview(controller: controller),
                    ),
            ),
            // Focus reticle.
            SignalBuilder(builder: (context) {
              final p = cameraStore.focusIndicatorTrigger.value;
              if (p == null) return const SizedBox();
              return Positioned(
                left: p.dx - 34,
                top: p.dy - 34,
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.accent, width: 2)),
                ),
              );
            }),
            // Zoom readout.
            SignalBuilder(builder: (context) {
              final zoom = cameraStore.currentZoom.value;
              if (zoom <= 1.02) return const SizedBox();
              return Positioned(
                top: 130,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: const BoxDecoration(color: Color(0x73000000), borderRadius: BorderRadius.all(Radius.circular(12))),
                    child: Text('${zoom.toStringAsFixed(1)}x', style: const TextStyle(color: AppColors.accent, fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ),
              );
            }),
            // Top controls, tray and manual panel (hidden while recording).
            SignalBuilder(builder: (context) {
              if (cameraStore.isRecording.value) return const SizedBox();
              return const Positioned.fill(
                child: Stack(
                  children: [
                    Positioned(top: 0, left: 0, right: 0, child: TopBar()),
                    Positioned.fill(child: TrayLayer()),
                    Positioned.fill(child: ManualControlsLayer()),
                  ],
                ),
              );
            }),
            // Scanner overlay.
            SignalBuilder(builder: (context) {
              if (cameraStore.mode.value != 'SCANNER') return const SizedBox();
              return Positioned.fill(child: FrameOverlay(isProcessing: cameraStore.frameProcessor.value != null));
            }),
            // Frame processor readout.
            SignalBuilder(builder: (context) {
              if (cameraStore.frameProcessor.value == null) return const SizedBox();
              return const ProcessorBadge();
            }),
            // Bottom controls.
            const Positioned(bottom: 0, left: 0, right: 0, child: BottomControls()),
            // Shutter flash overlay.
            SignalBuilder(builder: (context) {
              final trigger = cameraStore.shutterFlash.value;
              if (trigger == 0) return const SizedBox();
              return FlashOverlay(key: ValueKey('shutter_$trigger'));
            }),
            // FPS graph readout.
            SignalBuilder(builder: (context) {
              if (!cameraStore.showFpsGraph.value) return const SizedBox();
              return Positioned(
                right: 16,
                bottom: 200,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: const BoxDecoration(color: AppColors.surfaceStrong, borderRadius: BorderRadius.all(Radius.circular(10))),
                  child: Text('${cameraStore.fps.value} FPS', style: const TextStyle(color: AppColors.accent, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              );
            }),
            // Thumbnail badge for fresh photos.
            SignalBuilder(builder: (context) {
              final path = cameraStore.lastThumbnailPath.value;
              if (path == null || !File(path).existsSync() || cameraStore.isLastCapturedVideo.value || cameraStore.galleryOpen.value) return const SizedBox();
              return ThumbnailBadge(path: path, onTap: () => cameraStore.galleryOpen.value = true);
            }),
            // Recording HUD and error toast.
            const VideoRecordingHUD(),
            const CameraErrorToast(),
            // Gallery + media viewer overlays.
            const GalleryScreen(),
            const MediaViewer(),
          ],
        );
      }),
    );
  }
}

class _PermissionGuard extends StatelessWidget {
  const _PermissionGuard({required this.status, required this.onGrant});
  final int status;
  final VoidCallback onGrant;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.all(28),
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: AppColors.surfaceStrong,
          borderRadius: const BorderRadius.all(Radius.circular(24)),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.surfaceRaised),
              alignment: Alignment.center,
              child: const Icon(Icons.camera_alt_rounded, color: AppColors.accent, size: 30),
            ),
            const SizedBox(height: 16),
            const Text('Nitro Camera Ready', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              status == 0 ? 'Checking camera permission…' : 'Access required for high-performance preview',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.onSurfaceMuted, fontSize: 13),
            ),
            if (status == 2) ...[
              const SizedBox(height: 18),
              GestureDetector(
                onTap: onGrant,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  decoration: const BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.all(Radius.circular(20))),
                  child: const Text('GRANT CAMERA PERMISSION', style: TextStyle(color: AppColors.onAccent, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
