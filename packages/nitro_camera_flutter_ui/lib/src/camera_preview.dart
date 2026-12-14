import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nitro_camera/nitro_camera.dart';
import 'controller_listenable.dart';

/// How the preview fills its box (vision-camera's `resizeMode`).
enum PreviewResizeMode {
  /// Fill the box, cropping overflow (default).
  cover,

  /// Fit entirely inside the box, letterboxing as needed.
  contain,
}

/// Defines how the camera preview is rendered.
enum PreviewMode {
  /// Renders using Flutter's [Texture] widget. Best for performance and layering.
  texture,

  /// Renders using a native [AndroidView]. Uses hardware overlays for better
  /// battery efficiency but harder to layer Flutter widgets on top.
  ///
  /// **Android only** — no iOS platform view is registered, so on other
  /// platforms this falls back to [texture].
  platformView,

  /// Renders using [Texture] but wrapped in an Impeller-optimized fragment shader.
  impeller,
}

/// Renders the live camera preview using Flutter's GPU-accelerated [Texture] widget
/// or a native Platform View.
///
/// Wrap in an [AspectRatio] or [SizedBox] to control the layout size.
class CameraPreview extends StatelessWidget {
  const CameraPreview({
    super.key,
    required this.controller,
    this.mode = PreviewMode.platformView,
    this.resizeMode = PreviewResizeMode.cover,
    this.child,
  });

  /// The initialised [CameraController] providing the texture.
  final CameraController controller;

  /// The rendering mode to use.
  final PreviewMode mode;

  /// How the preview fills its box — [PreviewResizeMode.cover] (crop) or
  /// [PreviewResizeMode.contain] (letterbox).
  final PreviewResizeMode resizeMode;

  /// Optional overlay widget rendered on top of the camera preview.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller.listenable,
      builder: (context, _) {
        if (!controller.isInitialized) {
          return const Center(child: CircularProgressIndicator());
        }

        // Platform views only exist on Android — elsewhere fall back to the
        // Texture path instead of building an AndroidView that renders nothing.
        final effectiveMode = (mode == PreviewMode.platformView && defaultTargetPlatform != TargetPlatform.android) ? PreviewMode.texture : mode;

        Widget preview;
        switch (effectiveMode) {
          case PreviewMode.platformView:
            // Plain AndroidView + a TextureView-backed native view: Flutter
            // composites it via the Texture Layer path — correct aspect and
            // z-order. (A SurfaceView-backed view either falls back to Virtual
            // Display → slightly squeezed, or punches through behind Flutter
            // under Hybrid Composition → black preview.)
            // Key on textureId: creationParams are only sent at creation, so a
            // session reopen (new textureId) must create a NEW platform view —
            // otherwise the view stays bound to the dead session.
            preview = AndroidView(
              key: ValueKey('nitra_pv_${controller.textureId}'),
              viewType: 'dev.shreeman.nitro_camera/platform_view',
              creationParams: {'textureId': controller.textureId},
              creationParamsCodec: const StandardMessageCodec(),
            );
          case PreviewMode.impeller:
          case PreviewMode.texture:
            final texture = Texture(textureId: controller.textureId!);
            final transform = defaultTargetPlatform == TargetPlatform.android ? controller.previewTransform : null;
            if (transform != null && transform.direct == 1) {
              // Direct preview: the texture holds the raw sensor-orientation
              // buffer (an ImageReader-backed producer applies no transform),
              // so turn it upright here — clockwise by sensor ± display, as
              // camera_android_camerax's ImageReaderRotatedPreview does — and
              // mirror the front camera in SCREEN space after rotating (no
              // per-orientation axis choice, which is camerax's foldable bug,
              // flutter/flutter#190907). RotatedBox swaps the box's aspect.
              Widget upright = RotatedBox(
                quarterTurns: transform.rotationDegrees ~/ 90,
                child: SizedBox(
                  width: transform.bufferWidth.toDouble(),
                  height: transform.bufferHeight.toDouble(),
                  child: texture,
                ),
              );
              if (transform.mirrored == 1) upright = Transform.flip(flipX: true, child: upright);
              preview = FittedBox(
                fit: resizeMode == PreviewResizeMode.contain ? BoxFit.contain : BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: upright,
              );
            } else if (defaultTargetPlatform == TargetPlatform.android) {
              // The native GL renderer draws the FULL upright frame into the
              // producer surface (whose size Flutter controls and may not match
              // any aspect). Declaring the true content aspect here makes the
              // buffer's arbitrary aspect cancel out — same contract as iOS.
              // Content is upright, so swap stream dims when the sensor-vs-display
              // rotation leaves it portrait.
              final isLandscapeDisplay = MediaQuery.of(context).orientation == Orientation.landscape;
              final sensorRotated = controller.sensorOrientation % 180 != 0;
              final contentPortrait = sensorRotated != isLandscapeDisplay;
              final logicalWidth = contentPortrait ? controller.height : controller.width;
              final logicalHeight = contentPortrait ? controller.width : controller.height;
              preview = FittedBox(
                fit: resizeMode == PreviewResizeMode.contain ? BoxFit.contain : BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: logicalWidth.toDouble(),
                  height: logicalHeight.toDouble(),
                  child: texture,
                ),
              );
            } else {
              // iOS delivers the raw camera buffer via the Texture, so frame it
              // here: size a box to the (orientation-corrected) stream aspect and
              // cover/contain-fit it.
              final isPortrait = controller.sensorOrientation % 180 != 0;
              final logicalWidth = isPortrait ? controller.height : controller.width;
              final logicalHeight = isPortrait ? controller.width : controller.height;
              preview = FittedBox(
                fit: resizeMode == PreviewResizeMode.contain ? BoxFit.contain : BoxFit.cover,
                child: SizedBox(
                  width: logicalWidth.toDouble(),
                  height: logicalHeight.toDouble(),
                  child: texture,
                ),
              );
            }
        }

