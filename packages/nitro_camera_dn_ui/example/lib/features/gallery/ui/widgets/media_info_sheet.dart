import 'dart:io';
import 'dart:typed_data';

import 'package:dartnative/dartnative.dart';
import '../../services/capture_storage.dart';
import '../video_player_page.dart';
import 'media_tile.dart';
import '../../../camera/ui/theme/app_theme.dart';

/// Opens the dark-glass INFO sheet for a gallery item (in-tree overlay).
class MediaInfoSheet extends StatefulWidget {
  const MediaInfoSheet({super.key, required this.item, this.videoMeta, required this.onClose});
  final MediaEntry item;
  final VideoMeta? videoMeta;
  final VoidCallback onClose;

  @override
  State<MediaInfoSheet> createState() => _MediaInfoSheetState();
}

class _MediaInfoSheetState extends State<MediaInfoSheet> {
  int _sizeBytes = 0;
  DateTime? _date;
  int? _width;
  int? _height;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final item = widget.item;
    final file = File(item.path);
    try {
      final stat = await file.stat();
      _sizeBytes = stat.size;
      _date = stat.modified;
    } catch (_) {}
    int? w = widget.videoMeta?.width;
    int? h = widget.videoMeta?.height;
    if (!item.isVideo) {
      try {
        final bytes = await file.readAsBytes();
        final dims = _decodeDimensions(bytes);
        if (dims != null) {
          w = dims.$1;
          h = dims.$2;
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _width = w;
      _height = h;
      _loading = false;
    });
  }

  /// Lightweight JPEG/PNG header dimension probe (no full decode).
  (int, int)? _decodeDimensions(Uint8List bytes) {
    if (bytes.length > 24 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) {
      final b = ByteData.sublistView(bytes);
      return (b.getUint32(16), b.getUint32(20));
    }
    if (bytes.length > 4 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
      var i = 2;
      while (i + 9 < bytes.length) {
        if (bytes[i] != 0xFF) {
          i++;
          continue;
        }
        final marker = bytes[i + 1];
        if (marker == 0xD8 || marker == 0xD9) {
          i += 2;
          continue;
        }
        if (i + 3 >= bytes.length) break;
        final len = (bytes[i + 2] << 8) | bytes[i + 3];
        if (marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC) {
          if (i + 8 < bytes.length) {
            final h = (bytes[i + 5] << 8) | bytes[i + 6];
            final w = (bytes[i + 7] << 8) | bytes[i + 8];
            return (w, h);
          }
        }
        i += 2 + len;
      }
    }
    return null;
  }

  String _typeLabel() {
    final path = widget.item.path;
    final ext = path.contains('.') ? path.substring(path.lastIndexOf('.')).toLowerCase() : '';
    if (widget.item.isVideo) return '${ext.replaceFirst('.', '').toUpperCase()} VIDEO';
    if (CaptureStorage.isRawPath(path)) return 'RAW (DNG) PHOTO';
    return '${ext.replaceFirst('.', '').toUpperCase()} PHOTO';
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static String formatDate(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
  }

  String _basename(String path) => path.split('/').last;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: widget.onClose,
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.5)),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              top: false,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: Container(
                  margin: const EdgeInsets.all(12),
                  padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
                  decoration: BoxDecoration(
                    color: const Color(0xF20E1215),
                    borderRadius: const BorderRadius.all(Radius.circular(20)),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: const BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.all(Radius.circular(2)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Icon(item.isVideo ? Icons.videocam_rounded : Icons.photo_rounded, color: AppColors.accent, size: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _basename(item.path),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Divider(color: Color(0x14FFFFFF), height: 1),
                      const SizedBox(height: 12),
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator(color: AppColors.accent)),
                        )
                      else ...[
                        _InfoRow(label: 'TYPE', value: _typeLabel()),
                        if (_width != null && _height != null)
                          _InfoRow(label: 'RESOLUTION', value: '$_width × $_height'),
                        if (item.isVideo && widget.videoMeta != null)
                          _InfoRow(label: 'DURATION', value: formatClipDuration(widget.videoMeta!.duration)),
                        _InfoRow(label: 'SIZE', value: formatBytes(_sizeBytes)),
                        if (_date != null) _InfoRow(label: 'DATE', value: formatDate(_date!)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.2),
            ),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(color: Colors.white, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
