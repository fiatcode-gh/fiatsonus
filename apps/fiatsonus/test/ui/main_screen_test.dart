import 'package:fiatsonus/src/engine/device_sink.dart';
import 'package:fiatsonus/src/engine/engine_protocol.dart';
import 'package:fiatsonus/src/playback/soundscape_names.dart';
import 'package:fiatsonus/src/ui/app_theme.dart';
import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/fake_engine_client.dart';

Finder _key(String key) => find.byKey(Key(key));

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(_key(key)).data!;

Slider _slider(WidgetTester tester, String id) =>
    tester.widget<Slider>(_key('param-$id'));

/// The `Semantics` that makes the page dot of [id] one TalkBack node.
Semantics _dot(WidgetTester tester, String id) => tester.widget<Semantics>(
  find.ancestor(
    of: _key('soundscape-$id'),
    matching: find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.identifier == 'soundscape-$id',
    ),
  ),
);

/// Whether the page dot of [id] marks the selected soundscape.
bool _dotSelected(WidgetTester tester, String id) =>
    _dot(tester, id).properties.selected!;

/// Text [text] on the hero's visible page (not its hidden sizer copies).
Finder _inHero(String text) =>
    find.descendant(of: find.byType(PageView), matching: find.text(text));

/// The page the hero shows.
double _page(WidgetTester tester) =>
    tester.widget<PageView>(find.byType(PageView)).controller!.page!;

final Finder _bodyScrollable = find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

/// The main screen's vertical scroll position.
ScrollPosition _bodyScroll(WidgetTester tester) =>
    tester.state<ScrollableState>(_bodyScrollable).position;

/// Lets a page change run to its end with bounded pumps, so it also works
/// while the wave moves.
Future<void> _pumpPage(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(AppMotion.page + const Duration(milliseconds: 50));
  await tester.pump();
}

/// The only child node of the semantics container identified [identifier].
SemanticsNode _onlyChild(WidgetTester tester, String identifier) {
  final container = tester.getSemantics(find.bySemanticsIdentifier(identifier));
  expect(container.identifier, identifier);
  final children = <SemanticsNode>[];
  container.visitChildren((child) {
    children.add(child);
    return true;
  });
  return children.single;
}

/// The round Play/Stop's style, resolved for its resting state.
({Color? fill, Color? icon, BorderSide? side, OutlinedBorder? shape})
_playStyle(WidgetTester tester) {
  final style = tester.widget<FilledButton>(_key('playStop')).style!;
  return (
    fill: style.backgroundColor!.resolve({}),
    icon: style.foregroundColor!.resolve({}),
    side: style.side!.resolve({}),
    shape: style.shape!.resolve({}),
  );
}

/// The icon the round Play/Stop shows.
Finder get _playIcon =>
    find.descendant(of: _key('playStop'), matching: find.byType(Icon));

