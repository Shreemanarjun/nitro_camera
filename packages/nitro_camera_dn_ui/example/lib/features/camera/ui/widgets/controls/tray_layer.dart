import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../../state/camera_store.dart';
import 'filter_selector.dart';
import 'pro_strip.dart';
import 'sensor_tray.dart';

/// The bottom tray region above the main controls: PRO strip, sensor tray and
/// collapsible filter tray (same layout/animation recipe as Flutter).
class TrayLayer extends StatelessWidget {
  const TrayLayer({super.key});

  static const double kTrayBottom = 200;
  static const double kProStripSlot = ProStrip.kPillHeight + 12;

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      if (cameraStore.mode.value == 'SCANNER') return const SizedBox();
      final showFilters = cameraStore.showFilters.value;
      final hideSensorTray = showFilters || cameraStore.manualPanelOpen.value;
      return Stack(
        children: [
          if (!hideSensorTray)
            Positioned(
              left: 0,
              right: 0,
              bottom: kTrayBottom + kProStripSlot,
              child: const SensorTray(),
            ),
          if (!showFilters)
            Positioned(
              left: 0,
              right: 0,
              bottom: kTrayBottom,
              child: const ProStrip(),
            ),
          if (showFilters)
            Positioned(
              left: 0,
              right: 0,
              bottom: kTrayBottom + 10,
              child: const FilterSelector(),
            ),
        ],
      );
    });
  }
}
