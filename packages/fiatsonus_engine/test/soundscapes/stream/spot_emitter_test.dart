import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/primitives/grain_cloud.dart';
import 'package:fiatsonus_engine/src/primitives/rng.dart';
import 'package:fiatsonus_engine/src/soundscapes/stream/spot_emitter.dart';
import 'package:test/test.dart';

/// Absolute frame positions of every start of [nextStart] over [blocks]
/// blocks.
List<int> _starts(int Function(int frames) nextStart, int blocks) {
  final out = <int>[];
  for (var b = 0; b < blocks; b++) {
    var previous = 0;
    for (var at = nextStart(kBlockFrames); at != -1;) {
      expect(at, inInclusiveRange(0, kBlockFrames - 1));
      expect(at, greaterThanOrEqualTo(previous));
      previous = at;
      out.add(b * kBlockFrames + at);
      at = nextStart(kBlockFrames);
    }
  }
  return out;
}

/// Absolute frame of the first start, rendering whole blocks after the
/// [skipped] blocks already consumed.
int _first(SpotEmitter emitter, {int skipped = 0}) {
  for (var b = skipped; b < 100000; b++) {
    final at = emitter.nextStart(kBlockFrames);
    if (at != -1) return b * kBlockFrames + at;
  }
  fail('no start');
}

SpotEmitter _emitter(int seed, double regularity, double rate) =>
    SpotEmitter(Rng(seed), regularity: regularity)
      ..prepare(48000)
      ..rate = rate;

void main() {
  test("regularity 0 reproduces GrainCloud's offsets", () {
    final cloud = GrainCloud(Rng(5))
      ..prepare(48000)
      ..rate = 50;
    final emitter = _emitter(5, 0, 50);
    final blocks = 10 * 48000 ~/ kBlockFrames;
    final expected = _starts(cloud.nextStart, blocks);
    expect(expected.length, greaterThan(400));
    expect(_starts(emitter.nextStart, blocks), expected);
  });

  test('regularity 0.4 at 50 per second over 600 s: mean gap 20 ms, no gap '
      'under 0.4 mean gaps', () {
    final emitter = _emitter(5, 0.4, 50);
    final starts = _starts(emitter.nextStart, 600 * 48000 ~/ kBlockFrames);
    final gaps = [
      for (var i = 1; i < starts.length; i++) starts[i] - starts[i - 1],
    ];
    final mean = gaps.reduce((a, b) => a + b) / gaps.length / 48000;
    final shortest = gaps.reduce((a, b) => a < b ? a : b) / 48000;
    printOnFailure('mean $mean s, shortest $shortest s');
    expect(mean, closeTo(0.020, 0.02 * 0.020));
    expect(shortest, greaterThanOrEqualTo(0.4 * 0.020 * 0.99));
  });

  test('a rate change rescales the pending wait', () {
    final b = _emitter(5, 0.4, 2);
    final bFirst = _first(b);
    expect(bFirst, greaterThan(256));

    final a = _emitter(5, 0.4, 1);
    expect(a.nextStart(kBlockFrames), -1);
    a.rate = 2;
    expect(_first(a, skipped: 1), closeTo(bFirst + 128, 1));
  });

  test('rate 0 fires nothing; raising it starts grains', () {
    final emitter = SpotEmitter(Rng(1), regularity: 0.4)..prepare(48000);
    expect(emitter.rate, 0);
    for (var i = 0; i < 1000; i++) {
      expect(emitter.nextStart(kBlockFrames), -1);
    }
    emitter.rate = 200;
    expect(_starts(emitter.nextStart, 200), isNotEmpty);
  });

  test('rate is clamped to 0..4000 and NaN acts as 0', () {
    final emitter = SpotEmitter(Rng(1), regularity: 0.4)..prepare(48000);
    emitter.rate = 1e9;
    expect(emitter.rate, 4000);
    emitter.rate = -5;
    expect(emitter.rate, 0);
    emitter.rate = 300;
    emitter.rate = double.nan;
    expect(emitter.rate, 0);
    for (var i = 0; i < 100; i++) {
      expect(emitter.nextStart(kBlockFrames), -1);
    }
  });

  test('regularity is clamped to 0..0.95 and NaN acts as 0', () {
    List<int> starts(double regularity) =>
        _starts(_emitter(9, regularity, 300).nextStart, 500);
    expect(starts(-1), starts(0));
    expect(starts(double.nan), starts(0));
    expect(starts(2), starts(0.95));
    expect(starts(0.95), isNot(starts(0.9)));
  });
}
