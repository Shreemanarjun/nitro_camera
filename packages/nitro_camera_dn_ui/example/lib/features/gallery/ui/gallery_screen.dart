import 'dart:async';

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:dartnative_share/dartnative_share.dart';
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../camera/state/camera_store.dart';
import '../../camera/ui/theme/app_theme.dart';
import '../services/capture_storage.dart';
import 'widgets/gallery_dialogs.dart';
import 'widgets/media_tile.dart';

/// Full-screen media library overlay: 3-column grid (newest first), multi-select
/// with share/delete, tapping a tile opens the media viewer.
class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key});

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  bool _selecting = false;
  final Set<String> _selected = {};
  bool _confirmingDelete = false;

  void _exitSelection() {
    setState(() {
      _selecting = false;
      _selected.clear();
    });
  }

  void _toggle(String path) {
    setState(() {
      if (!_selected.remove(path)) _selected.add(path);
    });
  }

  void _shareSelected(List<MediaEntry> items) {
    if (_selected.isEmpty) return;
    final paths = [
      for (final m in items)
        if (_selected.contains(m.path)) m.path,
    ];
    if (paths.isEmpty) return;
    try {
      Share.shareFiles(paths);
    } catch (_) {}
  }

  Future<void> _deleteSelected() async {
    for (final path in _selected.toList()) {
      await cameraStore.removeMedia(path);
    }
    if (!mounted) return;
    setState(() {
      _confirmingDelete = false;
      _selecting = false;
      _selected.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      if (!cameraStore.galleryOpen.value) return const SizedBox();
      final items = cameraStore.capturedMedia.value.reversed.toList();
      final pad = MediaQuery.of(context).padding;
      return ColoredBox(
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Column(
                children: [
                  _appBar(context, items, pad.top),
                  Expanded(
                    child: items.isEmpty
                        ? const _EmptyState()
                        : GridView.builder(
                            padding: EdgeInsets.fromLTRB(2, 2, 2, pad.bottom + 2),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 2,
                              mainAxisSpacing: 2,
                            ),
                            itemCount: items.length,
                            itemBuilder: (context, i) {
                              final item = items[i];
                              return MediaTile(
                                key: ValueKey('tile:${item.path}'),
                                item: item,
                                selecting: _selecting,
                                selected: _selected.contains(item.path),
                                onTap: () {
                                  if (_selecting) {
                                    _toggle(item.path);
                                  } else {
                                    cameraStore.viewerIndex.value = i;
                                  }
                                },
                                onLongPress: () {
                                  if (_selecting) return;
                                  setState(() {
                                    _selecting = true;
                                    _selected.add(item.path);
                                  });
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
              if (_confirmingDelete)
                Positioned.fill(
                  child: ConfirmDeleteDialog(
                    count: _selected.length,
                    onCancel: () => setState(() => _confirmingDelete = false),
                    onConfirm: () => unawaited(_deleteSelected()),
                  ),
                ),
            ],
          ),
      );
    });
  }

  Widget _appBar(BuildContext context, List<MediaEntry> items, double topInset) {
    final n = items.length;
    final countLabel = '$n ITEM${n == 1 ? '' : 'S'}';
    return Container(
      color: Colors.black.withValues(alpha: 0.4),
      padding: EdgeInsets.only(top: topInset),
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (_selecting) {
                  _exitSelection();
                } else {
                  _exitSelection();
                  cameraStore.galleryOpen.value = false;
                }
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Icon(
                  _selecting ? Icons.close_rounded : Icons.arrow_back_ios_new_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: _selecting
                    ? Text(
                        '${_selected.length} SELECTED',
                        style: const TextStyle(color: AppColors.accent, fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 2),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'GALLERY',
                            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: 2),
                          ),
                          Text(
                            countLabel,
                            style: const TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.5),
                          ),
                        ],
                      ),
              ),
            ),
            if (_selecting) ...[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _shareSelected(items),
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: Icon(Icons.ios_share_rounded, color: Colors.white, size: 20),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (_selected.isEmpty) return;
                  setState(() => _confirmingDelete = true);
                },
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 22),
                ),
              ),
            ] else if (items.isNotEmpty)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _selecting = true),
                child: const Padding(
                  padding: EdgeInsets.all(14),
                  child: Icon(Icons.check_circle_outline_rounded, color: Colors.white, size: 20),
                ),
              )
            else
              const SizedBox(width: 48),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.photo_library_outlined, color: Colors.white12, size: 64),
          SizedBox(height: 18),
          Text(
            'NO CAPTURES YET',
            style: TextStyle(color: Colors.white38, fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 2),
          ),
          SizedBox(height: 8),
          Text(
            'Photos and videos you capture will appear here.',
            style: TextStyle(color: Colors.white24, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
