import 'package:fiatsonus/src/engine/device_sink.dart';
import 'package:fiatsonus/src/engine/engine_protocol.dart';
import 'package:fiatsonus/src/playback/soundscape_names.dart';
import 'package:fiatsonus/src/ui/choice_grid.dart';
import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';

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

/// A 393 × 500 dp view at 2.0× text, where the tiles sit below the fold.
Future<void> _pumpShortTall(WidgetTester tester, AppHarness app) async {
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

const String _hint = 'Stop playback to change the soundscape';

void main() {
  group('soundscape picker', () {
    testWidgets('lists every catalog soundscape by name, the stored one '
        'selected', (tester) async {
      final app = AppHarness();
      await app.pump(tester);

      expect(keysWithPrefix('soundscape-'), [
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
      final app = AppHarness();
      await app.pump(tester);

      await tester.tap(_key('soundscape-ocean'));
      await tester.pump();

      expect(app.settings.soundscapeId, 'ocean');
      expect(_tile(tester, 'soundscape-ocean').selected, isTrue);
      await app.openAdjust(tester);
      expect(keysWithPrefix('param-'), ['param-depth']);
      expect(find.text('Depth'), findsOneWidget);
      expect(_slider(tester, 'depth').value, 0.3);
      expect(app.store.writes, hasLength(1));
    });

    testWidgets('the chips stay enabled without a hint while playing and '
        'stopping', (tester) async {
      final app = AppHarness();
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
      final app = AppHarness();
      await app.pump(tester);
      await app.play(tester);

      await tester.tap(_key('soundscape-ocean'));
      await tester.pump();

      expect(_tile(tester, 'soundscape-ocean').selected, isTrue);
      expect(_text(tester, 'status'), 'Playing');
      await app.openAdjust(tester);
      expect(keysWithPrefix('param-'), ['param-depth']);
      final calls = app.rig.engine.calls;
      expect(calls.sublist(calls.length - 2), [
        (op: 'stop', soundscapeId: 'waterfall', fade: kSwitchOutFade),
        (op: 'start', soundscapeId: 'ocean', fade: kSwitchInFade),
      ]);
    });

    testWidgets('with the real catalog it lists exactly soundscapeIds', (
      tester,
    ) async {
      final app = AppHarness(
        catalog: {
          for (final id in soundscapeIds) id: createSoundscape(id)!.params,
        },
      );
      await app.pump(tester);

      expect(keysWithPrefix('soundscape-'), [
        for (final id in soundscapeIds) 'soundscape-$id',
      ]);
    });

    testWidgets('all five soundscape tiles are on screen at 393 × 780 '
        'without scrolling', (tester) async {
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      final keys = [for (final id in soundscapeIds) 'soundscape-$id'];
      for (final key in keys) {
        expect(_key(key).hitTestable(), findsOneWidget, reason: key);
        final rect = tester.getRect(_key(key));
        expect(rect.left, greaterThanOrEqualTo(0), reason: key);
        expect(rect.right, lessThanOrEqualTo(393), reason: key);
      }
      expectRows(tester, keys, 3);
      expect(_bodyScroll(tester).pixels, 0);
    });

    testWidgets('a tile is one TalkBack node with its name and state', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      final node = tester.getSemantics(_key('soundscape-ocean'));
      expect(node.identifier, 'soundscape-ocean');
      expect(
        node,
        isSemantics(
          label: 'Ocean',
          isButton: true,
          hasSelectedState: true,
          isSelected: false,
          hasTapAction: true,
        ),
      );
      await tester.tap(_key('soundscape-ocean'));
      await tester.pump();
      expect(
        tester.getSemantics(_key('soundscape-ocean')),
        isSemantics(label: 'Ocean', isSelected: true),
      );
      semantics.dispose();
    });

    testWidgets('the selected tile is brought into view at launch when the '
        'screen scrolls', (tester) async {
      final app = AppHarness(
        catalog: realCatalog(),
        stored: '{"v":1,"soundscape":"city","timerMinutes":0,"params":{}}',
      );
      await _pumpShortTall(tester, app);
      await tester.pump();
      await tester.pump();

      expect(_bodyScroll(tester).pixels, greaterThan(0));
      _expectInScrollView(tester, 'soundscape-city');
    });

    testWidgets('a selection change brings the tile into view', (tester) async {
      final app = AppHarness(
        catalog: realCatalog(),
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
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      await tester.tap(_key('soundscape-forest'));
      await tester.pump();

      expect(app.settings.soundscapeId, 'forest');
      expect(_tile(tester, 'soundscape-forest').selected, isTrue);
      await app.openAdjust(tester);
      expect(keysWithPrefix('param-'), [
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
      final app = AppHarness(catalog: realCatalog());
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
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      await tester.tap(_key('soundscape-city'));
      await tester.pump();

      expect(app.settings.soundscapeId, 'city');
      expect(_tile(tester, 'soundscape-city').selected, isTrue);
      await app.openAdjust(tester);
      expect(keysWithPrefix('param-'), [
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
      final app = AppHarness(catalog: realCatalog());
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

  testWidgets('status line and Play/Stop follow the phase', (tester) async {
    final app = AppHarness();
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

  testWidgets('a long press on the title opens the debug page; back returns', (
    tester,
  ) async {
    final app = AppHarness();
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
    final app = AppHarness();
    await app.pump(tester);
    app.settings.setSleepTimer(const Duration(minutes: 90));
    await app.play(tester);

    expect(find.text('Sleep timer · 90 min'), findsOneWidget);
    for (final key in [
      for (final scape in twoScapes.keys) 'soundscape-$scape',
      'playStop',
      'openTimer',
      'openAdjust',
    ]) {
      expect(_key(key).hitTestable(), findsOneWidget, reason: key);
    }
    expect(_bodyScroll(tester).maxScrollExtent, 0);
  });

  testWidgets('the main screen fits 393 × 780 dp for every real soundscape', (
    tester,
  ) async {
    final app = AppHarness(catalog: realCatalog());
    await app.pump(tester);
    app.settings.setSleepTimer(const Duration(minutes: 90));
    await app.play(tester);

    for (final id in soundscapeIds) {
      app.settings.selectSoundscape(id);
      await tester.pump();

      expect(_text(tester, 'timerEnd'), startsWith('Ends at'), reason: id);
      for (final key in [
        for (final scape in soundscapeIds) 'soundscape-$scape',
        'playStop',
        'openTimer',
        'openAdjust',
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
    final app = AppHarness(catalog: realCatalog());
    await app.pump(tester);

    for (final id in soundscapeIds) {
      app.settings.selectSoundscape(id);
      await tester.pump();

      expect(tester.takeException(), isNull, reason: id);
      for (final identifier in [
        for (final scape in soundscapeIds) 'soundscape-$scape',
        'playStop',
        'openTimer',
        'openAdjust',
      ]) {
        expect(
          find.bySemanticsIdentifier(identifier),
          findsOneWidget,
          reason: '$id $identifier',
        );
      }
      expect(_key('playStop').hitTestable(), findsOneWidget, reason: id);
    }
    semantics.dispose();
  });

  testWidgets('the header shows the lockup with the fiatsonus label and '
      'keeps the long press', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = AppHarness();
    await app.pump(tester);

    expect(find.bySemanticsLabel('fiatsonus'), findsOneWidget);
    final title = tester.getRect(_key('appTitle'));
    expect(title.width, greaterThanOrEqualTo(48));
    expect(title.height, greaterThanOrEqualTo(48));
    semantics.dispose();
  });

  testWidgets('the playing dot shows only while playing', (tester) async {
    final app = AppHarness();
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
      final app = AppHarness();
      await app.pump(tester);
      await expectGuidelines(tester);
      semantics.dispose();
    });

    testWidgets('guidelines pass while playing with a countdown', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness();
      await app.pump(tester);
      app.settings.setSleepTimer(const Duration(minutes: 30));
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
      final app = AppHarness();
      await app.pump(tester);

      for (final id in [
        for (final scape in twoScapes.keys) 'soundscape-$scape',
        'playStop',
        'openTimer',
        'openAdjust',
      ]) {
        expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
      }
      semantics.dispose();
    });

    testWidgets('every real soundscape tile identifier is in the semantics '
        'tree', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      for (final id in [
        for (final scape in soundscapeIds) 'soundscape-$scape',
      ]) {
        expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
      }
      semantics.dispose();
    });
  });
}
