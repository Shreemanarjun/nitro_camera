import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nitro_camera_flutter_ui/nitro_camera_flutter_ui.dart';
import 'package:nitro_camera_example/features/camera/processors/zxing_cpp_scan.dart';
import 'package:zxing_lib/zxing.dart';

/// Host comparison of the plugin's built-in decoder (zxing_lib, pure Dart)
/// against zxing-cpp (`nitro_zxing`, the example's [zxingCppHandlerFor]) on
/// the same synthetic 1280×720 luma frames: detect rate + median decode time.
/// Run: `flutter test test/zxing_compare_test.dart` (prints a table).
const _w = 1280, _h = 720, _reps = 9;

const _codes = {
  CodeFormat.qrCode: (
    BarcodeFormat.qrCode,
    'https://nitro.dev/camera?v=0.0.5',
    240,
    240,
  ),
  CodeFormat.dataMatrix: (
    BarcodeFormat.dataMatrix,
    'NITRO-DM-1234567890',
    200,
    200,
  ),
  CodeFormat.aztec: (BarcodeFormat.aztec, 'nitro aztec payload 42', 220, 220),
  CodeFormat.pdf417: (BarcodeFormat.pdf417, 'NITRO PDF417 0.0.5', 420, 160),
  CodeFormat.ean13: (BarcodeFormat.ean13, '5901234123457', 380, 160),
  CodeFormat.code128: (BarcodeFormat.code128, 'NITRO-128-ABC', 420, 160),
};

typedef _Distort = Uint8List Function(Uint8List, Random);

Uint8List _clean(Uint8List p, Random _) => p;
Uint8List _noise(Uint8List p, Random r) => Uint8List.fromList([
  for (final v in p) (v + r.nextInt(81) - 40).clamp(0, 255),
]);
Uint8List _lowContrast(Uint8List p, Random _) =>
    Uint8List.fromList([for (final v in p) 100 + v * 60 ~/ 255]);
Uint8List _inverted(Uint8List p, Random _) =>
    Uint8List.fromList([for (final v in p) 255 - v]);
Uint8List _blur(Uint8List p, Random _) {
  final o = Uint8List.fromList(p);
  for (var y = 1; y < _h - 1; y++) {
    for (var x = 1; x < _w - 1; x++) {
      var s = 0;
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          s += p[(y + dy) * _w + x + dx];
        }
      }
      o[y * _w + x] = s ~/ 9;
    }
  }
  return o;
}

const _distortions = <String, _Distort>{
  'clean': _clean,
  'noise±40': _noise,
  'low contrast': _lowContrast,
  'blur 3×3': _blur,
  'inverted': _inverted,
};

/// A light-grey 1280×720 frame with the code centred at [scale].
Uint8List _frame(BarcodeFormat fmt, String text, int cw, int ch, double scale) {
  final w = (cw * scale).round(), h = (ch * scale).round();
  final m = MultiFormatWriter().encode(text, fmt, w, h);
  final px = Uint8List(_w * _h)..fillRange(0, _w * _h, 200);
  final ox = (_w - m.width) ~/ 2, oy = (_h - m.height) ~/ 2;
  for (var y = 0; y < m.height; y++) {
    for (var x = 0; x < m.width; x++) {
      px[(oy + y) * _w + ox + x] = m.get(x, y) ? 20 : 235;
    }
  }
  return px;
}

({int hits, double medianMs}) _run(
  FrameData f,
  String want,
  CodeResult? Function(FrameData) decode,
) {
  decode(f); // warm-up
  var hits = 0;
  final ms = <double>[];
  final sw = Stopwatch();
  for (var i = 0; i < _reps; i++) {
    sw
      ..reset()
      ..start();
    final r = decode(f);
    sw.stop();
    ms.add(sw.elapsedMicroseconds / 1000);
    if (r?.text == want) hits++;
  }
  ms.sort();
  return (hits: hits, medianMs: ms[ms.length ~/ 2]);
}

void main() {
  test('zxing_lib (Dart) vs zxing-cpp (nitro_zxing) on synthetic frames', () {
    final cpp = zxingCppHandlerFor(CodeScanKind.all);
    final rows = <String>[];
    var dartHits = 0, cppHits = 0, total = 0;
    final dartMs = <double>[], cppMs = <double>[];
    for (final scale in [1.0, 0.5]) {
      for (final MapEntry(key: code, value: (fmt, text, cw, ch))
          in _codes.entries) {
        for (final MapEntry(key: name, value: distort)
            in _distortions.entries) {
          final px = distort(_frame(fmt, text, cw, ch, scale), Random(7));
          final f = FrameData(
            bytes: px,
            width: _w,
            height: _h,
            format: 0,
            bytesPerRow: _w,
          );
          final d = _run(f, text, (f) => decodeCodeFrame(f, CodeScanKind.all));
          final c = _run(f, text, cpp);
          total += _reps;
          dartHits += d.hits;
          cppHits += c.hits;
          dartMs.add(d.medianMs);
          cppMs.add(c.medianMs);
          rows.add(
            '| ${code.name} ×$scale | $name | ${d.hits}/$_reps · ${d.medianMs.toStringAsFixed(2)} ms '
            '| ${c.hits}/$_reps · ${c.medianMs.toStringAsFixed(2)} ms |',
          );
        }
      }
    }
    double med(List<double> l) => (l.toList()..sort())[l.length ~/ 2];
    // ignore: avoid_print
    print(
      [
        '| code | condition | zxing_lib (Dart) | zxing-cpp (nitro_zxing) |',
        '|---|---|---|---|',
        ...rows,
        '| **total** | | **${(100 * dartHits / total).toStringAsFixed(0)} %** · median ${med(dartMs).toStringAsFixed(2)} ms '
            '| **${(100 * cppHits / total).toStringAsFixed(0)} %** · median ${med(cppMs).toStringAsFixed(2)} ms |',
      ].join('\n'),
    );
    // zxing-cpp must never read less than the Dart engine it replaces.
    expect(cppHits, greaterThanOrEqualTo(dartHits));
  }, timeout: const Timeout(Duration(minutes: 10)));
}
