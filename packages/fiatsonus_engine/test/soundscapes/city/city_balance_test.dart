@Timeout(Duration(minutes: 30))
library;

import 'dart:typed_data';

import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:fiatsonus_engine/offline.dart';
import 'package:test/test.dart';

import '../../checks/soundscape_checks.dart';

/// LU under the tires solo at defaults (PLAN locked decision 6).
const _humUnder = 4.0;
const _rumbleUnder = 10.0;
const _enginesUnder = 10.0;

/// Allowed distance from every balance target, in LU.
const _tolerance = 1.0;

/// S4: largest distance of a layer solo under the full mix, in LU.
const _floor = 22.0;

/// The air-brake hiss (PLAN locked decision 19), measured in its own
/// half-second windows: LU under the tires solo at [_hissTarget], the
/// least it sits under the tires at [_hissClosest], and the fewest hisses
/// each hiss setting holds in 600 s. The floor is [_floor].
const _hissUnder = 11.0;
const _hissCeiling = 1.0;
const _hissMin = 10;

/// Largest spread of the five soundscapes' phone loudness, in LU (P8).
const _p8Limit = 2.0;

/// Mean full-mix loudness of seeds 1..[_seeds] at defaults over 10..600 s
/// (PLAN locked decision 7), and the allowed distance of the mean at each
/// rate.
const _mixLufs = -20.0;
const _mixTolerance = {48000: 0.10, 44100: 0.3};

/// Every seed's own loudness stays in this band.
const _seedMin = -21.0;
const _seedMax = -19.0;

/// Seeds 1..[_seeds] make up the population.
const _seeds = 10;

/// Pass-bys started in 600 s at Traffic 0 (locked decision 8), and the
/// fewest at the Traffic 0, Time 1 corner.
const _traffic0Min = 14;
const _traffic0Max = 26;
const _corner0Min = 6;

const _seconds = 600.0;
const _from = 10.0;

const _defaults = 'defaults';
const _traffic0 = 'Traffic 0';
const _distance0 = 'Distance 0';
const _time0 = 'Time 0';
const _corner = 'Traffic 0, Time 1';
const _hissTarget = 'Traffic 1';
const _hissClosest = 'Traffic 1, Distance 0';
const _hissFloorSettings = [
  _hissTarget,
  _hissClosest,
  'Traffic 1, Time 0',
  'Traffic 1, Distance 1',
];

const _settings = <String, Map<String, double>>{
  _defaults: {},
  _traffic0: {'traffic': 0.0},
  _distance0: {'distance': 0.0},
  _time0: {'time': 0.0},
  _corner: {'traffic': 0.0, 'time': 1.0},
  _hissTarget: {'traffic': 1.0},
  _hissClosest: {'traffic': 1.0, 'distance': 0.0},
  'Traffic 1, Time 0': {'traffic': 1.0, 'time': 0.0},
  'Traffic 1, Distance 1': {'traffic': 1.0, 'distance': 1.0},
};

/// The pass-bys judged as one layer.
const _passBys = {CityLayer.tires, CityLayer.engines, CityLayer.hiss};

/// The layers the floor judges at every setting, by name.
const _floorLayers = <String, Set<CityLayer>>{
  'rumble': {CityLayer.rumble},
  'hum': {CityLayer.hum},
  'pass-bys': _passBys,
};

/// What one render yields; renders are too large to keep.
final class _Stats {
  _Stats(this.lufs, this.peak, this.started, this.silentWindows, this.phone);

  /// Loudness over 10..600 s.
  final double lufs;
  final int peak;

  /// Pass-bys that got a slot.
  final int started;

  /// 10 s windows of the render whose loudness is not finite.
  final int silentWindows;

  /// Phone loudness over 10..600 s; only measured for full mixes.
  final double? phone;
}

final _cache = <String, _Stats>{};

String _name(Set<CityLayer>? solo) =>
    solo == null ? 'mix' : solo.map((l) => l.name).join('+');

/// Renders 600 s of City, [solo] (null: the full mix) at [setting], with
/// [seed] at [rate]; cached.
_Stats _stats(
  Set<CityLayer>? solo,
  String setting, {
  int seed = 1,
  int rate = 48000,
}) {
  final key = '${_name(solo)} @ $setting seed $seed $rate Hz';
  return _cache.putIfAbsent(key, () {
    final scape = CitySoundscape(solo: solo);
    final run = renderMaster(
      scape,
      rate: rate,
      seconds: _seconds,
      seed: seed,
      params: _settings[setting]!,
    );
    var silent = 0;
    for (var t = 0.0; t < _seconds; t += 10) {
      if (!lufsOf(run.out, rate, run.at(t), run.at(t + 10)).isFinite) {
        silent++;
      }
    }
    final s = _Stats(
      run.lufs(_from, _seconds),
      peakAbs(run.out, run.frames),
      scape.vehiclesStarted,
      silent,
      solo == null
          ? measureTexture(
              run.out,
              rate,
              run.at(_from),
              run.at(_seconds),
            ).phoneLufs
          : null,
    );
    print(
      '$key: ${s.lufs.toStringAsFixed(2)} LUFS, peak ${s.peak}, '
      '${s.started} pass-bys, $silent silent 10 s windows'
      '${s.phone == null ? '' : ', phone ${s.phone!.toStringAsFixed(2)}'}',
    );
    return s;
  });
}

