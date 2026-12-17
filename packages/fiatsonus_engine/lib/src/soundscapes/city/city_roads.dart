import 'dart:math' as math;
import 'dart:typed_data';

import '../../primitives/dsp_math.dart';
import '../../primitives/rng.dart';
import 'city_recipe.dart';

/// The two or three roads of a seed. Each road has its own distance band
/// (ascending with the index) and its own angle band, rotated by a seed
/// shift, so two roads are at least 10° apart. Everything is drawn in the
/// constructor; nothing changes afterwards.
final class CityRoads {
  final int _count;
  final Float64List _metres;
  final Float64List _angle;
  final Float64List _gain;
  final Float64List _bright;
  final double _norm;

  factory CityRoads(int seed) {
    final rng = Rng(seed);
    final count = 2 + (rng.nextU32() & 1);
    final shift = rng.nextDouble();
    final metres = Float64List(count);
    final angle = Float64List(count);
    final gain = Float64List(count);
    final bright = Float64List(count);
    var power = 0.0;
    for (var i = 0; i < count; i++) {
      final m = rng.range(0.25, 0.75);
      final a = rng.range(0.25, 0.75);
      metres[i] =
          CityRecipe.roadMinMetres *
          powD(
            CityRecipe.roadMaxMetres / CityRecipe.roadMinMetres,
            (i + m) / count,
          );
      final p = (i + a) / count + shift;
      angle[i] = CityRecipe.roadMaxAngle * (2 * (p - p.floorToDouble()) - 1);
      gain[i] = CityRecipe.roadGain(metres[i]);
      bright[i] = CityRecipe.roadBright(metres[i]);
      power += gain[i] * gain[i];
    }
    return CityRoads._(
      count,
      metres,
      angle,
      gain,
      bright,
      1 / math.sqrt(power / count),
    );
  }

  CityRoads._(
    this._count,
    this._metres,
    this._angle,
    this._gain,
    this._bright,
    this._norm,
  );

  /// Number of roads, 2 or 3.
  int get count => _count;

  /// Distance of [road] in metres, 20..150, ascending with the index.
  double metres(int road) => _metres[road];

  /// Angle of [road] off centre in radians, within ±[CityRecipe.roadMaxAngle].
  double angle(int road) => _angle[road];

  /// [CityRecipe.roadGain] of the road's distance.
  double gain(int road) => _gain[road];

  /// [CityRecipe.roadBright] of the road's distance.
  double bright(int road) => _bright[road];

  /// `1/sqrt(mean of gain²)`: seeds differ in place, not in loudness.
  double get norm => _norm;
}
