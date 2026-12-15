import 'dart:math' as math;

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../../state/camera_store.dart';
import '../common/feedback.dart';
import '../controls/control_panel.dart';
import '../controls/pro_controls.dart';
import '../../theme/app_theme.dart';

/// Unified settings surface (PRO + CONFIG) as an in-tree bottom sheet overlay.
class SettingsSheet extends StatelessWidget {
  const SettingsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final tab = cameraStore.settingsTab.value;
      final screen = MediaQuery.of(context).size;
      final bottomInset = MediaQuery.of(context).viewPadding.bottom;
      final sheetHeight = math.min(screen.height * 0.9, screen.height - 24);
      return Stack(
        fit: StackFit.expand,
          children: [
            // Scrim (tap outside to close).
            Positioned.fill(
              child: GestureDetector(
                onTap: () => cameraStore.settingsOpen.value = false,
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  child: Container(
                    width: screen.width,
                    height: sheetHeight,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.88),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                    ),
                    child: SafeArea(
                      top: true,
                      bottom: false,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(20, 12, 20, 32 + bottomInset),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Drag handle + close.
                            Row(
                              children: [
                                const SizedBox(width: 28),
                                const Spacer(),
                                Container(
                                  width: 40,
                                  height: 4,
                                  decoration: const BoxDecoration(
                                    color: Colors.white24,
                                    borderRadius: BorderRadius.all(Radius.circular(2)),
                                  ),
                                ),
                                const Spacer(),
                                GestureDetector(
                                  onTap: () => cameraStore.settingsOpen.value = false,
                                  behavior: HitTestBehavior.opaque,
                                  child: const Padding(
                                    padding: EdgeInsets.all(4),
                                    child: Icon(Icons.close, color: Colors.white54, size: 22),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),

                            // PRO | CONFIG segmented switch.
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.06),
                                  borderRadius: const BorderRadius.all(Radius.circular(22)),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _segment('PRO', Icons.tune, 'PRO', tab),
                                    _segment('CONFIG', Icons.settings_input_component, 'CONFIG', tab),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Active section.
                            Expanded(
                              child: SingleChildScrollView(
                                child: tab == 'CONFIG' ? const ConfigBody() : const ProControlsBody(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
      );
    });
  }

  Widget _segment(String label, IconData icon, String value, String activeTab) {
    final selected = activeTab == value;
    return GestureDetector(
      onTap: () {
        hapticSelection();
        cameraStore.settingsTab.value = value;
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.transparent,
          borderRadius: const BorderRadius.all(Radius.circular(20)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: selected ? Colors.black : Colors.white60),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.black : Colors.white60,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
