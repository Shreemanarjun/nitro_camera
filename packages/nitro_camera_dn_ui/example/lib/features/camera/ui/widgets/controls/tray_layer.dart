import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';
import '../../../state/camera_store.dart';
import '../../theme/app_theme.dart';

/// Floating filter tray shown above the bottom controls when Filters is on.
class TrayLayer extends StatelessWidget {
  const TrayLayer({super.key});
  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      if (!cameraStore.showFilters.value) return const SizedBox();
      final current = cameraStore.currentFilterName.value;
      return Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 430, left: 16, right: 16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surfaceStrong,
              borderRadius: const BorderRadius.all(Radius.circular(20)),
              border: Border.all(color: AppColors.border),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final name in CameraStore.filters.keys)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: GestureDetector(
                        onTap: () => cameraStore.setFilter(name),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                            color: current == name ? AppColors.accent : AppColors.surfaceRaised,
                            borderRadius: const BorderRadius.all(Radius.circular(14)),
                          ),
                          child: Text(name, style: TextStyle(color: current == name ? AppColors.onAccent : AppColors.onSurfaceMuted, fontSize: 10, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}
