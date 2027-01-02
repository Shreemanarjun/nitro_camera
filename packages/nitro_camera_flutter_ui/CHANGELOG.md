## 0.0.9

* Version aligned with `nitro_camera_dn_ui`; requires `nitro_camera ^0.0.8`.

## 0.0.8

* Requires `nitro_camera ^0.0.8`.

## 0.0.7

* Requires `nitro_camera ^0.0.7` (Android preview aspect crop + recorder timestamp fixes in core).

## 0.0.6

* Requires `nitro_camera ^0.0.6` — the core is now pure Dart and this package
  owns all Flutter wiring: `CameraPreview` (texture/platform view), `CameraView`,
  `controller.listenable` and `CameraFpsGraph` (`debug.dart`).
* Android/iOS preview glue moved into this package's native plugin
  (`TextureRegistry` / `FlutterTexture` and the Android platform view) on top
  of the host-agnostic core preview abstraction.

## 0.0.5

* Initial release: `CameraPreview`, `CameraView` and `CameraFpsGraph`, split out
  of `nitro_camera` so the core stays pure Dart.
