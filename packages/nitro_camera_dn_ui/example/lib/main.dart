import 'package:dartnative/dartnative.dart';
import 'package:nitro_camera_dn_ui/nitro_camera_dn_ui.dart';

import 'dartnative_plugin_registrant.dart';

void main() {
  DartNativePluginRegistrant.registerAll();
  runApp(const CameraScreen());
}

/// nitro_camera under DartNative: permission → back camera → live preview →
/// photo capture, on the same pure-Dart core the Flutter app uses.
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  String _status = 'Starting…';

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final permission = await CameraController.requestCameraPermission();
      if (permission != PermissionStatus.granted) {
        setState(() => _status = 'Camera permission: ${permission.name}');
        return;
      }
      final devices = await CameraController.getAvailableCameraDevices();
      final device = devices.backCamera() ?? devices.first;
      final controller = CameraController(device: device);
      await controller.initialize(width: 1280, height: 720, fps: 30);
      setState(() {
        _controller = controller;
        _status = 'Preview: ${device.name} · session ${controller.textureId}';
      });
    } catch (e) {
      setState(() => _status = 'Error: $e');
    }
  }

  Future<void> _takePhoto() async {
    final c = _controller;
    if (c == null) return;
    try {
      final photo = await c.takePhoto();
      setState(() => _status = 'Photo ${photo.width}×${photo.height} · ${photo.fileSize} B');
    } catch (e) {
      setState(() => _status = 'Photo failed: $e');
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return Scaffold(
      appBar: AppBar(title: const Text('nitro_camera · DartNative')),
      body: Column(
        children: [
          Expanded(child: c == null ? const SizedBox() : CameraPreview(controller: c)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(_status),
                const SizedBox(height: 12),
                FilledButton(onPressed: c == null ? null : _takePhoto, child: const Text('Take photo')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
