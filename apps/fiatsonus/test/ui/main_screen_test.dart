import 'package:fiatsonus/src/engine/device_sink.dart';
import 'package:fiatsonus/src/engine/engine_protocol.dart';
import 'package:fiatsonus/src/playback/sleep_timer.dart';
import 'package:fiatsonus/src/playback/soundscape_names.dart';
import 'package:fiatsonus/src/settings/settings.dart';
import 'package:fiatsonus/src/settings/settings_controller.dart';
import 'package:fiatsonus/src/ui/app.dart';
import 'package:fiatsonus/src/ui/choice_grid.dart';
import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_settings_store.dart';
import '../support/playback_rig.dart';

final Map<String, List<ParamSpec>> _twoScapes = {
  'waterfall': createSoundscape('waterfall')!.params,
  'ocean': const [ParamSpec('depth', 'Depth', 0.3)],
};

const String _stored =
    '{"v":1,"soundscape":"waterfall","timerMinutes":0,'
    '"params":{"waterfall":{"height":0.8}}}';

/// The app over a [PlaybackRig] and a [FakeSettingsStore], built from
/// [stored] like `main.dart` does at launch.
final class _App {
  _App({Map<String, List<ParamSpec>>? catalog, String stored = _stored})
    : catalog = catalog ?? _twoScapes {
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
}

/// Every soundscape the engine registers, with its real params.
Map<String, List<ParamSpec>> _realCatalog() => {
  for (final id in soundscapeIds) id: createSoundscape(id)!.params,
};

Finder _key(String key) => find.byKey(Key(key));

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(_key(key)).data!;

ChoiceTile _tile(WidgetTester tester, String key) =>
    tester.widget<ChoiceTile>(_key(key));

Slider _slider(WidgetTester tester, String id) =>
    tester.widget<Slider>(_key('param-$id'));

final Finder _bodyScrollable = find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

/// The main screen's vertical scroll position.
ScrollPosition _bodyScroll(WidgetTester tester) =>
    tester.state<ScrollableState>(_bodyScrollable).position;

/// Expects the cells under [keys] in rows of [perRow], in order row-major,
/// every cell of equal width and every row's cells on one top.
void _expectRows(WidgetTester tester, List<String> keys, int perRow) {
  final rects = [for (final key in keys) tester.getRect(_key(key))];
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

/// A 393 × 500 dp view at 2.0× text, where the tiles sit below the fold.
Future<void> _pumpShortTall(WidgetTester tester, _App app) async {
  tester.platformDispatcher.textScaleFactorTestValue = 2.0;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await app.pump(tester, size: const Size(1080, 1375));
}

/// Expects the cell under [key] to lie inside the vertical scrollable.
void _expectInScrollView(WidgetTester tester, String key) {
  final view = tester.getRect(_bodyScrollable);
  final rect = tester.getRect(_key(key));
  expect(rect.top, greaterThanOrEqualTo(view.top), reason: key);
  expect(rect.bottom, lessThanOrEqualTo(view.bottom), reason: key);
}

Iterable<String> _keysWithPrefix(String prefix) => find
    .byWidgetPredicate(
      (w) => switch (w.key) {
        ValueKey<String>(:final value) => value.startsWith(prefix),
        _ => false,
      },
    )
    .evaluate()
    .map((e) => (e.widget.key! as ValueKey<String>).value);

const String _hint = 'Stop playback to change the soundscape';

void main() {
  group('soundscape picker', () {
    testWidgets('lists every catalog soundscape by name, the stored one '
        'selected', (tester) async {
      final app = _App();
      await app.pump(tester);

      expect(_keysWithPrefix('soundscape-'), [
        'soundscape-waterfall',
        'soundscape-ocean',
      ]);
      expect(
        find.descendant(
          of: _key('soundscape-waterfall'),
          matching: find.text('Waterfall'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _key('soundscape-ocean'),
          matching: find.text(soundscapeName('ocean')),
        ),
        findsOneWidget,
      );
      expect(_tile(tester, 'soundscape-waterfall').selected, isTrue);
      expect(_tile(tester, 'soundscape-ocean').selected, isFalse);
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('tapping a soundscape while idle switches the sliders', (
      tester,
    ) async {
      final app = _App();
      await app.pump(tester);

      await tester.tap(_key('soundscape-ocean'));
      await tester.pump();

      expect(app.settings.soundscapeId, 'ocean');
      expect(_tile(tester, 'soundscape-ocean').selected, isTrue);
      expect(_keysWithPrefix('param-'), ['param-depth']);
      expect(find.text('Depth'), findsOneWidget);
      expect(_slider(tester, 'depth').value, 0.3);
      expect(app.store.writes, hasLength(1));
    });

    testWidgets('the chips stay enabled without a hint while playing and '
        'stopping', (tester) async {
      final app = _App();
      await app.pump(tester);

      await app.play(tester);
      for (final key in ['soundscape-waterfall', 'soundscape-ocean']) {
        expect(_tile(tester, key).onTap, isNotNull, reason: key);
      }
      expect(find.text(_hint), findsNothing);

      await tester.tap(_key('playStop'));
      await tester.pump();
      expect(app.rig.phase.name, 'stopping');
      for (final key in ['soundscape-waterfall', 'soundscape-ocean']) {
        expect(_tile(tester, key).onTap, isNotNull, reason: key);
      }
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('tapping a soundscape while playing crossfades to it', (
      tester,
    ) async {
      final app = _App();
      await app.pump(tester);
      await app.play(tester);

      await tester.tap(_key('soundscape-ocean'));
      await tester.pump();

      expect(_tile(tester, 'soundscape-ocean').selected, isTrue);
      expect(_keysWithPrefix('param-'), ['param-depth']);
      expect(_text(tester, 'status'), 'Playing');
      final calls = app.rig.engine.calls;
      expect(calls.sublist(calls.length - 2), [
        (op: 'stop', soundscapeId: 'waterfall', fade: kSwitchOutFade),
        (op: 'start', soundscapeId: 'ocean', fade: kSwitchInFade),
      ]);
    });

    testWidgets('with the real catalog it lists exactly soundscapeIds', (
      tester,
    ) async {
      final app = _App(
        catalog: {
          for (final id in soundscapeIds) id: createSoundscape(id)!.params,
        },
      );
      await app.pump(tester);

      expect(_keysWithPrefix('soundscape-'), [
        for (final id in soundscapeIds) 'soundscape-$id',
      ]);
    });

    testWidgets('all five soundscape tiles are on screen at 393 × 780 '
        'without scrolling', (tester) async {
      final app = _App(catalog: _realCatalog());
      await app.pump(tester);

      final keys = [for (final id in soundscapeIds) 'soundscape-$id'];
      for (final key in keys) {
        expect(_key(key).hitTestable(), findsOneWidget, reason: key);
        final rect = tester.getRect(_key(key));
        expect(rect.left, greaterThanOrEqualTo(0), reason: key);
        expect(rect.right, lessThanOrEqualTo(393), reason: key);
      }
      _expectRows(tester, keys, 3);
      expect(_bodyScroll(tester).pixels, 0);
    });

    testWidgets('a tile is one TalkBack node with its name and state', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = _App(catalog: _realCatalog());
      await app.pump(tester);

      for (final (key, label) in [
        ('soundscape-ocean', 'Ocean'),
        ('timer-30', '30 minutes'),
      ]) {
        final node = tester.getSemantics(_key(key));
        expect(node.identifier, key);
        expect(
          node,
          isSemantics(
            label: label,
            isButton: true,
            hasSelectedState: true,
            isSelected: false,
            hasTapAction: true,
          ),
          reason: key,
        );
        await tester.tap(_key(key));
        await tester.pump();
        expect(
          tester.getSemantics(_key(key)),
          isSemantics(label: label, isSelected: true),
          reason: key,
        );
      }
      semantics.dispose();
    });

    testWidgets('the selected tile is brought into view at launch when the '
        'screen scrolls', (tester) async {
      final app = _App(
        catalog: _realCatalog(),
        stored: '{"v":1,"soundscape":"city","timerMinutes":0,"params":{}}',
      );
      await _pumpShortTall(tester, app);
      await tester.pump();
      await tester.pump();

      expect(_bodyScroll(tester).pixels, greaterThan(0));
      _expectInScrollView(tester, 'soundscape-city');
    });

    testWidgets('a selection change brings the tile into view', (tester) async {
      final app = _App(
        catalog: _realCatalog(),
        stored: '{"v":1,"soundscape":"city","timerMinutes":0,"params":{}}',
      );
      await _pumpShortTall(tester, app);
      await tester.pump();
      final position = _bodyScroll(tester);
      position.jumpTo(position.maxScrollExtent);
      await tester.pump();
      expect(
        tester.getRect(_key('soundscape-waterfall')).bottom,
        lessThan(tester.getRect(_bodyScrollable).top),
      );

      app.settings.selectSoundscape('waterfall');
      await tester.pump();
      await tester.pump();

      _expectInScrollView(tester, 'soundscape-waterfall');
    });

    testWidgets('tapping Forest selects Forest', (tester) async {
      final app = _App(catalog: _realCatalog());
      await app.pump(tester);

      await tester.tap(_key('soundscape-forest'));
      await tester.pump();

      expect(app.settings.soundscapeId, 'forest');
      expect(_tile(tester, 'soundscape-forest').selected, isTrue);
      expect(_keysWithPrefix('param-'), [
        'param-insects',
        'param-warmth',
        'param-wind',
      ]);
      for (final label in ['Insects', 'Warmth', 'Wind']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(_slider(tester, 'insects').value, 0.5);
      expect(_slider(tester, 'warmth').value, 0.5);
      expect(_slider(tester, 'wind').value, 0.3);
      expect(app.store.writes, hasLength(1));
    });

    testWidgets('tapping Forest while playing crossfades to it', (
      tester,
    ) async {
      final app = _App(catalog: _realCatalog());
      await app.pump(tester);
      await app.play(tester);

      await tester.tap(_key('soundscape-forest'));
      await tester.pump();

      expect(_text(tester, 'status'), 'Playing');
      final calls = app.rig.engine.calls;
      expect(calls.sublist(calls.length - 2), [
        (op: 'stop', soundscapeId: 'waterfall', fade: kSwitchOutFade),
        (op: 'start', soundscapeId: 'forest', fade: kSwitchInFade),
      ]);
    });

    testWidgets('tapping City selects City', (tester) async {
      final app = _App(catalog: _realCatalog());
      await app.pump(tester);

      await tester.tap(_key('soundscape-city'));
      await tester.pump();

      expect(app.settings.soundscapeId, 'city');
      expect(_tile(tester, 'soundscape-city').selected, isTrue);
      expect(_keysWithPrefix('param-'), [
        'param-traffic',
        'param-distance',
        'param-time',
      ]);
      for (final label in ['Traffic', 'Distance', 'Time of night']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(_slider(tester, 'traffic').value, 0.4);
      expect(_slider(tester, 'distance').value, 0.6);
      expect(_slider(tester, 'time').value, 0.5);
      expect(app.store.writes, hasLength(1));
    });

    testWidgets('tapping City while playing crossfades to it', (tester) async {
      final app = _App(catalog: _realCatalog());
      await app.pump(tester);
      await app.play(tester);

      await tester.tap(_key('soundscape-city'));
      await tester.pump();

      expect(_text(tester, 'status'), 'Playing');
      final calls = app.rig.engine.calls;
      expect(calls.sublist(calls.length - 2), [
        (op: 'stop', soundscapeId: 'waterfall', fade: kSwitchOutFade),
        (op: 'start', soundscapeId: 'city', fade: kSwitchInFade),
      ]);
    });
  });

  group('sliders', () {
    testWidgets('one slider per param at its stored value with its label', (
      tester,
    ) async {
      final app = _App();
      await app.pump(tester);

      final specs = _twoScapes['waterfall']!;
      expect(_keysWithPrefix('param-'), [
        for (final spec in specs) 'param-${spec.id}',
      ]);
      for (final spec in specs) {
        final slider = _slider(tester, spec.id);
        expect(slider.value, spec.id == 'height' ? 0.8 : spec.defaultValue);
        expect(slider.min, 0);
        expect(slider.max, 1);
        expect(find.text(spec.label), findsOneWidget);
      }
    });

    testWidgets('a drag sends params live and writes once at its end', (
      tester,
    ) async {
      final app = _App();
      await app.pump(tester);
      app.rig.engine.params.clear();

      final gesture = await tester.startGesture(
        tester.getCenter(_key('param-spray')),
      );
      await gesture.moveBy(const Offset(40, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(40, 0));
      await tester.pump();

      expect(app.rig.engine.params, hasLength(greaterThanOrEqualTo(2)));
      for (final (scape, id, _) in app.rig.engine.params) {
        expect((scape, id), ('waterfall', 'spray'));
      }
      expect(app.store.writes, isEmpty);

      await gesture.up();
      await tester.pump();
      expect(app.store.writes, hasLength(1));
      expect(_slider(tester, 'spray').value, app.rig.engine.params.last.$3);
      expect(app.settings.value('spray'), greaterThan(0.4));
    });

    testWidgets('slider semantics: label, percent value, increase writes '
        'once', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = _App();
      await app.pump(tester);

      // The identifier sits on a container (Android's resource-id); the
      // slider is its only child node.
      final container = tester.getSemantics(_key('param-spray'));
      expect(container.identifier, 'param-spray');
      final children = <SemanticsNode>[];
      container.visitChildren((child) {
        children.add(child);
        return true;
      });
      expect(children, hasLength(1));
      final node = children.single;
      expect(
        node,
        isSemantics(
          isSlider: true,
          label: 'Spray',
          value: '40 %',
          hasIncreaseAction: true,
          hasDecreaseAction: true,
        ),
      );

      node.owner!.performAction(node.id, SemanticsAction.increase);
      await tester.pump();
      expect(app.settings.value('spray'), greaterThan(0.4));
      expect(app.store.writes, hasLength(1));
      semantics.dispose();
    });

    testWidgets('Reset to defaults restores the defaults and writes once, '
        'also while playing', (tester) async {
      final app = _App();
      await app.pump(tester);
      await app.play(tester);
      app.rig.engine.params.clear();

      await tester.tap(_key('resetParams'));
      await tester.pump();

      final specs = _twoScapes['waterfall']!;
      for (final spec in specs) {
        expect(_slider(tester, spec.id).value, spec.defaultValue);
      }
      expect(app.rig.engine.params, [
        for (final spec in specs) ('waterfall', spec.id, spec.defaultValue),
      ]);
      expect(app.store.writes, hasLength(1));
      expect(find.text('Reset to defaults'), findsOneWidget);
    });

    testWidgets('Reset to defaults restores Forest after a Wind drag', (
      tester,
    ) async {
      final app = _App(catalog: _realCatalog());
      await app.pump(tester);
      app.settings.selectSoundscape('forest');
      await tester.pump();

      await tester.drag(_key('param-wind'), const Offset(120, 0));
      await tester.pump();
      expect(_slider(tester, 'wind').value, greaterThan(0.3));

      await tester.tap(_key('resetParams'));
      await tester.pump();

      expect(_slider(tester, 'insects').value, 0.5);
      expect(_slider(tester, 'warmth').value, 0.5);
      expect(_slider(tester, 'wind').value, 0.3);
    });

    testWidgets('Reset to defaults restores City after a Traffic drag', (
      tester,
    ) async {
      final app = _App(catalog: _realCatalog());
      await app.pump(tester);
      app.settings.selectSoundscape('city');
      await tester.pump();

      await tester.drag(_key('param-traffic'), const Offset(120, 0));
      await tester.pump();
      expect(_slider(tester, 'traffic').value, greaterThan(0.4));

      await tester.tap(_key('resetParams'));
      await tester.pump();

      expect(_slider(tester, 'traffic').value, 0.4);
      expect(_slider(tester, 'distance').value, 0.6);
      expect(_slider(tester, 'time').value, 0.5);
    });
  });

  group('sleep timer', () {
    testWidgets('the eight timer choices sit in two rows of four', (
      tester,
    ) async {
      final app = _App();
      await app.pump(tester);

      _expectRows(tester, [
        for (final c in kSleepTimerChoices) 'timer-${c.inMinutes}',
      ], 4);
    });

    testWidgets('8 choices in order with their labels and spoken labels', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = _App();
      await app.pump(tester);

      final keys = [for (final c in kSleepTimerChoices) 'timer-${c.inMinutes}'];
      expect(_keysWithPrefix('timer-'), keys);
      Offset? previous;
      for (final (i, choice) in kSleepTimerChoices.indexed) {
        final key = keys[i];
        expect(
          find.descendant(
            of: _key(key),
            matching: find.text(sleepTimerLabel(choice)),
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(sleepTimerSemanticsLabel(choice)),
          findsOneWidget,
        );
        final at = tester.getTopLeft(_key(key));
        if (previous != null) {
          expect(
            at.dy > previous.dy ||
                (at.dy == previous.dy && at.dx > previous.dx),
            isTrue,
            reason: '$key comes after the choice before it',
          );
        }
        previous = at;
      }
      expect(_tile(tester, 'timer-0').selected, isTrue);
      expect(_key('timerEnd'), findsNothing);
      semantics.dispose();
    });

    testWidgets('a choice set while idle starts with playback, then shows '
        'the end in 24 h', (tester) async {
      tester.platformDispatcher.alwaysUse24HourFormatTestValue = true;
      addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
      final app = _App();
      await app.pump(tester);

      await tester.tap(_key('timer-30'));
      await tester.pump();
      expect(_tile(tester, 'timer-30').selected, isTrue);
      expect(_text(tester, 'timerEnd'), 'Starts with playback');
      expect(app.store.writes, hasLength(1));

      await app.play(tester);
      expect(_text(tester, 'timerEnd'), 'Ends at 23:30');
    });

    testWidgets('the end time follows the 12 h setting', (tester) async {
      tester.platformDispatcher.alwaysUse24HourFormatTestValue = false;
      addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
      final app = _App();
      await app.pump(tester);

      await tester.tap(_key('timer-30'));
      await tester.pump();
      await app.play(tester);
      expect(_text(tester, 'timerEnd'), 'Ends at 11:30 PM');
    });

    testWidgets('Off removes the end line', (tester) async {
      final app = _App();
      await app.pump(tester);
      await tester.tap(_key('timer-30'));
      await tester.pump();
      await app.play(tester);

      await tester.tap(_key('timer-0'));
      await tester.pump();
      expect(_key('timerEnd'), findsNothing);
      expect(app.rig.handler.sleepTimerEnd.value, isNull);
    });

    testWidgets('tapping the selected choice sets it again', (tester) async {
      final app = _App();
      await app.pump(tester);
      await tester.tap(_key('timer-15'));
      await tester.pump();

      await tester.tap(_key('timer-15'));
      await tester.pump();
      expect(_tile(tester, 'timer-15').selected, isTrue);
      expect(app.store.writes, hasLength(2));
    });
  });

  testWidgets('status line and Play/Stop follow the phase', (tester) async {
    final app = _App();
    await app.pump(tester);
    expect(_text(tester, 'status'), 'Ready');
    expect(find.text('Play'), findsOneWidget);

    await app.play(tester);
    expect(_text(tester, 'status'), 'Playing');
    expect(find.text('Stop'), findsOneWidget);
    expect(find.text('Play'), findsNothing);

    app.rig.engine.push(const EngineError('sink failed'));
    await tester.pump();
    expect(_text(tester, 'statusError'), 'sink failed');
  });

  testWidgets('launching with stored settings does not play', (tester) async {
    final app = _App(
      stored:
          '{"v":1,"soundscape":"ocean","timerMinutes":30,'
          '"params":{"ocean":{"depth":0.9}}}',
    );
    await app.pump(tester);
    await tester.pump(const Duration(seconds: 1));

    expect(app.rig.engine.ops, isEmpty);
    expect(_text(tester, 'status'), 'Ready');
    expect(_tile(tester, 'soundscape-ocean').selected, isTrue);
    expect(_slider(tester, 'depth').value, 0.9);
    expect(_text(tester, 'timerEnd'), 'Starts with playback');
  });

  testWidgets('a long press on the title opens the debug page; back returns', (
    tester,
  ) async {
    final app = _App();
    await app.pump(tester);
    expect(_key('stats'), findsNothing);

    await tester.longPress(_key('appTitle'));
    await tester.pumpAndSettle();
    expect(_key('stats'), findsOneWidget);
    expect(_key('playStop'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(_key('stats'), findsNothing);
    expect(_key('status'), findsOneWidget);
  });

  testWidgets('the main screen fits 393 × 780 dp without scrolling', (
    tester,
  ) async {
    final app = _App();
    await app.pump(tester);

    for (final key in [
      for (final c in kSleepTimerChoices) 'timer-${c.inMinutes}',
      for (final spec in _twoScapes['waterfall']!) 'param-${spec.id}',
      'resetParams',
      'playStop',
    ]) {
      expect(_key(key).hitTestable(), findsOneWidget, reason: key);
    }
    expect(_bodyScroll(tester).maxScrollExtent, 0);
  });

  testWidgets('the main screen fits 393 × 780 dp for every real soundscape', (
    tester,
  ) async {
    final app = _App(
      catalog: {
        for (final id in soundscapeIds) id: createSoundscape(id)!.params,
      },
    );
    await app.pump(tester);
    await tester.tap(_key('timer-30'));
    await tester.pump();
    await app.play(tester);

    for (final id in soundscapeIds) {
      app.settings.selectSoundscape(id);
      await tester.pump();

      expect(_text(tester, 'timerEnd'), startsWith('Ends at'), reason: id);
      for (final key in [
        for (final c in kSleepTimerChoices) 'timer-${c.inMinutes}',
        for (final spec in app.catalog[id]!) 'param-${spec.id}',
        'resetParams',
        'playStop',
      ]) {
        expect(_key(key).hitTestable(), findsOneWidget, reason: '$id $key');
      }
      expect(_bodyScroll(tester).maxScrollExtent, 0, reason: id);
    }
  });

  testWidgets('no overflow at 2.0× text for every real soundscape', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();
    final app = _App(catalog: _realCatalog());
    await app.pump(tester);

    for (final id in soundscapeIds) {
      app.settings.selectSoundscape(id);
      await tester.pump();

      expect(tester.takeException(), isNull, reason: id);
      for (final identifier in [
        for (final scape in soundscapeIds) 'soundscape-$scape',
        for (final c in kSleepTimerChoices) 'timer-${c.inMinutes}',
        for (final spec in app.catalog[id]!) 'param-${spec.id}',
        'resetParams',
        'playStop',
      ]) {
        expect(
          find.bySemanticsIdentifier(identifier),
          findsOneWidget,
          reason: '$id $identifier',
        );
      }
      expect(_key('playStop').hitTestable(), findsOneWidget, reason: id);
      for (final spec in app.catalog[id]!) {
        expect(
          tester.getBottomLeft(find.text(spec.label)).dy,
          lessThanOrEqualTo(tester.getTopLeft(_key('param-${spec.id}')).dy),
          reason: '$id ${spec.label} sits above its slider',
        );
      }
    }
    semantics.dispose();
  });

  testWidgets('at 1.0× each slider label sits beside its slider', (
    tester,
  ) async {
    final app = _App();
    await app.pump(tester);

    for (final spec in _twoScapes['waterfall']!) {
      final label = tester.getRect(find.text(spec.label));
      final slider = tester.getRect(_key('param-${spec.id}'));
      expect(label.right, lessThanOrEqualTo(slider.left), reason: spec.label);
      expect(
        label.center.dy,
        inInclusiveRange(slider.top, slider.bottom),
        reason: spec.label,
      );
    }
  });

  testWidgets('the header shows the lockup with the fiatsonus label and '
      'keeps the long press', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = _App();
    await app.pump(tester);

    expect(find.bySemanticsLabel('fiatsonus'), findsOneWidget);
    final title = tester.getRect(_key('appTitle'));
    expect(title.width, greaterThanOrEqualTo(48));
    expect(title.height, greaterThanOrEqualTo(48));
    semantics.dispose();
  });

  testWidgets('the playing dot shows only while playing', (tester) async {
    final app = _App();
    await app.pump(tester);
    expect(_key('playingIndicator'), findsNothing);

    await app.play(tester);
    expect(_key('playingIndicator'), findsOneWidget);

    await tester.tap(_key('playStop'));
    await tester.pump();
    app.rig.engine.push(const EngineStateChanged(playing: false));
    await tester.pump();
    expect(app.rig.phase.name, 'idle');
    expect(_key('playingIndicator'), findsNothing);
  });

  group('accessibility', () {
    Future<void> expectGuidelines(WidgetTester tester) async {
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }

    testWidgets('guidelines pass while idle', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = _App();
      await app.pump(tester);
      await expectGuidelines(tester);
      semantics.dispose();
    });

    testWidgets('guidelines pass while playing with a countdown', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = _App();
      await app.pump(tester);
      await tester.tap(_key('timer-30'));
      await tester.pump();
      await app.play(tester);
      expect(_text(tester, 'timerEnd'), startsWith('Ends at'));
      // Play turned into Stop: let the button's label colour finish its
      // transition so the settled colours are judged.
      await tester.pump(kThemeChangeDuration);
      await expectGuidelines(tester);
      semantics.dispose();
    });

    testWidgets('every device-script identifier is in the semantics tree', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = _App();
      await app.pump(tester);

      for (final id in [
        for (final scape in _twoScapes.keys) 'soundscape-$scape',
        for (final c in kSleepTimerChoices) 'timer-${c.inMinutes}',
        for (final spec in _twoScapes['waterfall']!) 'param-${spec.id}',
        'resetParams',
        'playStop',
      ]) {
        expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
      }
      semantics.dispose();
    });

    testWidgets('every real soundscape tile and City slider identifier is in '
        'the semantics tree', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = _App(catalog: _realCatalog());
      await app.pump(tester);
      app.settings.selectSoundscape('city');
      await tester.pump();

      for (final id in [
        for (final scape in soundscapeIds) 'soundscape-$scape',
        for (final spec in app.catalog['city']!) 'param-${spec.id}',
      ]) {
        expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
      }
      semantics.dispose();
    });
  });
}
