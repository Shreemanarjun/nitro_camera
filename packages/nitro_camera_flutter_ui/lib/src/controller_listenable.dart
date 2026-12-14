import 'package:flutter/foundation.dart';
import 'package:nitro_camera/nitro_camera.dart';

/// Bridges the pure-Dart [CameraController] listener API to Flutter's
/// [Listenable], for `ListenableBuilder` / `AnimatedBuilder`.
extension CameraControllerListenable on CameraController {
  /// A [Listenable] that fires whenever this controller notifies.
  Listenable get listenable => _cache[this] ??= _ControllerListenable(this);
}

final _cache = Expando<Listenable>('CameraController.listenable');

class _ControllerListenable implements Listenable {
  _ControllerListenable(this._controller);

  final CameraController _controller;

  @override
  void addListener(VoidCallback listener) => _controller.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _controller.removeListener(listener);
}
