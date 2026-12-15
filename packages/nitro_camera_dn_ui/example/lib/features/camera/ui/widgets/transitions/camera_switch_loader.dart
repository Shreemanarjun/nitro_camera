import 'package:dartnative/dartnative.dart';
import '../../theme/app_theme.dart';

/// Shown in place of the preview while the session reopens.
class CameraSwitchLoader extends StatelessWidget {
  const CameraSwitchLoader({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0C1214),
      alignment: Alignment.center,
      child: const CircularProgressIndicator(color: AppColors.accent),
    );
  }
}
