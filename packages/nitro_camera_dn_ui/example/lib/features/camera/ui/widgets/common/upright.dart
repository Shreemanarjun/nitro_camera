import 'package:dartnative/dartnative.dart';

/// Keeps a control upright; the DartNative UI is portrait-locked so this is a
/// pass-through.
class Upright extends StatelessWidget {
  const Upright({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}
