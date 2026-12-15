import 'package:dartnative/dartnative.dart';
import '../../theme/app_theme.dart';

/// Small glass pill used by the camera HUD.
class PillButton extends StatelessWidget {
  const PillButton({super.key, required this.label, this.icon, this.selected = false, this.onTap, this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8)});

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.onAccent : AppColors.onSurfaceMuted;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : AppColors.surface,
          borderRadius: const BorderRadius.all(Radius.circular(18)),
          border: Border.all(color: selected ? AppColors.accentBorder : AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon!, size: 15, color: fg), const SizedBox(width: 6)],
            Text(label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
          ],
        ),
      ),
    );
  }
}
