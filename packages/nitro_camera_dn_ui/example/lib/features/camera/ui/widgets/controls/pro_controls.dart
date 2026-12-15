import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera/nitro_camera.dart';
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../../state/camera_store.dart';
import 'session_panel.dart';
import '../../theme/app_theme.dart';

/// PRO controls content — full controller API exercise (exposure, WB, torch,
/// auto-focus, stabilization, quality, orientation, toggles, snapshot, session
/// read-backs), same as the Flutter example's ProControlsBody.
class ProControlsBody extends StatelessWidget {
  const ProControlsBody({super.key});

  @override
  Widget build(BuildContext context) {
    final s = cameraStore;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Exposure
        SignalBuilder(builder: (_) {
          final dev = s.currentDevice.value;
          return _SliderRow(
            label: 'EXPOSURE',
            value: s.exposure.value,
            min: dev?.minExposure ?? -2,
            max: dev?.maxExposure ?? 2,
            display: s.exposure.value.toStringAsFixed(1),
            onChanged: s.setExposure,
            trailing: _LockChip(locked: s.exposureLocked.value, onTap: () => s.lockExposure(!s.exposureLocked.value)),
          );
        }),

        // White balance
        SignalBuilder(builder: (_) {
          final k = s.whiteBalanceKelvin.value;
          return _SliderRow(
            label: 'WHITE BALANCE',
            value: (k == 0 ? 5000 : k).toDouble(),
            min: 2000,
            max: 8000,
            display: k == 0 ? 'AUTO' : '${k}K',
            onChanged: (v) => s.setWhiteBalance(v.round()),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _MiniBtn(label: 'AUTO', onTap: () => s.setWhiteBalance(0)),
                const SizedBox(width: 6),
                _LockChip(locked: s.whiteBalanceLocked.value, onTap: () => s.lockWhiteBalance(!s.whiteBalanceLocked.value)),
              ],
            ),
          );
        }),

        // Torch level
        SignalBuilder(builder: (_) {
          return _SliderRow(
            label: 'TORCH LEVEL',
            value: s.torchLevel.value,
            min: 0,
            max: 1,
            display: '${(s.torchLevel.value * 100).round()}%',
            onChanged: s.setTorchLevel,
          );
        }),

        const Divider(color: Color(0x1FFFFFFF), height: 28),

        // Auto-focus mode
        SignalBuilder(builder: (_) {
          final v = s.autoFocusMode.value;
          return _SegmentRow(
            label: 'AUTO FOCUS',
            selectedLabel: switch (v) {
              AutoFocusMode.off => 'OFF',
              AutoFocusMode.continuous => 'CONT',
              AutoFocusMode.locked => 'LOCK',
            },
            options: const ['OFF', 'CONT', 'LOCK'],
            selectedIndex: v.index,
            onChanged: (i) => s.setAutoFocus(AutoFocusMode.values[i]),
            trailing: _LockChip(locked: s.focusLocked.value, onTap: () => s.lockFocus(!s.focusLocked.value)),
          );
        }),

        // Video stabilization
        SignalBuilder(builder: (_) {
          final v = s.videoStabilization.value;
          return _SegmentRow(
            label: 'STABILIZATION',
            selectedLabel: const ['OFF', 'STD', 'CINE'][v.clamp(0, 2)],
            options: const ['OFF', 'STD', 'CINE'],
            selectedIndex: v,
            onChanged: s.setVideoStabilization,
          );
        }),

        // Photo quality
        SignalBuilder(builder: (_) {
          final v = s.photoQuality.value;
          return _SegmentRow(
            label: 'PHOTO QUALITY',
            selectedLabel: const ['SPEED', 'BAL', 'QUAL'][v.index],
            options: const ['SPEED', 'BAL', 'QUAL'],
            selectedIndex: v.index,
            onChanged: (i) => s.photoQuality.value = QualityPrioritization.values[i],
          );
        }),

        // Target orientation (-1 = follow device rotation)
        SignalBuilder(builder: (_) {
          const options = ['AUTO', '0°', '90°', '180°', '270°'];
          const values = [-1, 0, 90, 180, 270];
          final idx = values.indexOf(s.targetOrientation.value);
          return _SegmentRow(
            label: 'ORIENTATION',
            selectedLabel: options[idx < 0 ? 0 : idx],
            options: options,
            selectedIndex: idx < 0 ? 0 : idx,
            onChanged: (i) => s.setTargetOrientation(values[i]),
          );
        }),

        const Divider(color: Color(0x1FFFFFFF), height: 28),

        // Toggles
        SignalBuilder(builder: (_) => _ToggleRow(label: 'HDR', value: s.hdrEnabled.value, onChanged: s.setHdr)),
        SignalBuilder(builder: (_) => _ToggleRow(label: 'LOW-LIGHT BOOST', value: s.lowLightBoost.value, onChanged: s.setLowLightBoost)),
        SignalBuilder(builder: (_) => _ToggleRow(label: 'TORCH', value: s.torch.value, onChanged: s.setTorch)),

        const SizedBox(height: 12),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => s.takeSnapshot(),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(Radius.circular(12)),
              border: Border.all(color: AppColors.accent),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Icon(Icons.bolt, size: 16, color: AppColors.accent),
                SizedBox(width: 8),
                Text('TAKE SNAPSHOT', style: TextStyle(color: AppColors.accent, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 1)),
              ],
            ),
          ),
        ),

        const Divider(color: Color(0x1FFFFFFF), height: 28),
        const SessionPanel(),
      ],
    );
  }
}

