import 'package:material_ui/material_ui.dart';

import '../playback/playback_handler.dart';

/// Tells [handler] whether the output level is wanted: while the app is
/// resumed, this widget's route is not covered by an opaque route (its
/// tickers are enabled) and animations are allowed (PLAN D12). Builds
/// [child] as it is.
final class LevelDemand extends StatefulWidget {
  const LevelDemand({super.key, required this.handler, required this.child});

  final PlaybackHandler handler;
  final Widget child;

  @override
  State<LevelDemand> createState() => _LevelDemandState();
}

final class _LevelDemandState extends State<LevelDemand> {
  late final AppLifecycleListener _lifecycle;
  bool _tickersEnabled = false;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _sync());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickersEnabled = TickerMode.valuesOf(context).enabled;
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(LevelDemand oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.handler != widget.handler) {
      oldWidget.handler.setLevelDemand(false);
    }
    _sync();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    widget.handler.setLevelDemand(false);
    super.dispose();
  }

  /// `null` (before the platform's first report, and in tests) counts as
  /// resumed; every other state means the wave cannot be seen.
  void _sync() {
    final state = WidgetsBinding.instance.lifecycleState;
    widget.handler.setLevelDemand(
      (state == null || state == AppLifecycleState.resumed) &&
          _tickersEnabled &&
          !_reducedMotion,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
