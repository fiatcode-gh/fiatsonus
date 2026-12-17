import 'dart:math' as math;

import 'package:fiatsonus_engine/src/soundscapes/city/city_recipe.dart';
import 'package:fiatsonus_engine/src/soundscapes/city/city_roads.dart';
import 'package:test/test.dart';

typedef R = CityRecipe;

final _seeds = [for (var s = 1; s <= 200; s++) s];

const _degree = math.pi / 180;

void main() {
  test('count is 2 or 3, and both occur', () {
    final counts = {for (final s in _seeds) CityRoads(s).count};
    expect(counts, {2, 3});
  });

  test('metres, angle, gain and bright inside their ranges', () {
    for (final seed in _seeds) {
      final r = CityRoads(seed);
      for (var i = 0; i < r.count; i++) {
        expect(r.metres(i), inInclusiveRange(20, 150), reason: '$seed $i');
        if (i > 0) expect(r.metres(i), greaterThan(r.metres(i - 1)));
        expect(r.angle(i).abs(), lessThanOrEqualTo(30 * _degree));
        expect(r.gain(i), R.roadGain(r.metres(i)));
        expect(r.bright(i), R.roadBright(r.metres(i)));
        expect(r.gain(i), inInclusiveRange(0.3, 1.0));
        for (var j = 0; j < i; j++) {
          expect(
            (r.angle(i) - r.angle(j)).abs(),
            greaterThanOrEqualTo(9.9 * _degree),
            reason: '$seed $j $i',
          );
        }
      }
    }
  });

  test('norm makes the mean gain power 1', () {
    for (final seed in _seeds) {
      final r = CityRoads(seed);
      var sum = 0.0;
      for (var i = 0; i < r.count; i++) {
        sum += r.gain(i) * r.gain(i);
      }
      expect(r.norm * r.norm * sum / r.count, closeTo(1, 1e-9));
    }
  });

  test('the same seed gives the same roads; seeds 1 and 2 differ', () {
    List<double> values(CityRoads r) => [
      r.count.toDouble(),
      for (var i = 0; i < r.count; i++) ...[r.metres(i), r.angle(i)],
    ];
    expect(values(CityRoads(7)), values(CityRoads(7)));
    expect(values(CityRoads(1)), isNot(values(CityRoads(2))));
  });

  test('every value is finite', () {
    for (final seed in _seeds) {
      final r = CityRoads(seed);
      expect(r.norm.isFinite, isTrue);
      for (var i = 0; i < r.count; i++) {
        for (final v in [r.metres(i), r.angle(i), r.gain(i), r.bright(i)]) {
          expect(v.isFinite, isTrue, reason: '$seed $i');
        }
      }
    }
  });
}
