import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:dartnative_path_provider/dartnative_path_provider.dart';
import 'package:nitro_camera/native.dart' show NitroCamera;
import 'package:nitro_camera/nitro_camera.dart';
import 'package:signals_core/signals_core.dart';

import '../../gallery/services/media_services.dart';
import '../processors/frame_processor.dart';
import '../processors/zxing_cpp_scan.dart';

enum CameraStatus { closed, opening, closing, running, error }

/// Reactive state for the DartNative camera example — ported from the Flutter
/// example's CameraStore onto pure-Dart `signals_core` + the nitro_camera core.
class CameraStore {
  CameraStore() {
    // Auto-dismiss transient errors after a few seconds.
    effect(() {
      final msg = errorMessage.value;
      if (msg != null) {
        Future.delayed(const Duration(seconds: 4), () {
          if (!_disposed && errorMessage.value == msg) errorMessage.value = null;
        });
      }
    });
  }

  // ── Devices & session ──────────────────────────────────────────────────────
  final devices = signal<List<CameraDeviceInfo>>([]);
  final currentDevice = signal<CameraDeviceInfo?>(null);
  final loading = signal(true);
  final errorMessage = signal<String?>(null);
  final status = signal(CameraStatus.closed);
  final cameraPermission = signal(0); // 0 unknown, 1 granted, 2 denied
  final activeController = signal<CameraController?>(null);
  final resolvedConfig = signal<ResolvedCameraConfig?>(null);
  final sessionEvents = signal<List<CameraSessionEvent>>([]);
  final lastEvent = signal<CameraSessionEvent?>(null);

  // ── Capture ────────────────────────────────────────────────────────────────
  final isRecording = signal(false);
  final recordingDuration = signal(0);
  final isCapturing = signal(false);
  final lastCapturedPath = signal<String?>(null);
  final isLastCapturedVideo = signal(false);
  final capturedMedia = signal<List<({String path, bool isVideo})>>([]);
  final lastThumbnailPath = signal<String?>(null);
  final shutterFlash = signal(0);
  final photoTrigger = signal(0);
  final photoQuality = signal(QualityPrioritization.balanced);
  final videoCodec = signal(VideoCodec.h264);
  final geotagEnabled = signal(false);
  final micEnabled = signal(true);
  final slowMoEnabled = signal(false);
  final slowMoFps = signal(240);

  // ── Live settings ──────────────────────────────────────────────────────────
  final flashMode = signal(FlashMode.off);
  final currentZoom = signal(1.0);
  final exposure = signal(0.0);
  final focusDistance = signal(-1.0);
  final manualIso = signal(-1.0);
  final manualShutterNs = signal(-1.0);
  final whiteBalanceKelvin = signal(0);
  final hdrEnabled = signal(false);
  final lowLightBoost = signal(false);
  final torch = signal(false);
  final torchLevel = signal(1.0);
  final autoFocusMode = signal(AutoFocusMode.continuous);
  final exposureLocked = signal(false);
  final focusLocked = signal(false);
  final whiteBalanceLocked = signal(false);
  final videoStabilization = signal(0);
  final manualPanelOpen = signal(false);
  final rawPhoto = signal(false);

  // ── Format / stream config ─────────────────────────────────────────────────
  final width = signal(1920);
  final height = signal(1080);
  final fps = signal(60);
  final pixelFormat = signal(1); // 1 = BGRA
  final samplingRate = signal(1);
  final isProcessingFrames = signal(false);
  final resizeCover = signal(true);

  // ── UI ─────────────────────────────────────────────────────────────────────
  final mode = signal('PHOTO'); // PHOTO | VIDEO | SCANNER
  final currentFilterName = signal('NORMAL');
  final focusIndicatorTrigger = signal<Offset?>(null);
  final selectedAspectRatio = signal<double?>(null);
  final showFilters = signal(false);
  final quickSettingsOpen = signal(false);
  final showFpsGraph = signal(false);
  final galleryOpen = signal(false);
  final viewerIndex = signal<int?>(null);
  final settingsOpen = signal(false);
  final settingsTab = signal('PRO'); // PRO | CONFIG

  // ── Frame processor (demo LUMA) ─────────────────────────────────────────────
  final frameProcessor = signal<FrameProcessor?>(null);
  final processorFps = signal(0.0);
  final processorAvgMs = signal(0.0);
  StreamSubscription<CameraFrame>? _processorSub;
  int _procStatFrames = 0;
  double _procStatMs = 0;
  int _procStatWindowStart = 0;

