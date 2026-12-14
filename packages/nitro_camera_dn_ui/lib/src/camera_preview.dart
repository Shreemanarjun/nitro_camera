import 'dart:ffi';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:dartnative/dartnative.dart';
import 'package:dartnative/plugin.dart';
import 'package:nitro_camera/nitro_camera.dart';

/// Wiring for the DartNative plugin registrant (`dn pub get` emits the call).
abstract final class NitroCameraDn {
  static bool _registered = false;

  static void register() {
    if (_registered) return;
    _registered = true;
    DartNativeReconciler.registerElementFactory<_PreviewView>(_PreviewElement.new);
    // Android registers its provider from the plugin's onAttachedToEngine;
    // iOS pods self-register through this exported @_cdecl symbol.
    if (Platform.isIOS) {
      DynamicLibrary.process().lookupFunction<Void Function(), void Function()>('NitroCameraDnUiRegisterProvider')();
    }
  }
}

/// Live preview of [controller]'s session, rendered by a native view. Give it
/// definite bounds (a sized parent, `Expanded`, `Positioned.fill`).
class CameraPreview extends StatefulWidget {
  const CameraPreview({super.key, required this.controller});

  final CameraController controller;

  @override
  State<CameraPreview> createState() => _CameraPreviewState();
}

class _CameraPreviewState extends State<CameraPreview> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(CameraPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_changed);
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) => _PreviewView(sessionId: widget.controller.textureId ?? 0);
}

/// Native leaf: never built, mapped to [_PreviewElement] by the reconciler.
class _PreviewView extends Widget {
  const _PreviewView({required this.sessionId});

  final int sessionId;
}

// Must match the native providers (android/…/NitroCameraDnUiPlugin.kt, ios/…).
const _viewTypeKey = 'dev.shreeman.nitro_camera/preview';
const _tagSession = 1;
final int _viewType = ViewType.claim(_viewTypeKey);

class _PreviewElement extends NativeElement {
  _PreviewElement(_PreviewView super.widget);

  int get _sessionId => (widget as _PreviewView).sessionId;

  @override
  int get viewType => _viewType;

  @override
  ViewProps buildProps() => const FlexProps(direction: 0, grow: 1);

  // No intrinsic size: take the Stack's full width.
  @override
  bool get stretchAsStackFlowChild => true;

  @override
  void mount(Element? parent, UIKitReconciler reconciler) {
    super.mount(parent, reconciler);
    // Without stretch the view collapses to width 0 in a Column (black preview).
    emitMutation(SetAlignSelf(viewId!, 1));
    _sendSession();
  }

  @override
  void update(Widget newWidget) {
    final old = _sessionId;
    super.update(newWidget);
    if (_sessionId != old) _sendSession();
  }

  void _sendSession() => emitMutation(PluginMutation(viewId!, _tagSession, (ByteData(8)..setInt64(0, _sessionId, Endian.little)).buffer.asUint8List()));
}
