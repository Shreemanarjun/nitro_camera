import 'dart:typed_data';

import 'package:nitro_camera/nitro_camera.dart';
import 'package:nitro_camera_dn_example/features/camera/processors/zxing_cpp_scan.dart';
import 'package:nitro_zxing/nitro_zxing.dart';
import 'package:test/test.dart';

FrameData qrFrame(String text, {bool inverted = false}) {
  const w = 1280, h = 720;
  final img = NitroZxing.instance.encode(
    text,
    format: ZxingFormat.qrCode,
    width: 260,
  );
  final px = Uint8List(w * h)..fillRange(0, w * h, 200);
  final ox = (w - img.width) ~/ 2, oy = (h - img.height) ~/ 2;
  for (var y = 0; y < img.height; y++) {
    for (var x = 0; x < img.width; x++) {
      final v = img.pixels[y * img.width + x] == 0 ? 20 : 235;
      px[(oy + y) * w + ox + x] = inverted ? 255 - v : v;
    }
  }
  return FrameData(
    bytes: px,
    width: w,
    height: h,
    format: 0,
    timestamp: 1000,
    bytesPerRow: w,
  );
}

void main() {
  test('nitro_zxing handler decodes QR frames and maps corners', () {
    final scan = zxingCppHandlerFor(CodeScanKind.qr);
    final clean = scan(qrFrame('https://nitro.dev/dn-scan'));
    expect(clean?.text, 'https://nitro.dev/dn-scan');
    expect(clean?.format, CodeFormat.qrCode);
    expect(clean?.windowPoints, isNotNull);
    expect(clean!.windowPoints!.length, greaterThanOrEqualTo(4));
    for (final v in clean.windowPoints!) {
      expect(v, inInclusiveRange(0.0, 1.0));
    }
    // Inverted codes are probed periodically; get detected within a few frames.
    CodeResult? inv;
    for (var i = 0; i < 4 && inv == null; i++) {
      inv = scan(qrFrame('INVERTED-OK', inverted: true));
    }
    expect(inv?.text, 'INVERTED-OK');
    expect(inv?.format, CodeFormat.qrCode);
  });

  test('nitro_zxing handler decodes all-kind frame through native path', () {
    final scan = zxingCppHandlerFor(CodeScanKind.all);
    final r = scan(qrFrame('ALL-OK'));
    expect(r?.text, 'ALL-OK');
    expect(r?.format, CodeFormat.qrCode);
  });
}
