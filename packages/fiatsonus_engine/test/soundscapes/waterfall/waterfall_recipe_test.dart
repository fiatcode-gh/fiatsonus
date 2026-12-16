import 'dart:math' as math;

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/soundscapes/waterfall/waterfall_recipe.dart';
import 'package:test/test.dart';

typedef _Fn = double Function(double);

const _functions = <String, _Fn>{
  'roarLowPassHz': WaterfallRecipe.roarLowPassHz,
  'bodyLowPassHz': WaterfallRecipe.bodyLowPassHz,
  'bodyLevel': WaterfallRecipe.bodyLevel,
  'textureRate': WaterfallRecipe.textureRate,
  'sprayLevel': WaterfallRecipe.sprayLevel,
  'textureLevel': WaterfallRecipe.textureLevel,
  'distanceLowPassHz': WaterfallRecipe.distanceLowPassHz,
  'reverbSend': WaterfallRecipe.reverbSend,
  'outputGain': WaterfallRecipe.outputGain,
  'weightLevel': WaterfallRecipe.weightLevel,
  'poolRate': WaterfallRecipe.poolRate,
  'poolLevel': WaterfallRecipe.poolLevel,
  'poolHz': WaterfallRecipe.poolHz,
};

void _expectAt(_Fn f, List<double> args, List<double> want, double tol) {
  for (var i = 0; i < args.length; i++) {
    expect(f(args[i]), closeTo(want[i], tol), reason: 'at ${args[i]}');
  }
}