/// The engine calls made since [from].
List<EngineCall> _callsSince(AppHarness app, int from) =>
    app.rig.engine.calls.sublist(from);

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
      expect(_dot(tester, 'waterfall').properties.label, 'Waterfall');
      expect(_dot(tester, 'ocean').properties.label, soundscapeName('ocean'));
      expect(_dotSelected(tester, 'waterfall'), isTrue);
      expect(_dotSelected(tester, 'ocean'), isFalse);
      expect(_inHero('Waterfall'), findsOneWidget);
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('tapping a soundscape while idle switches the sliders', (
      tester,
    ) async {
      final app = AppHarness();
      await app.pump(tester);

      await tester.tap(_key('soundscape-ocean'));
      await _pumpPage(tester);

      expect(app.settings.soundscapeId, 'ocean');
      expect(_dotSelected(tester, 'ocean'), isTrue);
      await app.openAdjust(tester);
      expect(keysWithPrefix('param-'), ['param-depth']);
      expect(find.text('Depth'), findsOneWidget);
      expect(_slider(tester, 'depth').value, 0.3);
      expect(app.store.writes, hasLength(1));
    });

    testWidgets('the dots stay enabled without a hint while playing and '
        'stopping', (tester) async {
      final app = AppHarness();
      await app.pump(tester);

      await app.play(tester);
      for (final id in ['waterfall', 'ocean']) {
        expect(
          tester.widget<InkResponse>(_key('soundscape-$id')).onTap,
          isNotNull,
          reason: id,
        );
      }
      expect(find.text(_hint), findsNothing);

      await tester.tap(_key('playStop'));
      await tester.pump();
      expect(app.rig.phase.name, 'stopping');
      await tester.tap(_key('soundscape-ocean'));
      await _pumpPage(tester);
      expect(app.settings.soundscapeId, 'ocean');
      expect(_dotSelected(tester, 'ocean'), isTrue);
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('tapping a soundscape while playing crossfades to it', (
      tester,
    ) async {
      final app = AppHarness();
      await app.pump(tester);
      await app.play(tester);

      await tester.tap(_key('soundscape-ocean'));
      await _pumpPage(tester);

      expect(_dotSelected(tester, 'ocean'), isTrue);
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
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      expect(keysWithPrefix('soundscape-'), [
        for (final id in soundscapeIds) 'soundscape-$id',
      ]);
    });

    testWidgets('tapping Forest selects Forest', (tester) async {
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      await tester.tap(_key('soundscape-forest'));
      await _pumpPage(tester);

      expect(app.settings.soundscapeId, 'forest');
      expect(_dotSelected(tester, 'forest'), isTrue);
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
      await _pumpPage(tester);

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
      await _pumpPage(tester);

      expect(app.settings.soundscapeId, 'city');
      expect(_dotSelected(tester, 'city'), isTrue);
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
      await _pumpPage(tester);

      expect(_text(tester, 'status'), 'Playing');
      final calls = app.rig.engine.calls;
      expect(calls.sublist(calls.length - 2), [
        (op: 'stop', soundscapeId: 'waterfall', fade: kSwitchOutFade),
        (op: 'start', soundscapeId: 'city', fade: kSwitchInFade),
      ]);
    });
  });

  group('hero', () {
    testWidgets("the hero shows the selected soundscape's name and "
        'description', (tester) async {
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      for (final (i, id) in soundscapeIds.indexed) {
        app.settings.selectSoundscape(id);
        await _pumpPage(tester);

        expect(_inHero(soundscapeName(id)), findsOneWidget, reason: id);
        expect(_inHero(soundscapeDescription(id)), findsOneWidget, reason: id);
        expect(
          find.text('SOUNDSCAPE ${i + 1} / ${soundscapeIds.length}'),
          findsOneWidget,
          reason: id,
        );
      }
    });

    testWidgets('a swipe selects the next soundscape once', (tester) async {
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();

      expect(app.settings.soundscapeId, 'ocean');
      expect(app.store.writes, hasLength(1));
      expect(_dotSelected(tester, 'ocean'), isTrue);
      expect(_dotSelected(tester, 'waterfall'), isFalse);
      expect(find.text('SOUNDSCAPE 2 / 5'), findsOneWidget);
    });

    testWidgets('a drag released before half a page selects nothing', (
      tester,
    ) async {
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      await tester.drag(find.byType(PageView), const Offset(-80, 0));
      await tester.pumpAndSettle();

      expect(app.settings.soundscapeId, 'waterfall');
      expect(app.store.writes, isEmpty);
      expect(_page(tester), 0);
    });

    testWidgets('a swipe while playing crossfades once', (tester) async {
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);
      await app.play(tester);
      final from = app.rig.engine.calls.length;

      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      // The first frame starts the settling animation; the second ends it.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(_callsSince(app, from), [
        (op: 'stop', soundscapeId: 'waterfall', fade: kSwitchOutFade),
        (op: 'start', soundscapeId: 'ocean', fade: kSwitchInFade),
      ]);
      expect(_text(tester, 'status'), 'Playing');
    });

    testWidgets('a dot tap selects and the hero follows', (tester) async {
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      await tester.tap(_key('soundscape-city'));
      await tester.pumpAndSettle();

      expect(app.settings.soundscapeId, 'city');
      expect(app.store.writes, hasLength(1));
      expect(_page(tester), 4);
      expect(_inHero('City'), findsOneWidget);
    });

    testWidgets('a dot tap while playing crossfades once; the pages passed on '
        'the way select nothing', (tester) async {
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);
      await app.play(tester);
      final from = app.rig.engine.calls.length;

      await tester.tap(_key('soundscape-city'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 45));
      }

      expect(_callsSince(app, from), [
        (op: 'stop', soundscapeId: 'waterfall', fade: kSwitchOutFade),
        (op: 'start', soundscapeId: 'city', fade: kSwitchInFade),
      ]);
      expect(_page(tester), 4);
      expect(app.store.writes, hasLength(1));
    });

    testWidgets('an outside change moves the hero', (tester) async {
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      app.settings.selectSoundscape('stream');
      await _pumpPage(tester);

      expect(_page(tester), 2);
      expect(_inHero('Stream'), findsOneWidget);
      expect(app.store.writes, hasLength(1));
    });

    testWidgets('reduced motion: a dot tap jumps', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      await tester.tap(_key('soundscape-forest'));
      await tester.pump();

      expect(_page(tester), 3);
      expect(app.settings.soundscapeId, 'forest');
      expect(app.store.writes, hasLength(1));
    });

    testWidgets('a dot is one TalkBack node with its name and state', (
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
      await _pumpPage(tester);
      expect(
        tester.getSemantics(_key('soundscape-ocean')),
        isSemantics(label: 'Ocean', isSelected: true),
      );
      for (final id in soundscapeIds) {
        final size = tester.getSize(_key('soundscape-$id'));
        expect(size.width, greaterThanOrEqualTo(48), reason: id);
        expect(size.height, greaterThanOrEqualTo(48), reason: id);
      }
      semantics.dispose();
    });
  });

  testWidgets('the round Play/Stop is a ringed dark disc in both states', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final app = AppHarness();
    await app.pump(tester);
    final scheme = Theme.of(tester.element(_key('playStop'))).colorScheme;

    expect(tester.getSize(_key('playStop')), const Size.square(88));
    final idle = _playStyle(tester);
    expect(idle.fill, scheme.surfaceContainer);
    expect(idle.icon, scheme.primary);
    expect(idle.side!.width, 1.5);
    expect(idle.side!.color, scheme.primary.withValues(alpha: 0.6));
    expect(idle.shape, isA<CircleBorder>());
    expect(tester.widget<Icon>(_playIcon).icon, Icons.play_arrow_rounded);
    expect(tester.getSize(_playIcon), const Size.square(40));
    expect(
      _onlyChild(tester, 'playStop'),
      isSemantics(label: 'Play', isButton: true, hasTapAction: true),
    );

    await app.play(tester);
    // The transition ends; the next frame drops the outgoing Play icon.
    await tester.pump(AppMotion.medium + const Duration(milliseconds: 50));
    await tester.pump();
    final playing = _playStyle(tester);
    expect(playing.fill, scheme.surfaceContainer);
    expect(playing.icon, scheme.primary);
    expect(playing.side!.width, 1.5);
    expect(playing.side!.color, scheme.primary.withValues(alpha: 0.9));
    expect(tester.widget<Icon>(_playIcon).icon, Icons.stop_rounded);
    expect(
      _onlyChild(tester, 'playStop'),
      isSemantics(label: 'Stop', isButton: true, hasTapAction: true),
    );
    expect(find.bySemanticsLabel('Play'), findsNothing);
    semantics.dispose();
  });

  testWidgets('the status line is hidden while idle and nothing moves when '
      'playback starts', (tester) async {
    final app = AppHarness();
    await app.pump(tester);
    app.settings.setSleepTimer(const Duration(minutes: 30));
    await tester.pump();

    expect(_key('status'), findsNothing);
    expect(_key('timerEnd'), findsNothing);
    expect(find.text('Ready'), findsNothing);
    expect(find.text('Starts with playback'), findsNothing);
    final playTop = tester.getRect(_key('playStop')).top;
    final timerTop = tester.getRect(_key('openTimer')).top;

    await app.play(tester);
    expect(_text(tester, 'status'), 'Playing');
    expect(_text(tester, 'timerEnd'), startsWith('Ends at'));
    expect(tester.getRect(_key('playStop')).top, playTop);
    expect(tester.getRect(_key('openTimer')).top, timerTop);

    await tester.tap(_key('playStop'));
    await tester.pump();
    expect(_text(tester, 'status'), 'Fading out');
    app.rig.engine.push(const EngineStateChanged(playing: false));
    await tester.pump();
    expect(_key('status'), findsNothing);
    expect(tester.getRect(_key('playStop')).top, playTop);
    expect(tester.getRect(_key('openTimer')).top, timerTop);
  });

  testWidgets('an error shows while idle', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = AppHarness();
    await app.pump(tester);
    await app.play(tester);

    app.rig.engine.push(const EngineError('sink failed'));
    await tester.pump();

    expect(find.bySemanticsLabel('Play'), findsOneWidget);
    expect(_key('status'), findsNothing);
    expect(_text(tester, 'statusError'), 'sink failed');
    semantics.dispose();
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
    expect(_key('openTimer'), findsOneWidget);
  });

  testWidgets('the main screen fits 393 × 780 for every soundscape', (
    tester,
  ) async {
    tester.platformDispatcher.alwaysUse24HourFormatTestValue = false;
    addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
    final app = AppHarness(catalog: realCatalog());
    await app.pump(tester);
    app.settings.setSleepTimer(const Duration(minutes: 90));
    await app.play(tester);
    expect(
      find.descendant(of: _key('openTimer'), matching: find.text('90 min')),
      findsOneWidget,
    );

    final playTops = <double>{};
    for (final id in soundscapeIds) {
      app.settings.selectSoundscape(id);
      await _pumpPage(tester);

      expect(_bodyScroll(tester).maxScrollExtent, 0, reason: id);
      for (final key in [
        for (final scape in soundscapeIds) 'soundscape-$scape',
        'playStop',
        'openTimer',
        'openAdjust',
      ]) {
        expect(_key(key).hitTestable(), findsOneWidget, reason: '$id $key');
      }
      expect(
        tester.getRect(_key('openTimer')).top,
        tester.getRect(_key('openAdjust')).top,
        reason: id,
      );
      expect(_text(tester, 'timerEnd'), startsWith('Ends at'), reason: id);
      playTops.add(tester.getRect(_key('playStop')).top);
    }
    expect(playTops, hasLength(1));
  });

  testWidgets('no overflow at 2.0× for every soundscape', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();
    final app = AppHarness(catalog: realCatalog());
    await app.pump(tester);

    for (final id in soundscapeIds) {
      _bodyScroll(tester).jumpTo(0);
      app.settings.selectSoundscape(id);
      await _pumpPage(tester);

      expect(tester.takeException(), isNull, reason: id);
      final name = tester.getRect(_inHero(soundscapeName(id)));
      expect(name.left, greaterThanOrEqualTo(0), reason: id);
      expect(name.right, lessThanOrEqualTo(393), reason: id);
      for (final identifier in [
        for (final scape in soundscapeIds) 'soundscape-$scape',
        'soundscapeHero',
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
      await tester.ensureVisible(_key('openAdjust'));
      await tester.pump();
      expect(_key('openAdjust').hitTestable(), findsOneWidget, reason: id);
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

  group('wave and level', () {
    testWidgets('the wave moves only while playing', (tester) async {
      final app = AppHarness();
      await app.pump(tester);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);

      await app.play(tester);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(tester.binding.transientCallbackCount, greaterThan(0));

      await tester.tap(_key('playStop'));
      await tester.pump();
      app.rig.engine.push(const EngineStateChanged(playing: false));
      await tester.pump();
      await tester.pump(AppMotion.settle + const Duration(milliseconds: 100));
      await tester.pump();
      expect(app.rig.phase.name, 'idle');
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('the wave stops while the debug page covers it', (
      tester,
    ) async {
      final app = AppHarness();
      await app.pump(tester);
      await app.play(tester);
      expect(app.rig.engine.levelSwitches, [true]);

      await tester.longPress(_key('appTitle'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(_key('stats'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
      expect(app.rig.engine.levelSwitches, [true, false]);

      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      expect(app.rig.engine.levelSwitches, [true, false, true]);
    });

    testWidgets('no frame while the app is hidden', (tester) async {
      addTearDown(() {
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      });
      final app = AppHarness();
      await app.pump(tester);
      await app.play(tester);

      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();

      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(app.rig.engine.levelSwitches, [true, false]);
    });

    testWidgets('the level is on only while the playing wave can be seen', (
      tester,
    ) async {
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final app = AppHarness();
      final switches = app.rig.engine.levelSwitches;
      await app.pump(tester);
      expect(switches, isEmpty);

      await app.play(tester);
      expect(switches, [true]);
      app.rig.engine.push(const EngineLevel(-16));
      await tester.pump();
      expect(app.rig.handler.level.value, -16);

      await app.openTimer(tester);
      expect(_key('timer-30'), findsOneWidget);
      expect(switches, [true]);
      await tester.tapAt(const Offset(196, 40));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(_key('timer-30'), findsNothing);
      expect(switches, [true]);

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      await tester.pump();
      expect(switches, [true, false]);
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await tester.pump();
      expect(switches, [true, false, true]);

      await tester.tap(_key('playStop'));
      await tester.pump();
      app.rig.engine.push(const EngineStateChanged(playing: false));
      await tester.pump();
      expect(switches.last, isFalse);
      expect(app.rig.handler.level.value, isNull);
    });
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
      // Play turned into Stop: let the button finish its transition so the
      // settled colours are judged.
      await tester.pump(AppMotion.medium);
      await expectGuidelines(tester);
      semantics.dispose();
    });

    testWidgets('every device-script identifier is in the semantics tree', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      for (final id in [
        for (final scape in soundscapeIds) 'soundscape-$scape',
        'soundscapeHero',
        'playStop',
        'openTimer',
        'openAdjust',
      ]) {
        expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
      }
      semantics.dispose();
    });
  });
}
