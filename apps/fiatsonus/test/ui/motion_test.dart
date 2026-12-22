import 'package:fiatsonus/src/engine/engine_protocol.dart';
import 'package:fiatsonus/src/ui/app_theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';

Finder _key(String key) => find.byKey(Key(key));

FilledButton _playStop(WidgetTester tester) =>
    tester.widget<FilledButton>(_key('playStop'));

/// The round Play/Stop's ring alpha.
double _ringAlpha(WidgetTester tester) =>
    _playStop(tester).style!.side!.resolve({})!.color.a;

/// The drawn dot (not its 48 dp target) of soundscape [id].
Size _dotSize(WidgetTester tester, String id) {
  final center = find.descendant(
    of: _key('soundscape-$id'),
    matching: find.byType(Center),
  );
  return (tester.renderObject(center) as RenderPositionedBox).child!.size;
}

double _page(WidgetTester tester) =>
    tester.widget<PageView>(find.byType(PageView)).controller!.page!;

void _reduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

void _expectNoFrames(WidgetTester tester, String when) {
  expect(
    SchedulerBinding.instance.transientCallbackCount,
    0,
    reason: 'tickers $when',
  );
  expect(tester.binding.hasScheduledFrame, isFalse, reason: 'frame $when');
}

void main() {
  testWidgets('Play/Stop animates its ring', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = AppHarness(catalog: realCatalog());
    await app.pump(tester);

    await app.play(tester);
    await tester.pump(AppMotion.medium ~/ 2);

    final alpha = _ringAlpha(tester);
    expect(alpha, greaterThan(AppPlay.ringIdleAlpha));
    expect(alpha, lessThan(AppPlay.ringPlayingAlpha));
    final scheme = Theme.of(tester.element(_key('playStop'))).colorScheme;
    expect(
      _playStop(tester).style!.backgroundColor!.resolve({}),
      scheme.surfaceContainer,
    );
    expect(find.bySemanticsLabel('Stop'), findsOneWidget);
    expect(find.bySemanticsLabel('Play'), findsNothing);
    semantics.dispose();
  });

  testWidgets('reduced motion: Play/Stop takes its state on the first frame', (
    tester,
  ) async {
    _reduceMotion(tester);
    final app = AppHarness(catalog: realCatalog());
    await app.pump(tester);

    await app.play(tester);

    expect(
      _ringAlpha(tester),
      moreOrLessEquals(AppPlay.ringPlayingAlpha, epsilon: 1e-6),
    );
    expect(
      find.descendant(of: _key('playStop'), matching: find.byType(Icon)),
      findsOneWidget,
    );
  });

  testWidgets('the selected dot grows', (tester) async {
    final app = AppHarness(catalog: realCatalog());
    await app.pump(tester);

    await tester.tap(_key('soundscape-ocean'));
    await tester.pump();
    await tester.pump(AppMotion.short ~/ 2);

    final width = _dotSize(tester, 'ocean').width;
    expect(width, greaterThan(AppSize.dot));
    expect(width, lessThan(AppSize.dotSelectedWidth));

    await tester.pumpAndSettle();
    expect(_dotSize(tester, 'ocean').width, AppSize.dotSelectedWidth);
    expect(_dotSize(tester, 'waterfall').width, AppSize.dot);
  });

  testWidgets(
    'reduced motion: the dot and the page take their state on the first frame',
    (tester) async {
      _reduceMotion(tester);
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);

      await tester.tap(_key('soundscape-ocean'));
      await tester.pump();

      expect(_dotSize(tester, 'ocean').width, AppSize.dotSelectedWidth);
      expect(_dotSize(tester, 'waterfall').width, AppSize.dot);
      expect(_page(tester), 1);
    },
  );

  testWidgets('reduced motion: a sheet opens in one frame', (tester) async {
    _reduceMotion(tester);
    final app = AppHarness(catalog: realCatalog());
    await app.pump(tester);

    await tester.tap(_key('openAdjust'));
    await tester.pump();

    expect(_key('resetParams').hitTestable(), findsOneWidget);
    final top = tester.getRect(find.byType(BottomSheet)).top;
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(BottomSheet)).top, top);
  });

  testWidgets('idle: no frames once settled', (tester) async {
    final app = AppHarness(catalog: realCatalog());
    await app.pump(tester);
    await tester.pumpAndSettle();
    _expectNoFrames(tester, 'at launch');

    await tester.tap(_key('openTimer'));
    await tester.pumpAndSettle();
    expect(_key('timer-30'), findsOneWidget);
    await tester.tapAt(const Offset(196, 40));
    await tester.pumpAndSettle();
    expect(_key('timer-30'), findsNothing);
    _expectNoFrames(tester, 'after the timer sheet');

    await tester.tap(_key('soundscape-ocean'));
    await tester.pumpAndSettle();
    _expectNoFrames(tester, 'after a dot tap');
  });

  testWidgets('after Stop the screen settles', (tester) async {
    final app = AppHarness(catalog: realCatalog());
    await app.pump(tester);
    await app.play(tester);
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(_key('playStop'));
    await tester.pump();
    app.rig.engine.push(const EngineStateChanged(playing: false));
    await tester.pumpAndSettle();

    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  });

  testWidgets(
    "the debug page's stadium button keeps one Text while it animates",
    (tester) async {
      final app = AppHarness(catalog: realCatalog());
      await app.pump(tester);
      await tester.longPress(_key('appTitle'));
      await tester.pumpAndSettle();

      await app.play(tester);
      await tester.pump(AppMotion.medium ~/ 2);

      final texts = find.descendant(
        of: _key('playStop'),
        matching: find.byType(Text),
      );
      expect(texts, findsOneWidget);
      expect(tester.widget<Text>(texts).data, 'Stop');
    },
  );
}
