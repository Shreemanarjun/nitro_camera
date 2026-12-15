import 'dart:io';

import 'capture_storage.dart';

/// Service locator for the gallery (pure Dart, no native plugins required).
class MediaServices {
  MediaServices._();

  static CaptureStorage storage = CaptureStorage();
  static VideoThumbnails thumbnails = PureVideoThumbnails();

  static void reset() {
    storage = CaptureStorage();
    thumbnails = PureVideoThumbnails();
  }
}

/// Video metadata helpers. Video thumbnails are rendered by the video player
/// itself when a clip is opened; tiles show a play glyph + duration.
abstract class VideoThumbnails {
  Future<Duration?> durationOf(String videoPath);
  Future<void> primeDuration(String videoPath, Duration duration);
  Future<void> evict(String videoPath);
}

class PureVideoThumbnails implements VideoThumbnails {
  final _durations = <String, Duration>{};

  Future<File> _sidecar(String videoPath, String ext) async {
    final dir = await MediaServices.storage.thumbsDir();
    final name = videoPath.split('/').last;
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    return File('${dir.path}/$base$ext');
  }

  static bool _sane(Duration d) => d > Duration.zero && d <= const Duration(hours: 12);

  @override
  Future<Duration?> durationOf(String videoPath) async {
    final hit = _durations[videoPath];
    if (hit != null) return hit;
    try {
      final sidecar = await _sidecar(videoPath, '.dur');
      if (await sidecar.exists()) {
        final ms = int.tryParse((await sidecar.readAsString()).trim());
        final d = ms == null ? null : Duration(milliseconds: ms);
        if (d != null && _sane(d)) return _durations[videoPath] = d;
      }
      final d = await probeMp4Duration(videoPath);
      if (d == null || !_sane(d)) return null;
      await sidecar.writeAsString('${d.inMilliseconds}', flush: true);
      return _durations[videoPath] = d;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> primeDuration(String videoPath, Duration duration) async {
    if (!_sane(duration)) return;
    _durations[videoPath] = duration;
    try {
      await (await _sidecar(videoPath, '.dur')).writeAsString('${duration.inMilliseconds}', flush: true);
    } catch (_) {}
  }

  @override
  Future<void> evict(String videoPath) async {
    _durations.remove(videoPath);
    try {
      await (await _sidecar(videoPath, '.dur')).delete();
    } catch (_) {}
  }
}

/// Reads an MP4/MOV file's duration from its container header (moov→mvhd).
Future<Duration?> probeMp4Duration(String path) async {
  RandomAccessFile? f;
  try {
    f = await File(path).open();
    return await _scanBoxes(f, 0, await f.length(), inMoov: false);
  } catch (_) {
    return null;
  } finally {
    await f?.close();
  }
}

Future<Duration?> _scanBoxes(RandomAccessFile f, int start, int end, {required bool inMoov}) async {
  var offset = start;
  while (offset + 8 <= end) {
    await f.setPosition(offset);
    final header = await f.read(16);
    if (header.length < 8) return null;
    var size = _be32(header, 0);
    final type = String.fromCharCodes(header.sublist(4, 8));
    var headerLen = 8;
    if (size == 1) {
      if (header.length < 16) return null;
      size = _be64(header, 8);
      headerLen = 16;
    } else if (size == 0) {
      size = end - offset;
    }
    if (size < headerLen) return null;
    if (!inMoov && type == 'moov') {
      final d = await _scanBoxes(f, offset + headerLen, offset + size, inMoov: true);
      if (d != null) return d;
    } else if (inMoov && type == 'mvhd') {
      return _parseMvhd(f, offset + headerLen, offset + size);
    }
    offset += size;
  }
  return null;
}

Future<Duration?> _parseMvhd(RandomAccessFile f, int start, int end) async {
  await f.setPosition(start);
  final len = end - start;
  final b = await f.read(len < 32 ? len : 32);
  if (b.isEmpty) return null;
  final version = b[0];
  final int timescale;
  final int duration;
  if (version == 1) {
    if (b.length < 32) return null;
    timescale = _be32(b, 20);
    duration = _be64(b, 24);
  } else {
    if (b.length < 20) return null;
    timescale = _be32(b, 12);
    duration = _be32(b, 16);
    if (duration == 0xFFFFFFFF) return null;
  }
  if (timescale <= 0 || duration <= 0) return null;
  return Duration(microseconds: (duration * 1000000) ~/ timescale);
}

int _be32(List<int> b, int o) => (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
int _be64(List<int> b, int o) => (_be32(b, o) << 32) | _be32(b, o + 4);
