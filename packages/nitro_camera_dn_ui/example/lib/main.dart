import 'package:dartnative/dartnative.dart';
import 'package:nitro/nitro.dart';

import 'dartnative_plugin_registrant.dart';
import 'features/camera/state/camera_store.dart';
import 'features/camera/ui/camera_screen.dart';

void main() {
  DartNativePluginRegistrant.registerAll();
  NitroConfig.instance.enable(
    slowCallThresholdMs: 200,
    level: NitroLogLevel.warning,
  );
  // Pre-warm camera initialization in background after first frame draw.
  Future.delayed(Duration.zero, () => cameraStore.init());
  runApp(const CameraScreen());
}
