import 'dart:math' as math;

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/primitives/dsp_math.dart';
import 'package:fiatsonus_engine/src/soundscapes/ocean/ocean_recipe.dart';
import 'package:test/test.dart';

import '../../support/signals.dart';

typedef _Fn = double Function(double);

const _functions = <String, _Fn>{
  'sizeScale': OceanRecipe.sizeScale,
  'thumpChance': OceanRecipe.thumpChance,
  'gapScale': OceanRecipe.gapScale,
  'distanceLowPassHz': OceanRecipe.distanceLowPassHz,
  'reverbSend': OceanRecipe.reverbSend,
  'outputGain': OceanRecipe.outputGain,
  'grainDistanceGain': OceanRecipe.grainDistanceGain,
  'pebbleRate': OceanRecipe.pebbleRate,
  'pebbleLevel': OceanRecipe.pebbleLevel,
  'windLevel': OceanRecipe.windLevel,
};

void main() {
  test('params: ids, labels, defaults, order and smoothing', () {
    final p = OceanRecipe.params;
    expect(p.map((s) => s.id), ['size', 'rhythm', 'distance', 'beach', 'wind']);
    expect(p.map((s) => s.label), [
      'Wave size',
      'Wave rhythm',
      'Distance',
      'Beach',
      'Wind',
    ]);
    expect(p.map((s) => s.defaultValue), [0.5, 0.5, 0.3, 0.0, 0.2]);
    for (final s in p) {
      expect(s.smoothing, const Duration(milliseconds: 200));
    }
    expect(p[OceanRecipe.sizeIndex].id, 'size');
    expect(p[OceanRecipe.rhythmIndex].id, 'rhythm');
    expect(p[OceanRecipe.distanceIndex].id, 'distance');
    expect(p[OceanRecipe.beachIndex].id, 'beach');
    expect(p[OceanRecipe.windIndex].id, 'wind');
  });

  test('size mappings', () {
    expect(OceanRecipe.sizeScale(0), closeTo(0.25, 1e-12));
    expect(OceanRecipe.sizeScale(1), closeTo(1.0, 1e-12));
    expect(OceanRecipe.thumpChance(0), closeTo(0.2, 1e-12));
    expect(OceanRecipe.thumpChance(1), closeTo(0.8, 1e-12));
  });

  test('rhythm scales gaps from x1.4 to x0.7', () {
    expect(OceanRecipe.gapScale(0), closeTo(1.4, 1e-12));
    expect(OceanRecipe.gapScale(1), closeTo(0.7, 1e-12));
  });

  test('distance mappings', () {
    expect(OceanRecipe.distanceLowPassHz(0), closeTo(12000, 0.01));
    expect(OceanRecipe.distanceLowPassHz(1), closeTo(1500, 0.01));
    expect(OceanRecipe.reverbSend(0), closeTo(0.1, 1e-12));
    expect(OceanRecipe.reverbSend(1), closeTo(0.6, 1e-12));
    expect(
      ratioDb(OceanRecipe.outputGain(1), OceanRecipe.outputGain(0)),
      closeTo(-12, 1e-9),
    );
    expect(OceanRecipe.outputGain(0), closeTo(OceanRecipe.outputTrim, 1e-12));
    expect(OceanRecipe.grainDistanceGain(0), closeTo(1, 1e-12));
    expect(OceanRecipe.grainDistanceGain(1), closeTo(dbToGain(-18), 1e-12));
  });

  test('beach and wind mappings', () {
    expect(OceanRecipe.pebbleRate(0), 0.0);
    expect(OceanRecipe.pebbleRate(0.001), closeTo(100.4, 1e-9));
    expect(OceanRecipe.pebbleRate(1), closeTo(500, 1e-9));
    expect(OceanRecipe.pebbleLevel(0), 0.0);
    expect(OceanRecipe.windLevel(0), 0.0);
  });

  test('every mapping clamps its argument and stays finite', () {
    _functions.forEach((name, f) {
      expect(f(-1), f(0), reason: '$name(-1)');
      expect(f(7), f(1), reason: '$name(7)');
      expect(f(double.nan), f(0), reason: '$name(NaN)');
      expect(f(double.infinity), f(1), reason: '$name(inf)');
      expect(f(double.negativeInfinity), f(0), reason: '$name(-inf)');
    });
  });

  test('bubble damping and length', () {
    expect(
      OceanRecipe.bubbleDamping(1000),
      closeTo(87.0 * OceanRecipe.bubbleDampingScale, 0.5),
    );
    for (final f in [OceanRecipe.bubbleMinHz, OceanRecipe.bubbleMaxHz]) {
      final toFloor = math.log(1e4) / OceanRecipe.bubbleDamping(f);
      final seconds = OceanRecipe.bubbleSeconds(f);
      expect(seconds, lessThanOrEqualTo(OceanRecipe.bubbleMaxSeconds));
      if (toFloor < OceanRecipe.bubbleMaxSeconds) {
        expect(seconds, closeTo(toFloor, 1e-12), reason: '$f Hz');
      }
    }
  });

  test('grain voices fit the pool', () {
    expect(
      OceanRecipe.foamMaxRate * OceanRecipe.bubbleMaxSeconds +
          OceanRecipe.pebbleRate(1) * OceanRecipe.pebbleMaxSeconds,
      lessThanOrEqualTo(0.6 * (kMaxVoices - OceanRecipe.maxWaves)),
    );
  });

  test('pebble grains stay under the voice level cap', () {
    expect(
      OceanRecipe.pebbleGain * OceanRecipe.pebbleMaxLevel,
      lessThanOrEqualTo(4.0),
    );
  });

  test('backwash bump: a raised cosine around backwashCentre', () {
    expect(OceanRecipe.backwashBump(0.68), closeTo(1.0, 1e-12));
    expect(OceanRecipe.backwashBump(0.57), closeTo(0.5, 1e-12));
    expect(OceanRecipe.backwashBump(0.79), closeTo(0.5, 1e-12));
    expect(OceanRecipe.backwashBump(0.46), closeTo(0.0, 1e-12));
    expect(OceanRecipe.backwashBump(0.90), closeTo(0.0, 1e-12));
    expect(OceanRecipe.backwashBump(0.0), closeTo(0.0, 1e-12));
    expect(OceanRecipe.backwashBump(1.0), 0.0);
    expect(OceanRecipe.backwashBump(double.nan), 0.0);
  });

  test('three wave slots cover the longest wave at the shortest gap', () {
    expect(
      OceanRecipe.maxWaveSeconds,
      OceanRecipe.buildMaxSeconds +
          OceanRecipe.breakMaxSeconds +
          OceanRecipe.washMaxSeconds,
    );
    expect(
      OceanRecipe.maxWaveSeconds,
      lessThan(
        OceanRecipe.maxWaves *
            OceanRecipe.gapMinSeconds *
            OceanRecipe.gapScale(1),
      ),
    );
  });
}