  // ── Scanner ────────────────────────────────────────────────────────────────
  final scanKind = signal<CodeScanKind>(CodeScanKind.all);
  final scanOneShot = signal(false);
  final lastScanResult = signal<CodeResult?>(null);
  final scanHighlightPoints = signal<List<double>?>(null);
  final scanHighlightAt = signal<DateTime?>(null);
  final scanFps = signal(0.0);
  final scanAnalyzeMs = signal(0.0);
  final scanHitMs = signal(0.0);
  final scanFrameCount = signal(0);
  final scanOneShotDone = signal(false);
  final scanTorchHint = signal(false);
  CodeScanner? _scanner;
  StreamSubscription<CodeResult>? _scanResultSub;
  StreamSubscription<CodeResult>? _scanDetectionSub;
  StreamSubscription<FrameProcessStats>? _scanStatsSub;
  CameraController? _scannerController;
  CodeScanKind? _scannerKind;
  bool? _scannerOneShot;
  int _scannerEpoch = 0;
  Timer? _scanResultTimer;
  Timer? _scanHighlightTimer;
  DateTime _scanLastHighlightAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _scanLastAutoZoom = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _assistTimer;
  bool _assistSampling = false;
  // Throttled scanner stats (published ~1 Hz to keep the HUD cheap).
  int _scanWindowFrames = 0;
  int _scanTotalFrames = 0;
  double _scanAnalyzeSmooth = 0;
  double _scanHitSmooth = 0;
  DateTime? _scanFpsStart;
  DateTime _scanStatsPublishAt = DateTime.fromMillisecondsSinceEpoch(0);

  // ── Internal ───────────────────────────────────────────────────────────────
  StreamSubscription<CameraSessionEvent>? _eventSub;
  Timer? _recordingTimer;
  bool _opening = false;
  bool _reopenPending = false;
  bool _disposed = false;
  bool _recordingBusy = false;
  bool _slowMoActive = false;
  Future<void>? _initInFlight;
  bool _galleryHydrated = false;

  static const filters = <String, String>{
    'NORMAL': '',
    'INVERT': 'void main() { vec4 c = inputColor; fragColor = vec4(1.0 - c.rgb, c.a); }',
    'GRAYSCALE': 'void main() { vec4 c = inputColor; float luma = dot(c.rgb, vec3(0.299, 0.587, 0.114)); fragColor = vec4(vec3(luma), c.a); }',
    'SEPIA': 'void main() { vec4 c = inputColor; vec3 r = vec3(dot(c.rgb, vec3(0.393, 0.769, 0.189)), dot(c.rgb, vec3(0.349, 0.686, 0.168)), dot(c.rgb, vec3(0.272, 0.534, 0.131))); fragColor = vec4(r, c.a); }',
    'VIGNETTE': 'void main() { vec4 c = inputColor; float d = distance(uv, vec2(0.5)); float v = smoothstep(0.8, 0.3, d); fragColor = vec4(c.rgb * v, c.a); }',
    'CYBERPUNK': 'void main() { vec4 c = inputColor; float luma = dot(c.rgb, vec3(0.299, 0.587, 0.114)); vec3 pink = vec3(1.0, 0.0, 1.0); vec3 blue = vec3(0.0, 1.0, 1.0); fragColor = vec4(mix(blue, pink, luma), c.a); }',
  };

  /// Demo geotag (San Francisco). A real app would read GPS via a plugin.
  static const _demoLocation = (latitude: 37.7749, longitude: -122.4194, altitude: 12.0);

  // ── Derived (computed) ──────────────────────────────────────────────────────
  late final isRunning = computed(() => status.value == CameraStatus.running);
  late final isSwitching = computed(() => status.value == CameraStatus.opening || status.value == CameraStatus.closing);
  late final supports4K = computed(() => currentDevice.value?.formats.any((f) => f.videoWidth >= 3840) ?? false);
  late final resolutionLabel = computed(() {
    final rc = resolvedConfig.value;
    final w = rc != null ? math.max(rc.videoWidth, rc.videoHeight) : width.value;
    if (w >= 3840) return '4K';
    if (w >= 1920) return '1080P';
    return '720P';
  });
  late final canCapture = computed(() => activeController.value != null && !isCapturing.value);
  late final currentFormat = computed(() {
    final d = currentDevice.value;
    if (d == null) return null;
    return FormatResolver.resolve(d, [
      ResolutionConstraint(TargetResolution.closestTo(width.value, height.value)),
      FpsConstraint(fps.value.toDouble()),
    ]);
  });

  // ── Init & permissions ──────────────────────────────────────────────────────
  Future<void> init() {
    final pending = _initInFlight;
    if (pending != null) return pending;
    if (devices.value.isNotEmpty) return Future.value();
    final run = _initImpl();
    _initInFlight = run.whenComplete(() {
      if (devices.value.isEmpty) _initInFlight = null;
    });
    return _initInFlight!;
  }

  Future<void> _initImpl() async {
    await Future<void>.value();
    unawaited(hydrateGallery());
    try {
      loading.value = true;
      final perm = NitroCamera.instance.getCameraPermissionStatus();
      cameraPermission.value = perm;
      if (perm == 1) {
        final loaded = await CameraController.getAvailableCameraDevices();
        devices.value = List.from(loaded);
        final backCam = loaded.where((d) => d.isBackCamera).firstOrNull ?? loaded.firstOrNull;
        if (backCam != null && currentDevice.value == null) {
          await _open(backCam);
        } else {
          loading.value = false;
        }
      } else {
        loading.value = false;
      }
    } catch (e) {
      loading.value = false;
      errorMessage.value = '$e';
    }
  }

