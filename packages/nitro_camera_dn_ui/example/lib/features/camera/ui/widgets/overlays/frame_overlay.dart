import 'dart:math' as math;

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera/nitro_camera.dart';
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';
import '../../../state/camera_store.dart';
import '../../theme/app_theme.dart';

const double _kWindowSide = 280;
const double _kWindowRadius = 48;

/// Full scanner overlay: dimmed cutout, viewfinder, live stats, scan-kind
/// chips, zoom chips, result card, one-shot toggle, torch hint and highlights.
class FrameOverlay extends StatelessWidget {
  const FrameOverlay({super.key, required this.isProcessing});
  final bool isProcessing;

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      if (!isProcessing || !cameraStore.isProcessingFrames.value) return const SizedBox();
      final result = cameraStore.lastScanResult.value;
      final oneShot = cameraStore.scanOneShot.value;
      final oneShotDone = cameraStore.scanOneShotDone.value;
      final torchHint = cameraStore.scanTorchHint.value;
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // 0. Dimmed background with scanner cutout.
                  const Positioned.fill(child: CustomPaint(painter: _ScannerHolePainter())),

                  // 1. Compact scanner telemetry (below the top chrome).
                  Positioned(
                    left: 16,
                    top: 142,
                    child: _StatsCard(lastResult: result?.text),
                  ),

                  // 2. QR viewfinder (corner brackets + success state).
                  Center(
                    child: _Viewfinder(hasResult: result != null),
                  ),

                  // 2b. Live code highlight painted over the decode window.
                  SignalBuilder(builder: (context) {
                    final pts = cameraStore.scanHighlightPoints.value;
                    final at = cameraStore.scanHighlightAt.value;
                    if (pts == null || at == null || DateTime.now().difference(at).inMilliseconds >= 600) {
                      return const SizedBox();
                    }
                    final rect = _decodeWindowRectOnScreen(context);
                    return Positioned.fill(
                      child: CustomPaint(painter: _CodeHighlightPainter(points: pts, windowRect: rect)),
                    );
                  }),
                ],
              ),
            ),
          ),

          // 3. Detected result card (interactive copy button outside ignore).
          if (result != null)
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 280),
                child: _QRResultCard(result: result),
              ),
            ),

          // 4. Instruction + format family selector.
          Align(
            alignment: Alignment.center,
            child: Padding(
              padding: const EdgeInsets.only(top: 378),
              child: SignalBuilder(builder: (context) {
                final selected = cameraStore.scanKind.value;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _scanHint(selected),
                      style: const TextStyle(
                        color: AppColors.onSurfaceMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.2,
                        shadows: [Shadow(color: Color(0xCC000000), blurRadius: 6, offset: Offset(0, 1))],
                      ),
                    ),
                    const SizedBox(height: 8),
                    _ScanKindChips(selected: selected, onChanged: cameraStore.setScanKind),
                  ],
                );
              }),
            ),
          ),

          // 5. Quick zoom chips (right of the window).
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 14),
              child: SignalBuilder(builder: (context) {
                return _ZoomChips(current: cameraStore.currentZoom.value, onChanged: cameraStore.setZoom);
              }),
            ),
          ),

          // 6. One-shot / continuous segmented toggle.
          Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.only(top: 160, right: 16),
              child: _ScanModeToggle(oneShot: oneShot, onChanged: cameraStore.setScanOneShot),
            ),
          ),

          // 7. Low-light auto-assist torch suggestion.
          if (torchHint)
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 420),
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    cameraStore.setTorch(true);
                    cameraStore.scanTorchHint.value = false;
                  },
                  child: const _PulsingChip(label: 'LOW LIGHT — TAP FOR TORCH'),
                ),
              ),
            ),

          // 8. One-shot done: tap anywhere to re-arm.
          if (oneShotDone)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: cameraStore.resumeScan,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 230),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: const BorderRadius.all(Radius.circular(16)),
                      border: Border.all(color: AppColors.accent.withValues(alpha: 0.5)),
                    ),
                    child: const Text(
                      'TAP TO SCAN AGAIN',
                      style: TextStyle(color: AppColors.accent, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.4),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }
}

/// Where the decode window sits on screen (cover/contain-fitted centered square).
Rect _decodeWindowRectOnScreen(BuildContext context) {
  final size = MediaQuery.of(context).size;
  final ctrl = cameraStore.activeController.value;
  var fw = (ctrl?.width ?? 1920).toDouble();
  var fh = (ctrl?.height ?? 1080).toDouble();
  if (MediaQuery.of(context).orientation == Orientation.portrait && fw > fh) {
    final t = fw;
    fw = fh;
    fh = t;
  }
  final cover = cameraStore.resizeCover.value;
  final sx = size.width / fw, sy = size.height / fh;
  final scale = cover ? math.max(sx, sy) : math.min(sx, sy);
  final side = 0.72 * (fw < fh ? fw : fh) * scale;
  return Rect.fromCenter(center: Offset(size.width / 2, size.height / 2), width: side, height: side);
}

