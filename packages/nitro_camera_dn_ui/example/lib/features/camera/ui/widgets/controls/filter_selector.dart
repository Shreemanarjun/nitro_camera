import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../../state/camera_store.dart';
import '../../theme/app_theme.dart';

/// Horizontal filter tray matching the Flutter example's FilterSelector.
class FilterSelector extends StatelessWidget {
  const FilterSelector({super.key});

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final currentName = cameraStore.currentFilterName.value;
      final filterNames = CameraStore.filters.keys.toList();
      return SizedBox(
        height: 80,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final name in filterNames)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: GestureDetector(
                    onTap: () => cameraStore.setFilter(name),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: name == currentName ? AppColors.accent : Colors.white24, width: name == currentName ? 2 : 1),
                            gradient: _gradientFor(name),
                            boxShadow: name == currentName
                                ? [BoxShadow(color: AppColors.accent.withValues(alpha: 0.3), blurRadius: 10, spreadRadius: 1)]
                                : null,
                          ),
                          child: name == currentName ? const Icon(Icons.check, color: AppColors.accent, size: 16) : null,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          name,
                          style: TextStyle(
                            color: name == currentName ? AppColors.accent : Colors.white60,
                            fontSize: 11,
                            fontWeight: name == currentName ? FontWeight.w600 : FontWeight.w400,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    });
  }

  Gradient _gradientFor(String name) {
    switch (name) {
      case 'INVERT':
        return const LinearGradient(colors: [Colors.black, Colors.white]);
      case 'GRAYSCALE':
        return const LinearGradient(colors: [Color(0xFF9E9E9E), Color(0xFF607D8B)]);
      case 'SEPIA':
        return const LinearGradient(colors: [Color(0xFF704214), Color(0xFFC0A080)]);
      case 'VIGNETTE':
        return const LinearGradient(colors: [Colors.black, Colors.transparent], begin: Alignment.center, end: Alignment.bottomRight);
      case 'CYBERPUNK':
        return const LinearGradient(colors: [Color(0xFF00FFFF), Color(0xFFFF00FF)]);
      default:
        return LinearGradient(colors: [AppColors.accent.withValues(alpha: 0.2), AppColors.accent.withValues(alpha: 0.6)]);
    }
  }
}
