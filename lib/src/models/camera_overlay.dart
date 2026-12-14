import 'dart:convert';
import 'dart:typed_data';

/// Shapes and text drawn INTO the camera output — the preview and recorded
/// video show them, burned in — the role vision-camera's Skia frame
/// processors play for overlays (bounding boxes, labels, guides).
///
/// Coordinates are normalised to the upright camera frame, 0..1 with (0, 0)
/// top-left — the space frame processors and detectors report in — so a
/// detection's box can be drawn as-is. The overlay persists until replaced;
/// an empty overlay clears it. Apply with `CameraController.setOverlay`.
///
/// Colours are 32-bit ARGB (`0xAARRGGBB`; Flutter: `color.toARGB32()`).
///
/// ```dart
/// controller.setOverlay(CameraOverlay()
///   ..rect(0.2, 0.3, 0.6, 0.5, color: 0xFF69F0AE)
///   ..text('QR', x: 0.2, y: 0.27, color: 0xFF69F0AE));
/// ```
class CameraOverlay {
  final List<_Command> _commands = [];

  /// Whether nothing is drawn (applying it clears the overlay).
  bool get isEmpty => _commands.isEmpty;

  /// A rectangle outline ([strokeWidth] > 0) or filled ([strokeWidth] 0).
  /// [strokeWidth] is a fraction of the frame's shorter side.
  void rect(double left, double top, double right, double bottom, {required int color, double strokeWidth = 0.006}) =>
      _commands.add(_Command(_Op.rect, color, [left, top, right, bottom, strokeWidth]));

  /// A circle outline ([strokeWidth] > 0) or disc ([strokeWidth] 0). [radius]
  /// is a fraction of the frame's shorter side.
  void circle(double x, double y, double radius, {required int color, double strokeWidth = 0.006}) =>
      _commands.add(_Command(_Op.circle, color, [x, y, radius, strokeWidth]));

  /// A straight line from ([x1], [y1]) to ([x2], [y2]).
  void line(double x1, double y1, double x2, double y2, {required int color, double strokeWidth = 0.006}) =>
      _commands.add(_Command(_Op.line, color, [x1, y1, x2, y2, strokeWidth]));

  /// [text] with its top-left at ([x], [y]). [size] is the text height as a
  /// fraction of the frame's shorter side.
  void text(String text, {required double x, required double y, required int color, double size = 0.04}) =>
      _commands.add(_Command(_Op.text, color, [x, y, size], text));

  /// The wire form `NitroCamera.updateOverlay` takes, decoded by the native
  /// renderers (`OverlayCommands` on both platforms). Little-endian:
  /// `u8 version=1, u32 count`, then per command `u8 op, u32 argb`, the op's
  /// float32 values (rect: l t r b stroke · circle: x y radius stroke ·
  /// line: x1 y1 x2 y2 stroke · text: x y size) and, for text,
  /// `u32 byteLength` + UTF-8 bytes.
  Uint8List encode() {
    final b = BytesBuilder(copy: false)
      ..addByte(1)
      ..add(_u32(_commands.length));
    for (final c in _commands) {
      b
        ..addByte(c.op.index)
        ..add(_u32(c.color & 0xffffffff));
      for (final v in c.values) {
        b.add((ByteData(4)..setFloat32(0, v, Endian.little)).buffer.asUint8List());
      }
      final t = c.text;
      if (t != null) {
        final bytes = utf8.encode(t);
        b
          ..add(_u32(bytes.length))
          ..add(bytes);
      }
    }
    return b.toBytes();
  }

  static Uint8List _u32(int v) => (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List();

}

enum _Op { rect, circle, line, text }

class _Command {
  final _Op op;
  final int color;
  final List<double> values;
  final String? text;
  const _Command(this.op, this.color, this.values, [this.text]);
}