double _lufs(Set<CityLayer>? solo, String setting) =>
    _stats(solo, setting).lufs;

/// The hiss solo's windows at a setting: the first frame of every chunk in
/// which a hiss began, inside 10..600 s.
final _hissWindows = <String, List<int>>{};

/// Loudness of a stem over the hiss windows, by stem and setting.
final _hissCache = <String, double>{};

/// Loudness of [solo] (null: the full mix) at [setting] over every
/// half-second window from the start of a hiss (PLAN locked decision 19);
/// the windows come from the hiss solo's render. Cached.
double _hissLufs(Set<CityLayer>? solo, String setting) {
  final key = '${_name(solo)} @ $setting';
  final cached = _hissCache[key];
  if (cached != null) return cached;
  const rate = 48000;
  const win = rate ~/ 2;
  final hissOnly =
      solo != null && solo.length == 1 && solo.single == CityLayer.hiss;
  final starts = hissOnly ? <int>[] : _windowsOf(setting);
  final scape = CitySoundscape(solo: solo);
  var previousCount = 0;
  var previousFrame = 0;
  final run = renderMaster(
    scape,
    rate: rate,
    seconds: _seconds,
    params: _settings[setting]!,
    beforeChunk: hissOnly
        ? (_, frame) {
            final count = scape.activeVoices - scape.activeVehicles;
            if (count > previousCount) starts.add(previousFrame);
            previousCount = count;
            previousFrame = frame;
          }
        : null,
  );
  if (hissOnly) {
    starts.retainWhere((s) => s >= run.at(_from) && s + win <= run.frames);
    _hissWindows[setting] = starts;
  }
  final meter = LoudnessMeter(rate);
  for (final start in starts) {
    meter.add(
      Int16List.sublistView(run.out, start * 2, (start + win) * 2),
      win,
    );
  }
  final lufs = meter.lufs;
  print(
    'hiss windows $key: ${starts.length} windows, '
    '${lufs.toStringAsFixed(2)} LUFS',
  );
  return _hissCache[key] = lufs;
}

/// The hiss windows at [setting], rendering the hiss solo if needed.
List<int> _windowsOf(String setting) {
  if (!_hissWindows.containsKey(setting)) {
    _hissLufs({CityLayer.hiss}, setting);
  }
  return _hissWindows[setting]!;
}

/// LU the hiss sits under [solo] (null: the full mix) at [setting], in the
/// hiss's own windows.
double _hissUnderOf(Set<CityLayer>? solo, String setting) =>
    _hissLufs(solo, setting) - _hissLufs({CityLayer.hiss}, setting);

Matcher _near(double target, double tolerance) =>
    inInclusiveRange(target - tolerance, target + tolerance);

double _mean(Iterable<double> values) =>
    values.reduce((a, b) => a + b) / values.length;

/// Phone loudness over 10..70 s of a 74 s render of soundscape [id] at
/// 48 kHz, seed 1, defaults (PLAN section 2's record).
double _otherPhone(String id) {
  final run = renderMaster(createSoundscape(id)!, rate: 48000, seconds: 74);
  return measureTexture(run.out, 48000, run.at(_from), run.at(70)).phoneLufs;
}

