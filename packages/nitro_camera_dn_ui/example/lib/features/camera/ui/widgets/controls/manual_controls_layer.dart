import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../../state/camera_store.dart';
import '../../theme/app_theme.dart';

/// On-preview interactive manual controls: a vertical rack-focus rail on the
/// right edge + tappable SHUTTER / ISO stop wheels along the bottom.
class ManualControlsLayer extends StatelessWidget {
  const ManualControlsLayer({super.key});

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final mode = cameraStore.mode.value;
      if (!cameraStore.manualPanelOpen.value || mode == 'SCANNER') return const SizedBox();
      return const Stack(
        children: [
          Positioned(
            right: 12,
            top: 0,
            bottom: 300,
            child: Center(child: _FocusRail()),
          ),
          Positioned(left: 0, right: 0, bottom: 248, child: _ExposureWheels()),
        ],
      );
    });
  }
}

class _FocusRail extends StatelessWidget {
  const _FocusRail();
  static const double _h = 240;

  void _setFromDy(double dy) => cameraStore.setFocusDistance((dy / _h).clamp(0.0, 1.0).toDouble());

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final fd = cameraStore.focusDistance.value;
      final manual = fd >= 0;
      final frac = manual ? fd.clamp(0.0, 1.0).toDouble() : 0.0;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () => cameraStore.setFocusDistance(-1),
            behavior: HitTestBehavior.opaque,
            child: _Bubble(label: 'AF', active: !manual),
          ),
          const SizedBox(height: 10),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (d) => _setFromDy(d.localPosition.dy),
            onTapDown: (d) => _setFromDy(d.localPosition.dy),
            child: SizedBox(
              width: 44,
              height: _h,
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: 20.5,
                    child: Container(
                      width: 3,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: const BorderRadius.all(Radius.circular(2)),
                      ),
                    ),
                  ),
                  const Positioned(top: 2, left: 14, child: Icon(Icons.landscape_rounded, size: 16, color: Colors.white54)),
                  const Positioned(bottom: 2, left: 14, child: Icon(Icons.local_florist_rounded, size: 16, color: Colors.white54)),
                  Positioned(
                    top: (frac * _h).clamp(0.0, _h - 18.0).toDouble(),
                    left: 13,
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: manual ? AppColors.accent : Colors.white70,
                        shape: BoxShape.circle,
                        boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 4)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          _Bubble(label: manual ? fd.toStringAsFixed(2) : 'AUTO', active: manual),
        ],
      );
    });
  }
}

class _ExposureWheels extends StatelessWidget {
  const _ExposureWheels();

  static const _shutter = <int>[0, 30, 60, 125, 250, 500, 1000, 2000, 4000];
  static const _iso = <int>[0, 50, 100, 200, 400, 800, 1600, 3200];

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final ns = cameraStore.manualShutterNs.value;
      final curDenom = ns <= 0 ? 0 : (1e9 / ns).round();
      final iso = cameraStore.manualIso.value;
      final curIso = iso <= 0 ? 0 : iso.round();
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Wheel(
            title: 'SHUTTER',
            stops: _shutter,
            label: (d) => d == 0 ? 'AUTO' : '1/$d',
            isSelected: (d) => d == 0 ? ns <= 0 : curDenom == d,
            onTap: (d) => d == 0 ? cameraStore.setAutoExposure() : cameraStore.setManualShutter(1e9 / d),
          ),
          const SizedBox(height: 8),
          _Wheel(
            title: 'ISO',
            stops: _iso,
            label: (v) => v == 0 ? 'AUTO' : '$v',
            isSelected: (v) => v == 0 ? iso <= 0 : curIso == v,
            onTap: (v) => v == 0 ? cameraStore.setAutoExposure() : cameraStore.setManualIso(v.toDouble()),
          ),
        ],
      );
    });
  }
}

class _Wheel extends StatelessWidget {
  const _Wheel({
    required this.title,
    required this.stops,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });
  final String title;
  final List<int> stops;
  final String Function(int) label;
  final bool Function(int) isSelected;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 76,
          child: Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text(
              title,
              maxLines: 1,
              style: const TextStyle(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.8),
            ),
          ),
        ),
        Expanded(
          child: SizedBox(
            height: 34,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final s in stops)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => onTap(s),
                        behavior: HitTestBehavior.opaque,
                        child: _Bubble(label: label(s), active: isSelected(s)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.label, required this.active});
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: active ? AppColors.accent.withValues(alpha: 0.24) : Colors.black.withValues(alpha: 0.55),
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        border: Border.all(color: active ? AppColors.accent : Colors.white24),
      ),
      child: Text(
        label,
        style: TextStyle(color: active ? AppColors.accent : Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}
