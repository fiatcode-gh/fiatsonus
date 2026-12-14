import 'dart:math' as math;

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/soundscapes/stream/stream_recipe.dart';
import 'package:test/test.dart';

import '../../support/signals.dart';

typedef _Fn = double Function(double);

const _functions = <String, _Fn>{
  'gurgleRate': StreamRecipe.gurgleRate,
  'bedLevel': StreamRecipe.bedLevel,
  'clusterGapScale': StreamRecipe.clusterGapScale,
  'sizeShift': StreamRecipe.sizeShift,
  'bubbleMinSeconds': StreamRecipe.bubbleMinSeconds,
  'bubbleMaxSeconds': StreamRecipe.bubbleMaxSeconds,
  'bedCentreHz': StreamRecipe.bedCentreHz,
  'bedQ': StreamRecipe.bedQ,
  'splashRate': StreamRecipe.splashRate,
  'distanceLowPassHz': StreamRecipe.distanceLowPassHz,
  'reverbSend': StreamRecipe.reverbSend,
  'outputGain': StreamRecipe.outputGain,
  'spotCentreHz': StreamRecipe.spotCentreHz,
};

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
    expect(StreamRecipe.gurgleRate(0), closeTo(20, 1e-12));
    expect(StreamRecipe.gurgleRate(1), closeTo(200, 1e-12));
    expect(
      StreamRecipe.gurgleRate(0.5),
      closeTo(20 + 180 * math.pow(0.5, 1.5), 1e-12),
    );
    expect(
      StreamRecipe.bedLevel(0),
      closeTo(0.5 * StreamRecipe.bedGain, 1e-12),
    );
    expect(StreamRecipe.bedLevel(1), closeTo(StreamRecipe.bedGain, 1e-12));
    expect(StreamRecipe.clusterGapScale(0), closeTo(2, 1e-12));
    expect(StreamRecipe.clusterGapScale(0.5), closeTo(1, 1e-12));
    expect(StreamRecipe.clusterGapScale(1), closeTo(0.5, 1e-12));
  });

  test('size mappings', () {
    expect(StreamRecipe.sizeShift(0), closeTo(1.4, 1e-12));
    expect(StreamRecipe.sizeShift(1), closeTo(0.6, 1e-12));
    expect(StreamRecipe.bubbleMinSeconds(0), closeTo(0.010, 1e-12));
    expect(StreamRecipe.bubbleMaxSeconds(0), closeTo(0.030, 1e-12));
    expect(StreamRecipe.bubbleMinSeconds(1), closeTo(0.030, 1e-12));
    expect(StreamRecipe.bubbleMaxSeconds(1), closeTo(0.060, 1e-12));
    expect(StreamRecipe.bedCentreHz(0), closeTo(2500, 1e-9));
    expect(StreamRecipe.bedCentreHz(1), closeTo(600, 1e-9));
    expect(StreamRecipe.bedQ(0), closeTo(0.8, 1e-12));
    expect(StreamRecipe.bedQ(1), closeTo(0.5, 1e-12));
  });

  test('rockiness mappings', () {
    expect(StreamRecipe.splashRate(0), closeTo(0.5, 1e-12));
    expect(StreamRecipe.splashRate(1), closeTo(3, 1e-12));
    expect(StreamRecipe.clusterMaxCount(0), 3);
    expect(StreamRecipe.clusterMaxCount(0.4), 7);
    expect(StreamRecipe.clusterMaxCount(1), 12);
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
    expect(StreamRecipe.spotCentreHz(0), closeTo(250, 1e-9));
    expect(StreamRecipe.spotCentreHz(1), closeTo(700, 1e-9));
    expect(StreamRecipe.spotGain(2), closeTo(1, 1e-12));
    expect(StreamRecipe.spotGain(3), closeTo(1, 1e-12));
    expect(StreamRecipe.spotGain(6), closeTo(0.5, 1e-12));
    expect(StreamRecipe.spotGain(1), StreamRecipe.spotGain(2));
    expect(StreamRecipe.spotGain(9), StreamRecipe.spotGain(6));
    expect(StreamRecipe.spotGain(double.nan).isFinite, isTrue);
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
    final c = StreamRecipe.clusterMaxCount;
    expect(c(-1), c(0));
    expect(c(7), c(1));
    expect(c(double.nan), c(0));
    expect(c(double.infinity), c(1));
    expect(c(double.negativeInfinity), c(0));
  });

  test('grain voices fit the pool', () {
    expect(
      StreamRecipe.gurgleRate(1) * StreamRecipe.bubbleMaxSeconds(1) +
          StreamRecipe.clusterMaxBubbles +
          StreamRecipe.splashRate(1) * StreamRecipe.splashMaxSeconds,
      lessThanOrEqualTo(0.6 * kMaxVoices),
    );
  });

  test(
    'one cluster at a time: the shortest gap outlasts the longest window',
    () {
      expect(
        StreamRecipe.clusterGapMinSeconds * StreamRecipe.clusterGapScale(1),
        greaterThan(StreamRecipe.clusterWindowMaxSeconds),
      );
    },
  );

  test('sine bubbles stay under the pitch cap', () {
    expect(
      StreamRecipe.bubbleMaxHz *
          StreamRecipe.sizeShift(0) *
          (1 + StreamRecipe.bubbleSpread) *
          StreamRecipe.bubbleSweepMax,
      lessThanOrEqualTo(StreamRecipe.pitchCapHz),
    );
  });

  test('per-grain levels fit the voice cap', () {
    expect(
      StreamRecipe.bubbleGain * StreamRecipe.bubbleMaxLevel,
      lessThanOrEqualTo(4),
    );
    expect(
      StreamRecipe.splashGain * StreamRecipe.splashMaxLevel,
      lessThanOrEqualTo(4),
    );
  });
}
