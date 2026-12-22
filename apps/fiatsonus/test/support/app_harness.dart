import 'package:fiatsonus/src/engine/engine_protocol.dart';
import 'package:fiatsonus/src/settings/settings.dart';
import 'package:fiatsonus/src/settings/settings_controller.dart';
import 'package:fiatsonus/src/ui/app.dart';
import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_settings_store.dart';
import 'playback_rig.dart';

/// Waterfall with its real params and a one-param Ocean.
final Map<String, List<ParamSpec>> twoScapes = {
  'waterfall': createSoundscape('waterfall')!.params,
  'ocean': const [ParamSpec('depth', 'Depth', 0.3)],
};

/// Stored settings: Waterfall, no timer, Height at 0.8.
const String storedWaterfall =
    '{"v":1,"soundscape":"waterfall","timerMinutes":0,'
    '"params":{"waterfall":{"height":0.8}}}';

/// Every soundscape the engine registers, with its real params.
Map<String, List<ParamSpec>> realCatalog() => {
  for (final id in soundscapeIds) id: createSoundscape(id)!.params,
};

/// The app over a [PlaybackRig] and a [FakeSettingsStore], built from
/// [stored] like `main.dart` does at launch.
final class AppHarness {
  AppHarness({
    Map<String, List<ParamSpec>>? catalog,
    String stored = storedWaterfall,
  }) : catalog = catalog ?? twoScapes {
    store.stored = stored;
    final initial = decodeSettings(stored, this.catalog);
    rig = PlaybackRig(
      soundscapeId: initial.soundscapeId,
      sleepTimer: initial.timer,
    );
    settings = SettingsController(
      store: store,
      catalog: this.catalog,
      handler: rig.handler,
      initial: initial,
      log: (_) {},
    );
  }

  final Map<String, List<ParamSpec>> catalog;
  final FakeSettingsStore store = FakeSettingsStore();
  late final PlaybackRig rig;
  late final SettingsController settings;

  /// Pumps the app on a [size] px view at 2.75 px per dp; the default is
  /// 393 × 780 dp (the vivo's usable screen).
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1080, 2145),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FiatsonusApp(
        handler: rig.handler,
        settings: settings,
        sampleRate: 48000,
        sinkId: 'soloud',
      ),
    );
  }

  /// Taps Play and lets the engine report that it opened the sink.
  Future<void> play(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('playStop')));
    await tester.pump();
    rig.engine.push(const EngineStateChanged(playing: true));
    await tester.pump();
  }

  /// Opens the sleep-timer sheet from its control.
  Future<void> openTimer(WidgetTester tester) => _open(tester, 'openTimer');

  /// Opens the adjust sheet from its control.
  Future<void> openAdjust(WidgetTester tester) => _open(tester, 'openAdjust');

  // Bounded pumps, never a settle: the main screen may animate while playing.
  Future<void> _open(WidgetTester tester, String control) async {
    await tester.tap(find.byKey(Key(control)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
}

/// The string keys starting with [prefix], in tree order.
Iterable<String> keysWithPrefix(String prefix) => find
    .byWidgetPredicate(
      (w) => switch (w.key) {
        ValueKey<String>(:final value) => value.startsWith(prefix),
        _ => false,
      },
    )
    .evaluate()
    .map((e) => (e.widget.key! as ValueKey<String>).value);

/// Expects the cells under [keys] in rows of [perRow], in order row-major,
/// every cell of equal width and every row's cells on one top.
void expectRows(WidgetTester tester, List<String> keys, int perRow) {
  final rects = [for (final key in keys) tester.getRect(find.byKey(Key(key)))];
  for (final (i, rect) in rects.indexed) {
    final key = keys[i];
    expect(rect.width, moreOrLessEquals(rects.first.width), reason: key);
    final rowStart = rects[i - i % perRow];
    expect(rect.top, rowStart.top, reason: '$key row ${i ~/ perRow}');
    if (i % perRow > 0) {
      expect(rect.left, greaterThan(rects[i - 1].right), reason: key);
    } else if (i > 0) {
      expect(rect.top, greaterThan(rects[i - 1].bottom), reason: key);
      expect(rect.left, rects.first.left, reason: key);
    }
  }
}
