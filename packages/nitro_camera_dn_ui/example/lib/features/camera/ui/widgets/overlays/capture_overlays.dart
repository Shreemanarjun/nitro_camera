import 'dart:async';
import 'dart:io';

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import '../../theme/app_theme.dart';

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
    _timer = Timer(const Duration(milliseconds: 140), () { if (mounted) setState(() => _show = false); });
  }
  @override
  void dispose() { _timer?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) => _show ? Positioned.fill(child: ColoredBox(color: Color(0x66FFFFFF))) : const SizedBox();
}

class ThumbnailBadge extends StatelessWidget {
  const ThumbnailBadge({super.key, required this.path, required this.onTap});
  final String path;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 16,
      bottom: 200,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.border, width: 2)),
          child: ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(27)),
            child: Image.file(File(path), width: 54, height: 54, fit: BoxFit.cover),
          ),
        ),
      ),
    );
  }
}
