@Timeout(Duration(minutes: 20))
library;

import 'package:fiatsonus_engine/src/soundscapes/forest/forest_soundscape.dart';
import 'package:test/test.dart';

import '../../checks/soundscape_checks.dart';

/// LU under the crickets solo at defaults (PLAN locked decision 7).
const _katydidsUnder = 6.0;
const _airUnder = 18.0;
const _leavesUnder = 12.0;

/// LU of the rustle solo under the leaves solo, both at Wind 1.
const _rustleUnderLeaves = 8.0;

/// Allowed distance from every balance target, in LU.
const _tolerance = 1.0;

/// S4: largest distance of a layer solo under the full mix, in LU.
const _floor = 22.0;

/// Mean full-mix loudness of seeds 1..[_mixSeeds] at defaults over
/// 10..600 s (PLAN locked decision 10).
const _mixLufs = -20.0;

/// Allowed distance of the mean from [_mixLufs], in LU.
const _mixTolerance = 0.2;

/// Seeds 1..[_mixSeeds] make up the population the mean is taken over.
const _mixSeeds = 10;

const _defaults = 'defaults';
const _insects0 = 'Insects 0';
const _warmth0 = 'Warmth 0';
const _wind0 = 'Wind 0';
const _wind1 = 'Wind 1';

const _settings = <String, Map<String, double>>{
  _defaults: {},
  _insects0: {'insects': 0.0},
  _warmth0: {'warmth': 0.0},
  _wind0: {'wind': 0.0},
  _wind1: {'wind': 1.0},
};

/// The settings the floor judges every layer at (locked decision 6).
const _floorSettings = [_defaults, _insects0, _warmth0, _wind0];

/// Contract item 4 maps Insects 0 to no katydids: nothing sounds to judge.
const _katydidsExempt = {_insects0};

/// The leaves level is `leavesGain × Wind`: silent at Wind 0.
const _leavesExempt = {_wind0};

/// No rustle grain spawns at Wind ≤ 0.5, which every floor setting is; the
/// rustle is judged at Wind 1 instead.
const _rustleExempt = {_defaults, _insects0, _warmth0, _wind0};

const _exempt = <ForestLayer, Set<String>>{
  ForestLayer.katydids: _katydidsExempt,
  ForestLayer.leaves: _leavesExempt,
  ForestLayer.rustle: _rustleExempt,
};

/// The layers the floor judges at Wind 1, on top of [_floorSettings].
const _wind1Layers = [ForestLayer.rustle, ForestLayer.leaves];

final _cache = <String, double>{};

/// Standard loudness over 10..120 s of a 120 s master render at 48 kHz,
/// seed 1, of [layer] solo (null: the full mix) at [setting]; cached.
double _lufs(ForestLayer? layer, String setting) =>
    _cache.putIfAbsent('${layer?.name ?? 'mix'} @ $setting', () {
      final v = renderMaster(
        ForestSoundscape(solo: layer == null ? null : {layer}),
        rate: 48000,
        seconds: 120,
        params: _settings[setting]!,
      ).lufs(10, 120);
      print('${layer?.name ?? 'mix'} @ $setting: ${v.toStringAsFixed(2)} LUFS');
      return v;
    });

/// LU of [layer] solo under [reference] solo at [setting].
double _under(ForestLayer reference, ForestLayer layer, String setting) {
  final u = _lufs(reference, setting) - _lufs(layer, setting);
  print(
    '${layer.name} under ${reference.name} @ $setting: '
    '${u.toStringAsFixed(2)} LU',
  );
  return u;
}

Matcher _near(double target, double tolerance) =>
    inInclusiveRange(target - tolerance, target + tolerance);

void main() {
  group('balance', () {
    final cases = <(ForestLayer, ForestLayer, String, double)>[
      (ForestLayer.crickets, ForestLayer.katydids, _defaults, _katydidsUnder),
      (ForestLayer.crickets, ForestLayer.air, _defaults, _airUnder),
      (ForestLayer.crickets, ForestLayer.leaves, _defaults, _leavesUnder),
      (ForestLayer.leaves, ForestLayer.rustle, _wind1, _rustleUnderLeaves),
    ];
    for (final (reference, layer, setting, target) in cases) {
      test('${layer.name} sits $target ± $_tolerance LU under the '
          '${reference.name} at $setting', () {
        final u = _under(reference, layer, setting);
        expect(u, _near(target, _tolerance), reason: '$u LU');
      });
    }
  });

  group('layer floor', () {
    for (final setting in _floorSettings) {
      for (final layer in ForestLayer.values) {
        if (_exempt[layer]?.contains(setting) ?? false) continue;
        test('${layer.name} sits at most $_floor LU under the mix at '
            '$setting', () {
          final solo = _lufs(layer, setting);
          expect(solo.isFinite, isTrue, reason: '${layer.name} is silent');
          final u = _lufs(null, setting) - solo;
          print('floor ${layer.name} @ $setting: ${u.toStringAsFixed(2)} LU');
          expect(u, lessThanOrEqualTo(_floor), reason: '$u LU');
        });
      }
    }
    for (final layer in _wind1Layers) {
      test('${layer.name} sits at most $_floor LU under the mix at '
          '$_wind1', () {
        final u = _lufs(null, _wind1) - _lufs(layer, _wind1);
        print('floor ${layer.name} @ $_wind1: ${u.toStringAsFixed(2)} LU');
        expect(u, lessThanOrEqualTo(_floor), reason: '$u LU');
      });
    }
  });

  for (final rate in checkRates) {
    test('the full mix at defaults over 10..600 s averages $_mixLufs ± '
        '$_mixTolerance LUFS over seeds 1..$_mixSeeds at $rate Hz', () {
      final values = [
        for (var seed = 1; seed <= _mixSeeds; seed++)
          renderMaster(
            ForestSoundscape(),
            rate: rate,
            seconds: 600,
            seed: seed,
          ).lufs(10, 600),
      ];
      final mean = values.reduce((a, b) => a + b) / values.length;
      print(
        'POPULATION $rate Hz: '
        '${values.map((v) => v.toStringAsFixed(2)).join(' ')} '
        'mean ${mean.toStringAsFixed(3)}',
      );
      expect(mean, _near(_mixLufs, _mixTolerance), reason: '$mean LUFS');
    });
  }
}
