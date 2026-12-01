import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus/src/engine/device_sink.dart';
import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:flutter_test/flutter_test.dart';

const int _rate = 48000;
const int _window = _rate ~/ 10;

/// One second of uniform noise in ±0.3 per channel, looped.
final class _LoopedNoise implements Soundscape {
  _LoopedNoise(this.id, this._seed);

  @override
  final String id;
  final int _seed;
  late final Float32List _left;
  late final Float32List _right;
  int _at = 0;

  @override
  List<ParamSpec> get params => const [];

  @override
  void prepare(int sampleRate, int seed, NoiseBank noise) {
    final random = math.Random(_seed);
    _left = Float32List(sampleRate);
    _right = Float32List(sampleRate);
    for (var i = 0; i < sampleRate; i++) {
      _left[i] = (random.nextDouble() * 2 - 1) * 0.3;
      _right[i] = (random.nextDouble() * 2 - 1) * 0.3;
    }
  }

  @override
  void setParam(String id, double value) {}

  @override
  void render(Float32List left, Float32List right, int frames) {
    for (var i = 0; i < frames; i++) {
      left[i] += _left[_at];
      right[i] += _right[_at];
      if (++_at == _left.length) _at = 0;
    }
  }

  @override
  void reset() {}

  @override
  int get activeVoices => 0;
}

/// Mean power of each 100 ms window of [master]'s output over [seconds].
List<double> _windowPowers(Master master, int seconds) {
  final buffer = Int16List(_window * 2);
  final powers = <double>[];
  for (var w = 0; w < seconds * 10; w++) {
    master.render(buffer, _window);
    var sum = 0.0;
    for (final s in buffer) {
      sum += s * s;
    }
    powers.add(sum / buffer.length);
  }
  return powers;
}

double _db(double power, double reference) =>
    10 * math.log(power / reference) / math.ln10;

void main() {
  test('a switch crossfade keeps the level within -2.5..+1.5 dB and settles '
      'within 0.5 dB', () {
    final master = Master(sampleRate: _rate, seed: 1)
      ..add(_LoopedNoise('a', 11), gain: 0.2)
      ..add(_LoopedNoise('b', 22), gain: 0.2)
      ..start('a');
    final before = _windowPowers(master, 4);
    master
      ..stop('a', fade: kSwitchOutFade)
      ..start('b', fade: kSwitchInFade);
    final after = _windowPowers(master, 6);

    final steady = before.sublist(20).reduce((a, b) => a + b) / 20;
    for (var w = 0; w < 50; w++) {
      expect(
        _db(after[w], steady),
        inInclusiveRange(-2.5, 1.5),
        reason: 'window at switch + ${w * 100} ms',
      );
    }
    for (var w = 41; w < after.length; w++) {
      expect(
        _db(after[w], steady),
        inInclusiveRange(-0.5, 0.5),
        reason: 'window at switch + ${w * 100} ms',
      );
    }
  });
}
