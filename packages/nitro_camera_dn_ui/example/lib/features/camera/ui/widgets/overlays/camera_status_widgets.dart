import 'package:dartnative/dartnative.dart';
import '../../theme/app_theme.dart';

/// Permission gate matching the Flutter example's PermissionGuard.
class PermissionGuard extends StatelessWidget {
  const PermissionGuard({super.key, required this.cameraStatus, required this.onGrant});

  /// 0: unknown, 1: granted, 2: denied.
  final int cameraStatus;
  final VoidCallback onGrant;

  @override
  Widget build(BuildContext context) {
    if (cameraStatus == 1) return const SizedBox();
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.camera_rounded, color: AppColors.accent, size: 80),
          const SizedBox(height: 30),
          const Text(
            'Nitro Camera Ready',
            style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w600, letterSpacing: 2),
          ),
          const SizedBox(height: 10),
          const Text(
            'Access required for high-performance preview',
            style: TextStyle(color: Colors.white54, fontSize: 13, fontWeight: FontWeight.w400),
          ),
          const SizedBox(height: 40),
          GestureDetector(
            onTap: onGrant,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
              decoration: const BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.all(Radius.circular(20)),
              ),
              child: const Text(
                'GRANT CAMERA PERMISSION',
                style: TextStyle(color: Colors.black, fontWeight: FontWeight.w600, fontSize: 13, letterSpacing: 1.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dark-glass error card (same as the Flutter example).
class ErrorCard extends StatelessWidget {
  const ErrorCard({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.1),
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppColors.danger, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.danger, fontSize: 13, fontWeight: FontWeight.w600),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Transient top error toast wired to [cameraStore.errorMessage].
class CameraErrorToast extends StatelessWidget {
  const CameraErrorToast({super.key, required this.message, required this.onDismiss});
  final String? message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    if (message == null) return const SizedBox();
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 110, 16, 0),
        child: GestureDetector(
          onTap: onDismiss,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surfaceStrong,
              borderRadius: const BorderRadius.all(Radius.circular(12)),
              border: Border.all(color: AppColors.danger),
            ),
            child: Text(message!, style: const TextStyle(color: Colors.white, fontSize: 12)),
          ),
        ),
      ),
    );
  }
}
