import 'dart:async';
import 'dart:io';

import 'package:dartnative/dartnative.dart';
import 'package:dartnative_video_player/dartnative_video_player.dart';
import 'widgets/media_tile.dart';
import '../../camera/ui/theme/app_theme.dart';

/// Resolution + duration reported by the player once known (for INFO).
typedef VideoMeta = ({int width, int height, Duration duration});

/// Video pager page backed by ExoPlayer/AVPlayer: center play/pause, seek
/// slider with elapsed/total labels, mute toggle, auto-loop, metadata callback.
class VideoPlayerPage extends StatefulWidget {
  const VideoPlayerPage({
    super.key,
    required this.path,
    required this.active,
    this.bottomPadding = 0,
    this.onMeta,
  });

  final String path;

  /// Only the active pager page owns a native player.
  final bool active;

  /// Space reserved for the viewer's action bar below the controls.
  final double bottomPadding;

  final ValueChanged<VideoMeta>? onMeta;

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  VideoPlayerController? _controller;
  StreamSubscription<VideoEvent>? _eventSub;
  Timer? _pollTimer;

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  bool _muted = false;
  bool _error = false;
  bool _metaReported = false;
  double? _scrubMs;
  double _videoW = 0, _videoH = 0;

  @override
  void initState() {
    super.initState();
    if (widget.active) _spinUp();
  }

  @override
  void didUpdateWidget(VideoPlayerPage old) {
    super.didUpdateWidget(old);
    if (widget.active && _controller == null) {
      _spinUp();
    } else if (!widget.active && _controller != null) {
      _tearDown();
    }
  }

  @override
  void dispose() {
    _tearDown();
    super.dispose();
  }

