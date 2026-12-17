import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fiatsonus_engine/src/core/engine_constants.dart';
import 'package:fiatsonus_engine/src/primitives/noise_table.dart';
import 'package:fiatsonus_engine/src/soundscapes/city/city_vehicle.dart';
import 'package:test/test.dart';

const _rates = [44100, 48000];
final _banks = <int, NoiseBank>{};

NoiseBank _bank(int rate) => _banks.putIfAbsent(rate, () => NoiseBank(rate, 1));

/// A pass-by's begin values; every test changes only what it measures.
final class _Pass {
  int offset = 0;
  double seconds = 3;
  double tireLevel = 0.5;
  double engineLevel = 0.5;
  double metres = 30;
  double angle = 0;
  int direction = 1;
  double drop = 0.05;
  double tireHz = 800;
  double tireQ = 0.6;
  double engineHz = 80;
  double engineLowPassHz = 600;
  int oscillators = 2;
  double detune0 = 0;
  double detune1 = 0.005;
  double detune2 = -0.005;
  int pinkPos = 1000;
  int brownPos = 2000;
  bool toneEngine = true;
  bool audible = true;

  void beginOn(CityVehicle v) => v.begin(
    offset: offset,
    seconds: seconds,
    tireLevel: tireLevel,
    engineLevel: engineLevel,
    metres: metres,
    angle: angle,
    direction: direction,
    drop: drop,
    tireHz: tireHz,
    tireQ: tireQ,
    engineHz: engineHz,
    engineLowPassHz: engineLowPassHz,
    oscillators: oscillators,
    detune0: detune0,
    detune1: detune1,
    detune2: detune2,
    pinkPos: pinkPos,
    brownPos: brownPos,
    toneEngine: toneEngine,
    audible: audible,
  );

  int frames(int rate) => math.max(2, (seconds * rate).round());
}

/// Render flags and wobbles.
final class _Play {
  bool tires = true;
  bool engines = true;
  double wobble0 = 0;
  double wobble1 = 0;
  double wobble2 = 0;
}

CityVehicle _vehicle(int rate, _Pass pass) {
  final v = CityVehicle()..prepare(rate);
  pass.beginOn(v);
  return v;
}

void _block(
  CityVehicle v,
  NoiseBank bank,
  Float32List bl,
  Float32List br,
  int frames,
  _Play play,
) => v.render(
  bank,
  bl,
  br,
  frames,
  tires: play.tires,
  engines: play.engines,
  wobble0: play.wobble0,
  wobble1: play.wobble1,
  wobble2: play.wobble2,
);

/// Renders [v] alone in 256-frame blocks over [total] frames.
(Float32List, Float32List) _render(
  CityVehicle v,
  int rate,
  int total, [
  _Play? play,
]) {
  final p = play ?? _Play();
  final bank = _bank(rate);
  final left = Float32List(total);
  final right = Float32List(total);
  final bl = Float32List(kBlockFrames);
  final br = Float32List(kBlockFrames);
  for (var at = 0; at < total; at += kBlockFrames) {
    final n = math.min(kBlockFrames, total - at);
    bl.fillRange(0, n, 0.0);
    br.fillRange(0, n, 0.0);
    _block(v, bank, bl, br, n, p);
    left.setRange(at, at + n, bl);
    right.setRange(at, at + n, br);
  }
  return (left, right);
}

/// The whole pass-by of [pass] plus one block, at [rate].
(Float32List, Float32List) _pass(int rate, _Pass pass, [_Play? play]) =>
    _render(
      _vehicle(rate, pass),
      rate,
      pass.offset + pass.frames(rate) + kBlockFrames,
      play,
    );

double _peak(Float32List l, Float32List r) {
  var m = 0.0;
  for (var i = 0; i < l.length; i++) {
    m = math.max(m, math.max(l[i].abs(), r[i].abs()));
  }
  return m;
}

bool _allZero(Float32List b, [int from = 0, int? to]) {
  for (var i = from; i < (to ?? b.length); i++) {
    if (b[i] != 0.0) return false;
  }
  return true;
}

/// Energy of both channels over `[from, to)`.
double _energy(Float32List l, Float32List r, int from, int to) {
  var e = 0.0;
  for (var i = from; i < to; i++) {
    e += l[i] * l[i] + r[i] * r[i];
  }
  return e;
}

double _balance(Float32List l, Float32List r, int from, int to) {
  var el = 0.0, er = 0.0;
  for (var i = from; i < to; i++) {
    el += l[i] * l[i];
    er += r[i] * r[i];
  }
  return (er - el) / (er + el);
}

