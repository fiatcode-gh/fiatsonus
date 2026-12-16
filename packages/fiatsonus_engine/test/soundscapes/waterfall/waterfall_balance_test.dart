import 'package:fiatsonus_engine/offline.dart';
import 'package:fiatsonus_engine/src/soundscapes/waterfall/waterfall.dart';
import 'package:test/test.dart';

import '../../checks/soundscape_checks.dart';

/// LU under the roar solo for each new layer (PLAN K3).
const _targets = {
  WaterfallLayer.motion: 9.0,
  WaterfallLayer.weight: 11.0,
  WaterfallLayer.pool: 15.0,
};

const _fullLufs = -20.0;
const _rate = 48000;

/// M2: 120 s through the master at defaults, seed 1, measured over 10-120 s.
TextureMetrics _measure(Set<WaterfallLayer>? solo) {
  final run = renderMaster(Waterfall(solo: solo), rate: _rate, seconds: 120);
  return measureTexture(run.out, _rate, run.at(10), run.at(120));
}

void main() {
  late TextureMetrics roar;
  late TextureMetrics full;
  final layers = <WaterfallLayer, TextureMetrics>{};

  setUpAll(() {
    roar = _measure({WaterfallLayer.roar});
    full = _measure(null);
    for (final layer in _targets.keys) {
      layers[layer] = _measure({layer});
    }
    print(
      'M2 roar ${roar.lufs.toStringAsFixed(2)} LUFS '
      '(phone ${roar.phoneLufs.toStringAsFixed(2)})',
    );
    print(
      'M2 full ${full.lufs.toStringAsFixed(2)} LUFS '
      '(phone ${full.phoneLufs.toStringAsFixed(2)})',
    );
    for (final MapEntry(key: layer, value: m) in layers.entries) {
      print(
        'M2 ${layer.name} ${(roar.lufs - m.lufs).toStringAsFixed(2)} LU under '
        '(phone ${(roar.phoneLufs - m.phoneLufs).toStringAsFixed(2)})',
      );
    }
  });

  for (final MapEntry(key: layer, value: target) in _targets.entries) {
    test('${layer.name} sits $target LU under the roar', () {
      expect(roar.lufs - layers[layer]!.lufs, closeTo(target, 0.5));
    });
  }

  test('the full mix sits at $_fullLufs LUFS', () {
    expect(full.lufs, closeTo(_fullLufs, 0.5));
  });
}
