import 'dart:math' as math;

import 'package:nitro_camera_dn_ui/nitro_camera_dn_ui.dart';
import 'package:signals_core/signals_core.dart';

import 'frame_processor.dart';

/// Demo processor: computes the mean luma of the latest frame and publishes it
/// on [luma] (0..1) so the PROC badge can render live scene brightness.
class LuminanceProcessor implements FrameProcessor {
  final luma = signal(0.0);
  bool _busy = false;

  @override
  String get name => 'Luminance';

  @override
  void onAttach(CameraController controller) {
  }

  @override
  void onDetach() {
  }

  @override
  void processFrame(CameraFrame frame) {
    if (_busy || frame.pixels.isEmpty) return;
    _busy = true;
    try {
      final pixels = frame.pixels;
      var sum = 0;
      var count = 0;
      final step = math.max(1, pixels.length ~/ 512);
      for (var i = 0; i < pixels.length; i += step) {
        sum += pixels[i];
        count++;
      }
      if (count > 0) luma.value = (sum / count) / 255.0;
    } finally {
      _busy = false;
    }
  }
}

final luminanceProcessor = LuminanceProcessor();
