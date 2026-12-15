import 'dart:io';

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';
import '../../camera/state/camera_store.dart';
import '../../camera/ui/theme/app_theme.dart';

/// Simple full-screen gallery for captures made in this session.
class GalleryScreen extends StatelessWidget {
  const GalleryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      if (!cameraStore.galleryOpen.value) return const SizedBox();
      final media = cameraStore.capturedMedia.value.reversed.toList();
      return Positioned.fill(
        child: ColoredBox(
          color: const Color(0xF20B0E11),
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 16, 4),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => cameraStore.galleryOpen.value = false,
                        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                        tooltip: 'Back',
                      ),
                      const SizedBox(width: 4),
                      const Text('Gallery', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                Expanded(
                  child: media.isEmpty
                      ? const Center(child: Text('No captures yet', style: TextStyle(color: AppColors.onSurfaceMuted, fontSize: 14)))
                      : SingleChildScrollView(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              for (var i = 0; i < media.length; i++)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: GestureDetector(
                                    onTap: () => cameraStore.viewerIndex.value = i,
                                    child: Container(
                                      height: 220,
                                      width: double.infinity,
                                      decoration: BoxDecoration(
                                        color: AppColors.surfaceRaised,
                                        borderRadius: const BorderRadius.all(Radius.circular(14)),
                                        border: Border.all(color: AppColors.border),
                                      ),
                                      child: ClipRRect(
                                        borderRadius: const BorderRadius.all(Radius.circular(14)),
                                        child: media[i].isVideo
                                            ? const Center(child: Icon(Icons.play_circle_rounded, color: Colors.white, size: 54))
                                            : Image.file(File(media[i].path), fit: BoxFit.cover),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

/// Viewer for one captured photo/video.
class MediaViewer extends StatelessWidget {
  const MediaViewer({super.key});

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final index = cameraStore.viewerIndex.value;
      final media = cameraStore.capturedMedia.value.reversed.toList();
      if (index == null || index < 0 || index >= media.length) return const SizedBox();
      final item = media[index];
      return Positioned.fill(
        child: ColoredBox(
          color: const Color(0xFF000000),
          child: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Center(
                    child: item.isVideo
                        ? const Icon(Icons.play_circle_rounded, color: Colors.white, size: 72)
                        : Image.file(File(item.path), fit: BoxFit.contain),
                  ),
                ),
                Positioned(
                  top: 4,
                  left: 8,
                  child: IconButton(
                    onPressed: () => cameraStore.viewerIndex.value = null,
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    tooltip: 'Close',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
