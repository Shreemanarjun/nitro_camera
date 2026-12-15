import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:dartnative_share/dartnative_share.dart';
import 'package:image/image.dart' as img;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../camera/state/camera_store.dart';
import '../../camera/ui/theme/app_theme.dart';
import '../services/capture_storage.dart';
import 'video_player_page.dart';
import 'widgets/gallery_dialogs.dart';
import 'widgets/media_info_sheet.dart';
import 'widgets/media_tile.dart';

/// Swipeable full-screen viewer across every gallery item (photos, RAW and
/// videos), with share / rotate / save / delete / info actions.
class MediaViewerScreen extends StatefulWidget {
  const MediaViewerScreen({super.key, required this.initialIndex});
  final int initialIndex;

  @override
  State<MediaViewerScreen> createState() => _MediaViewerScreenState();
}

class _MediaViewerScreenState extends State<MediaViewerScreen> {
  late final PageController _page = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;
  final Map<String, int> _turns = {};
  final Map<String, int> _version = {};
  final Map<String, VideoMeta> _videoMeta = {};
  bool _savingRotation = false;
  bool _confirmingDelete = false;
  bool _infoOpen = false;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  int _turnsFor(String path) => _turns[path] ?? 0;

  void _rotate(String path) {
    setState(() => _turns[path] = (_turnsFor(path) + 1) % 4);
  }

