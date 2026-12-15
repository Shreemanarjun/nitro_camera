import 'dart:math' as math;

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera/nitro_camera.dart';
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../../state/camera_store.dart';
import '../../theme/app_theme.dart';
import '../common/feedback.dart';

class _Seg {
  const _Seg(this.text, this.selected, this.onTap);
  final String text;
  final bool selected;
  final VoidCallback onTap;
}

/// Quick-settings dropdown anchored under the top icon strip (same rows as the
/// Flutter example: resolution/fps/aspect + promoted settings + ALL SETTINGS).
class QuickPanel extends StatelessWidget {
  const QuickPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      if (!cameraStore.quickSettingsOpen.value) return const SizedBox();
      final screen = MediaQuery.of(context).size;
      final panelWidth = math.min(360.0, screen.width - 32);
      return Container(
        margin: const EdgeInsets.only(top: 10),
        width: panelWidth,
        height: math.min(screen.height * 0.55, 450),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.62),
          borderRadius: const BorderRadius.all(Radius.circular(20)),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // RESOLUTION.
              SignalBuilder(builder: (context) {
                final w = cameraStore.width.value;
                final has4K = cameraStore.supports4K.value;
                return _PanelRow(
                  label: 'RESOLUTION',
                  segments: [
                    _Seg('720P', w < 1920, () => cameraStore.setResolution(1280, 720)),
                    _Seg('1080P', w >= 1920 && w < 3840, () => cameraStore.setResolution(1920, 1080)),
                    if (has4K) _Seg('4K', w >= 3840, () => cameraStore.setResolution(3840, 2160)),
                  ],
                );
              }),

              // FPS.
              SignalBuilder(builder: (context) {
                final fps = cameraStore.fps.value;
                return _PanelRow(
                  label: 'FPS',
                  segments: [
                    _Seg('30', fps == 30, () => cameraStore.setFps(30)),
                    _Seg('60', fps == 60, () => cameraStore.setFps(60)),
                  ],
                );
              }),

              // ASPECT.
              SignalBuilder(builder: (context) {
                final ar = cameraStore.selectedAspectRatio.value;
                bool near(double v) => ar != null && (ar - v).abs() < 0.01;
                return _PanelRow(
                  label: 'ASPECT',
                  segments: [
                    _Seg('FULL', ar == null, () => cameraStore.selectedAspectRatio.value = null),
                    _Seg('16:9', near(16 / 9), () => cameraStore.selectedAspectRatio.value = 16 / 9),
                    _Seg('4:3', near(4 / 3), () => cameraStore.selectedAspectRatio.value = 4 / 3),
                    _Seg('1:1', near(1.0), () => cameraStore.selectedAspectRatio.value = 1.0),
                  ],
                );
              }),

              const Divider(color: Color(0x14FFFFFF), height: 12),

              // WHITE BALANCE presets.
              SignalBuilder(builder: (context) {
                final k = cameraStore.whiteBalanceKelvin.value;
                bool near(int v) => (k - v).abs() < 200;
                return _PanelRow(
                  label: 'WHITE BAL',
                  segments: [
                    _Seg('AUTO', k == 0, () => cameraStore.setWhiteBalance(0)),
                    _Seg('INCAND', near(3000), () => cameraStore.setWhiteBalance(3000)),
                    _Seg('DAYLIGHT', near(5500), () => cameraStore.setWhiteBalance(5500)),
                    _Seg('CLOUDY', near(6500), () => cameraStore.setWhiteBalance(6500)),
                  ],
                );
              }),

              // HDR.
              SignalBuilder(builder: (context) {
                final on = cameraStore.hdrEnabled.value;
                return _PanelRow(
                  label: 'HDR',
                  segments: [
                    _Seg('OFF', !on, () => cameraStore.setHdr(false)),
                    _Seg('ON', on, () => cameraStore.setHdr(true)),
                  ],
                );
              }),

              // VIDEO STABILIZATION.
              SignalBuilder(builder: (context) {
                final v = cameraStore.videoStabilization.value;
                return _PanelRow(
                  label: 'STABILIZE',
                  segments: [
                    _Seg('OFF', v == 0, () => cameraStore.setVideoStabilization(0)),
                    _Seg('STD', v == 1, () => cameraStore.setVideoStabilization(1)),
                    _Seg('CINE', v == 2, () => cameraStore.setVideoStabilization(2)),
                  ],
                );
              }),

              // GEOTAG.
              SignalBuilder(builder: (context) {
                final on = cameraStore.geotagEnabled.value;
                return _PanelRow(
                  label: 'GEOTAG',
                  segments: [
                    _Seg('OFF', !on, () => cameraStore.geotagEnabled.value = false),
                    _Seg('ON', on, () => cameraStore.geotagEnabled.value = true),
                  ],
                );
              }),

              // VIDEO CODEC.
              SignalBuilder(builder: (context) {
                final codec = cameraStore.videoCodec.value;
                return _PanelRow(
                  label: 'CODEC',
                  segments: [
                    _Seg('H.264', codec == VideoCodec.h264, () => cameraStore.videoCodec.value = VideoCodec.h264),
                    _Seg('H.265', codec == VideoCodec.hevc, () => cameraStore.videoCodec.value = VideoCodec.hevc),
                  ],
                );
              }),

              const SizedBox(height: 4),
              const Divider(color: Color(0x14FFFFFF), height: 12),

              // ALL SETTINGS entry.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  hapticSelection();
                  cameraStore.quickSettingsOpen.value = false;
                  cameraStore.settingsTab.value = 'PRO';
                  cameraStore.settingsOpen.value = true;
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(Icons.settings_rounded, color: AppColors.accent, size: 15),
                      SizedBox(width: 8),
                      Text(
                        'ALL SETTINGS',
                        style: TextStyle(
                          color: Color(0xF2FFD60A),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.6,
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
}

class _PanelRow extends StatelessWidget {
  const _PanelRow({required this.label, required this.segments});
  final String label;
  final List<_Seg> segments;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: const TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.4),
            ),
          ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: const BorderRadius.all(Radius.circular(12)),
                border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
              ),
              child: Row(
                children: [
                  for (final seg in segments)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          hapticSelection();
                          seg.onTap();
                        },
                        child: Container(
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: seg.selected ? AppColors.accent : Colors.transparent,
                            borderRadius: const BorderRadius.all(Radius.circular(10)),
                          ),
                          child: Text(
                            seg.text,
                            style: TextStyle(
                              color: seg.selected ? Colors.black : Colors.white60,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.6,
                            ),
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
    );
  }
}