  void _spinUp() {
    try {
      final controller = VideoPlayerController(
        dataSource: VideoDataSource.file(widget.path),
        autoPlay: true,
      );
      _controller = controller;
      controller.setLooping(true);
      controller.addListener(_onControllerUpdate);
      _eventSub = controller.events.listen(_onEvent);
      _pollTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted || _controller == null) return;
        final pos = Duration(milliseconds: _controller!.positionMs);
        if (pos != _position) setState(() => _position = pos);
        if (_controller!.isPlaying != _playing) setState(() => _playing = _controller!.isPlaying);
      });
      controller.initialize();
    } catch (_) {
      _error = true;
    }
  }

  void _tearDown() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _eventSub?.cancel();
    _eventSub = null;
    final c = _controller;
    _controller = null;
    if (c != null) {
      c.removeListener(_onControllerUpdate);
      try {
        c.dispose();
      } catch (_) {}
    }
    _playing = false;
  }

  void _onControllerUpdate() {
    if (!mounted || _controller == null) return;
    final c = _controller!;
    final dur = Duration(milliseconds: c.durationMs);
    final playing = c.isPlaying;
    final pos = Duration(milliseconds: c.positionMs);
    if (_duration != dur || _playing != playing || _position != pos) {
      setState(() {
        if (dur > Duration.zero) _duration = dur;
        _playing = playing;
        _position = pos;
      });
    }
    _reportMeta();
  }

  void _onEvent(VideoEvent e) {
    if (!mounted) return;
    switch (e.type) {
      case VideoEventType.initialized:
        setState(() {
          _duration = Duration(milliseconds: e.durationMs ?? _controller?.durationMs ?? 0);
          _videoW = e.width ?? _controller?.videoWidth ?? 0;
          _videoH = e.height ?? _controller?.videoHeight ?? 0;
          _playing = _controller?.isPlaying ?? true;
        });
        _reportMeta();
        break;
      case VideoEventType.error:
        if (mounted) setState(() => _error = true);
        break;
      case VideoEventType.play:
        if (mounted) setState(() => _playing = true);
        break;
      case VideoEventType.pause:
        if (mounted) setState(() => _playing = false);
        break;
      case VideoEventType.completed:
        final c = _controller;
        if (c != null) {
          try {
            c.seekTo(Duration.zero);
            c.play();
          } catch (_) {}
        }
        if (mounted) setState(() => _playing = true);
        break;
      default:
        break;
    }
  }

  void _reportMeta() {
    if (_metaReported || _error) return;
    final c = _controller;
    if (c == null) return;
    final w = _videoW > 0 ? _videoW : c.videoWidth;
    final h = _videoH > 0 ? _videoH : c.videoHeight;
    final d = _duration > Duration.zero ? _duration : Duration(milliseconds: c.durationMs);
    if (w <= 0 || h <= 0 || d <= Duration.zero) return;
    _metaReported = true;
    widget.onMeta?.call((width: w.round(), height: h.round(), duration: d));
  }

  void _togglePlay() {
    final c = _controller;
    if (c == null) return;
    try {
      if (c.isPlaying) {
        c.pause();
      } else {
        if (c.durationMs > 0 && c.positionMs >= c.durationMs) c.seekTo(Duration.zero);
        c.play();
      }
    } catch (_) {}
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    try {
      _controller?.setVolume(_muted ? 0 : 1);
    } catch (_) {}
  }

  Future<void> _seekTo(double ms) async {
    setState(() {
      _scrubMs = null;
      _position = Duration(milliseconds: ms.round());
    });
    try {
      _controller?.seekTo(Duration(milliseconds: ms.round()));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final durationMs = _duration.inMilliseconds > 0 ? _duration.inMilliseconds.toDouble() : 1.0;
    final posMs = (_scrubMs ?? _position.inMilliseconds.toDouble()).clamp(0.0, durationMs).toDouble();
    return Stack(
      children: [
        // Video surface.
        Positioned.fill(
          child: controller != null && !_error
              ? VideoPlayer(controller: controller, fit: BoxFit.contain)
              : const _Poster(path: ''),
        ),
        if (_error)
          const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.broken_image_outlined, color: Colors.white24, size: 48),
                SizedBox(height: 12),
                Text('Unable to play video', style: TextStyle(color: Colors.white38, fontSize: 13)),
              ],
            ),
          ),

        // Tap anywhere to play/pause.
        if (controller != null && !_error)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _togglePlay,
              child: const SizedBox.expand(),
            ),
          ),

        // Center play / pause.
        if (controller != null && !_error)
          Center(
            child: _playing && _scrubMs == null
                ? const SizedBox()
                : GestureDetector(
                    onTap: _togglePlay,
                    child: Container(
                      width: 72,
                      height: 72,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                      ),
                      child: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 40),
                    ),
                  ),
          ),

        // Seek controls.
        if (controller != null && !_error)
          Positioned(
            left: 0,
            right: 0,
            bottom: widget.bottomPadding,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: const BorderRadius.all(Radius.circular(14)),
                ),
                child: Row(
                  children: [
                    Text(
                      formatClipDuration(Duration(milliseconds: posMs.round())),
                      style: _timeStyle,
                    ),
                    Expanded(
                      child: Slider(
                        min: 0,
                        max: durationMs,
                        value: posMs,
                        activeColor: AppColors.accent,
                        inactiveColor: Colors.white24,
                        thumbColor: Colors.white,
                        onChanged: (v) => setState(() => _scrubMs = v),
                        onChangeEnd: (v) {
                          unawaited(_seekTo(v));
                        },
                      ),
                    ),
                    Text(formatClipDuration(_duration), style: _timeStyle),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _toggleMute,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                          color: _muted ? Colors.white38 : Colors.white,
                          size: 20,
                        ),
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

  static const _timeStyle = TextStyle(
    color: Colors.white,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    fontFamily: 'monospace',
  );
}

class _Poster extends StatelessWidget {
  const _Poster({required this.path});
  final String path;

  @override
  Widget build(BuildContext context) {
    if (path.isNotEmpty && File(path).existsSync()) {
      return Image.file(File(path), fit: BoxFit.contain);
    }
    return const ColoredBox(color: Colors.black);
  }
}