  Future<void> grantPermission() async {
    final s = await CameraController.requestCameraPermission();
    await CameraController.requestMicrophonePermission();
    cameraPermission.value = s == PermissionStatus.granted ? 1 : 2;
    if (cameraPermission.value == 1) await init();
  }

  // ── Session lifecycle ───────────────────────────────────────────────────────
  void _detachSession() {
    _eventSub?.cancel();
    _eventSub = null;
    _processorSub?.cancel();
    _processorSub = null;
    _stopScanner();
    _scanResultTimer?.cancel();
    _scanResultTimer = null;
  }

  Future<void> _open(CameraDeviceInfo device) async {
    if (_opening) {
      _reopenPending = true;
      return;
    }
    _opening = true;
    status.value = CameraStatus.opening;
    final old = activeController.value;
    _detachSession();
    if (old != null) {
      try {
        await old.closeSession();
      } catch (_) {}
    }
    CameraController? controller;
    try {
      controller = CameraController(device: device, audio: micEnabled.value);
      try {
        await controller.initialize(width: width.value, height: height.value, fps: fps.value);
      } catch (_) {
        await controller.initialize(width: 1280, height: 720, fps: 30);
      }
      if (_disposed) {
        await controller.dispose();
        if (old != null) await old.dispose();
        return;
      }
      currentDevice.value = device;
      activeController.value = controller;
      if (old != null) unawaited(old.dispose());
      _eventSub = controller.events.listen(_onSessionEvent);
      resolvedConfig.value = controller.resolvedConfig;
      await reapplyCurrentSettings();
      _attachProcessor();
      _syncFrameDelivery();
      _syncScanner();
      status.value = CameraStatus.running;
    } catch (e) {
      activeController.value = null;
      if (old != null) {
        try {
          await old.dispose();
        } catch (_) {}
      }
      errorMessage.value = '$e';
      status.value = CameraStatus.error;
    } finally {
      _opening = false;
      loading.value = false;
      if (_reopenPending && !_disposed) {
        _reopenPending = false;
        final d = currentDevice.value;
        if (d != null) unawaited(_open(d));
      }
    }
  }

  Future<void> _reopen() async {
    final d = currentDevice.value;
    if (d == null) return;
    if (_opening) {
      _reopenPending = true;
      return;
    }
    await _open(d);
  }

  /// Re-applies every live setting to a freshly-opened session.
  Future<void> reapplyCurrentSettings() async {
    final ctrl = activeController.value;
    if (ctrl == null || !ctrl.isInitialized) return;
    try {
      final base = ctrl.configuration ?? const CameraConfiguration();
      await ctrl.configure(
        base.copyWith(
          zoom: currentZoom.value,
          exposure: exposure.value,
          flash: flashMode.value,
          torch: torch.value,
          whiteBalanceKelvin: whiteBalanceKelvin.value,
          videoHdr: hdrEnabled.value,
          lowLightBoost: lowLightBoost.value,
          videoStabilization: VideoStabilizationMode.values[videoStabilization.value],
          autoFocus: autoFocusMode.value,
          enableFrameProcessing: _frameDeliveryNeeded,
          pixelFormat: PixelFormat.fromNative(pixelFormat.value),
          samplingRate: samplingRate.value,
          filterShader: filters[currentFilterName.value] ?? '',
        ),
      );
      try {
        ctrl.setTargetOrientation(targetOrientation.value);
      } catch (_) {}
      if (focusDistance.value >= 0) {
        try {
          ctrl.setFocusDistance(focusDistance.value);
        } catch (_) {}
      }
      if (manualIso.value > 0 && manualShutterNs.value > 0) {
        try {
          ctrl.setManualExposure(
            iso: manualIso.value,
            exposureDuration: Duration(microseconds: (manualShutterNs.value / 1000).round()),
          );
        } catch (_) {}
      }
      if (exposureLocked.value) {
        try {
          ctrl.lockExposure(locked: true);
        } catch (_) {}
      }
      if (focusLocked.value) {
        try {
          ctrl.lockFocus(locked: true);
        } catch (_) {}
      }
      if (whiteBalanceLocked.value) {
        try {
          ctrl.lockWhiteBalance(locked: true);
        } catch (_) {}
      }
      if (torchLevel.value != 1.0 && torch.value) {
        try {
          ctrl.setTorchLevel(torchLevel.value);
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('reapplyCurrentSettings: $e');
    }
    resolvedConfig.value = ctrl.resolvedConfig;
  }

  void _onSessionEvent(CameraSessionEvent e) {
    lastEvent.value = e;
    final log = [...sessionEvents.value, e];
    sessionEvents.value = log.length > 20 ? log.sublist(log.length - 20) : log;
    if (e.isError) errorMessage.value = e.message;
    switch (e.type) {
      case CameraEventType.photoCaptureShutter:
        shutterFlash.value++;
        break;
      case CameraEventType.photoThumbnail:
        if (e.message.isNotEmpty) lastThumbnailPath.value = e.message;
        break;
      case CameraEventType.stopped:
        final p = e.message;
        if (isRecording.value && p.isNotEmpty && File(p).existsSync()) {
          _onRecordingFinished(p);
        }
        break;
      default:
        break;
    }
  }

  SessionState? sessionState() {
    final c = activeController.value;
    if (c == null || !c.isInitialized) return null;
    try {
      return c.getSessionState();
    } catch (_) {
      return null;
    }
  }

  // ── Devices ─────────────────────────────────────────────────────────────────
  Future<void> selectDevice(CameraDeviceInfo d) async {
    if (currentDevice.value?.id == d.id && activeController.value != null) return;
    currentDevice.value = d;
    currentZoom.value = d.neutralZoom;
    _processorSub?.cancel();
    _processorSub = null;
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
    final baseline = list.firstWhere((d) => d.lensType == CameraLensType.wideAngle, orElse: () => list.first);
    selectDevice(baseline);
  }

  void toggleLens() => selectLens(currentDevice.value?.position == CameraPosition.front ? CameraPosition.back : CameraPosition.front);

  // ── Mode / stream ───────────────────────────────────────────────────────────
  Future<void> setMode(String m) async {
    if (mode.value == m) return;
    if (m != 'VIDEO' && videoStabilization.value != 0) {
      setVideoStabilization(0);
    }
    mode.value = m;
    final scanning = m == 'SCANNER';
    isProcessingFrames.value = scanning;
    setPixelFormat(scanning ? 0 : 1);
    _syncFrameDelivery();
    _syncScanner();
  }

  void toggleProcessing(bool val) {
    isProcessingFrames.value = val;
    _syncFrameDelivery();
    _syncScanner();
  }

  void setResolution(int w, int h) {
    if ((width.value - w).abs() < 10 && (height.value - h).abs() < 10) return;
    width.value = w;
    height.value = h;
    unawaited(_reopen());
  }

  void setFps(int f) {
    if (fps.value == f) return;
    fps.value = f;
    unawaited(_reopen());
  }

  void setPixelFormat(int format) {
    pixelFormat.value = format;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.setPixelFormat(PixelFormat.fromNative(format));
      } catch (e) {
        errorMessage.value = '$e';
      }
    }
  }