/// Zero crossings of `L + R` per second / 2 over `[from, to)`.
double _zeroCrossingHz(
  Float32List l,
  Float32List r,
  int from,
  int to,
  int rate,
) {
  var count = 0;
  var last = l[from] + r[from];
  for (var i = from + 1; i < to; i++) {
    final x = l[i] + r[i];
    if (x != 0.0) {
      if (last != 0.0 && (x > 0) != (last > 0)) count++;
      last = x;
    }
  }
  return count / 2 / ((to - from) / rate);
}

double _median(List<double> xs) {
  final s = [...xs]..sort();
  return (s[s.length ~/ 2 - 1] + s[s.length ~/ 2]) / 2;
}

/// Early-over-late zero-crossing rate of the first and last third.
double _earlyOverLate(int rate, _Pass pass, _Play play) {
  final (l, r) = _pass(rate, pass, play);
  final n = pass.frames(rate);
  final third = n ~/ 3;
  return _zeroCrossingHz(l, r, 0, third, rate) /
      _zeroCrossingHz(l, r, n - third, n, rate);
}

/// The tone engine's pitch ratio, second eighth over seventh.
double _toneRatio(int rate, double drop) {
  final pass = _Pass()
    ..detune0 = 0
    ..detune1 = 0
    ..detune2 = 0
    ..engineLowPassHz = 900
    ..engineHz = 100
    ..seconds = 10
    ..drop = drop;
  final play = _Play()..tires = false;
  final (l, r) = _pass(rate, pass, play);
  final e = pass.frames(rate) ~/ 8;
  return _zeroCrossingHz(l, r, e, 2 * e, rate) /
      _zeroCrossingHz(l, r, 6 * e, 7 * e, rate);
}

void _expectClose(
  (Float32List, Float32List) a,
  (Float32List, Float32List) b,
  double tolerance,
) {
  for (var i = 0; i < a.$1.length; i++) {
    expect(a.$1[i], closeTo(b.$1[i], tolerance), reason: 'L at $i');
    expect(a.$2[i], closeTo(b.$2[i], tolerance), reason: 'R at $i');
  }
}

bool _same((Float32List, Float32List) a, (Float32List, Float32List) b) {
  for (var i = 0; i < a.$1.length; i++) {
    if (a.$1[i] != b.$1[i] || a.$2[i] != b.$2[i]) return false;
  }
  return true;
}

