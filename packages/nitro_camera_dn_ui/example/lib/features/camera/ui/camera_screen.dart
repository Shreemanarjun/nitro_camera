import 'dart:io';

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera/native.dart' show NitroCamera;
import 'package:nitro_camera_dn_ui/nitro_camera_dn_ui.dart';
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../gallery/ui/gallery_screen.dart';
import '../../gallery/ui/media_viewer_screen.dart';
import '../state/camera_store.dart';
import 'theme/app_theme.dart';
import 'widgets/common/feedback.dart';
import 'widgets/controls/bottom_controls.dart';
import 'widgets/controls/manual_controls_layer.dart';
import 'widgets/controls/top_bar.dart';
import 'widgets/controls/tray_layer.dart';
import 'widgets/overlays/camera_status_widgets.dart';
import 'widgets/overlays/capture_overlays.dart';
import 'widgets/overlays/filtered_preview.dart';
import 'widgets/overlays/frame_overlay.dart';
import 'widgets/overlays/processor_badge.dart';
import 'widgets/sheets/settings_sheet.dart';
import 'widgets/transitions/camera_switch_loader.dart';
import 'widgets/transitions/switch_dim_overlay.dart';

/// The camera screen: preview + gestures (tap-to-focus, pinch-zoom, mode
/// swipe), the control trays, the scanner overlay and the capture overlays.
/// All state lives in [cameraStore]; this widget is pure composition.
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

  void _handleSwipe(DragEndDetails details) {
    final v = details.primaryVelocity ?? details.velocity.pixelsPerSecond.dx;
    const modes = ['SCANNER', 'PHOTO', 'VIDEO'];
    final currentIndex = modes.indexOf(cameraStore.mode.value);
    if (v < -300) {
      if (currentIndex >= 0 && currentIndex < modes.length - 1) {
        cameraStore.setMode(modes[currentIndex + 1]);
      }
    } else if (v > 300) {
      if (currentIndex > 0) {
        cameraStore.setMode(modes[currentIndex - 1]);
      }
    }
  }

  void _openLastCapture() {
    final items = cameraStore.capturedMedia.value.reversed.toList();
    if (items.isEmpty) return;
    final last = cameraStore.lastCapturedPath.value;
    var index = items.indexWhere((m) => m.path == last);
    if (index < 0) index = 0;
    cameraStore.viewerIndex.value = index;
  }

  void _handleTapToFocus(TapUpDetails details, double pvW, double pvH, double pvLeft, double pvTop) {
    if (pvW <= 0 || pvH <= 0) return;
    final local = details.localPosition;
    final x = (local.dx / pvW).clamp(0.0, 1.0).toDouble();
    final y = (local.dy / pvH).clamp(0.0, 1.0).toDouble();
    cameraStore.setFocusPoint(x, y);
    cameraStore.focusIndicatorTrigger.value = Offset(pvLeft + local.dx, pvTop + local.dy);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SignalBuilder(builder: (context) {
        final permission = cameraStore.cameraPermission.value;
        if (permission != 1) {
          return PermissionGuard(cameraStatus: permission, onGrant: () => cameraStore.grantPermission());
        }
        final loading = cameraStore.loading.value;
        if (loading) {
          return const Center(child: CircularProgressIndicator(color: AppColors.accent));
        }

        final controller = cameraStore.activeController.value;
        final screen = MediaQuery.of(context).size;
        final ar = cameraStore.selectedAspectRatio.value;
        final cover = cameraStore.resizeCover.value;
        final galleryOpen = cameraStore.galleryOpen.value;
        final viewerIndex = cameraStore.viewerIndex.value;
        final settingsOpen = cameraStore.settingsOpen.value;
        final fullOverlay = galleryOpen || viewerIndex != null || settingsOpen;

        // Preview viewport sizing: full-screen cover by default; aspect-ratio
        // selection letterboxes the box; CONTAIN fits the upright content.
        double pvW = screen.width, pvH = screen.height;
        if (ar != null) {
          if (screen.width / screen.height > ar) {
            pvH = screen.height;
            pvW = pvH * ar;
          } else {
            pvW = screen.width;
            pvH = pvW / ar;
          }
        } else if (!cover && controller != null && controller.isInitialized) {
          final sensorRotated = controller.sensorOrientation % 180 != 0;
          final logicalW = sensorRotated ? controller.height : controller.width;
          final logicalH = sensorRotated ? controller.width : controller.height;
          final contentAspect = logicalH == 0 ? 1.0 : logicalW / logicalH;
          if (screen.width / screen.height > contentAspect) {
            pvH = screen.height;
            pvW = pvH * contentAspect;
          } else {
            pvW = screen.width;
            pvH = pvW / contentAspect;
          }
        }
        final pvLeft = (screen.width - pvW) / 2;
        final pvTop = (screen.height - pvH) / 2;

        return Stack(
          fit: StackFit.expand,
          children: [
            // 1. Camera preview + gestures (always mounted, bottom layer).
            Positioned(
              left: pvLeft,
              top: pvTop,
              width: pvW,
              height: pvH,
              child: controller == null
                  ? const Center(
                      child: Text('SELECT A CAMERA', style: TextStyle(color: Colors.white24, fontSize: 13)),
                    )
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) => _handleTapToFocus(d, pvW, pvH, pvLeft, pvTop),
                      onHorizontalDragEnd: _handleSwipe,
                      onScaleStart: (_) => _baseScale = cameraStore.currentZoom.value,
                      onScaleUpdate: (details) {
                        final newZoom = _baseScale * details.scale;
                        if ((newZoom - cameraStore.currentZoom.value).abs() > 0.05) {
                          hapticSelection();
                        }
                        cameraStore.setZoom(newZoom);
                      },
                      child: FilteredPreview(child: CameraPreview(controller: controller)),
                    ),
            ),

            // ---- Camera chrome (hidden while a full-screen overlay is open so
            // native z-order can never put it above the overlay) ----
            if (!fullOverlay) ...[
              // Session-reopen loader + dim overlay.
              Positioned.fill(
                child: SignalBuilder(builder: (context) {
                  if (!cameraStore.isSwitching.value) return const SizedBox();
                  return const CameraSwitchLoader();
                }),
              ),
              const Positioned.fill(child: SwitchDimOverlay()),

              // Zoom indicator.
              Positioned(
                left: 0,
                right: 0,
                top: screen.height * 0.3,
                child: SignalBuilder(builder: (context) {
                  final zoom = cameraStore.currentZoom.value;
                  if (zoom <= 1.02) return const SizedBox();
                  return Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: const BoxDecoration(
                        color: Colors.black45,
                        borderRadius: BorderRadius.all(Radius.circular(12)),
                      ),
                      child: Text(
                        '${zoom.toStringAsFixed(1)}x',
                        style: const TextStyle(color: AppColors.accent, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  );
                }),
              ),

              // Tap-to-focus reticle.
              Positioned.fill(
                child: SignalBuilder(builder: (context) {
                  final offset = cameraStore.focusIndicatorTrigger.value;
                  if (offset == null) return const SizedBox();
                  return Stack(
                    fit: StackFit.expand,
                    children: [FocusIndicator(key: ValueKey(offset), offset: offset)],
                  );
                }),
              ),

              // Top controls + tray layer (hidden while recording).
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _HideWhileRecording(child: const TopBar()),
              ),
              const Positioned.fill(child: _HideWhileRecording(child: TrayLayer())),

              // Scanner overlay (QR / 1D / 2D / ALL).
              Positioned.fill(
                child: SignalBuilder(builder: (context) {
                  if (cameraStore.mode.value != 'SCANNER') return const SizedBox();
                  return const FrameOverlay(isProcessing: true);
                }),
              ),

              // Custom frame-processor readout (PROC chip).
              Positioned(
                left: 16,
                top: 120,
                child: SignalBuilder(builder: (context) {
                  if (cameraStore.frameProcessor.value == null) return const SizedBox();
                  return const ProcessorBadge();
                }),
              ),

              // Interactive manual focus + exposure layer.
              const Positioned.fill(child: _HideWhileRecording(child: ManualControlsLayer())),

              // Bottom main controls.
              const Positioned(bottom: 0, left: 0, right: 0, child: BottomControls()),

              // Shutter flash at the native shutter moment.
              Positioned.fill(
                child: SignalBuilder(builder: (context) {
                  final trigger = cameraStore.shutterFlash.value;
                  if (trigger == 0) return const SizedBox();
                  return FlashOverlay(key: ValueKey('shutter_$trigger'));
                }),
              ),

              // Fast preview thumbnail (photo capture).
              Positioned(
                left: 16,
                bottom: 200,
                child: SignalBuilder(builder: (context) {
                  final path = cameraStore.lastThumbnailPath.value;
                  if (path == null || !File(path).existsSync() || cameraStore.isLastCapturedVideo.value) {
                    return const SizedBox();
                  }
                  return ThumbnailBadge(key: ValueKey(path), path: path, onTap: _openLastCapture);
                }),
              ),

              // Dev FPS graph overlay.
              Positioned(
                right: 16,
                bottom: 200,
                child: SignalBuilder(builder: (context) {
                  if (!cameraStore.showFpsGraph.value) return const SizedBox();
                  return CameraFpsGraph(targetFps: cameraStore.fps.value.toDouble());
                }),
              ),

              // Recording HUD.
              Positioned.fill(
                child: SignalBuilder(builder: (context) {
                  if (!cameraStore.isRecording.value) return const SizedBox();
                  return const VideoRecordingHUD();
                }),
              ),
            ],

            // Gallery overlay.
            if (galleryOpen) const Positioned.fill(child: GalleryScreen()),

            // Media viewer overlay.
            if (viewerIndex != null)
              Positioned.fill(
                child: MediaViewerScreen(key: ValueKey('viewer_$viewerIndex'), initialIndex: viewerIndex),
              ),

            // Unified PRO / CONFIG settings sheet.
            if (settingsOpen) const Positioned.fill(child: SettingsSheet()),

            // Dismissible error toast (topmost feedback).
            Positioned.fill(
              child: SignalBuilder(builder: (context) {
                final msg = cameraStore.errorMessage.value;
                if (msg == null) return const SizedBox();
                return CameraErrorToast(message: msg, onDismiss: () => cameraStore.errorMessage.value = null);
              }),
            ),
          ],
        );
      }),
    );
  }
}

/// Hides a control while recording is live.
class _HideWhileRecording extends StatelessWidget {
  const _HideWhileRecording({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      if (cameraStore.isRecording.value) return const SizedBox();
      return child;
    });
  }
}
