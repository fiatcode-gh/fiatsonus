import 'dart:math' as math;

import 'package:fiatsonus/src/ui/app_theme.dart';
import 'package:fiatsonus/src/ui/seed_wave.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _box = Size(345, 112);
const _mid = 56.0;
const _xs = [100.0, 150.0, 200.0, 250.0, 300.0];

Path _outline(SeedWaveGeometry geometry, double scale, double phase) {
  final path = Path();
  geometry.outline(path, scale: scale, phase: phase);
  return path;
}

/// The centre y of the drawn stroke in the column [x, x + width].
double _centreAt(Path path, double x, {double width = 1}) => Path.combine(
  PathOperation.intersect,
  path,
  Path()..addRect(Rect.fromLTWH(x, 0, width, _box.height)),
).getBounds().center.dy;

/// The upward crests (local minima of y) in [ys].
int _peaks(List<double> ys) {
  var count = 0;
  for (var i = 1; i < ys.length - 1; i++) {
    if (ys[i] < ys[i - 1] && ys[i] <= ys[i + 1]) count++;
  }
  return count;
}

/// The index of the first upward crest in [ys] after [from], or -1.
int _firstCrest(List<double> ys, {int from = 0}) {
  for (var i = math.max(1, from + 1); i < ys.length - 1; i++) {
    if (ys[i] < ys[i - 1] && ys[i] <= ys[i + 1]) return i;
  }
  return -1;
}

SeedWaveFlow _settled(double loudness) =>
    SeedWaveFlow()..advance(const Duration(days: 1), loudness, motion: 0);

Path _path(WidgetTester tester) {
  late Path path;
  expect(
    tester.renderObject(
      find.descendant(
        of: find.byType(SeedWave),
        matching: find.byType(CustomPaint),
      ),
    ),
    paints..something((method, args) {
      if (method != #drawPath) return false;
      path = args[0] as Path;
      return true;
    }),
  );
  return path;
}

double _height(WidgetTester tester) => _path(tester).getBounds().height;

Future<void> _pumpSteps(
  WidgetTester tester,
  int count, [
  Duration step = const Duration(milliseconds: 100),
]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(step);
  }
}

/// Hosts a wave whose `playing` flag the test flips through [playing].
Widget _host(
  ValueNotifier<bool> playing,
  ValueListenable<double?> level, {
  bool tickersEnabled = true,
}) => MaterialApp(
  theme: buildAppTheme(),
  home: Center(
    child: SizedBox(
      width: _box.width,
      child: TickerMode(
        enabled: tickersEnabled,
        child: ValueListenableBuilder<bool>(
          valueListenable: playing,
          builder: (context, value, _) =>
              SeedWave(playing: value, level: level),
        ),
      ),
    ),
  ),
);

