import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';
import '../../../state/camera_store.dart';

/// Full-preview freeze overlay for session reopens: dims whatever is on screen
/// while the switch is in flight (never intercepts touches).
class SwitchDimOverlay extends StatelessWidget {
  const SwitchDimOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final switching = cameraStore.isSwitching.value;
      return IgnorePointer(
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          opacity: switching ? 1 : 0,
          child: Container(color: Colors.black.withValues(alpha: 0.45)),
        ),
      );
    });
  }
}