  Future<void> _saveRotation(String path) async {
    final turns = _turnsFor(path);
    if (turns == 0 || _savingRotation) return;
    setState(() => _savingRotation = true);
    try {
      await bakeRotationIntoFile((path: path, quarterTurns: turns));
      try {
        ImageCache.evict(FileImage(File(path)));
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _turns[path] = 0;
        _version[path] = (_version[path] ?? 0) + 1;
      });
      showGallerySnack(context, 'Rotation saved');
    } catch (e) {
      if (mounted) showGallerySnack(context, 'Save failed');
      debugPrint('Save rotation failed: $e');
    } finally {
      if (mounted) setState(() => _savingRotation = false);
    }
  }

  void _share(String path) {
    try {
      Share.shareFiles([path]);
    } catch (_) {}
  }

  Future<void> _delete(String path) async {
    setState(() => _confirmingDelete = false);
    await cameraStore.removeMedia(path);
    if (!mounted) return;
    final remaining = cameraStore.capturedMedia.value.length;
    if (remaining == 0) {
      cameraStore.viewerIndex.value = null;
    } else if (_index >= remaining) {
      final target = remaining - 1;
      setState(() => _index = target);
      try {
        _page.jumpToPage(target);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final items = cameraStore.capturedMedia.value.reversed.toList();
      if (items.isEmpty) return const SizedBox();
      final index = _index.clamp(0, items.length - 1);
      final current = items[index];
      final isRaw = CaptureStorage.isRawPath(current.path);
      final rotated = !current.isVideo && _turnsFor(current.path) != 0;
      final bottomPad = MediaQuery.of(context).viewPadding.bottom;
      final topPad = MediaQuery.of(context).padding.top;

      return ColoredBox(
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Pager.
              Positioned.fill(
                child: PageView.builder(
                  controller: _page,
                  itemCount: items.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (context, i) {
                    final item = items[i];
                    if (item.isVideo) {
                      return VideoPlayerPage(
                        key: ValueKey('video:${item.path}'),
                        path: item.path,
                        active: i == index,
                        bottomPadding: bottomPad + 92,
                        onMeta: (meta) => _videoMeta[item.path] = meta,
                      );
                    }
                    return _PhotoPage(
                      key: ValueKey('photo:${item.path}:${_version[item.path] ?? 0}'),
                      path: item.path,
                      quarterTurns: _turnsFor(item.path),
                    );
                  },
                ),
              ),

              // Top bar.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: Container(
                  padding: EdgeInsets.only(top: topPad),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black.withValues(alpha: 0.6), Colors.transparent],
                    ),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => cameraStore.viewerIndex.value = null,
                        child: const Padding(
                          padding: EdgeInsets.all(14),
                          child: Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              current.path.split('/').last,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                            Text(
                              '${index + 1} / ${items.length}',
                              style: const TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.5),
                            ),
                          ],
                        ),
                      ),
                      if (isRaw) Padding(padding: const EdgeInsets.only(right: 14), child: rawBadge()),
                    ],
                  ),
                ),
              ),

              // Bottom action bar.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.4),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                  ),
                  padding: EdgeInsets.only(bottom: bottomPad, top: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ActionButton(
                          icon: Icons.ios_share_rounded,
                          label: 'SHARE',
                          onTap: () => _share(current.path),
                        ),
                      ),
                      if (!current.isVideo)
                        Expanded(
                          child: _ActionButton(
                            icon: Icons.rotate_90_degrees_cw_rounded,
                            label: 'ROTATE',
                            onTap: () => _rotate(current.path),
                          ),
                        ),
                      if (rotated && !isRaw)
                        Expanded(
                          child: _ActionButton(
                            icon: Icons.save_alt_rounded,
                            label: 'SAVE',
                            color: AppColors.accent,
                            busy: _savingRotation,
                            onTap: () => _saveRotation(current.path),
                          ),
                        ),
                      Expanded(
                        child: _ActionButton(
                          icon: Icons.delete_outline_rounded,
                          label: 'DELETE',
                          color: AppColors.danger,
                          onTap: () => setState(() => _confirmingDelete = true),
                        ),
                      ),
                      Expanded(
                        child: _ActionButton(
                          icon: Icons.info_outlined,
                          label: 'INFO',
                          onTap: () => setState(() => _infoOpen = true),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (_infoOpen)
                Positioned.fill(
                  child: MediaInfoSheet(
                    item: current,
                    videoMeta: _videoMeta[current.path],
                    onClose: () => setState(() => _infoOpen = false),
                  ),
                ),

              if (_confirmingDelete)
                Positioned.fill(
                  child: ConfirmDeleteDialog(
                    count: 1,
                    onCancel: () => setState(() => _confirmingDelete = false),
                    onConfirm: () => unawaited(_delete(current.path)),
                  ),
                ),
            ],
          ),
      );
    });
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = Colors.white,
    this.busy = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: busy ? null : onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accent))
            else
              Icon(icon, color: color, size: 22),
            const SizedBox(height: 5),
            Text(
              label,
              style: TextStyle(color: color.withValues(alpha: 0.9), fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoPage extends StatelessWidget {
  const _PhotoPage({super.key, required this.path, required this.quarterTurns});
  final String path;
  final int quarterTurns;

  @override
  Widget build(BuildContext context) {
    final isRaw = CaptureStorage.isRawPath(path);
    final size = MediaQuery.of(context).size;
    final picture = isRaw
        ? _RawPreview(path: path)
        : SizedBox(
            width: size.width,
            height: size.height,
            child: Image.file(
              File(path),
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => _RawPreview(path: path),
            ),
          );
    return InteractiveViewer(
      minScale: 1.0,
      maxScale: 6.0,
      panEnabled: false,
      scaleEnabled: true,
      child: Center(
        child: Transform.rotate(
          angle: quarterTurns * math.pi / 2,
          child: picture,
        ),
      ),
    );
  }
}

class _RawPreview extends StatelessWidget {
  const _RawPreview({required this.path});
  final String path;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 300,
      height: 380,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF17242B), Color(0xFF0B1013)],
        ),
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.camera_rounded, color: Colors.white24, size: 56),
          const SizedBox(height: 18),
          const Text(
            'RAW · DNG',
            style: TextStyle(color: AppColors.accent, fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 2),
          ),
          const SizedBox(height: 8),
          const Text('No in-app preview — use SHARE to export.', style: TextStyle(color: Colors.white38, fontSize: 11)),
          const SizedBox(height: 12),
          Text(
            path.split('/').last,
            style: const TextStyle(color: Colors.white24, fontSize: 11, fontFamily: 'monospace'),
          ),
        ],
      ),
    );
  }
}

/// Rewrites [job.path] with its pixels rotated by `quarterTurns * 90°`.
Future<void> bakeRotationIntoFile(({String path, int quarterTurns}) job) async {
  final file = File(job.path);
  final bytes = await file.readAsBytes();
  final src = img.decodeImage(bytes);
  if (src == null) {
    throw UnsupportedError('Cannot decode ${job.path} for rotation');
  }
  final rotated = img.copyRotate(src, angle: job.quarterTurns * 90);
  final lower = job.path.toLowerCase();
  final out = lower.endsWith('.png') ? img.encodePng(rotated) : img.encodeJpg(rotated, quality: 95);
  await file.writeAsBytes(out, flush: true);
}
