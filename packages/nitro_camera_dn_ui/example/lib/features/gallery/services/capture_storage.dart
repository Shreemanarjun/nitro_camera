import 'dart:io';

import 'package:dartnative_path_provider/dartnative_path_provider.dart';

/// A gallery entry: an absolute file path + whether it is a video.
typedef MediaEntry = ({String path, bool isVideo});

/// Permanent on-device library for captures (same layout as the Flutter
/// example): `<documents>/captures/IMG_… / RAW_… / VID_…`.
class CaptureStorage {
  /// [root] overrides the documents dir (used by tests to avoid path_provider).
  CaptureStorage({this.root});

  final Directory? root;
  Directory? _dir;

  static const videoExtensions = {'.mp4', '.mov', '.m4v'};
  static const imageExtensions = {'.jpg', '.jpeg', '.png', '.heic', '.dng'};

  static String _basename(String path) {
    final i = path.lastIndexOf('/');
    return i < 0 ? path : path.substring(i + 1);
  }

  static String _extension(String path) {
    final name = _basename(path);
    final i = name.lastIndexOf('.');
    return i <= 0 ? '' : name.substring(i).toLowerCase();
  }

  static bool isVideoPath(String path) => videoExtensions.contains(_extension(path));

  static bool isRawPath(String path) => _extension(path) == '.dng';

  Future<Directory> capturesDir() async {
    final cached = _dir;
    if (cached != null) return cached;
    final base = root ?? Directory(getApplicationDocumentsDirectory());
    final dir = Directory('${base.path}/captures');
    await dir.create(recursive: true);
    return _dir = dir;
  }

  /// Hidden cache for video thumbnails / duration sidecars.
  Future<Directory> thumbsDir() async {
    final dir = Directory('${(await capturesDir()).path}/.thumbs');
    await dir.create(recursive: true);
    return dir;
  }

  /// Moves a fresh capture out of the cache dir into the library with a clean
  /// `IMG_/RAW_/VID_<timestamp>` name. Returns the new absolute path.
  Future<String> persist(String srcPath, {DateTime? capturedAt}) async {
    final src = File(srcPath);
    final dir = await capturesDir();
    final ext = _extension(srcPath);
    final prefix = switch (ext) {
      _ when videoExtensions.contains(ext) => 'VID',
      '.dng' => 'RAW',
      _ => 'IMG',
    };
    final stamp = _stamp(capturedAt ?? _bestCaptureTime(src));

    var target = File('${dir.path}/${prefix}_$stamp$ext');
    var n = 1;
    while (await target.exists()) {
      target = File('${dir.path}/${prefix}_${stamp}_${n++}$ext');
    }
    try {
      await src.rename(target.path);
    } on FileSystemException {
      await src.copy(target.path);
      try {
        await src.delete();
      } catch (_) {}
    }
    return target.path;
  }

  /// Scans the library, newest first (timestamps are embedded in the names).
  Future<List<MediaEntry>> loadAll() async {
    final dir = await capturesDir();
    final entries = <MediaEntry>[];
    await for (final e in dir.list()) {
      if (e is! File) continue;
      final ext = _extension(e.path);
      if (videoExtensions.contains(ext)) {
        entries.add((path: e.path, isVideo: true));
      } else if (imageExtensions.contains(ext)) {
        entries.add((path: e.path, isVideo: false));
      }
    }
    entries.sort((a, b) {
      final byTime = _sortKey(b.path).compareTo(_sortKey(a.path));
      return byTime != 0 ? byTime : _basename(b.path).compareTo(_basename(a.path));
    });
    return entries;
  }

  Future<void> delete(String path) async {
    try {
      await File(path).delete();
    } catch (_) {}
  }

  DateTime _bestCaptureTime(File f) {
    try {
      return f.lastModifiedSync();
    } catch (_) {
      return DateTime.now();
    }
  }

  static String _stamp(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}${two(t.month)}${two(t.day)}_${two(t.hour)}${two(t.minute)}${two(t.second)}';
  }

  static String _sortKey(String path) {
    var name = _basename(path);
    final dot = name.lastIndexOf('.');
    if (dot > 0) name = name.substring(0, dot);
    return RegExp(r'^(IMG|RAW|VID)_').hasMatch(name) ? name.substring(4) : name;
  }
}
