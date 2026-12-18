import 'dart:math' as math;

import 'package:fiatsonus_engine/src/soundscapes/city/city_recipe.dart';
import 'package:test/test.dart';

typedef R = CityRecipe;

const _eps = 1e-12;

/// 0, 0.05, …, 1.
final _grid = [for (var i = 0; i <= 20; i++) i / 20];

void main() {
  test('params: ids, labels and defaults', () {
    expect(R.params.map((p) => p.id), ['traffic', 'distance', 'time']);
    expect(R.params.map((p) => p.label), [
      'Traffic',
      'Distance',
      'Time of night',
    ]);
    expect(R.params.map((p) => p.defaultValue), [0.4, 0.6, 0.5]);
  });

  group('events', () {
    test('eventSeconds runs 30 s to 2 s and falls strictly', () {
      expect(R.eventSeconds(0), closeTo(30, _eps));
      expect(R.eventSeconds(1), closeTo(2, _eps));
      expect(R.eventSeconds(0.4), closeTo(10.16, 0.01));
      for (var i = 1; i < _grid.length; i++) {
        expect(
          R.eventSeconds(_grid[i]),
          lessThan(R.eventSeconds(_grid[i - 1])),
        );
      }
    });

    test('eventScale at Time 0.5 is eventSeconds over the base', () {
      for (final t in _grid) {
        expect(
          R.eventScale(t, 0.5),
          closeTo(R.eventSeconds(t) / R.eventBaseSeconds, _eps),
        );
      }
    });

    test('eventScale stays inside the scheduler clamp at every corner', () {
      for (final traffic in [0.0, 1.0]) {
        for (final time in [0.0, 1.0]) {
          final scale = R.eventScale(traffic, time);
          expect(scale, inInclusiveRange(0.1, 10), reason: '$traffic $time');
          expect(
            R.eventBaseSeconds * R.eventGapMin * scale,
            greaterThanOrEqualTo(0.05),
            reason: '$traffic $time',
          );
        }
      }
    });
  });

  group('vehicle types', () {
    test('bike and bus shares at Time 0, 0.5 and 1', () {
      expect(R.bikeShare(0), closeTo(0.10, _eps));
      expect(R.bikeShare(0.5), closeTo(0.325, _eps));
      expect(R.bikeShare(1), closeTo(0.55, _eps));
      expect(R.busShare(0), closeTo(0.15, _eps));
      expect(R.busShare(0.5), closeTo(0.10, _eps));
      expect(R.busShare(1), closeTo(0.05, _eps));
    });

    test('the car keeps a share; bikes lead late, cars early', () {
      for (final t in _grid) {
        expect(R.bikeShare(t) + R.busShare(t), lessThan(1));
      }
      double car(double t) => 1 - R.bikeShare(t) - R.busShare(t);
      expect(R.bikeShare(1), greaterThan(car(1)));
      expect(car(0), greaterThan(R.bikeShare(0)));
    });

    test('typeOf splits the roll by the shares', () {
      const rolls = [0.0, 0.32, 0.33, 0.42, 0.43, 0.999];
      expect(rolls.map((r) => R.typeOf(r, 0.5)), [
        CityVehicleType.motorbike,
        CityVehicleType.motorbike,
        CityVehicleType.bus,
        CityVehicleType.bus,
        CityVehicleType.car,
        CityVehicleType.car,
      ]);
    });

    test('three-entry tables address the type index', () {
      for (final table in [
        R.passMinSeconds,
        R.passMaxSeconds,
        R.engineMinHz,
        R.engineMaxHz,
        R.engineBoost,
      ]) {
        expect(table.length, CityVehicleType.values.length);
      }
    });
  });

  group('beds', () {
    test('rumbleLevel follows Traffic, Time and the walk', () {
      final base = R.rumbleLevel(0.4, 0.5, 0);
      expect(base, closeTo(R.rumbleGain, _eps));
      expect(R.rumbleLevel(0, 0.5, 0), closeTo(0.5 * base, _eps));
      expect(R.rumbleLevel(1, 0.5, 0), closeTo(1.75 * base, _eps));
      expect(R.rumbleLevel(0.4, 0, 0), closeTo(1.25 * base, _eps));
      expect(R.rumbleLevel(0.4, 1, 0), closeTo(0.75 * base, _eps));
      expect(R.rumbleLevel(0.4, 0.5, 1), closeTo(1.25 * base, _eps));
      expect(R.rumbleLevel(0.4, 0.5, -1), closeTo(0.75 * base, _eps));
    });

    test('rumbleHz spans 80 to 250 Hz over the walk', () {
      expect(R.rumbleHz(-1), closeTo(80, 1e-9));
      expect(R.rumbleHz(1), closeTo(250, 1e-9));
    });

    test('humLevel is humGain at walk 0 and swells by humWalkDepth', () {
      expect(R.humLevel(0), R.humGain);
      expect(R.humWalkDepth, greaterThan(0));
      expect(R.humLevel(1), closeTo(R.humGain * (1 + R.humWalkDepth), _eps));
      expect(R.humLevel(-1), closeTo(R.humGain * (1 - R.humWalkDepth), _eps));
    });
  });

  group('distance', () {
    test('distance maps the slider to 0.3..1', () {
      expect(R.distance(0), closeTo(0.3, _eps));
      expect(R.distance(1), closeTo(1.0, _eps));
      expect(R.distance(0.6), closeTo(0.72, _eps));
    });

    test('lowPassHz falls from 3 kHz to 800 Hz', () {
      expect(R.lowPassHz(0), closeTo(3000, 1e-9));
      expect(R.lowPassHz(1), closeTo(800, 1e-9));
      expect(R.lowPassHz(R.distance(0)), closeTo(2018, 2));
      for (var i = 1; i < _grid.length; i++) {
        expect(R.lowPassHz(_grid[i]), lessThan(R.lowPassHz(_grid[i - 1])));
      }
    });

    test('reverbSend runs 0.25 at the nearest setting to 0.6 at d 1', () {
      expect(R.reverbSend(R.distance(0)), closeTo(0.25, _eps));
      expect(R.reverbSend(1), closeTo(0.6, _eps));
    });
  });

  group('roads', () {
    test('roadGain runs 1 at 20 m to the floor at 150 m, falling', () {
      expect(R.roadGain(20), closeTo(1.0, _eps));
      expect(R.roadGain(150), closeTo(0.3, _eps));
      for (var m = 21.0; m <= 150; m += 1) {
        expect(R.roadGain(m), lessThan(R.roadGain(m - 1)));
      }
    });

    test('roadBright runs 1 at 20 m to 0.7 at 150 m', () {
      expect(R.roadBright(20), closeTo(1.0, _eps));
      expect(R.roadBright(150), closeTo(0.7, _eps));
    });
  });

  group('pass-by shape', () {
    test('bell is 0 at and outside the ends, 1 at the middle', () {
      for (final u in [-1.0, 1.0, -1.5, 1.5, -10.0, 10.0]) {
        expect(R.bell(u), 0.0);
      }
      expect(R.bell(0), closeTo(1, _eps));
    });

    test('bell is even and rises on (−1, 0)', () {
      for (var i = 1; i < 100; i++) {
        final u = -1 + i / 100;
        expect(R.bell(u), closeTo(R.bell(-u), _eps));
        expect(R.bell(u), greaterThan(R.bell(u - 0.01)));
      }
    });

    test('dopplerShape runs −1, 0, +1; odd and rising', () {
      for (final m in [20.0, 60.0, 150.0]) {
        expect(R.dopplerShape(-1, m), closeTo(-1, _eps));
        expect(R.dopplerShape(0, m), closeTo(0, _eps));
        expect(R.dopplerShape(1, m), closeTo(1, _eps));
        for (var i = 1; i <= 100; i++) {
          final u = -1 + i / 50;
          expect(R.dopplerShape(u, m), closeTo(-R.dopplerShape(-u, m), _eps));
          expect(
            R.dopplerShape(u, m),
            greaterThan(R.dopplerShape(u - 0.02, m)),
          );
        }
      }
      expect(R.dopplerShape(0.25, 20), greaterThan(R.dopplerShape(0.25, 150)));
    });

    test('pitchFactor falls by drop from start to end', () {
      const drop = 0.05;
      expect(R.pitchFactor(-1, 60, drop), closeTo(1 + drop / 2, _eps));
      expect(R.pitchFactor(0, 60, drop), closeTo(1, _eps));
      expect(R.pitchFactor(1, 60, drop), closeTo(1 - drop / 2, _eps));
    });

    test('panAt: centre, direction, mirror and width', () {
      const angles = [-30.0, -10.0, 0.0, 20.0, 30.0];
      for (final deg in angles) {
        final a = deg * math.pi / 180;
        for (final m in [20.0, 150.0]) {
          expect(R.panAt(0, m, a, 1), closeTo(R.panWidth * math.sin(a), _eps));
          for (var i = 0; i <= 100; i++) {
            final u = -1 + i / 50;
            expect(R.panAt(u, m, a, 1), closeTo(R.panAt(-u, m, a, -1), _eps));
            expect(R.panAt(u, m, a, 1).abs(), lessThanOrEqualTo(R.panWidth));
            expect(R.panAt(u, m, a, -1).abs(), lessThanOrEqualTo(R.panWidth));
            if (i > 0) {
              final p = u - 0.02;
              // Rising before the clamp flattens it at ±π/2.
              final rises = m == 150 ? greaterThan : greaterThanOrEqualTo;
              expect(R.panAt(u, m, a, 1), rises(R.panAt(p, m, a, 1)));
              expect(
                R.panAt(u, m, a, -1),
                m == 150
                    ? lessThan(R.panAt(p, m, a, -1))
                    : lessThanOrEqualTo(R.panAt(p, m, a, -1)),
              );
            }
          }
        }
      }
    });
  });
}