class _ScannerHolePainter extends CustomPainter {
  const _ScannerHolePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withValues(alpha: 0.5);
    final cx = size.width / 2, cy = size.height / 2;
    const half = _kWindowSide / 2;
    final holeTop = cy - half, holeBottom = cy + half;
    final holeLeft = cx - half, holeRight = cx + half;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, math.max(0, holeTop)), paint);
    canvas.drawRect(Rect.fromLTWH(0, holeBottom, size.width, math.max(0, size.height - holeBottom)), paint);
    canvas.drawRect(Rect.fromLTWH(0, math.max(0, holeTop), math.max(0, holeLeft), math.min(size.height, holeBottom) - math.max(0, holeTop)), paint);
    canvas.drawRect(Rect.fromLTWH(holeRight, math.max(0, holeTop), math.max(0, size.width - holeRight), math.min(size.height, holeBottom) - math.max(0, holeTop)), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CodeHighlightPainter extends CustomPainter {
  const _CodeHighlightPainter({required this.points, required this.windowRect});
  final List<double> points;
  final Rect windowRect;

  @override
  void paint(Canvas canvas, Size size) {
    final mapped = <Offset>[];
    for (var i = 0; i + 1 < points.length; i += 2) {
      mapped.add(Offset(windowRect.left + points[i] * windowRect.width, windowRect.top + points[i + 1] * windowRect.height));
    }
    if (mapped.isEmpty) return;
    final stroke = Paint()
      ..color = AppColors.success
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    if (mapped.length == 2) {
      canvas.drawLine(mapped[0], mapped[1], stroke);
    } else {
      var minX = double.infinity, maxX = -double.infinity, minY = double.infinity, maxY = -double.infinity;
      for (final p in mapped) {
        if (p.dx < minX) minX = p.dx;
        if (p.dx > maxX) maxX = p.dx;
        if (p.dy < minY) minY = p.dy;
        if (p.dy > maxY) maxY = p.dy;
      }
      final r = Rect.fromLTRB(minX - 12, minY - 12, maxX + 12, maxY + 12);
      canvas.drawRRect(RRect.fromRectAndRadius(r, 10), stroke);
    }
    final dot = Paint()..color = AppColors.success;
    for (final p in mapped) {
      canvas.drawCircle(p, 4, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _CodeHighlightPainter old) => true;
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({this.lastResult});
  final String? lastResult;

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final fps = cameraStore.scanFps.value;
      final analyze = cameraStore.scanAnalyzeMs.value;
      final hit = cameraStore.scanHitMs.value;
      final frames = cameraStore.scanFrameCount.value;
      final found = lastResult != null;
      final analyzeColor = analyze == 0
          ? AppColors.onSurfaceDim
          : analyze < 20
              ? AppColors.success
              : analyze < 50
                  ? AppColors.accent
                  : AppColors.danger;
      return Container(
        width: 156,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.all(Radius.circular(18)),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: found ? AppColors.success : AppColors.accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  found ? 'CODE FOUND' : 'SCANNING',
                  style: TextStyle(
                    color: found ? AppColors.success : AppColors.onSurface,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(height: 1, color: Colors.white.withValues(alpha: 0.08)),
            const SizedBox(height: 2),
            _StatRow(icon: Icons.bolt, label: 'STREAM', value: '${fps.toInt()} FPS', color: AppColors.accent),
            _StatRow(
              icon: Icons.timer_outlined,
              label: 'ANALYZE',
              value: analyze == 0 ? '—' : '${analyze.toStringAsFixed(1)} ms',
              color: AppColors.accent,
              valueColor: analyzeColor,
            ),
            _StatRow(
              icon: Icons.check_circle_outline,
              label: 'HIT AVG',
              value: hit == 0 ? '—' : '${hit.toStringAsFixed(1)} ms',
              color: AppColors.success,
              valueColor: hit == 0 ? AppColors.onSurfaceDim : AppColors.success,
            ),
            _StatRow(icon: Icons.numbers, label: 'FRAMES', value: '$frames', color: AppColors.onSurfaceMuted),
          ],
        ),
      );
    });
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.valueColor = AppColors.onSurface,
  });
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 24,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 12),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.onSurfaceMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          Text(
            value,
            style: TextStyle(color: valueColor, fontSize: 11, fontWeight: FontWeight.w600, fontFamily: AppText.mono),
          ),
        ],
      ),
    );
  }
}

class _Viewfinder extends StatelessWidget {
  const _Viewfinder({required this.hasResult});
  final bool hasResult;

  @override
  Widget build(BuildContext context) {
    final color = hasResult ? AppColors.success : AppColors.accent;
    return SizedBox(
      width: _kWindowSide,
      height: _kWindowSide,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.10),
                borderRadius: const BorderRadius.all(Radius.circular(_kWindowRadius)),
                border: Border.all(color: color.withValues(alpha: 0.18), width: 2),
              ),
            ),
          ),
          Positioned(top: 0, left: 0, child: _Corner(top: true, left: true, color: color)),
          Positioned(top: 0, right: 0, child: _Corner(top: true, left: false, color: color)),
          Positioned(bottom: 0, left: 0, child: _Corner(top: false, left: true, color: color)),
          Positioned(bottom: 0, right: 0, child: _Corner(top: false, left: false, color: color)),
          if (hasResult)
            const Center(
              child: Icon(Icons.check_circle_outline, color: AppColors.success, size: 60),
            ),
        ],
      ),
    );
  }
}

