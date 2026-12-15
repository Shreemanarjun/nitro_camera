import 'dart:async';
import 'dart:io';

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';
import '../../../state/camera_store.dart';
import '../../theme/app_theme.dart';

/// White full-screen flash fired at the native shutter moment.
class FlashOverlay extends StatefulWidget {
  const FlashOverlay({super.key});
  @override
  State<FlashOverlay> createState() => _FlashOverlayState();
}

class _FlashOverlayState extends State<FlashOverlay> {
  bool _show = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 140), () {
      if (mounted) setState(() => _show = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox();
    return const IgnorePointer(child: ColoredBox(color: Color(0x66FFFFFF)));
  }
}

/// REC pill with a pulsing dot + elapsed time (single recording timer).
class VideoRecordingHUD extends StatelessWidget {
  const VideoRecordingHUD({super.key});

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      if (!cameraStore.isRecording.value) return const SizedBox();
      final s = cameraStore.recordingDuration.value;
      final str = '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
      return Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 120),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: const BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.all(Radius.circular(20))),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _PulseDot(),
                const SizedBox(width: 10),
                Text(str, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontFamily: 'monospace', fontSize: 16)),
              ],
            ),
          ),
        ),
      );
    });
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot();
  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot> {
  bool _dim = false;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() => _dim = !_dim);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 400),
      opacity: _dim ? 0.35 : 1.0,
      child: Container(
        width: 10,
        height: 10,
        decoration: const BoxDecoration(color: AppColors.danger, shape: BoxShape.circle),
      ),
    );
  }
}

/// Tap-to-focus reticle that fades out and clears its store trigger.
class FocusIndicator extends StatefulWidget {
  const FocusIndicator({super.key, required this.offset});
  final Offset offset;

  @override
  State<FocusIndicator> createState() => _FocusIndicatorState();
}

class _FocusIndicatorState extends State<FocusIndicator> {
  bool _faded = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      setState(() => _faded = true);
      if (cameraStore.focusIndicatorTrigger.value == widget.offset) {
        cameraStore.focusIndicatorTrigger.value = null;
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: widget.offset.dx - 35,
      top: widget.offset.dy - 35,
      child: IgnorePointer(
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          opacity: _faded ? 0 : 1,
          child: Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 1.5),
              color: Colors.white.withValues(alpha: 0.1),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.center_focus_weak, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }
}

/// Fast preview thumbnail delivered at capture; auto-dismisses after 2 s.
class ThumbnailBadge extends StatefulWidget {
  const ThumbnailBadge({super.key, required this.path, this.onTap});
  final String path;
  final VoidCallback? onTap;

  @override
  State<ThumbnailBadge> createState() => _ThumbnailBadgeState();
}

class _ThumbnailBadgeState extends State<ThumbnailBadge> {
  bool _visible = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!File(widget.path).existsSync()) return const SizedBox();
    return IgnorePointer(
      ignoring: !_visible,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 300),
        opacity: _visible ? 1 : 0,
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(Radius.circular(10)),
              border: Border.all(color: AppColors.accent, width: 1.5),
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(9)),
              child: Image.file(File(widget.path), width: 54, height: 54, fit: BoxFit.cover),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dev FPS graph overlay (rolling bars + current FPS readout).
class CameraFpsGraph extends StatefulWidget {
  const CameraFpsGraph({super.key, this.targetFps = 60});
  final double targetFps;

  @override
  State<CameraFpsGraph> createState() => _CameraFpsGraphState();
}

class _CameraFpsGraphState extends State<CameraFpsGraph> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  DateTime _lastSample = DateTime.now();
  int _framesSinceSample = 0;
  final List<double> _history = [];
  double _current = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  void _onTick(Duration elapsed) {
    _framesSinceSample++;
    final now = DateTime.now();
    final dt = now.difference(_lastSample).inMilliseconds;
    if (dt >= 250) {
      _lastSample = now;
      _current = _framesSinceSample * 1000 / dt;
      _framesSinceSample = 0;
      _history.add(_current);
      if (_history.length > 48) _history.removeAt(0);
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = (_current / widget.targetFps).clamp(0.0, 1.0).toDouble();
    final color = Color.lerp(Colors.redAccent, Colors.greenAccent, ratio) ?? Colors.greenAccent;
    return Container(
      width: 108,
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _FpsPainter(List.of(_history), widget.targetFps, color))),
          Positioned(
            left: 0,
            top: 0,
            child: Text(
              '${_current.round()} FPS',
              style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w900, fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }
}

class _FpsPainter extends CustomPainter {
  _FpsPainter(this.history, this.targetFps, this.color);
  final List<double> history;
  final double targetFps;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (history.isEmpty) return;
    final bw = size.width / history.length;
    final paint = Paint()..color = color.withValues(alpha: 0.75);
    for (var i = 0; i < history.length; i++) {
      final h = (history[i] / targetFps).clamp(0.0, 1.0) * size.height;
      canvas.drawRect(Rect.fromLTWH(i * bw, size.height - h, bw * 0.8, h), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _FpsPainter old) => true;
}
