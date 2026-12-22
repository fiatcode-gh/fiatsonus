import 'dart:async';

import 'package:fiatsonus/src/engine/engine_protocol.dart';
import 'package:fiatsonus/src/ui/level_demand.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/playback_rig.dart';

/// A [LevelDemand] on the home route of an app, with its handler's rig.
final class _App {
  final PlaybackRig rig = PlaybackRig();
  final GlobalKey<NavigatorState> key = GlobalKey();

  List<bool> get switches => rig.engine.levelSwitches;

  Future<void> pump(WidgetTester tester) async {
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    });
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        home: Scaffold(
          body: LevelDemand(handler: rig.handler, child: const SizedBox()),
        ),
      ),
    );
  }

  Future<void> play(WidgetTester tester) async {
    unawaited(rig.handler.play());
    await tester.pump();
    rig.engine.push(const EngineStateChanged(playing: true));
    await tester.pump();
  }

  /// Pumps the app and plays; reporting is then on.
  Future<void> playing(WidgetTester tester) async {
    await pump(tester);
    await play(tester);
    expect(switches, [true]);
  }
}

void main() {
  testWidgets('on while playing and visible, off when idle again', (
    tester,
  ) async {
    final app = _App();
    await app.playing(tester);

    unawaited(app.rig.handler.stop());
    await tester.pump();
    app.rig.engine.push(const EngineStateChanged(playing: false));
    await tester.pump();

    expect(app.switches, [true, false]);
  });

  testWidgets('the app leaving the foreground switches it off', (tester) async {
    final app = _App();
    await app.playing(tester);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(app.switches, [true, false]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(app.switches, [true, false]);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(app.switches, [true, false]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(app.switches, [true, false, true]);
  });

  testWidgets('reduced motion switches it off', (tester) async {
    final app = _App();
    await app.playing(tester);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    await tester.pump();
    expect(app.switches, [true, false]);

    tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    await tester.pump();
    expect(app.switches, [true, false, true]);
  });

  testWidgets('an opaque route over it switches it off, a sheet does not', (
    tester,
  ) async {
    final app = _App();
    await app.playing(tester);

    unawaited(
      showModalBottomSheet<void>(
        context: app.key.currentContext!,
        builder: (_) => const SizedBox(height: 200),
      ),
    );
    await tester.pumpAndSettle();
    expect(app.switches, [true]);
    app.key.currentState!.pop();
    await tester.pumpAndSettle();
    expect(app.switches, [true]);

    unawaited(
      app.key.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()),
      ),
    );
    await tester.pumpAndSettle();
    expect(app.switches, [true, false]);

    app.key.currentState!.pop();
    await tester.pumpAndSettle();
    expect(app.switches, [true, false, true]);
  });

  testWidgets('removed from the tree it lets go', (tester) async {
    final app = _App();
    await app.playing(tester);

    await tester.pumpWidget(const SizedBox());

    expect(app.switches.last, isFalse);
  });
}
