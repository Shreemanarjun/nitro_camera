import 'dart:async';
import 'dart:io';

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:nitro_camera_dn_ui/nitro_camera_dn_ui.dart';
import 'package:signals_core/signals_core.dart';

import '../processors/frame_processor.dart';

enum CameraStatus { closed, opening, closing, running, error }

/// Reactive state for the DartNative camera example — ported from the Flutter
/// example's CameraStore onto pure-Dart `signals_core` + the nitro_camera core.
class CameraStore {
  final devices = signal<List<CameraDeviceInfo>>([]);
  final currentDevice = signal<CameraDeviceInfo?>(null);
  final loading = signal(true);
  final errorMessage = signal<String?>(null);
  final status = signal(CameraStatus.closed);
  final cameraPermission = signal(0); // 0 unknown, 1 granted, 2 denied
  final activeController = signal<CameraController?>(null);

  final isRecording = signal(false);
  final recordingDuration = signal(0);
  final isCapturing = signal(false);
  final lastCapturedPath = signal<String?>(null);
  final isLastCapturedVideo = signal(false);
  final capturedMedia = signal<List<({String path, bool isVideo})>>([]);
  final lastThumbnailPath = signal<String?>(null);
  final shutterFlash = signal(0);

  final flashMode = signal(FlashMode.off);
  final currentZoom = signal(1.0);
  final hdrEnabled = signal(false);
  final lowLightBoost = signal(false);
  final torch = signal(false);
  final rawPhoto = signal(false);
  final manualPanelOpen = signal(false);
  final frameProcessor = signal<FrameProcessor?>(null);
  final showFpsGraph = signal(false);
  final showFilters = signal(false);
  final currentFilterName = signal('NORMAL');
  final quickSettingsOpen = signal(false);
  final controlMode = signal('FILTERS');
  final selectedAspectRatio = signal<double?>(null);
  final focusIndicatorTrigger = signal<Offset?>(null);
  final mode = signal('PHOTO');
  final galleryOpen = signal(false);
  final viewerIndex = signal<int?>(null);
  final width = signal(1920);
  final height = signal(1080);
  final fps = signal(60);

  StreamSubscription<CameraFrame>? _processorSub;
  Timer? _recordingTimer;
  bool _opening = false;
  bool _disposed = false;

  static const filters = <String, String>{
    'NORMAL': '',
    'INVERT': 'void main() { vec4 c = inputColor; fragColor = vec4(1.0 - c.rgb, c.a); }',
    'GRAYSCALE': 'void main() { vec4 c = inputColor; float luma = dot(c.rgb, vec3(0.299, 0.587, 0.114)); fragColor = vec4(vec3(luma), c.a); }',
    'SEPIA': 'void main() { vec4 c = inputColor; vec3 r = vec3(dot(c.rgb, vec3(0.393, 0.769, 0.189)), dot(c.rgb, vec3(0.349, 0.686, 0.168)), dot(c.rgb, vec3(0.272, 0.534, 0.131))); fragColor = vec4(r, c.a); }',
    'VIGNETTE': 'void main() { vec4 c = inputColor; float d = distance(uv, vec2(0.5)); float v = smoothstep(0.8, 0.3, d); fragColor = vec4(c.rgb * v, c.a); }',
  };

  Future<void> init() async {
    if (_opening) return;
    loading.value = true;
    errorMessage.value = null;
    try {
      final permission = await CameraController.requestCameraPermission();
      cameraPermission.value = permission == PermissionStatus.granted ? 1 : 2;
      if (permission != PermissionStatus.granted) {
        loading.value = false;
        return;
      }
      final list = await CameraController.getAvailableCameraDevices();
      devices.value = list;
      if (list.isEmpty) {
        errorMessage.value = 'No camera found';
        loading.value = false;
        return;
      }
      final current = currentDevice.value;
      final keep = current == null ? null : list.where((d) => d.id == current.id).firstOrNull;
      final target = keep ?? list.where((d) => d.position == CameraPosition.back).firstOrNull ?? list.first;
      await _open(target);
    } catch (e) {
      errorMessage.value = '$e';
      loading.value = false;
      status.value = CameraStatus.error;
    }
  }

  Future<void> grantPermission() async {
    final result = await CameraController.requestCameraPermission();
    cameraPermission.value = result == PermissionStatus.granted ? 1 : 2;
    if (cameraPermission.value == 1) await init();
  }

  Future<void> _open(CameraDeviceInfo device) async {
    if (_opening) return;
    _opening = true;
    status.value = CameraStatus.opening;
    loading.value = true;
    final old = activeController.value;
    activeController.value = null;
    old?.dispose();
    _processorSub?.cancel();
    _processorSub = null;
    try {
      final controller = CameraController(device: device);
      try {
        await controller.initialize(width: width.value, height: height.value, fps: fps.value);
      } catch (_) {
        await controller.initialize(width: 1280, height: 720, fps: 30);
      }
      if (_disposed) {
        await controller.dispose();
        return;
      }
      currentDevice.value = device;
      activeController.value = controller;
      currentZoom.value = 1.0;
      hdrEnabled.value = false;
      lowLightBoost.value = false;
      torch.value = false;
      rawPhoto.value = false;
      filterValue(controller, currentFilterName.value);
      _attachProcessor();
      status.value = CameraStatus.running;
    } catch (e) {
      errorMessage.value = '$e';
      status.value = CameraStatus.error;
    } finally {
      _opening = false;
      loading.value = false;
    }
  }

  Future<void> selectDevice(CameraDeviceInfo d) async {
    if (currentDevice.value?.id == d.id && activeController.value != null) return;
    await _open(d);
  }

