import 'package:fiatsonus_engine/src/primitives/rng.dart';
import 'package:fiatsonus_engine/src/soundscapes/ocean/wave_sets.dart';
import 'package:test/test.dart';

List<WaveKind> _sequence(int seed, int n) {
  final sets = WaveSets(Rng(seed))..prepare();
  return [for (var i = 0; i < n; i++) sets.next()];
}

/// Maximal runs of equal kinds, in order.
List<(WaveKind, int)> _runs(List<WaveKind> kinds) {
  final runs = <(WaveKind, int)>[];
  for (final k in kinds) {
    if (runs.isNotEmpty && runs.last.$1 == k) {
      runs.last = (k, runs.last.$2 + 1);
    } else {
      runs.add((k, 1));
    }
  }
  return runs;
}

const _bounds = {
  WaveKind.normal: (4, 8),
  WaveKind.set: (2, 3),
  WaveKind.calm: (2, 3),
};

void main() {
  test('cycles normal 4-8, set 2-3, calm 2-3 from a normal run', () {
    final runs = _runs(_sequence(Rng.mix(1, 2), 2000));
    expect(runs.first.$1, WaveKind.normal);
    final seen = {for (final k in WaveKind.values) k: <int>{}};
    // The last run may be cut short by the end of the sequence.
    for (var i = 0; i < runs.length - 1; i++) {
      final (kind, count) = runs[i];
      expect(
        kind,
        WaveKind.values[i % WaveKind.values.length],
        reason: 'run $i',
      );
      final (lo, hi) = _bounds[kind]!;
      expect(count, inInclusiveRange(lo, hi), reason: 'run $i ($kind)');
      seen[kind]!.add(count);
    }
    for (final kind in WaveKind.values) {
      final (lo, hi) = _bounds[kind]!;
      expect(seen[kind], {for (var c = lo; c <= hi; c++) c}, reason: '$kind');
    }
  });

  test('equal seeds give equal sequences; another seed differs', () {
    final a = _sequence(7, 500);
    expect(_sequence(7, 500), a);
    expect(_sequence(8, 500), isNot(a));
  });

  test('prepare restarts with a normal run', () {
    final sets = WaveSets(Rng(3))..prepare();
    for (var i = 0; i < 10; i++) {
      sets.next();
    }
    sets.prepare();
    expect(sets.next(), WaveKind.normal);
  });
}