class _LabelRow extends StatelessWidget {
  const _LabelRow({required this.label, required this.child, this.trailing});
  final String label;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: const TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.4),
              ),
              ?trailing,
            ],
          ),
          child,
        ],
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.display,
    required this.onChanged,
    this.trailing,
  });
  final String label;
  final double value, min, max;
  final String display;
  final ValueChanged<double> onChanged;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final lo = min, hi = max <= min ? min + 1 : max;
    return _LabelRow(
      label: '$label   ·   $display',
      trailing: trailing,
      child: Slider(
        value: value.clamp(lo, hi).toDouble(),
        min: lo,
        max: hi,
        activeColor: AppColors.accent,
        inactiveColor: Colors.white10,
        thumbColor: AppColors.accent,
        onChanged: onChanged,
      ),
    );
  }
}

class _SegmentRow extends StatelessWidget {
  const _SegmentRow({
    required this.label,
    required this.selectedLabel,
    required this.options,
    required this.selectedIndex,
    required this.onChanged,
    this.trailing,
  });
  final String label;
  final String selectedLabel;
  final List<String> options;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return _LabelRow(
      label: label,
      trailing: trailing,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < options.length; i++)
              GestureDetector(
                onTap: () => onChanged(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: i == selectedIndex ? AppColors.accent.withValues(alpha: 0.15) : Colors.transparent,
                    borderRadius: const BorderRadius.all(Radius.circular(10)),
                    border: Border.all(color: i == selectedIndex ? AppColors.accent : Colors.white12),
                  ),
                  child: Text(
                    options[i],
                    style: TextStyle(
                      color: i == selectedIndex ? AppColors.accent : Colors.white54,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({required this.label, required this.value, required this.onChanged});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: AppColors.accent,
            activeTrackColor: AppColors.accent.withValues(alpha: 0.2),
          ),
        ],
      ),
    );
  }
}

class _LockChip extends StatelessWidget {
  const _LockChip({required this.locked, required this.onTap});
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(locked ? Icons.lock : Icons.lock_open, size: 16, color: locked ? AppColors.accent : Colors.white38),
      ),
    );
  }
}

class _MiniBtn extends StatelessWidget {
  const _MiniBtn({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Text(label, style: const TextStyle(color: AppColors.accent, fontSize: 11, fontWeight: FontWeight.w600)),
      ),
    );
  }
}