  void toggleCamera() {
    final list = devices.value;
    if (list.length < 2) return;
    final cur = currentDevice.value;
    final index = cur == null ? 0 : list.indexWhere((d) => d.id == cur.id);
    final next = list[(index + 1) % list.length];
    selectDevice(next);
  }

  void selectLens(CameraPosition position) {
    final list = devices.value.where((d) => d.position == position).toList();
    if (list.isEmpty) return;
    final cur = currentDevice.value;
    if (cur != null && cur.position == position) return;
    selectDevice(list.first);
  }

  void toggleLens() => selectLens(currentDevice.value?.position == CameraPosition.front ? CameraPosition.back : CameraPosition.front);

  Future<void> setMode(String m) async {
    mode.value = m;
    if (isRecording.value && m != 'VIDEO') await toggleRecording();
  }

  void setFlash(FlashMode m) {
    activeController.value?.setFlash(m);
    flashMode.value = m;
  }

  void setZoom(double z) {
    final c = activeController.value;
    if (c == null) return;
    final clamped = z.clamp(c.device.minZoom, c.device.maxZoom).toDouble();
    c.setZoom(clamped);
    currentZoom.value = clamped;
  }

  void setFocusPoint(double x, double y) {
    activeController.value?.focus(x, y);
  }

  void setHdr(bool enabled) {
    try {
      activeController.value?.setHdr(enabled: enabled);
      hdrEnabled.value = enabled;
    } catch (e) {
      errorMessage.value = '$e';
    }
  }

  void setLowLightBoost(bool enabled) {
    try {
      activeController.value?.setLowLightBoost(enabled: enabled);
      lowLightBoost.value = enabled;
    } catch (e) {
      errorMessage.value = '$e';
    }
  }

  void setBalanced() {
    hdrEnabled.value = false;
    lowLightBoost.value = false;
    try {
      activeController.value?.setHdr(enabled: false);
      activeController.value?.setLowLightBoost(enabled: false);
    } catch (_) {}
  }

  void setTorch(bool enabled) {
    try {
      activeController.value?.setTorch(enabled: enabled);
      torch.value = enabled;
    } catch (e) {
      errorMessage.value = '$e';
    }
  }

  void setFilter(String name) {
    currentFilterName.value = name;
    final c = activeController.value;
    if (c != null) filterValue(c, name);
  }

  void filterValue(CameraController c, String name) {
    try {
      c.setFilterShader(filters[name] ?? '');
    } catch (_) {}
  }

  void setFrameProcessor(FrameProcessor? processor) {
    if (identical(frameProcessor.value, processor)) return;
    _processorSub?.cancel();
    _processorSub = null;
    frameProcessor.value?.onDetach();
    frameProcessor.value = processor;
    _attachProcessor();
    activeController.value?.setFrameProcessing(enabled: processor != null || mode.value == 'SCANNER');
  }

  void _attachProcessor() {
    final p = frameProcessor.value;
    final c = activeController.value;
    if (p == null || c == null) return;
    p.onAttach(c);
    _processorSub = c.frameStream.listen(p.processFrame);
  }

  void setResolution(int w, int h, int f) {
    if (width.value == w && height.value == h && fps.value == f) return;
    width.value = w;
    height.value = h;
    fps.value = f;
    final device = currentDevice.value;
    if (device != null) _open(device);
  }

  Future<void> takePhoto() async {
    final c = activeController.value;
    if (c == null || isCapturing.value) return;
    isCapturing.value = true;
    shutterFlash.value++;
    try {
      final photo = await c.takePhoto();
      lastCapturedPath.value = photo.path;
      isLastCapturedVideo.value = false;
      lastThumbnailPath.value = photo.path;
      capturedMedia.value = [ ...capturedMedia.value, (path: photo.path, isVideo: false) ];
    } catch (e) {
      errorMessage.value = 'Photo failed: $e';
    } finally {
      isCapturing.value = false;
    }
  }

  Future<void> toggleRecording() async {
    final c = activeController.value;
    if (c == null) return;
    if (!isRecording.value) {
      shutterFlash.value++;
      final path = '${Directory.systemTemp.path}/nitro_camera_${DateTime.now().millisecondsSinceEpoch}.mp4';
      try {
        await c.startRecording(path, codec: VideoCodec.h264);
        lastCapturedPath.value = path;
        isRecording.value = true;
        recordingDuration.value = 0;
        _recordingTimer?.cancel();
        _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (isRecording.value) recordingDuration.value++;
        });
      } catch (e) {
        errorMessage.value = 'Record failed: $e';
      }
    } else {
      _recordingTimer?.cancel();
      _recordingTimer = null;
      try {
        final result = await c.stopRecording();
        final path = result.path.isEmpty ? lastCapturedPath.value : result.path;
        if (path != null) {
          lastCapturedPath.value = path;
          isLastCapturedVideo.value = true;
          lastThumbnailPath.value = path;
          capturedMedia.value = [ ...capturedMedia.value, (path: path, isVideo: true) ];
        }
      } catch (e) {
        errorMessage.value = 'Stop failed: $e';
      } finally {
        isRecording.value = false;
        recordingDuration.value = 0;
      }
    }
  }

  Future<void> capture() async {
    if (mode.value == 'VIDEO') {
      await toggleRecording();
    } else {
      await takePhoto();
    }
  }

  void dispose() {
    _disposed = true;
    _recordingTimer?.cancel();
    _processorSub?.cancel();
    frameProcessor.value?.onDetach();
    activeController.value?.dispose();
  }
}

final cameraStore = CameraStore();