class _Corner extends StatelessWidget {
  const _Corner({required this.top, required this.left, this.color = AppColors.accent});
  final bool top;
  final bool left;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const len = 45.0;
    const thick = 5.0;
    return SizedBox(
      width: len,
      height: len,
      child: Stack(
        children: [
          Positioned(
            top: top ? 0 : null,
            bottom: top ? null : 0,
            left: left ? 0 : null,
            right: left ? null : 0,
            child: Container(width: len, height: thick, color: color),
          ),
          Positioned(
            top: top ? 0 : null,
            bottom: top ? null : 0,
            left: left ? 0 : null,
            right: left ? null : 0,
            child: Container(width: thick, height: len, color: color),
          ),
        ],
      ),
    );
  }
}

class _QRResultCard extends StatelessWidget {
  const _QRResultCard({required this.result});
  final CodeResult result;

  @override
  Widget build(BuildContext context) {
    final label = [
      result.format.name.toUpperCase(),
      if (result.isGs1) 'GS1',
      if (result.isbn != null) 'ISBN',
    ].join('  ·  ');
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(
        color: AppColors.surfaceStrong,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.35), width: 1.5),
        boxShadow: AppShadow.soft,
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.success.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: const Icon(Icons.qr_code_scanner_rounded, color: AppColors.success, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: AppColors.success, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.4),
                ),
                const SizedBox(height: 4),
                Text(
                  result.text,
                  style: const TextStyle(color: AppColors.onSurface, fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.2),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              try {
                Clipboard.setData(ClipboardData(text: result.text));
                HapticFeedback.selectionClick();
              } catch (_) {}
            },
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.surfaceRaised,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.content_copy_rounded, color: AppColors.onSurfaceMuted, size: 17),
            ),
          ),
        ],
      ),
    );
  }
}

class _PulsingChip extends StatelessWidget {
  const _PulsingChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    // Static (no opacity pulse): avoids continuous overlay repaints in dark
    // scenes while the torch suggestion is shown.
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.surfaceStrong,
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        border: Border.all(color: AppColors.accentBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.flashlight_on_rounded, color: AppColors.accent, size: 15),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(color: AppColors.accent, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.1),
          ),
        ],
      ),
    );
  }
}

class _ZoomChips extends StatelessWidget {
  const _ZoomChips({required this.current, required this.onChanged});
  final double current;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.all(Radius.circular(22)),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final z in const [1.0, 2.0, 3.0])
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                onChanged(z);
              },
              child: Container(
                width: 38,
                height: 38,
                margin: const EdgeInsets.symmetric(vertical: 2),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: (current - z).abs() < 0.35 ? AppColors.accent : Colors.transparent,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${z.toInt()}×',
                  style: TextStyle(
                    color: (current - z).abs() < 0.35 ? AppColors.onAccent : AppColors.onSurfaceMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ScanKindChips extends StatelessWidget {
  const _ScanKindChips({required this.selected, required this.onChanged});
  final CodeScanKind selected;
  final ValueChanged<CodeScanKind> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.all(Radius.circular(22)),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final kind in CodeScanKind.values)
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                onChanged(kind);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: kind == selected ? AppColors.accent : Colors.transparent,
                  borderRadius: const BorderRadius.all(Radius.circular(17)),
                ),
                child: Text(
                  kind.label,
                  style: TextStyle(
                    color: kind == selected ? AppColors.onAccent : AppColors.onSurfaceMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}


String _scanHint(CodeScanKind kind) => switch (kind) {
  CodeScanKind.qr => 'ALIGN A QR CODE WITHIN THE FRAME',
  CodeScanKind.oneD => 'ALIGN A 1D BARCODE WITHIN THE FRAME',
  CodeScanKind.twoD => 'ALIGN A 2D CODE WITHIN THE FRAME',
  CodeScanKind.postal => 'ALIGN A POSTAL CODE WITHIN THE FRAME',
  CodeScanKind.pharma => 'ALIGN A PHARMACODE WITHIN THE FRAME',
  CodeScanKind.all => 'ALIGN A CODE WITHIN THE FRAME',
};

/// Two-state segmented control matching the scanner's format picker.
class _ScanModeToggle extends StatelessWidget {
  const _ScanModeToggle({required this.oneShot, required this.onChanged});
  final bool oneShot;
  final ValueChanged<bool> onChanged;

  Widget _segment(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.transparent,
          borderRadius: const BorderRadius.all(Radius.circular(15)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppColors.onAccent : AppColors.onSurfaceMuted,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.9,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _segment('CONTINUOUS', !oneShot, () => onChanged(false)),
          _segment('ONE-SHOT', oneShot, () => onChanged(true)),
        ],
      ),
    );
  }
}
