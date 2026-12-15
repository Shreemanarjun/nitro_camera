import 'dart:async';

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera/nitro_camera.dart';
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';
import 'package:signals_core/signals_core.dart' hide Signal;

import '../../../state/camera_store.dart';
import '../common/feedback.dart';
import '../common/glass_tooltip.dart';
import '../../theme/app_theme.dart';

enum _Bubble { none, exposure, torch }

/// Mode-aware PRO strip: slim horizontally-scrollable pill row above the mode
/// tabs with the same contextual pills as the Flutter example.
class ProStrip extends StatefulWidget {
  const ProStrip({super.key});

  static const double kPillHeight = 32;

  @override
  State<ProStrip> createState() => _ProStripState();
}

class _ProStripState extends State<ProStrip> {
  _Bubble _bubble = _Bubble.none;
  Timer? _dismissTimer;
  String _lastMode = cameraStore.mode.value;
  late final void Function() _stopModeWatch;

  @override
  void initState() {
    super.initState();
    _stopModeWatch = effect(() {
      final m = cameraStore.mode.value;
      if (m == _lastMode) return;
      _lastMode = m;
      _closeBubble();
    });
  }

  @override
  void dispose() {
    _stopModeWatch();
    _dismissTimer?.cancel();
    super.dispose();
  }