        return Stack(
          fit: StackFit.expand,
          children: [preview, if (child case final c?) c],
        );
      },
    );
  }
}

/// A [GestureDetector] wrapper that translates tap positions to normalised
/// camera coordinates (0.0–1.0) and focuses there.
///
/// vision-camera's `TapToFocusGestureController` with its
/// `addOnTapListener` / `addOnFocusCompletedListener` (v5.2.4): [onTap] fires
/// on every tap, before focusing; [onFocusCompleted] fires once the focus
/// scan for that tap has ended (`focused` = it ended sharp), e.g. to fade out
/// a focus ring.
class TapToFocusDetector extends StatelessWidget {
  const TapToFocusDetector({
    super.key,
    required this.controller,
    required this.child,
    this.onTap,
    this.onFocusCompleted,
  });

  final CameraController controller;
  final Widget child;

  /// The tapped point, normalised to 0..1 of this widget ((0,0) = top-left).
  final ValueChanged<Offset>? onTap;

  /// The tapped point and whether its focus scan ended sharp. Not called when
  /// the camera can't focus (fixed-focus lenses): exposure is still metered
  /// at the point, but there is no scan to complete.
  final void Function(Offset point, bool focused)? onFocusCompleted;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapUp: (details) {
        final box = context.findRenderObject() as RenderBox?;
        if (box == null) return;
        final local = box.globalToLocal(details.globalPosition);
        final point = Offset(
          (local.dx / box.size.width).clamp(0.0, 1.0),
          (local.dy / box.size.height).clamp(0.0, 1.0),
        );
        onTap?.call(point);
        final completed = onFocusCompleted;
        if (completed == null) {
          controller.focus(point.dx, point.dy);
          return;
        }
        // Only an awaitable focus can report completion. It throws on
        // fixed-focus cameras, where the plain call still meters exposure.
        // onError guards focusAt alone, so an error thrown by the callback
        // itself is not swallowed (and doesn't trigger a second focus).
        unawaited(
          controller
              .focusAt(point.dx, point.dy)
              .then(
                (focused) => completed(point, focused),
                onError: (Object _) {
                  // The session may have closed while the scan ran.
                  if (controller.isInitialized) {
                    try {
                      controller.focus(point.dx, point.dy);
                    } on CameraException catch (_) {}
                  }
                },
              ),
        );
      },
      child: child,
    );
  }
}

/// A pinch-to-zoom wrapper that drives [controller.setZoom].
class PinchToZoomDetector extends StatefulWidget {
  const PinchToZoomDetector({
    super.key,
    required this.controller,
    required this.child,
    this.minZoom,
    this.maxZoom,
    this.onZoomChanged,
  });

  final CameraController controller;
  final Widget child;

  /// The zoom factor the pinch just set (after clamping). Called many times
  /// during one pinch — vision-camera's `ZoomGestureController`
  /// `addOnZoomChangedListener` (v5.2.4), e.g. for a live "2.4×" label.
  final ValueChanged<double>? onZoomChanged;

  /// Zoom clamp overrides. Default to the device's own
  /// [CameraDeviceInfo.minZoom] / [CameraDeviceInfo.maxZoom] range.
  final double? minZoom;
  final double? maxZoom;

  @override
  State<PinchToZoomDetector> createState() => _PinchToZoomDetectorState();
}

class _PinchToZoomDetectorState extends State<PinchToZoomDetector> {
  double _baseZoom = 1.0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onScaleStart: (_) => _baseZoom = widget.controller.zoom,
      onScaleUpdate: (details) {
        final device = widget.controller.device;
        final newZoom = (_baseZoom * details.scale).clamp(
          widget.minZoom ?? device.minZoom,
          widget.maxZoom ?? device.maxZoom,
        );
        widget.controller.setZoom(newZoom);
        widget.onZoomChanged?.call(newZoom);
      },
      child: widget.child,
    );
  }
}
