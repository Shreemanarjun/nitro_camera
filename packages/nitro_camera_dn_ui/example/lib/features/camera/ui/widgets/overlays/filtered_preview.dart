import 'package:dartnative/dartnative.dart';

/// Pass-through on Android (filters run in the native GL renderer). On iOS the
/// DartNative preview is a native layer, so the platform filter path is used
/// there as well.
class FilteredPreview extends StatelessWidget {
  const FilteredPreview({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}
