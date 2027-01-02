## 0.0.9 - 2027-01-02

* Requires `nitro_camera ^0.0.8` (Android upgrade fix and Gradle Kotlin cleanup).

## 0.0.8

* Declares `nitro_camera` on dartpub.dev so DartNative apps resolve the core
  from the registry instead of pub.dev.

## 0.0.7

* Requires `nitro_camera ^0.0.7`.
* Published to dartpub.dev as a DartNative plugin; Android preview hosting resolves
  the core at runtime so the module builds standalone.
* Example: full Flutter-example UI parity (scanner, video/gallery, settings, pro/manual controls).

## 0.0.6

* Initial release: DartNative `CameraPreview` widget on top of the pure-Dart
  `nitro_camera` core, with a native preview view on Android (`TextureView`) and
  iOS (`AVSampleBufferDisplayLayer`).
