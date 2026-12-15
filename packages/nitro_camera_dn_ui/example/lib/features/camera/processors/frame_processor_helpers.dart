/// Composition helpers mirroring react-native-vision-camera's frame-processor
/// toolkit, adapted for the DartNative example:
///
///  * [TargetFpsProcessor]      = VisionCamera `runAtTargetFps(fps, ...)`
///  * [AsyncFrameProcessor]     = VisionCamera `AsyncRunner.runAsync(...)`
///  * [CompositeFrameProcessor] = calling multiple plugins in one processor
library;

import 'dart:developer' as developer;

import 'package:nitro_camera/nitro_camera.dart';

import 'frame_processor.dart';

/// Runs [inner] at most [targetFps] times per second, dropping every frame
/// that arrives faster (VisionCamera `runAtTargetFps` parity).
class TargetFpsProcessor implements FrameProcessor {
  final FrameProcessor inner;
  final double targetFps;
  int _lastAcceptedTs = 0;

  TargetFpsProcessor({required this.targetFps, required this.inner}) : assert(targetFps > 0);

  @override
  String get name => '${inner.name}@${targetFps.toStringAsFixed(0)}fps';

  @override
  void onAttach(CameraController controller) => inner.onAttach(controller);

  @override
  void processFrame(CameraFrame frame) {
    final minIntervalMs = 1000 / targetFps;
    if (_lastAcceptedTs != 0 && (frame.timestamp - _lastAcceptedTs) < minIntervalMs) {
      return;
    }
    _lastAcceptedTs = frame.timestamp;
    inner.processFrame(frame);
  }

  @override
  void onDetach() {
    _lastAcceptedTs = 0;
    inner.onDetach();
  }
}

/// Base class for heavy processors (VisionCamera `runAsync` parity).
abstract class AsyncFrameProcessor<T> implements FrameProcessor {
  bool _busy = false;

  /// Frames skipped because [processAsync] was still running (diagnostics).
  int droppedFrames = 0;

  /// Whether an async invocation is currently in flight.
  bool get isBusy => _busy;

  T copyForAsync(CameraFrame frame);

  Future<void> processAsync(T data);

  @override
  void processFrame(CameraFrame frame) {
    if (_busy) {
      droppedFrames++;
      return;
    }
    final data = copyForAsync(frame);
    _busy = true;
    () async {
      try {
        await processAsync(data);
      } catch (e) {
        developer.log('AsyncFrameProcessor "$name" failed: $e', name: 'nitro_camera_dn');
      } finally {
        _busy = false;
      }
    }();
  }
}

/// Fans one frame out to several processors.
class CompositeFrameProcessor implements FrameProcessor {
  final List<FrameProcessor> children;

  CompositeFrameProcessor(this.children) : assert(children.isNotEmpty);

  @override
  String get name => children.map((c) => c.name).join('+');

  @override
  void onAttach(CameraController controller) {
    for (final c in children) {
      c.onAttach(controller);
    }
  }

  @override
  void processFrame(CameraFrame frame) {
    for (final c in children) {
      try {
        c.processFrame(frame);
      } catch (e) {
        developer.log('FrameProcessor "${c.name}" failed: $e', name: 'nitro_camera_dn');
      }
    }
  }

  @override
  void onDetach() {
    for (final c in children) {
      c.onDetach();
    }
  }
}
