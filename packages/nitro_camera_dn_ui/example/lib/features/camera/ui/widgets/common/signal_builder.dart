import 'package:dartnative/dartnative.dart' hide signal, Signal, effect, computed;
import 'package:signals_core/signals_core.dart';

/// Rebuilds when a signal read inside [builder] changes. DartNative's
/// counterpart of signals_flutter's `SignalBuilder` / `Watch`, built on the
/// pure-Dart `signals_core` so the state layer needs no Flutter package.
class SignalBuilder extends StatefulWidget {
  const SignalBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context) builder;

  @override
  State<SignalBuilder> createState() => _SignalBuilderState();
}

class _SignalBuilderState extends State<SignalBuilder> {
  Widget? _child;
  bool _first = true;
  void Function()? _stop;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  void _subscribe() {
    _first = true;
    _stop?.call();
    _stop = effect(() {
      final child = widget.builder(context);
      if (_first) {
        _child = child;
        _first = false;
      } else if (mounted) {
        setState(() => _child = child);
      }
    });
  }

  @override
  void didUpdateWidget(SignalBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Parent rebuilds pass a fresh builder closure; re-subscribe so local
    // state captured by the new closure is reflected and signal tracking
    // stays live.
    _subscribe();
  }

  @override
  void dispose() {
    _stop?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _child ?? const SizedBox();
}

/// signals_flutter's `Watch`, same signature.
typedef Watch = SignalBuilder;