void main() {
  final geometry = SeedWaveGeometry(_box);

  /// The range of the rest swell's height over two half-wave cycles.
  final (double lo, double hi) restRange = () {
    var lo = double.infinity;
    var hi = double.negativeInfinity;
    for (var i = 0; i < 200; i++) {
      final h = _outline(geometry, 0.7, i / 100).getBounds().height;
      lo = math.min(lo, h);
      hi = math.max(hi, h);
    }
    return (lo, hi);
  }();

  group('SeedWaveGeometry', () {
    const strokeMax = 0.04 * 112;
    const amax = 112 / 2 - strokeMax / 2;

    test('amplitudes grow from the seed to the full height', () {
      final a = geometry.amplitudes;
      expect(a, hasLength(11));
      for (var i = 1; i < a.length; i++) {
        expect(a[i], greaterThan(a[i - 1]));
      }
      expect(a.last, closeTo(amax, 1e-9));
      expect(a.first / a.last, closeTo(0.218, 0.001));
    });

    test('the stroke starts thin and is full by 28 %', () {
      expect(geometry.strokeAt(0), closeTo(0.3 * strokeMax, 1e-9));
      expect(geometry.strokeAt(0.14), greaterThan(0.3 * strokeMax));
      expect(geometry.strokeAt(0.14), lessThan(strokeMax));
      expect(geometry.strokeAt(0.28), closeTo(strokeMax, 1e-9));
      expect(geometry.strokeAt(1), closeTo(strokeMax, 1e-9));
    });

    test('samples at most every 2 dp', () {
      expect(geometry.sampleCount, lessThanOrEqualTo(345 / 2 + 1));
    });

    test('the outline stays inside the box', () {
      for (final scale in [1.0, 0.7, 0.15]) {
        for (final phase in [0.0, 0.5, 1.3, 7.25]) {
          final bounds = _outline(geometry, scale, phase).getBounds();
          expect(bounds.left, closeTo(0, 0.5));
          expect(bounds.top, greaterThanOrEqualTo(-0.5));
          expect(bounds.bottom, lessThanOrEqualTo(112.5));
          expect(bounds.right, lessThanOrEqualTo(345));
        }
      }
    });

    test('the scale sets the swell, down to a flat line by the seed', () {
      double height(double scale) =>
          _outline(geometry, scale, 0).getBounds().height;
      expect(height(1) - height(0.7), greaterThan(10));
      expect(height(0.7) - height(0.15), greaterThan(10));
      expect(height(0), closeTo(2 * geometry.seedRadius, 0.5));
    });

    test('the wave leaves the seed on its centre line at every phase', () {
      // The wave starts at x0 = 3 · seedRadius. The geometry has no public
      // centreline, so this probes the drawn stroke in a 0.5 dp column there:
      // the bound is the half-stroke (0.67 dp) plus the slope across it.
      final x0 = 3 * geometry.seedRadius;
      for (final phase in [0.0, 0.25, 0.5, 1.3]) {
        expect(
          _centreAt(_outline(geometry, 1, phase), x0, width: 0.5),
          closeTo(_mid, 0.75),
        );
      }
    });

    test('half a cycle mirrors the wave, a whole one restores it', () {
      const p = 0.3;
      final base = _outline(geometry, 1, p);
      final half = _outline(geometry, 1, p + 1);
      final whole = _outline(geometry, 1, p + 2);
      for (final x in _xs) {
        final y = _centreAt(base, x);
        expect(_centreAt(half, x) - _mid, closeTo(-(y - _mid), 0.3));
        expect(_centreAt(whole, x), closeTo(y, 0.01));
      }
    });
  });

  group('SeedWaveFlow', () {
    test('maps the level to a loudness, a swell and a speed', () {
      expect(SeedWaveFlow.loudnessOf(-36), closeTo(0, 1e-12));
      expect(SeedWaveFlow.loudnessOf(-16), closeTo(1, 1e-12));
      expect(SeedWaveFlow.loudnessOf(-26), closeTo(0.5, 1e-12));
      expect(SeedWaveFlow.loudnessOf(-100), 0);
      expect(SeedWaveFlow.loudnessOf(0), 1);
      expect(SeedWaveFlow.restLoudness, closeTo(11 / 17, 1e-12));
      expect(
        SeedWaveFlow.loudnessOf(null),
        closeTo(SeedWaveFlow.restLoudness, 1e-12),
      );
      expect(SeedWaveFlow.swellAt(0), closeTo(0.15, 1e-12));
      expect(SeedWaveFlow.swellAt(1), closeTo(1.0, 1e-12));
      expect(
        SeedWaveFlow.swellAt(SeedWaveFlow.restLoudness),
        closeTo(0.7, 1e-12),
      );
      expect(SeedWaveFlow.speedAt(0), closeTo(0.15, 1e-12));
      expect(SeedWaveFlow.speedAt(1), closeTo(1.2, 1e-12));
    });

    test('a step follows the time constant', () {
      final flow = _settled(0)
        ..advance(const Duration(milliseconds: 1200), 1, motion: 0);
      expect(flow.loudness, closeTo(1 - math.exp(-1), 1e-6));
      expect(flow.phase, 0);
    });

    test('the phase follows the speed', () {
      final rising = _settled(0)
        ..advance(const Duration(seconds: 1), 1, motion: 1);
      expect(
        rising.phase,
        closeTo(0.15 + 1.05 * (1 - 1.2 * (1 - math.exp(-1 / 1.2))), 1e-9),
      );
      expect(rising.phase, closeTo(0.487594, 1e-6));
      expect(rising.loudness, closeTo(0.565402, 1e-6));
      final loud = _settled(1)
        ..advance(const Duration(seconds: 1), 1, motion: 1);
      expect(loud.phase, closeTo(1.2, 1e-9));
      final quiet = _settled(0)
        ..advance(const Duration(seconds: 1), 0, motion: 1);
      expect(quiet.phase, closeTo(0.15, 1e-9));
    });

    test('the result does not depend on the frame rate', () {
      final once = SeedWaveFlow()
        ..advance(const Duration(seconds: 1), 1, motion: 1);
      final steps = SeedWaveFlow();
      for (var i = 0; i < 50; i++) {
        steps.advance(const Duration(milliseconds: 20), 1, motion: 1);
      }
      expect(steps.loudness, closeTo(once.loudness, 1e-9));
      expect(steps.phase, closeTo(once.phase, 1e-9));
    });

    test('motion scales the flow, not the smoothing', () {
      final full = _settled(0)
        ..advance(const Duration(seconds: 1), 1, motion: 1);
      final half = _settled(0)
        ..advance(const Duration(seconds: 1), 1, motion: 0.5);
      final none = _settled(0)
        ..advance(const Duration(seconds: 1), 1, motion: 0);
      expect(half.phase, closeTo(full.phase / 2, 1e-12));
      expect(half.loudness, closeTo(full.loudness, 1e-12));
      expect(none.phase, 0);
    });

    test('the scale runs from the rest shape to the swell', () {
      expect(_settled(0).scale(0), closeTo(0.7, 1e-12));
      expect(_settled(1).scale(0), closeTo(0.7, 1e-12));
      expect(_settled(0).scale(1), closeTo(0.15, 1e-12));
      expect(_settled(1).scale(1), closeTo(1.0, 1e-12));
      expect(SeedWaveFlow().scale(1), closeTo(0.7, 1e-12));
      expect(_settled(1).scale(0.5), closeTo(0.85, 1e-12));
    });

    test('reset returns to rest, keeps the phase and does not notify', () {
      final flow = _settled(0)
        ..advance(const Duration(seconds: 1), 1, motion: 1);
      final phase = flow.phase;
      var calls = 0;
      flow.addListener(() => calls++);
      flow.reset();
      expect(flow.loudness, closeTo(SeedWaveFlow.restLoudness, 1e-12));
      expect(flow.phase, phase);
      expect(calls, 0);
      flow.advance(const Duration(milliseconds: 16), 1, motion: 1);
      expect(calls, 1);
    });
  });

  group('SeedWave', () {
    late ValueNotifier<bool> playing;
    late ValueNotifier<double?> level;

    setUp(() {
      playing = ValueNotifier(false);
      level = ValueNotifier(null);
    });

    Future<double> idleRest(WidgetTester tester) async {
      await tester.pumpWidget(_host(playing, level));
      return _height(tester);
    }

    Future<void> play(WidgetTester tester, double? dbfs) async {
      level.value = dbfs;
      playing.value = true;
      await tester.pump();
    }

    testWidgets('still while idle', (tester) async {
      await tester.pumpWidget(_host(playing, level));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('moves while playing', (tester) async {
      await tester.pumpWidget(_host(playing, level));
      playing.value = true;
      await tester.pump(const Duration(milliseconds: 1200));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      expect(tester.binding.hasScheduledFrame, isTrue);
    });

    testWidgets('no rebuild per tick', (tester) async {
      await tester.pumpWidget(_host(playing, level));
      playing.value = true;
      await tester.pump();
      CustomPaint paint() => tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(SeedWave),
          matching: find.byType(CustomPaint),
        ),
      );
      final before = paint();
      await tester.pump(const Duration(milliseconds: 500));
      expect(identical(paint(), before), isTrue);
      level.value = -20;
      await tester.pump(const Duration(milliseconds: 100));
      expect(identical(paint(), before), isTrue);
    });

    testWidgets('after Stop it eases out, then stops', (tester) async {
      await tester.pumpWidget(_host(playing, level));
      playing.value = true;
      await _pumpSteps(tester, 10);
      playing.value = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pump(AppMotion.settle);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
      final bounds = _path(tester).getBounds();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_path(tester).getBounds(), bounds);
    });

    testWidgets('reduced motion: still while playing', (tester) async {
      final rest = await idleRest(tester);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      level.value = -16;
      playing.value = true;
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_height(tester), closeTo(rest, 0.5));
    });

    testWidgets('muted ticker: still while playing', (tester) async {
      playing.value = true;
      await tester.pumpWidget(_host(playing, level, tickersEnabled: false));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('the swells flow outward from the seed', (tester) async {
      await tester.pumpWidget(_host(playing, level));
      await play(tester, -22.8);
      await _pumpSteps(tester, 30);
      final near = <double>[];
      final far = <double>[];
      for (var i = 0; i < 200; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        final path = _path(tester);
        near.add(_centreAt(path, 150));
        far.add(_centreAt(path, 165));
      }
      final a = _firstCrest(near);
      expect(a, greaterThan(0));
      final b = _firstCrest(far, from: a);
      expect(b, greaterThan(0));
      final lag = (b - a) * 0.02;
      expect(lag, greaterThan(0.3));
      expect(lag, lessThan(1.0));
    });

    testWidgets('a louder level flows faster', (tester) async {
      await tester.pumpWidget(_host(playing, level));
      await play(tester, -16);
      await _pumpSteps(tester, 60);
      Future<int> crests() async {
        final ys = <double>[];
        for (var i = 0; i < 160; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          ys.add(_centreAt(_path(tester), 200));
        }
        return _peaks(ys);
      }

      final loud = await crests();
      level.value = -36;
      await _pumpSteps(tester, 80);
      final quiet = await crests();
      expect(loud, greaterThanOrEqualTo(4));
      expect(quiet, lessThanOrEqualTo(1));
    });

    testWidgets('a loud level swells the wave and a quiet one flattens it', (
      tester,
    ) async {
      final rest = await idleRest(tester);
      await play(tester, -16);
      await _pumpSteps(tester, 100);
      final loud = _height(tester);
      level.value = -36;
      await _pumpSteps(tester, 100);
      final quiet = _height(tester);
      expect(loud, greaterThan(rest + 15));
      expect(quiet, lessThan(rest - 40));
    });

    testWidgets('the swell is smoothed', (tester) async {
      await tester.pumpWidget(_host(playing, level));
      await play(tester, -36);
      await _pumpSteps(tester, 100);
      final hq = _height(tester);
      level.value = -16;
      await _pumpSteps(tester, 3);
      final h3 = _height(tester);
      await _pumpSteps(tester, 100);
      final hl = _height(tester);
      expect(h3 - hq, greaterThan(5));
      expect(h3 - hq, lessThan(0.35 * (hl - hq)));
    });

    testWidgets('no level holds the rest swell', (tester) async {
      final (lo, hi) = restRange;
      await tester.pumpWidget(_host(playing, level));
      await play(tester, null);
      // The painter reuses one Path, so read the centres as they are drawn.
      List<double>? first;
      late List<double> last;
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        final path = _path(tester);
        expect(path.getBounds().height, inInclusiveRange(lo - 0.5, hi + 0.5));
        last = [for (final x in _xs) _centreAt(path, x)];
        first ??= last;
      }
      expect([
        for (var j = 0; j < _xs.length; j++) (last[j] - first![j]).abs(),
      ], contains(greaterThan(1)));
    });

    testWidgets('a level that goes away returns to rest', (tester) async {
      final (lo, hi) = restRange;
      await tester.pumpWidget(_host(playing, level));
      await play(tester, -16);
      await _pumpSteps(tester, 60);
      level.value = null;
      await _pumpSteps(tester, 100);
      expect(_height(tester), inInclusiveRange(lo - 1, hi + 1));
    });
  });
}
