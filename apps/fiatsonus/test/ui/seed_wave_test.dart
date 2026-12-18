import 'dart:math' as math;

import 'package:fiatsonus/src/ui/app_theme.dart';
import 'package:fiatsonus/src/ui/seed_wave.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _box = Size(345, 112);

Float64List _all(double scale) =>
    Float64List.fromList(List<double>.filled(11, scale));

Rect _bounds(SeedWaveGeometry geometry, Float64List scales) {
  final path = Path();
  geometry.outline(path, scales: scales);
  return path.getBounds();
}

SeedWaveEnvelope _envelopeAt(double value) {
  final envelope = SeedWaveEnvelope(11);
  envelope.advance(const Duration(days: 1), value);
  return envelope;
}

double _height(WidgetTester tester) {
  late double height;
  expect(
    tester.renderObject(
      find.descendant(
        of: find.byType(SeedWave),
        matching: find.byType(CustomPaint),
      ),
    ),
    paints..something((method, args) {
      if (method != #drawPath) return false;
      height = (args[0] as Path).getBounds().height;
      return true;
    }),
  );
  return height;
}

Future<void> _pumpSteps(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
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
  group('SeedWaveGeometry', () {
    final geometry = SeedWaveGeometry(_box);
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
      final ramp = Float64List.fromList([for (var i = 0; i < 11; i++) i / 10]);
      for (final scales in [_all(1), _all(0.3), ramp]) {
        final bounds = _bounds(geometry, scales);
        expect(bounds.left, closeTo(0, 0.5));
        expect(bounds.top, greaterThanOrEqualTo(-0.5));
        expect(bounds.bottom, lessThanOrEqualTo(112.5));
        expect(bounds.right, lessThanOrEqualTo(345));
      }
    });

    test('the scales set the swell, down to a flat line by the seed', () {
      final full = _bounds(geometry, _all(1)).height;
      final rest = _bounds(geometry, _all(0.7)).height;
      final quiet = _bounds(geometry, _all(0.3)).height;
      expect(full - rest, greaterThan(10));
      expect(rest - quiet, greaterThan(10));
      expect(
        _bounds(geometry, _all(0)).height,
        closeTo(2 * geometry.seedRadius, 0.5),
      );
    });
  });

  group('SeedWaveEnvelope', () {
    test('loudness maps -36..-16 dBFS to 0..1', () {
      expect(SeedWaveEnvelope.loudness(-36), closeTo(0, 1e-12));
      expect(SeedWaveEnvelope.loudness(-16), closeTo(1, 1e-12));
      expect(SeedWaveEnvelope.loudness(-26), closeTo(0.5, 1e-12));
      expect(SeedWaveEnvelope.loudness(-100), 0);
      expect(SeedWaveEnvelope.loudness(0), 1);
      expect(SeedWaveEnvelope.restLoudness, closeTo(4 / 7, 1e-12));
      expect(
        SeedWaveEnvelope.loudness(null),
        closeTo(SeedWaveEnvelope.restLoudness, 1e-12),
      );
    });

    test('a step follows the stated time constants', () {
      final envelope = _envelopeAt(0);
      expect(envelope.values, everyElement(0));
      envelope.advance(const Duration(milliseconds: 1500), 1);
      final v = envelope.values;
      expect(v[0], closeTo(1 - math.exp(-1), 1e-6));
      expect(v[10], closeTo(1 - math.exp(-1.5 / 2.5), 1e-6));
      for (var i = 1; i < v.length; i++) {
        expect(v[i], lessThan(v[i - 1]));
      }
    });

    test('the result does not depend on the frame rate', () {
      final once = SeedWaveEnvelope(11)..advance(const Duration(seconds: 1), 1);
      final steps = SeedWaveEnvelope(11);
      for (var i = 0; i < 50; i++) {
        steps.advance(const Duration(milliseconds: 20), 1);
      }
      for (var i = 0; i < 11; i++) {
        expect(steps.values[i], closeTo(once.values[i], 1e-9));
      }
    });

    test('a fall follows the same time constants', () {
      final envelope = _envelopeAt(1)
        ..advance(const Duration(milliseconds: 1500), 0);
      expect(envelope.values[0], closeTo(math.exp(-1), 1e-6));
    });

    test('scales run from the rest shape to the envelope', () {
      final scales = Float64List(11);
      _envelopeAt(1).scalesInto(scales, 0);
      expect(scales, everyElement(closeTo(0.7, 1e-12)));
      _envelopeAt(0).scalesInto(scales, 1);
      expect(scales, everyElement(closeTo(0.3, 1e-12)));
      _envelopeAt(1).scalesInto(scales, 1);
      expect(scales, everyElement(closeTo(1, 1e-12)));
      SeedWaveEnvelope(11).scalesInto(scales, 1);
      expect(scales, everyElement(closeTo(0.7, 1e-12)));
    });

    test('advance notifies once', () {
      final envelope = SeedWaveEnvelope(11);
      var calls = 0;
      envelope.addListener(() => calls++);
      envelope.advance(const Duration(milliseconds: 16), 1);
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

    Future<double> loud(WidgetTester tester) async {
      playing.value = true;
      level.value = -16;
      await tester.pump();
      await _pumpSteps(tester, 100);
      return _height(tester);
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

    testWidgets('after stop it settles, then stops', (tester) async {
      await tester.pumpWidget(_host(playing, level));
      playing.value = true;
      await _pumpSteps(tester, 10);
      playing.value = false;
      await tester.pump();
      await tester.pump(AppMotion.settle + const Duration(milliseconds: 50));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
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

    testWidgets('a loud level swells the wave and a quiet one flattens it', (
      tester,
    ) async {
      final rest = await idleRest(tester);
      final loudHeight = await loud(tester);
      level.value = -36;
      await _pumpSteps(tester, 100);
      final quietHeight = _height(tester);
      expect(loudHeight, greaterThan(rest + 15));
      expect(quietHeight, lessThan(rest - 15));
    });

    testWidgets('the swell is smoothed', (tester) async {
      final rest = await idleRest(tester);
      playing.value = true;
      await tester.pump();
      await _pumpSteps(tester, 10);
      expect(_height(tester), closeTo(rest, 0.5));
      level.value = -16;
      await _pumpSteps(tester, 3);
      final h300 = _height(tester);
      await _pumpSteps(tester, 100);
      final loudHeight = _height(tester);
      expect(h300 - rest, greaterThan(0));
      expect(h300 - rest, lessThan(0.35 * (loudHeight - rest)));
    });

    testWidgets('no level holds the rest shape', (tester) async {
      final rest = await idleRest(tester);
      playing.value = true;
      await tester.pump();
      await _pumpSteps(tester, 30);
      expect(_height(tester), closeTo(rest, 0.5));
    });

    testWidgets('a level that goes away returns to rest', (tester) async {
      final rest = await idleRest(tester);
      await loud(tester);
      level.value = null;
      await _pumpSteps(tester, 150);
      expect(_height(tester), closeTo(rest, 1));
    });
  });
}
