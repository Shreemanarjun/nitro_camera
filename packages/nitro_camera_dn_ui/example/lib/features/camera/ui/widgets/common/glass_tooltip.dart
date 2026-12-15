import 'package:dartnative/dartnative.dart';

/// Semantics/tooltip wrapper — DartNative's Tooltip adds the platform hint.
class GlassTooltip extends StatelessWidget {
  const GlassTooltip({super.key, required this.message, required this.child, this.preferBelow = false});
  final String message;
  final Widget child;
  final bool preferBelow;
  @override
  Widget build(BuildContext context) => Tooltip(message: message, child: child);
}