void main() {
  group('balance', () {
    final cases = <(CityLayer, double)>[
      (CityLayer.hum, _humUnder),
      (CityLayer.rumble, _rumbleUnder),
      (CityLayer.engines, _enginesUnder),
    ];
    for (final (layer, target) in cases) {
      test('${layer.name} sits $target ± $_tolerance LU under the tires at '
          '$_defaults', () {
        final u =
            _lufs({CityLayer.tires}, _defaults) - _lufs({layer}, _defaults);
        print('${layer.name} under tires: ${u.toStringAsFixed(2)} LU');
        expect(u, _near(target, _tolerance), reason: '$u LU');
      });
    }
  });

  group('layer floor', () {
    void floor(String name, Set<CityLayer> solo, String setting) {
      test('$name sits at most $_floor LU under the mix at $setting', () {
        final s = _lufs(solo, setting);
        expect(s.isFinite, isTrue, reason: '$name is silent');
        final u = _lufs(null, setting) - s;
        print('floor $name @ $setting: ${u.toStringAsFixed(2)} LU');
        expect(u, lessThanOrEqualTo(_floor), reason: '$u LU');
      });
    }

    for (final setting in _settings.keys) {
      for (final MapEntry(key: name, value: solo) in _floorLayers.entries) {
        floor(name, solo, setting);
      }
    }
    floor('engines', {CityLayer.engines}, _defaults);
  });

  group('air-brake hiss', () {
    for (final setting in _hissFloorSettings) {
      test('holds at least $_hissMin hisses in 600 s at $setting', () {
        final n = _windowsOf(setting).length;
        print('hisses @ $setting: $n');
        expect(n, greaterThanOrEqualTo(_hissMin));
      });
    }

    test('sits $_hissUnder ± $_tolerance LU under the tires at '
        '$_hissTarget', () {
      final u = _hissUnderOf({CityLayer.tires}, _hissTarget);
      print('hiss under tires @ $_hissTarget: ${u.toStringAsFixed(2)} LU');
      expect(u, _near(_hissUnder, _tolerance), reason: '$u LU');
    });

    for (final setting in _hissFloorSettings) {
      test('sits at most $_floor LU under the mix at $setting', () {
        final u = _hissUnderOf(null, setting);
        print('hiss floor @ $setting: ${u.toStringAsFixed(2)} LU');
        expect(u, lessThanOrEqualTo(_floor), reason: '$u LU');
      });
    }

    test('sits at least $_hissCeiling LU under the tires at '
        '$_hissClosest', () {
      final u = _hissUnderOf({CityLayer.tires}, _hissClosest);
      print('hiss ceiling @ $_hissClosest: ${u.toStringAsFixed(2)} LU');
      expect(u, greaterThanOrEqualTo(_hissCeiling), reason: '$u LU');
    });
  });

  group('Traffic 0', () {
    test('starts $_traffic0Min..$_traffic0Max pass-bys in 600 s', () {
      final n = _stats(null, _traffic0).started;
      expect(n, inInclusiveRange(_traffic0Min, _traffic0Max));
    });

    test('the rumble sounds in every 10 s window', () {
      expect(_stats({CityLayer.rumble}, _traffic0).silentWindows, 0);
    });

    test('starts at least $_corner0Min pass-bys in 600 s at $_corner', () {
      expect(_stats(null, _corner).started, greaterThanOrEqualTo(_corner0Min));
    });
  });

  for (final rate in checkRates) {
    test('seeds 1..$_seeds at $rate Hz sit in $_seedMin..$_seedMax LUFS and '
        'average $_mixLufs ± ${_mixTolerance[rate]}', () {
      final values = [
        for (var seed = 1; seed <= _seeds; seed++)
          _stats(null, _defaults, seed: seed, rate: rate).lufs,
      ];
      final mean = _mean(values);
      print(
        'POPULATION $rate Hz: '
        '${values.map((v) => v.toStringAsFixed(2)).join(' ')} '
        'mean ${mean.toStringAsFixed(3)}',
      );
      for (final v in values) {
        expect(v, inInclusiveRange(_seedMin, _seedMax), reason: '$v LUFS');
      }
      expect(mean, _near(_mixLufs, _mixTolerance[rate]!), reason: '$mean');
    });

    test('the full mix of seeds 1..$_seeds at $rate Hz peaks at most '
        '$maxLegalPeak', () {
      final peaks = [
        for (var seed = 1; seed <= _seeds; seed++)
          _stats(null, _defaults, seed: seed, rate: rate).peak,
      ];
      print('PEAKS $rate Hz: ${peaks.join(' ')}');
      for (final p in peaks) {
        expect(p, lessThanOrEqualTo(maxLegalPeak));
      }
    });
  }

  test('P8: the five phone loudnesses spread at most $_p8Limit LU', () {
    final phones = <String, double>{
      for (final id in soundscapeIds)
        id: id == 'city'
            ? _mean([
                for (var seed = 1; seed <= _seeds; seed++)
                  _stats(null, _defaults, seed: seed).phone!,
              ])
            : _otherPhone(id),
    };
    final values = phones.values;
    final spread =
        values.reduce((a, b) => a > b ? a : b) -
        values.reduce((a, b) => a < b ? a : b);
    print(
      'P8: ${phones.entries.map((e) => '${e.key} ${e.value.toStringAsFixed(2)}').join(', ')}; '
      'spread ${spread.toStringAsFixed(2)}',
    );
    expect(spread, lessThanOrEqualTo(_p8Limit), reason: '$spread LU');
  });
}