  void setSamplingRate(int rate) {
    samplingRate.value = rate;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.setSamplingRate(rate);
      } catch (e) {
        errorMessage.value = '$e';
      }
    }
  }

  void setVideoStabilization(int m) {
    videoStabilization.value = m;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.setVideoStabilization(VideoStabilizationMode.values[m]);
      } catch (e) {
        errorMessage.value = '$e';
      }
    }
  }

  // ── Live controls ───────────────────────────────────────────────────────────
  void setFlash(FlashMode m) {
    flashMode.value = m;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.setFlash(m);
      } catch (e) {
        errorMessage.value = '$e';
      }
    }
  }

  void setZoom(double z) {
    final dev = currentDevice.value;
    final c = activeController.value;
    if (dev == null || c == null || !c.isInitialized) return;
    final clamped = z.clamp(dev.minZoom, dev.maxZoom).toDouble();
    currentZoom.value = clamped;
    try {
      c.setZoom(clamped);
    } catch (_) {}
  }

  void setExposure(double v) {
    exposure.value = v;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.setExposure(v);
      } catch (e) {
        errorMessage.value = '$e';
      }
    }
  }

  /// Manual focus: -1 restores auto-focus, else 0.0 (far) .. 1.0 (near).
  void setFocusDistance(double v) {
    focusDistance.value = v;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.setFocusDistance(v);
      } catch (_) {}
    }
  }

  void setManualIso(double iso) {
    manualIso.value = iso;
    if (manualShutterNs.value <= 0) manualShutterNs.value = 16666667; // 1/60s
    _applyManualExposure();
  }

  void setManualShutter(double ns) {
    manualShutterNs.value = ns;
    if (manualIso.value <= 0) manualIso.value = 400;
    _applyManualExposure();
  }

  void setAutoExposure() {
    manualIso.value = -1;
    manualShutterNs.value = -1;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.setAutoExposure();
      } catch (_) {}
    }
  }

  void _applyManualExposure() {
    final iso = manualIso.value, ns = manualShutterNs.value;
    final c = activeController.value;
    if (iso > 0 && ns > 0 && c != null && c.isInitialized) {
      try {
        c.setManualExposure(iso: iso, exposureDuration: Duration(microseconds: (ns / 1000).round()));
      } catch (e) {
        errorMessage.value = '$e';
      }
    }
  }

  void setWhiteBalance(int kelvin) {
    whiteBalanceKelvin.value = kelvin;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.setWhiteBalance(kelvin);
      } catch (e) {
        errorMessage.value = '$e';
      }
    }
  }

  void setHdr(bool enabled) {
    final c = activeController.value;
    try {
      if (c != null && c.isInitialized) c.setHdr(enabled: enabled);
      hdrEnabled.value = enabled;
    } catch (e) {
      errorMessage.value = '$e';
    }
  }

  void setLowLightBoost(bool enabled) {
    final c = activeController.value;
    try {
      if (c != null && c.isInitialized) c.setLowLightBoost(enabled: enabled);
      lowLightBoost.value = enabled;
    } catch (e) {
      errorMessage.value = '$e';
    }
  }

  void setTorch(bool enabled) {
    final c = activeController.value;
    try {
      if (c != null && c.isInitialized) c.setTorch(enabled: enabled);
      torch.value = enabled;
    } catch (e) {
      errorMessage.value = '$e';
    }
  }

  void setTorchLevel(double level) {
    final clamped = level.clamp(0.0, 1.0).toDouble();
    torchLevel.value = clamped;
    torch.value = clamped > 0;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.setTorchLevel(clamped);
      } catch (e) {
        errorMessage.value = '$e';
      }
    }
  }

  void setAutoFocus(AutoFocusMode m) {
    autoFocusMode.value = m;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.setAutoFocus(m);
      } catch (e) {
        errorMessage.value = '$e';
      }
    }
  }

  void lockExposure(bool locked) {
    exposureLocked.value = locked;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.lockExposure(locked: locked);
      } catch (e) {
        errorMessage.value = '$e';
      }
    }
  }

  void lockFocus(bool locked) {
    focusLocked.value = locked;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.lockFocus(locked: locked);
      } catch (e) {
        errorMessage.value = '$e';
      }
    }
  }

  void lockWhiteBalance(bool locked) {
    whiteBalanceLocked.value = locked;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.lockWhiteBalance(locked: locked);
      } catch (e) {
        errorMessage.value = '$e';
      }
    }
  }

  final targetOrientation = signal(-1); // -1 = follow device rotation

  void setTargetOrientation(int degrees) {
    targetOrientation.value = degrees;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.setTargetOrientation(degrees);
      } catch (e) {
        errorMessage.value = '$e';
      }
    }
  }

  void setFocusPoint(double x, double y) {
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.focus(x, y);
      } catch (_) {}
    }
  }

  void setFilter(String name) {
    currentFilterName.value = name;
    final c = activeController.value;
    if (c != null && c.isInitialized) {
      try {
        c.setFilterShader(filters[name] ?? '');
      } catch (_) {}
    }
  }

  void setMicEnabled(bool enabled) {
    if (micEnabled.value == enabled) return;
    micEnabled.value = enabled;
    unawaited(_reopen());
  }

  // ── Frame processing (demo LUMA processor) ──────────────────────────────────
  bool get _frameDeliveryNeeded => isProcessingFrames.value || frameProcessor.value != null;

  void _syncFrameDelivery() {
    final c = activeController.value;
    if (c == null || !c.isInitialized) return;
    try {
      c.setFrameProcessing(enabled: _frameDeliveryNeeded);
    } catch (_) {}
  }

  void setFrameProcessor(FrameProcessor? processor) {
    final old = frameProcessor.value;
    if (identical(old, processor)) return;
    _processorSub?.cancel();
    _processorSub = null;
    old?.onDetach();
    _resetProcessorStats();
    frameProcessor.value = processor;
    final c = activeController.value;
    if (processor != null && c != null && c.isInitialized) {
      _attachProcessor();
    }
    _syncFrameDelivery();
  }

  void clearFrameProcessor() => setFrameProcessor(null);

  void _resetProcessorStats() {
    _procStatFrames = 0;
    _procStatMs = 0;
    _procStatWindowStart = 0;
    processorFps.value = 0;
    processorAvgMs.value = 0;
  }

  void _attachProcessor() {
    final p = frameProcessor.value;
    final c = activeController.value;
    if (p == null || c == null || !c.isInitialized) return;
    _processorSub?.cancel();
    p.onAttach(c);
    _processorSub = c.frameStream.listen(handleFrame);
  }

  void handleFrame(CameraFrame frame) {
    final p = frameProcessor.value;
    if (p == null) return;
    final sw = Stopwatch()..start();
    try {
      p.processFrame(frame);
    } catch (e) {
      debugPrint('FrameProcessor "${p.name}" failed: $e');
    }
    sw.stop();
    _procStatFrames++;
    _procStatMs += sw.elapsedMicroseconds / 1000.0;
    _procStatWindowStart = _procStatWindowStart == 0 ? frame.timestamp : _procStatWindowStart;
    final span = frame.timestamp - _procStatWindowStart;
    if (span >= 1000) {
      processorFps.value = _procStatFrames * 1000 / span;
      processorAvgMs.value = _procStatMs / _procStatFrames;
      _procStatFrames = 0;
      _procStatMs = 0;
      _procStatWindowStart = frame.timestamp;
    }
  }

  // ── Scanner ─────────────────────────────────────────────────────────────────
  void setScanKind(CodeScanKind k) {
    if (scanKind.value == k) return;
    scanKind.value = k;
    if (mode.value == 'SCANNER') _syncScanner();
  }

  void setScanOneShot(bool v) {
    if (scanOneShot.value == v) return;
    scanOneShot.value = v;
    if (mode.value == 'SCANNER') _syncScanner();
  }

  void resumeScan() {
    _scanner?.resume();
    scanOneShotDone.value = false;
    lastScanResult.value = null;
    _scanHighlightTimer?.cancel();
    batch(() {
      scanHighlightPoints.value = null;
      scanHighlightAt.value = null;
    });
  }

  void _syncScanner() {
    final c = activeController.value;
    final should = mode.value == 'SCANNER' && isProcessingFrames.value && c != null && c.isInitialized;
    if (!should) {
      _stopScanner();
      return;
    }
    final kind = scanKind.value;
    final oneShot = scanOneShot.value;
    if (_scanner != null && _scannerController == c && _scannerKind == kind && _scannerOneShot == oneShot) return;
    _stopScanner();
    unawaited(_startScanner(c, kind, oneShot));
  }

  Future<void> _startScanner(CameraController c, CodeScanKind kind, bool oneShot) async {
    final epoch = ++_scannerEpoch;
    final scanner = CodeScanner(
      kind: kind,
      mode: oneShot ? ScanMode.oneShot : ScanMode.continuous,
      handler: zxingCppHandlerFor(kind),
    );
    try {
      await scanner.start(c.frameStream, direct: true);
    } catch (e) {
      try {
        await scanner.dispose();
      } catch (_) {}
      errorMessage.value = 'Scanner unavailable: $e';
      return;
    }
    if (_disposed || epoch != _scannerEpoch || mode.value != 'SCANNER' || !isProcessingFrames.value) {
      try {
        await scanner.dispose();
      } catch (_) {}
      return;
    }
    _scanner = scanner;
    _scannerController = c;
    _scannerKind = kind;
    _scannerOneShot = oneShot;
    _scanResultSub = scanner.results.listen(_onScanResult);
    _scanDetectionSub = scanner.detections.listen(_onScanDetection);
    _scanStatsSub = scanner.stats.listen(_onScanStats);
    _startAssistSampler();
    scanOneShotDone.value = false;
  }

  void _stopScanner() {
    _scannerEpoch++;
    _scanResultSub?.cancel();
    _scanResultSub = null;
    _scanDetectionSub?.cancel();
    _scanDetectionSub = null;
    _scanStatsSub?.cancel();
    _scanStatsSub = null;
    _assistTimer?.cancel();
    _assistTimer = null;
    _assistSampling = false;
    final scanner = _scanner;
    _scanner = null;
    if (scanner != null) {
      unawaited(scanner.dispose().catchError((_) {}));
    }
    _scannerController = null;
    _scannerKind = null;
    _scannerOneShot = null;
    _resetScanUiState();
  }

  void _resetScanUiState() {
    _scanWindowFrames = 0;
    _scanTotalFrames = 0;
    _scanAnalyzeSmooth = 0;
    _scanHitSmooth = 0;
    _scanFpsStart = null;
    _scanStatsPublishAt = DateTime.fromMillisecondsSinceEpoch(0);
    _scanLastHighlightAt = DateTime.fromMillisecondsSinceEpoch(0);
    _scanLastAutoZoom = DateTime.fromMillisecondsSinceEpoch(0);
    _scanHighlightTimer?.cancel();
    _scanHighlightTimer = null;
    lastScanResult.value = null;
    scanHighlightPoints.value = null;
    scanHighlightAt.value = null;
    scanOneShotDone.value = false;
    scanTorchHint.value = false;
    scanFps.value = 0;
    scanAnalyzeMs.value = 0;
    scanHitMs.value = 0;
    scanFrameCount.value = 0;
  }

  void _onScanResult(CodeResult r) {
    final prev = lastScanResult.value;
    final changed = prev == null || prev.text != r.text || prev.format != r.format || prev.isGs1 != r.isGs1;
    if (changed) {
      HapticFeedback.vibrate();
      HapticFeedback.selectionClick();
      lastScanResult.value = r;
    }
    if (scanOneShot.value) {
      scanOneShotDone.value = true;
    }
    _scanResultTimer?.cancel();
    if (!scanOneShot.value) {
      _scanResultTimer = Timer(const Duration(seconds: 2), () {
        if (!_disposed) lastScanResult.value = null;
      });
    }
  }

  void _onScanDetection(CodeResult r) {
    final pts = r.windowPoints;
    if (pts == null || pts.length < 2) return;
    final now = DateTime.now();
    // Raw detections fire on every scanned frame (up to 60 Hz). Repainting
    // the highlight overlay at that rate is expensive in DartNative, so
    // publish the highlight at ~5 Hz; a timer clears it when the code leaves.
    if (now.difference(_scanLastHighlightAt).inMilliseconds < 200) return;
    _scanLastHighlightAt = now;
    batch(() {
      scanHighlightPoints.value = pts;
      scanHighlightAt.value = now;
    });
    _scanHighlightTimer?.cancel();
    _scanHighlightTimer = Timer(const Duration(milliseconds: 650), () {
      if (_disposed) return;
      batch(() {
        scanHighlightPoints.value = null;
        scanHighlightAt.value = null;
      });
    });
    if (pts.length >= 4) {
      var minX = 1.0, maxX = 0.0, minY = 1.0, maxY = 0.0;
      for (var i = 0; i + 1 < pts.length; i += 2) {
        if (pts[i] < minX) minX = pts[i];
        if (pts[i] > maxX) maxX = pts[i];
        if (pts[i + 1] < minY) minY = pts[i + 1];
        if (pts[i + 1] > maxY) maxY = pts[i + 1];
      }
      final spanX = maxX - minX, spanY = maxY - minY;
      final span = spanX > spanY ? spanX : spanY;
      final zoom = currentZoom.value;
      if (span < 0.22 && zoom < 2.9 && now.difference(_scanLastAutoZoom).inSeconds >= 2) {
        _scanLastAutoZoom = now;
        setZoom((zoom + 1).clamp(1.0, 3.0));
      }
    }
  }

  /// Throttled scanner stats — publishes at ~1 Hz in one batch so the HUD is
  /// cheap even when zxing-cpp decodes every frame at 30 fps.
  void _accumulateScanFrame({required double analyzeMs, required bool success}) {
    _scanTotalFrames++;
    _scanWindowFrames++;
    if (analyzeMs > 0) {
      _scanAnalyzeSmooth = _scanAnalyzeSmooth == 0 ? analyzeMs : _scanAnalyzeSmooth * 0.8 + analyzeMs * 0.2;
      if (success) {
        _scanHitSmooth = _scanHitSmooth == 0 ? analyzeMs : _scanHitSmooth * 0.8 + analyzeMs * 0.2;
      }
    }
    final now = DateTime.now();
    final start = _scanFpsStart ??= now;
    if (now.difference(_scanStatsPublishAt).inMilliseconds < 1000) return;
    final dt = now.difference(start).inMicroseconds / 1e6;
    final fps = dt > 0 ? _scanWindowFrames / dt : 0.0;
    _scanWindowFrames = 0;
    _scanFpsStart = now;
    _scanStatsPublishAt = now;
    final frames = _scanTotalFrames;
    final analyze = _scanAnalyzeSmooth;
    final hit = _scanHitSmooth;
    batch(() {
      scanFps.value = fps;
      scanFrameCount.value = frames;
      scanAnalyzeMs.value = analyze;
      scanHitMs.value = hit;
    });
  }

  void _onScanStats(FrameProcessStats s) {
    _accumulateScanFrame(analyzeMs: s.elapsedMillis, success: s.success);
  }

  /// Low-light torch hint: grab one frame every 2 s instead of staying
  /// subscribed to the per-frame stream on the UI isolate (that woke the UI
  /// isolate for every camera frame just to read 256 bytes).
  void _startAssistSampler() {
    _assistTimer?.cancel();
    _assistTimer = Timer.periodic(const Duration(seconds: 2), (_) => _sampleAssistFrame());
    _sampleAssistFrame();
  }

  Future<void> _sampleAssistFrame() async {
    if (_assistSampling) return;
    final c = _scannerController;
    if (c == null || !c.isInitialized) return;
    _assistSampling = true;
    try {
      final f = await c.frameStream.first.timeout(const Duration(milliseconds: 700));
      if (_disposed || _scannerController != c) return;
      final px = f.pixels;
      if (px.isEmpty) return;
      var sum = 0;
      final step = px.length > 256 ? px.length ~/ 256 : 1;
      var n = 0;
      for (var i = 0; i < px.length; i += step) {
        sum += px[i];
        n++;
      }
      if (n == 0) return;
      final mean = sum / n;
      final want = mean < 45 && !torch.value;
      if (want != scanTorchHint.value) scanTorchHint.value = want;
    } catch (_) {
      // No frame within the timeout — try again on the next tick.
    } finally {
      _assistSampling = false;
    }
  }

  // ── Capture ─────────────────────────────────────────────────────────────────
  Future<void> takePhoto() => _capture(
    () => activeController.value!.takePhotoWithOptions(
      PhotoCaptureOptions(
        flash: flashMode.value,
        quality: photoQuality.value,
        location: geotagEnabled.value ? _demoLocation : null,
        outputFormat: rawPhoto.value ? PhotoOutputFormat.dng : PhotoOutputFormat.jpeg,
      ),
    ),
  );

  Future<void> takeSnapshot() => _capture(() => activeController.value!.takeSnapshot());

  Future<void> _capture(Future<PhotoResult> Function() run) async {
    if (isCapturing.value || activeController.value == null) return;
    try {
      isCapturing.value = true;
      photoTrigger.value++;
      HapticFeedback.mediumImpact();
      final result = await run();
      final storedPath = await _persistCapture(result.path, isVideo: false);
      batch(() {
        lastCapturedPath.value = storedPath;
        isLastCapturedVideo.value = false;
        lastThumbnailPath.value = storedPath;
        capturedMedia.value = [
          ...capturedMedia.value,
          (path: storedPath, isVideo: false),
        ];
      });
      HapticFeedback.lightImpact();
    } catch (e) {
      debugPrint('Capture failed: $e');
      if (rawPhoto.value) {
        rawPhoto.value = false;
        errorMessage.value = "RAW (DNG) isn't available on this camera — switched to JPEG.";
      } else {
        errorMessage.value = 'Capture failed: $e';
      }
    } finally {
      isCapturing.value = false;
    }
  }

  Future<void> toggleRecording() async {
    if (_recordingBusy) return;
    _recordingBusy = true;
    try {
      await _toggleRecordingImpl();
    } finally {
      _recordingBusy = false;
    }
  }

  Future<void> _toggleRecordingImpl() async {
    final ctrl = activeController.value;
    if (ctrl == null) return;
    if (isRecording.value) {
      try {
        final result = _slowMoActive ? await ctrl.stopHighSpeedRecording() : await ctrl.stopRecording();
        _slowMoActive = false;
        final path = result.path;
        final ok = path.isNotEmpty && File(path).existsSync() && result.fileSize > 0;
        if (ok) {
          _onRecordingFinished(path, duration: Duration(milliseconds: result.durationMs));
        } else {
          _recordingTimer?.cancel();
          _recordingTimer = null;
          batch(() {
            isRecording.value = false;
            recordingDuration.value = 0;
            errorMessage.value = 'Recording failed — no video was written.';
          });
        }
      } catch (e) {
        isRecording.value = false;
        _recordingTimer?.cancel();
        _recordingTimer = null;
        errorMessage.value = 'Stop video failed: $e';
      }
    } else {
      try {
        final dir = getTemporaryDirectory();
        final stamp = DateTime.now().millisecondsSinceEpoch;
        if (slowMoEnabled.value) {
          final path = '$dir/slowmo_$stamp.mp4';
          final started = await ctrl.startHighSpeedRecording(path, fps: slowMoFps.value);
          if (!started) {
            errorMessage.value = 'Slow-mo unavailable at ${slowMoFps.value}fps on this camera.';
            return;
          }
          _slowMoActive = true;
        } else {
          final ext = videoCodec.value == VideoCodec.hevc ? 'mov' : 'mp4';
          final path = '$dir/video_$stamp.$ext';
          await ctrl.startRecording(
            path,
            codec: videoCodec.value,
            fileType: videoCodec.value == VideoCodec.hevc ? VideoFileType.mov : VideoFileType.mp4,
            location: geotagEnabled.value ? _demoLocation : null,
          );
        }
        isRecording.value = true;
        recordingDuration.value = 0;
        _recordingTimer?.cancel();
        _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (isRecording.value) recordingDuration.value++;
        });
      } catch (e) {
        errorMessage.value = 'Start video failed: $e';
      }
    }
  }

  void _onRecordingFinished(String path, {Duration? duration}) {
    _recordingTimer?.cancel();
    _recordingTimer = null;
    batch(() {
      isRecording.value = false;
      recordingDuration.value = 0;
    });
    unawaited(_finishVideo(path, duration: duration));
  }

  Future<void> _finishVideo(String path, {Duration? duration}) async {
    final storedPath = await _persistCapture(path, isVideo: true);
    if (duration != null && duration > Duration.zero) {
      unawaited(MediaServices.thumbnails.primeDuration(storedPath, duration));
    }
    batch(() {
      lastCapturedPath.value = storedPath;
      isLastCapturedVideo.value = true;
      capturedMedia.value = [
        ...capturedMedia.value,
        (path: storedPath, isVideo: true),
      ];
    });
  }

  // ── Media library ───────────────────────────────────────────────────────────
  Future<void> hydrateGallery() async {
    if (_galleryHydrated) return;
    _galleryHydrated = true;
    try {
      final items = await MediaServices.storage.loadAll();
      if (items.isEmpty) return;
      batch(() {
        capturedMedia.value = [...items.reversed];
        lastCapturedPath.value = items.first.path;
        isLastCapturedVideo.value = items.first.isVideo;
      });
    } catch (e) {
      debugPrint('Gallery hydration failed: $e');
    }
  }

  Future<String> _persistCapture(String rawPath, {required bool isVideo}) async {
    var path = rawPath;
    try {
      path = await MediaServices.storage.persist(rawPath, capturedAt: DateTime.now());
    } catch (e) {
      debugPrint('Capture persist failed (keeping cache path): $e');
    }
    return path;
  }

  Future<void> removeMedia(String path) async {
    final wasVideo = capturedMedia.value.any((m) => m.path == path && m.isVideo);
    batch(() {
      capturedMedia.value = [
        for (final m in capturedMedia.value)
          if (m.path != path) m,
      ];
      if (lastCapturedPath.value == path) {
        final last = capturedMedia.value.lastOrNull;
        lastCapturedPath.value = last?.path;
        isLastCapturedVideo.value = last?.isVideo ?? false;
      }
    });
    await MediaServices.storage.delete(path);
    if (wasVideo) await MediaServices.thumbnails.evict(path);
  }

  void dispose() {
    _disposed = true;
    _recordingTimer?.cancel();
    _scanResultTimer?.cancel();
    _scanHighlightTimer?.cancel();
    _assistTimer?.cancel();
    _detachSession();
    frameProcessor.value?.onDetach();
    activeController.value?.dispose();
  }
}

/// App-wide store singleton.
final cameraStore = CameraStore();
