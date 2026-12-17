import 'dart:math' as math;

/// Magnitude below which a recursive state is flushed to exactly zero (S9).
const double kDenormalFloor = 1e-20;

/// Clamps [x] to [lo]..[hi] without boxing. NaN maps to [lo].
@pragma('vm:prefer-inline')
double clampD(double x, double lo, double hi) =>
    x >= lo ? (x <= hi ? x : hi) : lo;

/// Returns 0.0 when [x] is closer to zero than [kDenormalFloor], else [x].
///
/// Written as a product instead of `x.abs() < kDenormalFloor`, whose `abs`
/// branches on the sign of [x]: the same result for every double, because a
/// difference is zero only for equal operands and keeps its sign, and inside
/// the floor neither factor is small enough for the product to reach zero.
@pragma('vm:prefer-inline')
double flushDenormal(double x) =>
    (x - kDenormalFloor) * (x + kDenormalFloor) < 0.0 ? 0.0 : x;

/// [base] raised to [exponent], with [base] clamped to `>= 0` so the result is
/// never NaN from a negative base.
@pragma('vm:prefer-inline')
double powD(double base, double exponent) =>
    math.pow(base > 0 ? base : 0.0, exponent).toDouble();

/// `sin(2πp)` for `p` in `[0, 1)` within 0.0011: a parabola sharpened by one
/// correction term. Exactly 0 at 0 and 0.5, 1 at 0.25 and −1 at 0.75. Pure
/// arithmetic, so every platform renders the same.
@pragma('vm:prefer-inline')
double sine01(double p) {
  final u = p < 0.5 ? p : p - 1.0;
  final z = 2.0 * u;
  final y = 4.0 * z * (1.0 - z.abs());
  return y + 0.225 * (y * y.abs() - y);
}

/// Linear gain for a level in decibels.
double dbToGain(double db) => powD(10.0, db / 20.0);
