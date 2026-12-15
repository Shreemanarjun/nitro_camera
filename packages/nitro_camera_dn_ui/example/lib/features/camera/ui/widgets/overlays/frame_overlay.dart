import 'package:dartnative/dartnative.dart';
import '../../theme/app_theme.dart';

/// Scanner frame overlay shown in SCANNER mode.
class FrameOverlay extends StatelessWidget {
  const FrameOverlay({super.key, this.isProcessing = false});
  final bool isProcessing;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 250,
        height: 250,
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.all(Radius.circular(18)),
          border: Border.all(color: AppColors.accent, width: 2),
        ),
      ),
    );
  }
}
