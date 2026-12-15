import 'package:fiatsonus_engine/src/soundscapes/stream/stream_soundscape.dart';
import 'package:fiatsonus_engine/src/tooling/texture_metrics.dart';
import 'package:test/test.dart';

import '../../checks/soundscape_checks.dart';

// Balance targets, PLAN K3/K5; changed only by the lock, task 16.
const rushUnderGurgle = 4.0;
const plopsUnderGurgle = 15.0;

const _rates = [48000, 44100];
const _sizes = [0.0, 0.4, 1.0];

// Each render is cached so a test run with `--plain-name` renders only what
// that test needs, and a full run renders each case once.
final _m1 = <int, TextureMetrics>{};
final _m2 = <String, TextureMetrics>{};

/// M1 (PLAN K6): full-mix texture, 70 s, window 10–70 s.
TextureMetrics _fullMix(int rate) => _m1.putIfAbsent(rate, () {
  final run = renderMaster(StreamSoundscape(), rate: rate, seconds: 70);
  return measureTexture(run.out, rate, run.at(10), run.at(70));
});

/// M2 (PLAN K6): a layer solo, 120 s, window 10–120 s.
TextureMetrics _solo(
  StreamLayer layer, {
  int rate = 48000,
  Map<String, double> params = const {},
}) => _m2.putIfAbsent('$layer $rate $params', () {
  final run = renderMaster(
    StreamSoundscape(solo: {layer}),
    rate: rate,
    seconds: 120,
    params: params,
  );
  return measureTexture(run.out, rate, run.at(10), run.at(120));
});

String _size(double s) => s == s.roundToDouble() ? '${s.toInt()}' : '$s';

void main() {
  for (final rate in _rates) {
    test('texture gates at defaults at $rate Hz', () {
      final m = _fullMix(rate);
      print(
        '$rate Hz: gap ${m.gapShare.toStringAsFixed(3)} '
        'below500 ${m.belowShare.toStringAsFixed(3)} '
        'crack_s ${m.cracksPerSecond.toStringAsFixed(2)} '
        'lufs ${m.lufs.toStringAsFixed(2)} '
        'phone_lufs ${m.phoneLufs.toStringAsFixed(2)}',
      );
      expect(m.gapShare, lessThanOrEqualTo(0.03), reason: 'gap');
      expect(m.belowShare, lessThanOrEqualTo(0.30), reason: 'below500');
      expect(m.cracksPerSecond, lessThanOrEqualTo(0.4), reason: 'crack_s');
    });
  }

  for (final rate in _rates) {
    for (final size in _sizes) {
      test('rush is at least 3 LU under the gurgle at size ${_size(size)} '
          'at $rate Hz', () {
        final params = {'size': size};
        final gurgle = _solo(
          StreamLayer.gurgle,
          rate: rate,
          params: params,
        ).lufs;
        final rush = _solo(StreamLayer.rush, rate: rate, params: params).lufs;
        print(
          'size $size at $rate Hz: rush '
          '${(gurgle - rush).toStringAsFixed(2)} LU under',
        );
        expect(gurgle - rush, greaterThanOrEqualTo(3.0));
      });
    }
  }

  test('balances at defaults are within 1 LU of their targets', () {
    final gurgle = _solo(StreamLayer.gurgle);
    print(
      'gurgle solo: lufs ${gurgle.lufs.toStringAsFixed(2)} '
      'phone_lufs ${gurgle.phoneLufs.toStringAsFixed(2)}',
    );
    final failures = <String>[];
    for (final (layer, target) in [
      (StreamLayer.rush, rushUnderGurgle),
      (StreamLayer.plops, plopsUnderGurgle),
    ]) {
      final m = _solo(layer);
      final under = gurgle.lufs - m.lufs;
      final phoneUnder = gurgle.phoneLufs - m.phoneLufs;
      print(
        '${layer.name} solo: lufs ${m.lufs.toStringAsFixed(2)} '
        'phone_lufs ${m.phoneLufs.toStringAsFixed(2)}; '
        '${under.toStringAsFixed(3)} LU under '
        '(phone ${phoneUnder.toStringAsFixed(3)}), target $target',
      );
      if ((under - target).abs() > 1.0) {
        failures.add('${layer.name} ${under.toStringAsFixed(2)} vs $target');
      }
    }
    expect(failures, isEmpty);
  });

  for (final rate in [44100, 48000]) {
    test('full mix is -20 ± 1 LUFS at $rate Hz', () {
      final m = _fullMix(rate);
      print('full mix at $rate Hz: lufs ${m.lufs.toStringAsFixed(2)}');
      expect(m.lufs, inInclusiveRange(-21.0, -19.0));
    });
  }
}