void main() {
  test('params: ids, labels, defaults, order and smoothing', () {
    final p = WaterfallRecipe.params;
    expect(p.map((s) => s.id), ['height', 'spray', 'width', 'distance']);
    expect(p.map((s) => s.label), ['Height', 'Spray', 'Width', 'Distance']);
    expect(p.map((s) => s.defaultValue), [0.5, 0.4, 0.7, 0.4]);
    for (final s in p) {
      expect(s.smoothing, const Duration(milliseconds: 200));
    }
  });

  test('height mappings', () {
    const at = [0.0, 0.5, 1.0];
    _expectAt(WaterfallRecipe.roarLowPassHz, at, [6000, 8000, 10000], 1e-9);
    _expectAt(WaterfallRecipe.bodyLowPassHz, at, [250, 185, 120], 1e-9);
    _expectAt(WaterfallRecipe.bodyLevel, at, [0.3, 0.65, 1.0], 1e-12);
    _expectAt(WaterfallRecipe.textureRate, at, [100, 250, 400], 1e-9);
  });

  test('spray level is linear', () {
    _expectAt(WaterfallRecipe.sprayLevel, [0, 0.4, 1], [0, 0.4, 1], 1e-12);
    expect(WaterfallRecipe.sprayLevel(0), 0.0);
  });

  test('distance mappings', () {
    _expectAt(WaterfallRecipe.distanceLowPassHz, [0, 1], [12000, 1500], 0.01);
    expect(WaterfallRecipe.distanceLowPassHz(0.4), closeTo(5223, 1));
    _expectAt(WaterfallRecipe.reverbSend, [0, 0.4, 1], [0.1, 0.3, 0.6], 1e-12);
    expect(
      WaterfallRecipe.outputGain(0),
      closeTo(WaterfallRecipe.outputTrim, 1e-12),
    );
    expect(
      WaterfallRecipe.outputGain(1),
      closeTo(WaterfallRecipe.outputTrim * 0.2512, 0.0005),
    );
    expect(WaterfallRecipe.textureLevel(0), closeTo(1.4, 1e-12));
    expect(WaterfallRecipe.textureLevel(1), closeTo(1.4 * 0.2512, 0.0005));
  });

  test('new layer mappings', () {
    const at = [0.0, 0.5, 1.0];
    _expectAt(WaterfallRecipe.poolRate, at, [30, 50, 70], 1e-9);
    expect(WaterfallRecipe.poolHz(0), WaterfallRecipe.poolMinHz);
    expect(WaterfallRecipe.poolHz(1), WaterfallRecipe.poolMaxHz);
    expect(
      WaterfallRecipe.poolHz(0.5),
      closeTo(
        math.sqrt(WaterfallRecipe.poolMinHz * WaterfallRecipe.poolMaxHz),
        1e-9,
      ),
    );
    const g = WaterfallRecipe.weightGain;
    _expectAt(WaterfallRecipe.weightLevel, at, [g * 0.3, g * 0.65, g], 1e-12);
    const relative = [1.0, 1.0, 0.7];
    for (var i = 0; i < relative.length; i++) {
      expect(
        WaterfallRecipe.motionLevel(i),
        closeTo(WaterfallRecipe.motionGain * relative[i], 1e-12),
        reason: 'motion band $i',
      );
    }
  });

  test('the pool fades with Distance like the texture', () {
    for (final d in [0.0, 0.25, 0.5, 1.0]) {
      expect(
        WaterfallRecipe.poolLevel(d) * WaterfallRecipe.textureGain,
        closeTo(
          WaterfallRecipe.textureLevel(d) * WaterfallRecipe.poolGain,
          1e-12,
        ),
        reason: 'at $d',
      );
    }
  });

  test('pool attacks end on whole half periods', () {
    for (var hz = WaterfallRecipe.poolMinHz.toInt(); hz <= 1500; hz++) {
      final attack = WaterfallRecipe.poolAttack(hz.toDouble());
      final n = 2 * hz * attack;
      expect((n - n.round()).abs(), lessThanOrEqualTo(1e-9), reason: '$hz');
      expect(n.round(), greaterThanOrEqualTo(1), reason: '$hz');
      expect(attack, greaterThanOrEqualTo(0.0005), reason: '$hz');
      expect(
        (attack - WaterfallRecipe.poolAttackSeconds).abs(),
        lessThanOrEqualTo(1 / (4 * hz) + 1e-12),
        reason: '$hz',
      );
    }
    expect(WaterfallRecipe.poolAttack(300), closeTo(1 / 600, 1e-15));
    expect(WaterfallRecipe.poolAttack(1000), closeTo(0.001, 1e-15));
    expect(WaterfallRecipe.poolAttack(1200), closeTo(1 / 1200, 1e-15));
  });

  test('voice budget', () {
    expect(
      WaterfallRecipe.textureVoices + WaterfallRecipe.poolVoices,
      lessThanOrEqualTo(kMaxVoices),
    );
    expect(
      WaterfallRecipe.textureRate(1) *
          (1 + WaterfallRecipe.clumpDepth) *
          WaterfallRecipe.grainMaxSeconds,
      lessThanOrEqualTo(0.6 * WaterfallRecipe.textureVoices),
    );
    expect(
      WaterfallRecipe.poolRate(1) * WaterfallRecipe.poolMaxSeconds,
      lessThanOrEqualTo(0.6 * WaterfallRecipe.poolVoices),
    );
  });

  test('every mapping clamps its argument and stays finite', () {
    _functions.forEach((name, f) {
      expect(f(-1), f(0), reason: '$name(-1)');
      expect(f(2), f(1), reason: '$name(2)');
      expect(f(double.nan), f(0), reason: '$name(NaN)');
      for (final x in [-1.0, 0.0, 0.5, 1.0, 2.0, double.nan]) {
        expect(f(x).isFinite, isTrue, reason: '$name($x)');
      }
    });
  });

  test('tunable constants equal the plan values', () {
    expect(WaterfallRecipe.roarGain, 1.0);
    expect(WaterfallRecipe.bodyGain, 1.0);
    expect(WaterfallRecipe.sprayGain, 1.0);
    expect(WaterfallRecipe.textureGain, 1.4);
    expect(WaterfallRecipe.textureDistanceDb, -12.0);
    expect(WaterfallRecipe.wetGain, 0.5);
    expect(WaterfallRecipe.outputTrim, 0.687);
    expect(WaterfallRecipe.motionGain, 0.298);
    expect(WaterfallRecipe.weightGain, 0.829);
    expect(WaterfallRecipe.poolGain, 0.263);
    expect(WaterfallRecipe.clumpDepth, 0.5);
    expect(WaterfallRecipe.motionSlowDepth, 0.6);
    expect(WaterfallRecipe.motionFastDepth, 0.3);
    expect(WaterfallRecipe.poolMaxHz, 1200);
  });
}