  void _armDismiss() {
    _dismissTimer?.cancel();
    _dismissTimer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted && _bubble != _Bubble.none) setState(() => _bubble = _Bubble.none);
    });
  }

  void _toggleBubble(_Bubble which) {
    setState(() => _bubble = _bubble == which ? _Bubble.none : which);
    if (_bubble == _Bubble.none) {
      _dismissTimer?.cancel();
    } else {
      _armDismiss();
    }
  }

  void _closeBubble() {
    _dismissTimer?.cancel();
    if (mounted && _bubble != _Bubble.none) {
      setState(() => _bubble = _Bubble.none);
    }
  }

  void _cycleQuality() {
    const values = QualityPrioritization.values;
    final next = values[(cameraStore.photoQuality.value.index + 1) % values.length];
    cameraStore.photoQuality.value = next;
  }

  void _cycleWhiteBalance() {
    const presets = [0, 3000, 5500, 6500];
    final k = cameraStore.whiteBalanceKelvin.value;
    var i = presets.indexWhere((p) => (k - p).abs() < 200);
    if (i < 0) i = 0;
    cameraStore.setWhiteBalance(presets[(i + 1) % presets.length]);
  }

  void _cycleStabilization() {
    cameraStore.setVideoStabilization((cameraStore.videoStabilization.value + 1) % 3);
  }

  void _cycleFps() {
    cameraStore.setFps(cameraStore.fps.value == 30 ? 60 : 30);
  }

  void _cycleSampling() {
    final next = cameraStore.samplingRate.value % 3 + 1;
    cameraStore.setSamplingRate(next);
  }

  static String _qualityLabel(QualityPrioritization q) => switch (q) {
    QualityPrioritization.speed => 'SPEED',
    QualityPrioritization.balanced => 'BALANCED',
    QualityPrioritization.quality => 'QUALITY',
  };

  static String _evLabel(double ev) => ev == 0 ? 'EV 0' : 'EV ${ev > 0 ? '+' : ''}${ev.toStringAsFixed(1)}';

  static String _wbLabel(int kelvin) => kelvin == 0 ? 'WB AUTO' : 'WB ${kelvin}K';

  static String _stabLabel(int mode) => switch (mode) {
    1 => 'STAB STD',
    2 => 'STAB CINE',
    _ => 'STAB OFF',
  };

  static String _torchLabel(bool on, double level) {
    if (!on) return 'TORCH';
    if (level >= 0.995) return 'TORCH ON';
    return 'TORCH ${(level * 100).round()}%';
  }

  List<Widget> _manualPill() => [
        SignalBuilder(builder: (context) {
          final open = cameraStore.manualPanelOpen.value;
          final engaged =
              cameraStore.focusDistance.value >= 0 || cameraStore.manualIso.value > 0 || cameraStore.manualShutterNs.value > 0;
          return _ProPill(
            icon: Icons.tune_rounded,
            label: 'MANUAL',
            tooltip: 'Manual focus & exposure',
            active: open || engaged,
            onTap: () => cameraStore.manualPanelOpen.value = !open,
          );
        }),
      ];

  Widget _hdrPill() => SignalBuilder(builder: (context) {
        final on = cameraStore.hdrEnabled.value;
        return _ProPill(icon: Icons.hdr_on_rounded, label: 'HDR', tooltip: 'HDR', active: on, onTap: () => cameraStore.setHdr(!on));
      });

  Widget _torchPill() => SignalBuilder(builder: (context) {
        final on = cameraStore.torch.value;
        final level = cameraStore.torchLevel.value;
        return _ProPill(
          icon: on ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded,
          label: _torchLabel(on, level),
          tooltip: 'Torch — long-press for level',
          active: on,
          onTap: () => cameraStore.setTorch(!on),
          onLongPress: () {
            hapticMedium();
            _toggleBubble(_Bubble.torch);
          },
        );
      });

  List<Widget> _photoPills() => [
        ..._manualPill(),
        SignalBuilder(builder: (context) {
          final q = cameraStore.photoQuality.value;
          return _ProPill(
            icon: Icons.high_quality_rounded,
            label: _qualityLabel(q),
            tooltip: 'Photo quality',
            active: q != QualityPrioritization.balanced,
            onTap: _cycleQuality,
          );
        }),
        _hdrPill(),
        SignalBuilder(builder: (context) {
          final on = cameraStore.lowLightBoost.value;
          return _ProPill(
            icon: Icons.nightlight_round,
            label: 'LOW LIGHT',
            tooltip: 'Low light boost',
            active: on,
            onTap: () => cameraStore.setLowLightBoost(!on),
          );
        }),
        SignalBuilder(builder: (context) {
          final ev = cameraStore.exposure.value;
          return _ProPill(
            icon: Icons.exposure_rounded,
            label: _evLabel(ev),
            tooltip: 'Exposure compensation',
            active: ev != 0 || _bubble == _Bubble.exposure,
            onTap: () => _toggleBubble(_Bubble.exposure),
          );
        }),
        SignalBuilder(builder: (context) {
          final k = cameraStore.whiteBalanceKelvin.value;
          return _ProPill(
            icon: Icons.wb_sunny_outlined,
            label: _wbLabel(k),
            tooltip: 'White balance',
            active: k != 0,
            onTap: _cycleWhiteBalance,
          );
        }),
        _torchPill(),
      ];

  List<Widget> _scannerPills() => [
        SignalBuilder(builder: (context) {
          final fps = cameraStore.fps.value;
          return _ProPill(
            icon: Icons.speed_rounded,
            label: 'FPS $fps',
            tooltip: 'Scan frame rate',
            active: fps != 60,
            onTap: _cycleFps,
          );
        }),
        SignalBuilder(builder: (context) {
          final rate = cameraStore.samplingRate.value;
          return _ProPill(
            icon: Icons.blur_linear_rounded,
            label: 'ANALYZE 1:$rate',
            tooltip: 'Analyze every ${rate == 1 ? 'frame' : '${rate}th frame'}',
            active: rate != 1,
            onTap: _cycleSampling,
          );
        }),
      ];

  List<Widget> _videoPills() => [
        ..._manualPill(),
        SignalBuilder(builder: (context) {
          final v = cameraStore.videoStabilization.value;
          return _ProPill(
            icon: Icons.video_stable_rounded,
            label: _stabLabel(v),
            tooltip: 'Video stabilization',
            active: v != 0,
            onTap: _cycleStabilization,
          );
        }),
        SignalBuilder(builder: (context) {
          final on = cameraStore.geotagEnabled.value;
          return _ProPill(
            icon: Icons.location_on_outlined,
            label: 'GEOTAG',
            tooltip: 'Geotag captures',
            active: on,
            onTap: () => cameraStore.geotagEnabled.value = !on,
          );
        }),
        SignalBuilder(builder: (context) {
          final on = cameraStore.micEnabled.value;
          return _ProPill(
            icon: on ? Icons.mic_none_rounded : Icons.mic_off_rounded,
            label: on ? 'MIC' : 'MIC OFF',
            tooltip: 'Record audio with video',
            active: on,
            onTap: () => cameraStore.setMicEnabled(!on),
          );
        }),
        SignalBuilder(builder: (context) {
          final on = cameraStore.slowMoEnabled.value;
          final fps = cameraStore.slowMoFps.value;
          return _ProPill(
            icon: Icons.slow_motion_video_rounded,
            label: on ? 'SLO-MO $fps' : 'SLO-MO',
            tooltip: 'Slow-motion recording — tap cycles 240 / 120 / off',
            active: on,
            onTap: () {
              if (!on) {
                cameraStore.slowMoFps.value = 240;
                cameraStore.slowMoEnabled.value = true;
              } else if (fps == 240) {
                cameraStore.slowMoFps.value = 120;
              } else {
                cameraStore.slowMoEnabled.value = false;
              }
            },
          );
        }),
        SignalBuilder(builder: (context) {
          final on = cameraStore.showFpsGraph.value;
          return _ProPill(
            icon: Icons.show_chart_rounded,
            label: 'FPS GRAPH',
            tooltip: 'FPS graph overlay',
            active: on,
            onTap: () => cameraStore.showFpsGraph.value = !on,
          );
        }),
        _hdrPill(),
        _torchPill(),
      ];

  Widget _buildBubble() {
    switch (_bubble) {
      case _Bubble.exposure:
        return _SliderBubble(
          label: 'EV',
          child: SignalBuilder(builder: (context) {
            final ev = cameraStore.exposure.value;
            return _BubbleSlider(
              value: ev.clamp(-4.0, 4.0).toDouble(),
              min: -4,
              max: 4,
              valueLabel: _evLabel(ev),
              onChanged: (v) {
                final snapped = v.abs() < 0.15 ? 0.0 : v;
                cameraStore.setExposure(snapped);
                _armDismiss();
              },
            );
          }),
        );
      case _Bubble.torch:
        return _SliderBubble(
          label: 'TORCH',
          child: SignalBuilder(builder: (context) {
            final level = cameraStore.torchLevel.value;
            return _BubbleSlider(
              value: level.clamp(0.0, 1.0).toDouble(),
              min: 0,
              max: 1,
              valueLabel: '${(level * 100).round()}%',
              onChanged: (v) {
                cameraStore.setTorchLevel(v);
                _armDismiss();
              },
            );
          }),
        );
      case _Bubble.none:
        return const SizedBox();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final mode = cameraStore.mode.value;
      final pills = switch (mode) {
        'VIDEO' => _videoPills(),
        'SCANNER' => _scannerPills(),
        _ => _photoPills(),
      };
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildBubble(),
          SizedBox(
            height: ProStrip.kPillHeight,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < pills.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    pills[i],
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    });
  }
}

