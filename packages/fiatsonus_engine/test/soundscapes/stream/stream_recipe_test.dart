import 'dart:math' as math;

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/primitives/dsp_math.dart';
import 'package:fiatsonus_engine/src/soundscapes/stream/stream_recipe.dart';
import 'package:test/test.dart';

import '../../support/signals.dart';

typedef _Fn = double Function(double);

const _functions = <String, _Fn>{
  'gurgleRate': StreamRecipe.gurgleRate,
  'rushLevel': _rushLevelDiagonal,
  'sizeShift': StreamRecipe.sizeShift,
  'rushShift': StreamRecipe.rushShift,
  'walkDepth': StreamRecipe.walkDepth,
  'rushHighGain': StreamRecipe.rushHighGain,
  'plopGapScale': StreamRecipe.plopGapScale,
  'distanceLowPassHz': StreamRecipe.distanceLowPassHz,
  'reverbSend': StreamRecipe.reverbSend,
  'outputGain': StreamRecipe.outputGain,
  'spotCentreHz': StreamRecipe.spotCentreHz,
};

double _rushLevelDiagonal(double x) => StreamRecipe.rushLevel(x, x);

void main() {
  test('params: ids, labels, defaults, order and smoothing', () {
    final p = StreamRecipe.params;
    expect(p.map((s) => s.id), ['flow', 'size', 'rockiness', 'distance']);
    expect(p.map((s) => s.label), ['Flow', 'Size', 'Rockiness', 'Distance']);
    expect(p.map((s) => s.defaultValue), [0.5, 0.4, 0.4, 0.3]);
    for (final s in p) {
      expect(s.smoothing, const Duration(milliseconds: 200));
    }
    expect(p[StreamRecipe.flowIndex].id, 'flow');
    expect(p[StreamRecipe.sizeIndex].id, 'size');
    expect(p[StreamRecipe.rockinessIndex].id, 'rockiness');
    expect(p[StreamRecipe.distanceIndex].id, 'distance');
  });

  test('flow mappings', () {
    expect(StreamRecipe.gurgleRate(0), closeTo(15, 1e-3));
    expect(StreamRecipe.gurgleRate(0.5), closeTo(52.123, 1e-3));
    expect(StreamRecipe.gurgleRate(1), closeTo(120, 1e-3));
  });

  test('rush level: half at flow 0 and size 0.4, +3 dB at flow 1 and '
      'size 1', () {
    expect(
      StreamRecipe.rushLevel(0, 0.4),
      closeTo(0.5 * StreamRecipe.rushGain, 1e-12),
    );
    expect(
      StreamRecipe.rushLevel(1, 1),
      closeTo(StreamRecipe.rushGain * dbToGain(3.0), 1e-12),
    );
  });

  test('rush high gain: 0.5 at rockiness 0.4, +1.8 dB at rockiness 1', () {
    expect(StreamRecipe.rushHighGain(0.4), closeTo(0.5, 1e-12));
    expect(StreamRecipe.rushHighGain(1), closeTo(0.5 * dbToGain(1.8), 1e-12));
  });

  test('rush levels fit the band clamp', () {
    expect(
      StreamRecipe.rushLevel(1, 1) * math.max(1, StreamRecipe.rushHighGain(1)),
      lessThanOrEqualTo(4),
    );
  });

  test('size mappings', () {
    expect(StreamRecipe.sizeShift(0), closeTo(1.5, 1e-4));
    expect(StreamRecipe.sizeShift(0.4), closeTo(1.00413, 1e-4));
    expect(StreamRecipe.sizeShift(1), closeTo(0.55, 1e-4));
    expect(StreamRecipe.rushShift(0), closeTo(1.3, 1e-12));
    expect(StreamRecipe.rushShift(1), closeTo(0.7, 1e-12));
  });

  test('rockiness mappings', () {
    expect(StreamRecipe.plopGapScale(0), closeTo(1, 1e-12));
    expect(StreamRecipe.plopGapScale(1), closeTo(1 / 3, 1e-12));
    expect(StreamRecipe.walkDepth(0), closeTo(0.18, 1e-12));
    expect(StreamRecipe.walkDepth(0.4), closeTo(0.30, 1e-12));
    expect(StreamRecipe.walkDepth(1), closeTo(0.48, 1e-12));
  });

  test('distance mappings', () {
    expect(StreamRecipe.distanceLowPassHz(0), closeTo(12000, 0.01));
    expect(StreamRecipe.distanceLowPassHz(1), closeTo(2500, 0.01));
    expect(StreamRecipe.reverbSend(0), closeTo(0.1, 1e-12));
    expect(StreamRecipe.reverbSend(1), closeTo(0.5, 1e-12));
    expect(
      ratioDb(StreamRecipe.outputGain(1), StreamRecipe.outputGain(0)),
      closeTo(-9, 1e-9),
    );
    expect(StreamRecipe.outputGain(0), closeTo(StreamRecipe.outputTrim, 1e-12));
  });

  test('spot mappings', () {
    expect(StreamRecipe.spotCentreHz(0), closeTo(600, 1e-9));
    expect(StreamRecipe.spotCentreHz(1), closeTo(1800, 1e-9));
    expect(StreamRecipe.spotGain(2), closeTo(1, 1e-12));
    expect(StreamRecipe.spotGain(3), closeTo(1, 1e-12));
    expect(StreamRecipe.spotGain(6), closeTo(0.5, 1e-12));
    expect(StreamRecipe.spotGain(1), StreamRecipe.spotGain(2));
    expect(StreamRecipe.spotGain(9), StreamRecipe.spotGain(6));
    expect(StreamRecipe.spotGain(double.nan).isFinite, isTrue);
  });

  test('bubble level: a 10 dB spread, boosted below 700 Hz up to 1.5', () {
    expect(StreamRecipe.bubbleLevel(0, 700), closeTo(1, 1e-12));
    expect(StreamRecipe.bubbleLevel(1, 700), closeTo(dbToGain(-10), 1e-12));
    expect(StreamRecipe.bubbleLevel(0, 175), closeTo(1.5, 1e-12));
    expect(StreamRecipe.bubbleLevel(0, 2800), closeTo(0.5, 1e-12));
  });

  test('bubble attack: whole half periods nearest 1 ms, at most a third '
      'of the length', () {
    expect(StreamRecipe.bubbleAttack(220, 0.15), closeTo(1 / 440, 1e-12));
    expect(StreamRecipe.bubbleAttack(330, 0.15), closeTo(1 / 660, 1e-12));
    expect(StreamRecipe.bubbleAttack(700, 0.15), closeTo(1 / 1400, 1e-12));
    expect(StreamRecipe.bubbleAttack(1000, 0.15), closeTo(0.001, 1e-12));
    expect(StreamRecipe.bubbleAttack(1600, 0.15), closeTo(3 / 3200, 1e-12));
    expect(StreamRecipe.bubbleAttack(2400, 0.15), closeTo(5 / 4800, 1e-12));
    expect(StreamRecipe.bubbleAttack(1000, 0.0015), closeTo(0.0005, 1e-12));
    for (var f0 = 150.0; f0 <= 3000; f0 += 37) {
      final halves = StreamRecipe.bubbleAttack(f0, 0.15) * 2 * f0;
      expect(halves, closeTo(halves.roundToDouble(), 1e-9), reason: '$f0');
      expect(halves.round(), greaterThanOrEqualTo(1), reason: '$f0');
      if (f0 >= 250) {
        expect(
          (StreamRecipe.bubbleAttack(f0, 0.15) - 0.001).abs(),
          lessThanOrEqualTo(1 / (4 * f0) + 1e-12),
          reason: '$f0',
        );
      }
    }
  });

  test('every mapping clamps its argument and stays finite', () {
    _functions.forEach((name, f) {
      expect(f(-1), f(0), reason: '$name(-1)');
      expect(f(7), f(1), reason: '$name(7)');
      expect(f(double.nan), f(0), reason: '$name(NaN)');
      expect(f(double.infinity), f(1), reason: '$name(inf)');
      expect(f(double.negativeInfinity), f(0), reason: '$name(-inf)');
      for (final x in [0.0, 0.5, 1.0]) {
        expect(f(x).isFinite, isTrue, reason: '$name($x)');
      }
    });
  });

  test('grain voices fit the pool', () {
    expect(
      StreamRecipe.gurgleRate(1) * StreamRecipe.bubbleMaxSeconds +
          StreamRecipe.plopVoicesMax,
      lessThanOrEqualTo(0.6 * kMaxVoices),
    );
  });

  /// Seconds from a plop's start to its last bubble's start, at most.
  const plopSpan =
      StreamRecipe.plopFirstMaxDelay +
      StreamRecipe.plopMaxFollowers * StreamRecipe.plopFollowMaxDelay;

  test("one plop's bubbles are all due before the next plop", () {
    expect(
      StreamRecipe.plopMinGapSeconds * StreamRecipe.plopGapScale(1),
      greaterThan(plopSpan),
    );
  });

  test('at most two plops overlap', () {
    expect(
      2 * StreamRecipe.plopMinGapSeconds * StreamRecipe.plopGapScale(1),
      greaterThan(
        plopSpan +
            math.max(
              StreamRecipe.bubbleMaxSeconds,
              StreamRecipe.plopSlapMaxSeconds,
            ),
      ),
    );
    expect(StreamRecipe.plopVoicesMax, 2 * (2 + StreamRecipe.plopMaxFollowers));
  });

  test('plop bubbles stay under the pitch cap', () {
    const xi = StreamRecipe.plopBubbleRise;
    for (final raw in [100.0, 1000.0, 3000.0, 10000.0]) {
      expect(
        StreamRecipe.capPitch(raw, xi) * (1 + math.ln10 * xi),
        lessThanOrEqualTo(StreamRecipe.pitchCapHz * (1 + 1e-12)),
        reason: 'raw $raw',
      );
    }
    expect(StreamRecipe.capPitch(500, xi), 500);
  });

  test(
    'the centre cap folds in the pitch range limit and the largest rise',
    () {
      expect(
        StreamRecipe.spotCentreCapHz *
            StreamRecipe.pitchSpreadRatio *
            (1 + math.ln10 * StreamRecipe.bubbleRiseMax),
        closeTo(StreamRecipe.pitchCapHz, 1e-9),
      );
    },
  );

  test('sine bubbles stay under the pitch cap', () {
    final a = math.log(StreamRecipe.pitchSpreadRatio);
    const grid = [0.0, 0.25, 0.5, 0.75, 1.0];
    for (final p in grid) {
      for (final s in grid) {
        for (final x in [-a, 0.0, a]) {
          for (final xi in [0.0, StreamRecipe.bubbleRiseMax]) {
            expect(
              StreamRecipe.gurgleCentreHz(p, s) *
                  math.exp(x) *
                  (1 + math.ln10 * xi),
              lessThanOrEqualTo(StreamRecipe.pitchCapHz * (1 + 1e-12)),
              reason: 'p $p s $s x $x xi $xi',
            );
          }
        }
      }
    }
  });

  test('per-grain levels fit the voice cap', () {
    expect(
      StreamRecipe.bubbleGain * StreamRecipe.bubbleLevelBoostMax,
      lessThanOrEqualTo(4),
    );
    expect(
      StreamRecipe.plopGain * StreamRecipe.plopMaxLevel,
      lessThanOrEqualTo(4),
    );
  });
}
