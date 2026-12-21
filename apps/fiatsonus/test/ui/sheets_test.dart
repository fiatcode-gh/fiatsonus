import 'package:fiatsonus/src/playback/sleep_timer.dart';
import 'package:fiatsonus/src/playback/soundscape_names.dart';
import 'package:fiatsonus/src/ui/app_theme.dart';
import 'package:fiatsonus/src/ui/choice_grid.dart';
import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';

Finder _key(String key) => find.byKey(Key(key));

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(_key(key)).data!;

ChoiceTile _tile(WidgetTester tester, String key) =>
    tester.widget<ChoiceTile>(_key(key));

Slider _slider(WidgetTester tester, String id) =>
    tester.widget<Slider>(_key('param-$id'));

final List<String> _timerKeys = [
  for (final c in kSleepTimerChoices) 'timer-${c.inMinutes}',
];

/// The open sheet's vertical scrollable.
final Finder _sheetScrollable = find.descendant(
  of: find.byType(BottomSheet),
  matching: find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  ),
);

/// Text [text] inside the open sheet.
Finder _inSheet(String text) =>
    find.descendant(of: find.byType(BottomSheet), matching: find.text(text));

/// Closes the open sheet as the system back does.
Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// Opens the timer sheet and chooses [minutes], which closes it.
Future<void> _chooseTimer(
  WidgetTester tester,
  AppHarness app,
  int minutes,
) async {
  await app.openTimer(tester);
  await tester.tap(_key('timer-$minutes'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// Text [text] inside the control keyed [id].
Finder _inControl(String id, String text) =>
    find.descendant(of: _key(id), matching: find.text(text));

/// The colour of the text [text] inside the control keyed [id].
Color? _textColor(WidgetTester tester, String id, String text) =>
    tester.widget<Text>(_inControl(id, text)).style?.color;

/// The icon inside the control keyed [id].
Icon _controlIcon(WidgetTester tester, String id) => tester.widget<Icon>(
  find.descendant(of: _key(id), matching: find.byType(Icon)),
);

/// Expects the control identified [id] to be one button node labelled
/// [spoken]: the identifier sits on a container (Android's resource-id) and
/// the button is its only child node.
void _expectControlNode(WidgetTester tester, String id, String spoken) {
  final container = tester.getSemantics(find.bySemanticsIdentifier(id));
  expect(container.identifier, id);
  final children = <SemanticsNode>[];
  container.visitChildren((child) {
    children.add(child);
    return true;
  });
  expect(
    children.single,
    isSemantics(label: spoken, isButton: true, hasTapAction: true),
  );
}

void main() {
  group('controls', () {
    testWidgets('the timer control shows the choice; amber marks a set timer', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness();
      await app.pump(tester);
      final scheme = Theme.of(tester.element(_key('openTimer'))).colorScheme;

      expect(find.byType(OutlinedButton), findsNothing);
      final off = _controlIcon(tester, 'openTimer');
      expect(off.icon, Icons.timer_outlined);
      expect(off.color, scheme.onSurfaceVariant);
      expect(_inControl('openTimer', 'Sleep timer'), findsOneWidget);
      expect(_textColor(tester, 'openTimer', 'Off'), scheme.onSurface);
      _expectControlNode(tester, 'openTimer', 'Sleep timer, Off');

      await _chooseTimer(tester, app, 30);
      expect(_textColor(tester, 'openTimer', '30 min'), scheme.primary);
      expect(_controlIcon(tester, 'openTimer').color, scheme.primary);
      _expectControlNode(tester, 'openTimer', 'Sleep timer, 30 minutes');
      semantics.dispose();
    });

    testWidgets('the adjust control says whether the sound is at its '
        'defaults', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness(
        stored: '{"v":1,"soundscape":"ocean","timerMinutes":0,"params":{}}',
      );
      await app.pump(tester);
      final scheme = Theme.of(tester.element(_key('openAdjust'))).colorScheme;

      expect(_textColor(tester, 'openAdjust', 'Default'), scheme.onSurface);
      final icon = _controlIcon(tester, 'openAdjust');
      expect(icon.icon, Icons.tune);
      expect(icon.color, scheme.onSurfaceVariant);
      _expectControlNode(tester, 'openAdjust', 'Adjust sound, Default');

      app.settings.setParam('depth', 0.5);
      await tester.pump();
      expect(_textColor(tester, 'openAdjust', 'Custom'), scheme.onSurface);
      _expectControlNode(tester, 'openAdjust', 'Adjust sound, Custom');

      app.settings.resetParams();
      await tester.pump();
      expect(_inControl('openAdjust', 'Default'), findsOneWidget);
      _expectControlNode(tester, 'openAdjust', 'Adjust sound, Default');
      semantics.dispose();
    });

    testWidgets('back closes a sheet', (tester) async {
      final app = AppHarness();
      await app.pump(tester);
      await app.openAdjust(tester);
      expect(_key('resetParams'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(_key('resetParams'), findsNothing);
      expect(_key('openAdjust').hitTestable(), findsOneWidget);
    });
  });

  group('timer sheet', () {
    testWidgets('choosing a timer closes the sheet', (tester) async {
      final app = AppHarness();
      await app.pump(tester);
      await app.openTimer(tester);

      await tester.tap(_key('timer-30'));
      await tester.pumpAndSettle();

      expect(_key('timer-30'), findsNothing);
      expect(app.store.writes, hasLength(1));
      expect(_key('timerEnd'), findsNothing);
      expect(_inControl('openTimer', '30 min'), findsOneWidget);
    });

    testWidgets('the timer sheet holds the eight choices in two rows of '
        'four under its title', (tester) async {
      final app = AppHarness();
      await app.pump(tester);
      await app.openTimer(tester);

      expect(_inSheet('Sleep timer'), findsOneWidget);
      expectRows(tester, _timerKeys, 4);
    });

    testWidgets('8 choices in order with their labels and spoken labels', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness();
      await app.pump(tester);
      await app.openTimer(tester);

      expect(keysWithPrefix('timer-'), _timerKeys);
      Offset? previous;
      for (final (i, choice) in kSleepTimerChoices.indexed) {
        final key = _timerKeys[i];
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

    testWidgets('a choice is one TalkBack node with its name and state', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness();
      await app.pump(tester);
      await app.openTimer(tester);

      final node = tester.getSemantics(_key('timer-30'));
      expect(node.identifier, 'timer-30');
      expect(
        node,
        isSemantics(
          label: '30 minutes',
          isButton: true,
          hasSelectedState: true,
          isSelected: false,
          hasTapAction: true,
        ),
      );
      await tester.tap(_key('timer-30'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await app.openTimer(tester);
      expect(
        tester.getSemantics(_key('timer-30')),
        isSemantics(label: '30 minutes', isSelected: true),
      );
      semantics.dispose();
    });

    testWidgets('a choice set while idle starts with playback, then shows '
        'the end in 24 h', (tester) async {
      tester.platformDispatcher.alwaysUse24HourFormatTestValue = true;
      addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
      final app = AppHarness();
      await app.pump(tester);

      await _chooseTimer(tester, app, 30);
      expect(_key('timerEnd'), findsNothing);
      expect(_inControl('openTimer', '30 min'), findsOneWidget);
      expect(app.store.writes, hasLength(1));
      await app.openTimer(tester);
      expect(_tile(tester, 'timer-30').selected, isTrue);
      await _back(tester);

      await app.play(tester);
      expect(_text(tester, 'timerEnd'), 'Ends at 23:30');
    });

    testWidgets('the end time follows the 12 h setting', (tester) async {
      tester.platformDispatcher.alwaysUse24HourFormatTestValue = false;
      addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
      final app = AppHarness();
      await app.pump(tester);

      await _chooseTimer(tester, app, 30);
      await app.play(tester);
      expect(_text(tester, 'timerEnd'), 'Ends at 11:30 PM');
    });

    testWidgets('Off removes the end line', (tester) async {
      final app = AppHarness();
      await app.pump(tester);
      await _chooseTimer(tester, app, 30);
      await app.play(tester);

      await _chooseTimer(tester, app, 0);
      expect(_key('timerEnd'), findsNothing);
      expect(app.rig.handler.sleepTimerEnd.value, isNull);
    });

    testWidgets('at 1.0× each choice centres its content', (tester) async {
      final app = AppHarness();
      await app.pump(tester);
      await _chooseTimer(tester, app, 30);
      await app.openTimer(tester);

      for (final (i, choice) in kSleepTimerChoices.indexed) {
        final key = _timerKeys[i];
        final tile = tester.getRect(_key(key));
        final label = tester.getRect(
          find.descendant(
            of: _key(key),
            matching: find.text(sleepTimerLabel(choice)),
          ),
        );
        final dot = find.descendant(
          of: _key(key),
          matching: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.decoration is BoxDecoration &&
                (w.decoration as BoxDecoration).shape == BoxShape.circle,
          ),
        );
        if (choice.inMinutes == 30) {
          final group = tester.getRect(dot).expandToInclude(label);
          expect(
            group.center.dx,
            moreOrLessEquals(tile.center.dx, epsilon: 0.5),
            reason: key,
          );
        } else {
          expect(dot, findsNothing, reason: key);
          expect(
            label.center.dx,
            moreOrLessEquals(tile.center.dx, epsilon: 0.5),
            reason: key,
          );
        }
      }
    });

    testWidgets('choosing the selected choice sets it again', (tester) async {
      final app = AppHarness();
      await app.pump(tester);
      await _chooseTimer(tester, app, 15);

      await app.openTimer(tester);
      expect(_tile(tester, 'timer-15').selected, isTrue);
      await tester.tap(_key('timer-15'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(app.store.writes, hasLength(2));
      await app.openTimer(tester);
      expect(_tile(tester, 'timer-15').selected, isTrue);
    });
  });

  group('adjust sheet', () {
    testWidgets('the adjust sheet is titled with the soundscape and holds its '
        'sliders and Reset', (tester) async {
      final app = AppHarness();
      await app.pump(tester);

      await app.openAdjust(tester);
      expect(_inSheet('Waterfall'), findsOneWidget);
      expect(keysWithPrefix('param-'), [
        for (final spec in twoScapes['waterfall']!) 'param-${spec.id}',
      ]);
      expect(_key('resetParams'), findsOneWidget);
      await _back(tester);

      app.settings.selectSoundscape('ocean');
      await tester.pump();
      await app.openAdjust(tester);
      expect(_inSheet(soundscapeName('ocean')), findsOneWidget);
      expect(keysWithPrefix('param-'), ['param-depth']);
      expect(_slider(tester, 'depth').value, 0.3);
      expect(_key('resetParams'), findsOneWidget);
    });

    testWidgets('one slider per param at its stored value with its label', (
      tester,
    ) async {
      final app = AppHarness();
      await app.pump(tester);
      await app.openAdjust(tester);

      final specs = twoScapes['waterfall']!;
      expect(keysWithPrefix('param-'), [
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

    testWidgets('a drag sends params live, writes once at its end and keeps '
        'the sheet open', (tester) async {
      final app = AppHarness();
      await app.pump(tester);
      await app.openAdjust(tester);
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
      await tester.pump(const Duration(milliseconds: 400));
      expect(_key('resetParams').hitTestable(), findsOneWidget);
    });

    testWidgets('slider semantics: label, percent value, increase writes '
        'once', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness();
      await app.pump(tester);
      await app.openAdjust(tester);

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
      final app = AppHarness();
      await app.pump(tester);
      await app.play(tester);
      await app.openAdjust(tester);
      app.rig.engine.params.clear();

      await tester.tap(_key('resetParams'));
      await tester.pump();

      final specs = twoScapes['waterfall']!;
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
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);
      app.settings.selectSoundscape('forest');
      await tester.pump();
      await app.openAdjust(tester);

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
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);
      app.settings.selectSoundscape('city');
      await tester.pump();
      await app.openAdjust(tester);

      await tester.drag(_key('param-traffic'), const Offset(120, 0));
      await tester.pump();
      expect(_slider(tester, 'traffic').value, greaterThan(0.4));

      await tester.tap(_key('resetParams'));
      await tester.pump();

      expect(_slider(tester, 'traffic').value, 0.4);
      expect(_slider(tester, 'distance').value, 0.6);
      expect(_slider(tester, 'time').value, 0.5);
    });

    testWidgets('at 1.0× each slider label sits above its full-width slider, '
        'aligned with its track and closer to it than to the slider '
        'before', (tester) async {
      final app = AppHarness();
      await app.pump(tester);
      await app.openAdjust(tester);
      final sheet = tester.getRect(_sheetScrollable);

      double? previousTrack;
      for (final spec in twoScapes['waterfall']!) {
        final label = tester.getRect(find.text(spec.label));
        final slider = tester.getRect(_key('param-${spec.id}'));
        final track = slider.center.dy;
        expect(slider.left, sheet.left + AppSpace.l, reason: spec.label);
        expect(slider.right, sheet.right - AppSpace.l, reason: spec.label);
        expect(slider.height, greaterThanOrEqualTo(40), reason: spec.label);
        expect(label.bottom, lessThanOrEqualTo(slider.top), reason: spec.label);
        expect(
          label.left,
          moreOrLessEquals(slider.left + AppSize.sliderOverlay, epsilon: 0.5),
          reason: spec.label,
        );
        final own = track - label.bottom;
        expect(own, lessThanOrEqualTo(20), reason: spec.label);
        if (previousTrack != null) {
          expect(
            label.top - previousTrack,
            greaterThanOrEqualTo(own + 8),
            reason: spec.label,
          );
        }
        previousTrack = track;
      }
    });

    testWidgets('Reset is a quiet restart button', (tester) async {
      final app = AppHarness();
      await app.pump(tester);
      await app.openAdjust(tester);
      final scheme = Theme.of(tester.element(_key('resetParams'))).colorScheme;

      Color? paintedColor(Finder finder) => tester
          .renderObject<RenderParagraph>(
            find.descendant(of: finder, matching: find.byType(RichText)),
          )
          .text
          .style
          ?.color;

      final icon = find.descendant(
        of: _key('resetParams'),
        matching: find.byIcon(Icons.restart_alt),
      );
      expect(tester.getSize(icon), const Size.square(18));
      expect(paintedColor(icon), scheme.onSurfaceVariant);
      expect(
        paintedColor(
          find.descendant(
            of: _key('resetParams'),
            matching: find.text('Reset to defaults'),
          ),
        ),
        scheme.onSurfaceVariant,
      );
    });

    testWidgets('the Ocean adjust sheet fits 393 × 780 without scrolling', (
      tester,
    ) async {
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);
      app.settings.selectSoundscape('ocean');
      await tester.pump();
      await app.openAdjust(tester);

      for (final key in [
        for (final spec in app.catalog['ocean']!) 'param-${spec.id}',
        'resetParams',
      ]) {
        expect(_key(key).hitTestable(), findsOneWidget, reason: key);
      }
      expect(
        tester
            .state<ScrollableState>(_sheetScrollable)
            .position
            .maxScrollExtent,
        0,
      );
    });
  });

  testWidgets('launching with stored settings does not play', (tester) async {
    final app = AppHarness(
      stored:
          '{"v":1,"soundscape":"ocean","timerMinutes":30,'
          '"params":{"ocean":{"depth":0.9}}}',
    );
    await app.pump(tester);
    await tester.pump(const Duration(seconds: 1));

    expect(app.rig.engine.ops, isEmpty);
    expect(_key('status'), findsNothing);
    expect(
      tester
          .widget<Semantics>(
            find.ancestor(
              of: _key('soundscape-ocean'),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Semantics &&
                    w.properties.identifier == 'soundscape-ocean',
              ),
            ),
          )
          .properties
          .selected,
      isTrue,
    );
    expect(_inControl('openTimer', '30 min'), findsOneWidget);
    await app.openAdjust(tester);
    expect(_slider(tester, 'depth').value, 0.9);
  });

  testWidgets('2.0× text: both sheets show every target without overflow', (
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
      // At 2.0× the main screen scrolls: bring the control into view first.
      await tester.ensureVisible(_key('openAdjust'));
      await tester.pump();
      await app.openAdjust(tester);

      expect(tester.takeException(), isNull, reason: id);
      final specs = app.catalog[id]!;
      for (final spec in specs) {
        expect(
          tester.getBottomLeft(find.text(spec.label)).dy,
          lessThanOrEqualTo(tester.getTopLeft(_key('param-${spec.id}')).dy),
          reason: '$id ${spec.label} sits above its slider',
        );
      }
      for (final identifier in [
        for (final spec in specs) 'param-${spec.id}',
        'resetParams',
      ]) {
        expect(
          find.bySemanticsIdentifier(identifier),
          findsOneWidget,
          reason: '$id $identifier',
        );
      }
      final last = _key('param-${specs.last.id}');
      await tester.ensureVisible(last);
      await tester.pump();
      expect(last.hitTestable(), findsOneWidget, reason: id);
      await _back(tester);
    }

    await tester.ensureVisible(_key('openTimer'));
    await tester.pump();
    await app.openTimer(tester);
    expect(tester.takeException(), isNull);
    for (final identifier in _timerKeys) {
      expect(
        find.bySemanticsIdentifier(identifier),
        findsOneWidget,
        reason: identifier,
      );
    }
    semantics.dispose();
  });

  group('accessibility', () {
    Future<void> expectGuidelines(WidgetTester tester) async {
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }

    testWidgets('guidelines pass with each sheet open', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness();
      await app.pump(tester);

      await app.openTimer(tester);
      await expectGuidelines(tester);
      await _back(tester);

      await app.openAdjust(tester);
      await expectGuidelines(tester);
      semantics.dispose();
    });

    testWidgets('every sheet target is in the semantics tree', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      await app.openTimer(tester);
      for (final id in _timerKeys) {
        expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
      }
      await _back(tester);

      for (final scape in ['waterfall', 'city']) {
        app.settings.selectSoundscape(scape);
        await tester.pump();
        await app.openAdjust(tester);
        for (final id in [
          for (final spec in app.catalog[scape]!) 'param-${spec.id}',
          'resetParams',
        ]) {
          expect(
            find.bySemanticsIdentifier(id),
            findsOneWidget,
            reason: '$scape $id',
          );
        }
        await _back(tester);
      }
      semantics.dispose();
    });
  });
}