void main() {
  for (final rate in _rates) {
    group('$rate Hz', () {
      test('a vehicle that was not started is idle and adds zeros', () {
        final v = CityVehicle()..prepare(rate);
        expect(v.isActive, isFalse);
        expect(v.isQuiet, isTrue);
        final (l, r) = _render(v, rate, 4 * kBlockFrames);
        expect(_allZero(l) && _allZero(r), isTrue);
      });

      test('a pass-by lasts round(seconds × rate) frames after its '
          'offset', () {
        final pass = _Pass()..offset = 100;
        final n = pass.frames(rate);
        expect(n, (3 * rate).round());
        final v = _vehicle(rate, pass);
        final bank = _bank(rate);
        final total = 100 + n + 2 * kBlockFrames;
        final left = Float32List(total);
        final right = Float32List(total);
        final bl = Float32List(kBlockFrames);
        final br = Float32List(kBlockFrames);
        final play = _Play();
        // Blocks end one frame before the pass-by's end, then one frame.
        var at = 0;
        while (at < total) {
          var size = math.min(kBlockFrames, total - at);
          final end = 100 + n;
          if (at < end - 1 && at + size > end - 1) size = end - 1 - at;
          if (at == end - 1) size = 1;
          bl.fillRange(0, size, 0.0);
          br.fillRange(0, size, 0.0);
          _block(v, bank, bl, br, size, play);
          left.setRange(at, at + size, bl);
          right.setRange(at, at + size, br);
          at += size;
          expect(v.isActive, at < end, reason: 'after $at frames');
        }
        expect(_allZero(left, 0, 100) && _allZero(right, 0, 100), isTrue);
        expect(_peak(left, right), greaterThan(0.0));
        expect(_energy(left, right, 100, 100 + n), greaterThan(0.0));
        expect(_allZero(left, 100 + n) && _allZero(right, 100 + n), isTrue);
        expect(v.isQuiet, isTrue);
      });

      test('the first and last frame are exact zeros and the ends do not '
          'jump', () {
        final pass = _Pass()..offset = 37;
        final (l, r) = _pass(rate, pass);
        final n = pass.frames(rate);
        final first = 37;
        final last = 37 + n - 1;
        expect([l[first], r[first], l[last], r[last]], [0.0, 0.0, 0.0, 0.0]);
        final limit = 0.01 * _peak(l, r);
        final w = (0.05 * rate).round();
        for (final (from, to) in [(first, first + w), (last - w, last + 1)]) {
          for (var i = from + 1; i < to; i++) {
            expect((l[i] - l[i - 1]).abs(), lessThan(limit), reason: 'L $i');
            expect((r[i] - r[i - 1]).abs(), lessThan(limit), reason: 'R $i');
          }
        }
      });

      for (final layer in ['tires', 'engine']) {
        test('the $layer alone swells in the middle of the pass-by', () {
          final pass = _Pass()..seconds = 4;
          final play = _Play()
            ..tires = layer == 'tires'
            ..engines = layer == 'engine';
          final (l, r) = _pass(rate, pass, play);
          final e = pass.frames(rate) ~/ 8;
          final db = [
            for (var s = 0; s < 8; s++)
              10 * math.log(_energy(l, r, s * e, (s + 1) * e)) / math.ln10,
          ];
          final loudest = db.indexOf(db.reduce(math.max));
          expect(loudest, anyOf(3, 4));
          expect(db[0], lessThan(db[loudest] - 8));
          expect(db[7], lessThan(db[loudest] - 8));
        });
      }

      test('the pass-by pans across in its direction and leans to its '
          'angle', () {
        double eighthBalance(int direction, int eighth) {
          final pass = _Pass()..direction = direction;
          final (l, r) = _pass(rate, pass);
          final e = pass.frames(rate) ~/ 8;
          return _balance(l, r, eighth * e, (eighth + 1) * e);
        }

        expect(eighthBalance(1, 0), lessThan(-0.5));
        expect(eighthBalance(1, 7), greaterThan(0.5));
        expect(eighthBalance(-1, 0), greaterThan(0.5));
        expect(eighthBalance(-1, 7), lessThan(-0.5));

        double whole(double degrees) {
          final pass = _Pass()..angle = degrees * math.pi / 180;
          final (l, r) = _pass(rate, pass);
          return _balance(l, r, 0, l.length);
        }

        expect(whole(20), greaterThan(0.0));
        expect(whole(-20), lessThan(0.0));
      });

      test('the tone engine falls by the pitch law', () {
        final steep = _toneRatio(rate, 0.08);
        final gentle = _toneRatio(rate, 0.03);
        printOnFailure('ratios at $rate Hz: $steep, $gentle');
        expect(steep, inInclusiveRange(1.06, 1.095));
        expect(gentle, inInclusiveRange(1.018, 1.040));
      });

      test('the noise engine falls in pitch', () {
        final ratios = [
          for (var k = 0; k < 8; k++)
            _earlyOverLate(
              rate,
              _Pass()
                ..toneEngine = false
                ..engineHz = 100
                ..drop = 0.08
                ..seconds = 10
                ..brownPos = 1000 + 20011 * k,
              _Play()..tires = false,
            ),
        ];
        // Higher early than late by at least half the law's rise (about 1.08
        // between the thirds' centres); with no fall the median sits within
        // about 1 % of 1.
        expect(_median(ratios), greaterThan(1.03));
      });

      test('the tires fall in pitch', () {
        final ratios = [
          for (var k = 0; k < 8; k++)
            _earlyOverLate(
              rate,
              _Pass()
                ..tireHz = 800
                ..tireQ = 2
                ..drop = 0.08
                ..seconds = 10
                ..pinkPos = 1000 + 20011 * k,
              _Play()..engines = false,
            ),
        ];
        // Higher early than late by at least half the law's rise (about 1.08
        // between the thirds' centres); with no fall the median sits within
        // about 1 % of 1.
        expect(_median(ratios), greaterThan(1.03));
      });

      test('the noise engine is brown noise at the engine pitch', () {
        final engineOnly = _Play()..tires = false;
        _Pass noise() => _Pass()..toneEngine = false;
        expect(
          _same(
            _pass(rate, noise()..brownPos = 1000, engineOnly),
            _pass(rate, noise()..brownPos = 50000, engineOnly),
          ),
          isFalse,
        );
        double rateAt(double hz) {
          final pass = noise()..engineHz = hz;
          final (l, r) = _pass(rate, pass, engineOnly);
          return _zeroCrossingHz(l, r, 0, pass.frames(rate), rate);
        }

        expect(rateAt(60), lessThan(rateAt(180)));
      });

      test('the tone engine does not read the brown table', () {
        final engineOnly = _Play()..tires = false;
        expect(
          _same(
            _pass(rate, _Pass()..brownPos = 1000, engineOnly),
            _pass(rate, _Pass()..brownPos = 50000, engineOnly),
          ),
          isTrue,
        );
      });

      test('oscillator count, wobble and detune shape the tone engine', () {
        final engineOnly = _Play()..tires = false;
        final base = _pass(rate, _Pass()..oscillators = 2, engineOnly);
        expect(
          _same(base, _pass(rate, _Pass()..oscillators = 3, engineOnly)),
          isFalse,
        );
        expect(
          _same(
            base,
            _pass(
              rate,
              _Pass()..oscillators = 2,
              _Play()
                ..tires = false
                ..wobble0 = 0.7,
            ),
          ),
          isFalse,
        );
        final flat = _pass(rate, _Pass()..detune1 = 0, engineOnly);
        expect(
          _same(flat, _pass(rate, _Pass()..detune1 = 0.01, engineOnly)),
          isFalse,
        );
      });

      test('the layer flags drop one part each', () {
        final pass = _Pass();
        final none = _pass(
          rate,
          pass,
          _Play()
            ..tires = false
            ..engines = false,
        );
        expect(_allZero(none.$1) && _allZero(none.$2), isTrue);
        final silent = _vehicle(rate, pass);
        _render(
          silent,
          rate,
          pass.frames(rate) + 1,
          _Play()
            ..tires = false
            ..engines = false,
        );
        expect(silent.isActive, isFalse);

        final full = _pass(rate, pass);
        final tires = _pass(rate, pass, _Play()..engines = false);
        final engine = _pass(rate, pass, _Play()..tires = false);
        final sumL = Float32List(full.$1.length);
        final sumR = Float32List(full.$1.length);
        for (var i = 0; i < sumL.length; i++) {
          sumL[i] = tires.$1[i] + engine.$1[i];
          sumR[i] = tires.$2[i] + engine.$2[i];
        }
        _expectClose((sumL, sumR), full, 1e-5 * _peak(full.$1, full.$2));
      });

      test('an inaudible pass-by adds zeros and ends on time', () {
        final pass = _Pass()..audible = false;
        final n = pass.frames(rate);
        final v = _vehicle(rate, pass);
        final (l, r) = _render(v, rate, n - 1);
        expect(_allZero(l) && _allZero(r), isTrue);
        expect(v.isActive, isTrue);
        final (l2, r2) = _render(v, rate, 1);
        expect(_allZero(l2) && _allZero(r2), isTrue);
        expect(v.isActive, isFalse);
      });

      test('begin while active restarts the pass-by from 0', () {
        final pass = _Pass();
        final fresh = _pass(rate, pass);
        final v = _vehicle(rate, _Pass()..seconds = 8);
        _render(v, rate, 40 * kBlockFrames);
        expect(v.isActive, isTrue);
        pass.beginOn(v);
        final restarted = _render(v, rate, pass.frames(rate) + kBlockFrames);
        expect(_same(restarted, fresh), isTrue);
        expect(v.isActive, isFalse);
      });

      test('sixteen loud vehicles together stay finite', () {
        final bank = _bank(rate);
        final vehicles = [
          for (var k = 0; k < 16; k++)
            _vehicle(
              rate,
              _Pass()
                ..tireLevel = 1
                ..engineLevel = 1
                ..metres = 20
                ..oscillators = 2 + (k & 1)
                ..toneEngine = k < 8
                ..tireQ = 4
                ..engineHz = 30 + 10.0 * k
                ..pinkPos = 997 * k
                ..brownPos = 1999 * k,
            ),
        ];
        final bl = Float32List(kBlockFrames);
        final br = Float32List(kBlockFrames);
        final play = _Play()
          ..wobble0 = 1
          ..wobble1 = -1
          ..wobble2 = 1;
        while (vehicles.any((v) => v.isActive)) {
          bl.fillRange(0, kBlockFrames, 0.0);
          br.fillRange(0, kBlockFrames, 0.0);
          for (final v in vehicles) {
            _block(v, bank, bl, br, kBlockFrames, play);
          }
          for (var i = 0; i < kBlockFrames; i++) {
            expect(bl[i].isFinite && br[i].isFinite, isTrue);
          }
        }
      });

      test('reset makes an active vehicle idle and quiet at once', () {
        final v = _vehicle(rate, _Pass());
        _render(v, rate, 20 * kBlockFrames);
        expect(v.isActive, isTrue);
        expect(v.isQuiet, isFalse);
        v.reset();
        expect(v.isActive, isFalse);
        expect(v.isQuiet, isTrue);
        final (l, r) = _render(v, rate, 2 * kBlockFrames);
        expect(_allZero(l) && _allZero(r), isTrue);
      });
    });
  }
}
