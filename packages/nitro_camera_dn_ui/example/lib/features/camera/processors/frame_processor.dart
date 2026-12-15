import 'package:nitro_camera_dn_ui/nitro_camera_dn_ui.dart';

/// Dart-side frame processor contract — plugins receive every camera frame on
/// the shared broadcast stream and can draw into the live analysis result.
abstract class FrameProcessor {
  String get name;
  void onAttach(CameraController controller);
  void onDetach();
  void processFrame(CameraFrame frame);
}
