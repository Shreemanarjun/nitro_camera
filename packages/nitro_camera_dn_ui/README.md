# nitro_camera_dn_ui

DartNative widgets for [nitro_camera](https://pub.dev/packages/nitro_camera):
a native `CameraPreview` on top of the pure-Dart core. Re-exports the core, so
one import covers both:

```sh
dn pub add nitro_camera_dn_ui
```

```dart
import 'package:nitro_camera_dn_ui/nitro_camera_dn_ui.dart';
```

`dn pub get` adds `NitroCameraDn.register()` to the app's plugin registrant.
The Android provider hosts the core `PreviewTextureView`; the iOS pod
self-registers a DNPluginProvider and installs a preview host that renders
frames in an `AVSampleBufferDisplayLayer`.

See the [nitro_camera README](https://github.com/Shreemanarjun/nitro_camera#readme) for the full API.
