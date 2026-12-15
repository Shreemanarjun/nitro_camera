import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera/nitro_camera.dart';
import 'package:nitro_camera_dn_example/features/camera/ui/widgets/common/signal_builder.dart';

import '../../../state/camera_store.dart';
import '../../theme/app_theme.dart';

const _mono = TextStyle(
  color: AppColors.accent,
  fontSize: 11,
  fontFamily: 'monospace',
  fontWeight: FontWeight.w600,
);

/// Read-back panel: negotiated [ResolvedCameraConfig], live getSessionState(),
/// and the rolling native event log.
class SessionPanel extends StatelessWidget {
  const SessionPanel({super.key});

  static String _describe(ResolvedCameraConfig r) =>
      '${r.videoWidth}×${r.videoHeight} @ ${r.selectedFps}fps'
      ' · ${r.pixelFormat.name}'
      ' · af:${r.autoFocusSystem.value}'
      '${r.videoHdrEnabled ? ' · HDR' : ''}';

  @override
  Widget build(BuildContext context) {
    return SignalBuilder(builder: (context) {
      final resolved = cameraStore.resolvedConfig.value;
      final events = cameraStore.sessionEvents.value;
      final state = cameraStore.sessionState();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const _Header('NEGOTIATED CONFIG'),
          Text(resolved == null ? '—' : _describe(resolved), style: _mono),
          const SizedBox(height: 10),
          const _Header('LIVE SESSION STATE'),
          Text(
            state == null
                ? '—'
                : 'running:${state.running} · ${state.width}×${state.height}'
                    ' @ ${state.fps}fps · ${state.pixelFormat.name}',
            style: _mono,
          ),
          const SizedBox(height: 10),
          const _Header('SESSION EVENTS'),
          if (events.isEmpty)
            const Text('no events yet', style: _mono)
          else
            for (final e in events.reversed.take(6))
              Text(
                '• ${e.type.name}'
                '${e.reason.name != 'none' ? ' (${e.reason.name})' : ''}'
                '${e.message.isNotEmpty ? ': ${e.message}' : ''}',
                style: TextStyle(
                  color: e.isError ? AppColors.danger : Colors.white54,
                  fontSize: 11,
                  fontFamily: 'monospace',
                ),
              ),
        ],
      );
    });
  }
}

class _Header extends StatelessWidget {
  const _Header(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4, top: 4),
      child: Text(
        title,
        style: const TextStyle(color: Colors.white30, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.4),
      ),
    );
  }
}
