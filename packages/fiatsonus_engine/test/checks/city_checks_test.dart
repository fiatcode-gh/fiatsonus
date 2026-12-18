import 'dart:typed_data';

import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:fiatsonus_engine/offline.dart';
import 'package:test/test.dart';

import '../support/fake_soundscape.dart';
import 'soundscape_checks.dart';

// PLAN locked decision 5: no click variant, the absolute limit judges the
// full mix (see the click margin group below).
const _config = SoundscapeCheckConfig(
  id: 'city',
  lufsMin: -21.0,
  lufsMax: -19.0,
  // The edge and corner renders measure -26.03 (48 kHz, traffic 0, distance
  // 1, time 1) to -13.81 (44.1 kHz, traffic 1, distance 0, time 0): widened
  // by about 3 LU and rounded out.
  edgeLufsMin: -29.0,
  edgeLufsMax: -10.0,
  levelSeconds: 600,
  // Kept at 0.5 while the fade-law check passes at both rates (the limiter
  // must stay linear, peak under 16000). The 55 s default render peaks at
  // 12886 (44.1 kHz) and 12132 (48 kHz) at 0.5.
  stressGain: 0.5,
);

/// The busiest corner: the most pass-bys at the highest rate.
const _busy = {'traffic': 1.0, 'time': 0.0};

/// Most vehicles and hiss voices allowed at once at [_busy] (16 slots plus
/// the 4 hiss voices). 600 s there start 442 pass-bys, drop none and peak at
/// 10 (44.1 kHz) and 9 (48 kHz) voices.
const _busyMaxVoices = 20;

/// Every edge and corner the generic edge check renders.
List<Map<String, double>> _edges(List<ParamSpec> specs) => [
  for (final spec in specs) ...[
    {spec.id: 0.0},
    {spec.id: 1.0},
  ],
  ...paramCorners(specs),
];

void main() {
  defineSoundscapeChecks(_config);

  group('S8: a master fault resets the city', () {
    for (final rate in checkRates) {
      test('$rate Hz: during a pass-by', () {
        final city = CitySoundscape();
        final fake = FakeSoundscape(left: 0, right: 0);
        final master = Master(sampleRate: rate, seed: 1)
          ..add(city)
          ..add(fake)
          ..start(city.id)
          ..start(fake.id);
        final out = Int16List(kBlockFrames * 2);
        // At least 400 blocks, then on until a vehicle is passing.
        var blocks = 0;
        while (blocks < 400 || city.activeVehicles == 0) {
          master.render(out, kBlockFrames);
          blocks++;
        }
        expect(city.isQuiet, isFalse);
        fake.faultAtBlock = fake.renderCount;

        master.render(out, kBlockFrames);
        expect(out, everyElement(0));
        expect(master.faultBlocks, 1);
        expect(city.isQuiet, isTrue);
        expect(city.activeVehicles, 0);

        master.render(out, kBlockFrames);
        expect(city.isQuiet, isFalse);
        // The master restarts the slot with a 2 s fade-in.
        for (var b = 0; b < 2 * rate ~/ kBlockFrames; b++) {
          master.render(out, kBlockFrames);
        }
        expect(out.any((s) => s != 0), isTrue, reason: 'audio resumes');
        expect(master.faultBlocks, 1);
      });
    }
  });

  // The full mix's largest maxJumpZ against the limit 12, at 44.1 / 48 kHz:
  // static (600 s) 5.06 / 5.47; sweeps traffic 4.87 / 4.65, distance
  // 4.61 / 4.83, time 4.71 / 4.75; toggle 4.50 / 4.70; edges 5.96 / 5.24.
  group('click margin', () {
    for (final rate in checkRates) {
      test('$rate Hz: static, sweeps, toggle and edges under the limit', () {
        final specs = CitySoundscape().params;
        final margins = <String, double>{};
        double z(MasterRun run) => maxJumpZ(run.out, run.frames);

        margins['static'] = z(
          renderMaster(CitySoundscape(), rate: rate, seconds: 600),
        );
        for (final spec in specs) {
          margins['sweep ${spec.id}'] = z(
            renderSweep(CitySoundscape(), rate: rate, paramId: spec.id),
          );
        }
        margins['toggle'] = z(
          renderMaster(
            CitySoundscape(),
            rate: rate,
            seconds: 30,
            beforeChunk: (run, f) {
              final counter = f * 2 ~/ rate;
              for (var i = 0; i < specs.length; i++) {
                run.master.setParam(
                  'city',
                  specs[i].id,
                  (counter >> i & 1).toDouble(),
                );
              }
            },
          ),
        );
        var edges = 0.0;
        for (final params in _edges(specs)) {
          final e = z(
            renderMaster(
              CitySoundscape(),
              rate: rate,
              seconds: 20,
              params: params,
            ),
          );
          if (e > edges) edges = e;
        }
        margins['edges'] = edges;

        print(
          'CLICK MARGIN $rate Hz (limit $maxJump): ${[for (final MapEntry(:key, :value) in margins.entries) '$key ${value.toStringAsFixed(2)}'].join(', ')}',
        );
        margins.forEach(
          (name, value) =>
              expect(value, lessThanOrEqualTo(maxJump), reason: name),
        );
      });
    }
  });

  group('busy corner: traffic 1, time 0 for 600 s', () {
    for (final rate in checkRates) {
      test('$rate Hz: clean, no vehicle dropped, voices bounded', () {
        final city = CitySoundscape();
        final run = renderMaster(city, rate: rate, seconds: 600, params: _busy);
        print(
          'BUSY $rate Hz: started ${city.vehiclesStarted}, dropped '
          '${city.vehiclesDropped}, max voices ${run.maxVoices}, '
          'maxJumpZ ${maxJumpZ(run.out, run.frames).toStringAsFixed(2)}, '
          'peak ${peakAbs(run.out, run.frames)}',
        );
        expectCleanRender(run, 'busy corner');
        expect(city.vehiclesDropped, 0);
        expect(run.maxVoices, lessThanOrEqualTo(_busyMaxVoices));
      });
    }
  });

  group('level over seeds', () {
    for (final rate in checkRates) {
      test('$rate Hz: seeds 1..10, 10 s..600 s, in band and no DC', () {
        final levels = <double>[];
        for (var seed = 1; seed <= 10; seed++) {
          final run = renderMaster(
            CitySoundscape(),
            rate: rate,
            seconds: 600,
            seed: seed,
          );
          levels.add(run.lufs(10, 600));
          for (final channel in [0, 1]) {
            expect(
              dcOffset(run.out, run.frames, channel).abs(),
              lessThan(maxDc),
              reason: 'seed $seed: DC channel $channel',
            );
          }
        }
        print(
          'SEED LUFS $rate Hz: '
          '${levels.map((l) => l.toStringAsFixed(2)).join(' ')}',
        );
        for (var i = 0; i < levels.length; i++) {
          expect(
            levels[i],
            inInclusiveRange(_config.lufsMin, _config.lufsMax),
            reason: 'seed ${i + 1}',
          );
        }
      });
    }
  });
}
