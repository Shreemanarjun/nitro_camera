# nitro_camera_flutter_ui

Flutter widgets for [nitro_camera](https://pub.dev/packages/nitro_camera):
`CameraPreview`, `CameraView`, `controller.listenable` and the `CameraFpsGraph`
debug HUD (`package:nitro_camera_flutter_ui/debug.dart`).

`nitro_camera` itself is pure Dart; this package adds the Flutter layer and
re-exports the core, so one import covers both:

```dart
import 'package:nitro_camera_flutter_ui/nitro_camera_flutter_ui.dart';
```

See the [nitro_camera README](https://github.com/Shreemanarjun/nitro_camera#readme) for setup and the full API.
