import 'package:dartnative/dartnative.dart';
import 'package:nitro/nitro.dart';

import 'dartnative_plugin_registrant.dart';
import 'features/camera/ui/camera_screen.dart';

void main() {
  DartNativePluginRegistrant.registerAll();
  // Lock the camera UI to portrait (same as the Flutter example).
  try {
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
  } catch (_) {}
  NitroConfig.instance.enable(
    slowCallThresholdMs: 200,
    level: NitroLogLevel.warning,
  );
  runApp(const CameraScreen());
}
