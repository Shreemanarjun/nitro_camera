import 'package:dartnative/dartnative.dart';
import '../../theme/app_theme.dart';

class CameraSwitchLoader extends StatelessWidget {
  const CameraSwitchLoader({super.key});
  @override
  Widget build(BuildContext context) => const Center(child: CircularProgressIndicator(color: AppColors.accent));
}