class _ProPill extends StatelessWidget {
  const _ProPill({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.active,
    required this.onTap,
    this.onLongPress,
  });
  final IconData icon;
  final String label;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final fg = active ? Colors.black : Colors.white70;
    return GlassTooltip(
      message: tooltip,
      preferBelow: false,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          hapticSelection();
          onTap();
        },
        onLongPress: onLongPress,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          height: ProStrip.kPillHeight,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: active ? AppColors.accent : Colors.black.withValues(alpha: 0.55),
            borderRadius: const BorderRadius.all(Radius.circular(16)),
            border: Border.all(color: active ? AppColors.accent : Colors.white.withValues(alpha: 0.10)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SliderBubble extends StatelessWidget {
  const _SliderBubble({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      width: 300,
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.4),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _BubbleSlider extends StatelessWidget {
  const _BubbleSlider({
    required this.value,
    required this.min,
    required this.max,
    required this.valueLabel,
    required this.onChanged,
  });
  final double value;
  final double min;
  final double max;
  final String valueLabel;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Slider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            activeColor: AppColors.accent,
            inactiveColor: Colors.white24,
            thumbColor: AppColors.accent,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 52,
          child: Text(
            valueLabel,
            textAlign: TextAlign.right,
            style: const TextStyle(color: AppColors.accent, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.6),
          ),
        ),
      ],
    );
  }
}
