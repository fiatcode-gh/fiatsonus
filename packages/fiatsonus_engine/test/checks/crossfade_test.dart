import 'package:fiatsonus_engine/fiatsonus_engine.dart';
import 'package:test/test.dart';

import '../support/ocean_variants.dart';
import 'soundscape_checks.dart';

// The app's switch fades, `kSwitchInFade` and `kSwitchOutFade` in
// `apps/fiatsonus/lib/src/engine/device_sink.dart` (PLAN D5).
const _switchIn = Duration(seconds: 1);
const _switchOut = Duration(seconds: 4);
const _stopFade = Duration(seconds: 3);

/// A master holding every soundscape of [soundscapeIds], built by [build]
/// and added in order, with the first (the waterfall) started; [seconds]
/// sizes the capture. Every soundscape is also added to [scapes].
MasterRun _catalogRun(
  int rate,
  double seconds, [
  List<Soundscape>? scapes,
  Soundscape? Function(String id) build = createSoundscape,
]) {
  final all = [for (final id in soundscapeIds) build(id)!];
  scapes?.addAll(all);
  final run = MasterRun(all.first, rate: rate, seconds: seconds);
  for (var i = 1; i < all.length; i++) {
    run.master.add(all[i]);
  }
  return run;
}

void main() {
  group('an added, stopped ocean changes nothing', () {
    for (final rate in checkRates) {
      test('$rate Hz: the waterfall is byte-identical for 20 s', () {
        expect(soundscapeIds.first, 'waterfall');
        final catalog = _catalogRun(rate, 20)..renderToEnd();
        final alone = renderMaster(Waterfall(), rate: rate, seconds: 20);
        expect(catalog.out, alone.out);
      });
    }
  });

  group('switching while playing', () {
    for (final rate in checkRates) {
      test('$rate Hz: crossfades are clean and the voices bounded', () {
        var maxVoices = 0;
        MasterRun script(Soundscape? Function(String id) build) {
          final scapes = <Soundscape>[];
          final run = _catalogRun(rate, 80, scapes, build);
          maxVoices = 0;
          void sampleVoices() {
            for (final scape in scapes) {
              if (scape.activeVoices > maxVoices) {
                maxVoices = scape.activeVoices;
              }
            }
          }

          void renderTo(double seconds) => run.render(
            run.at(seconds) - run.frames,
            beforeChunk: (_) {
              sampleVoices();
            },
          );

          var playing = 'waterfall';
          void switchTo(String id) {
            run.master
              ..stop(playing, fade: _switchOut)
              ..start(id, fade: _switchIn);
            playing = id;
          }

          renderTo(20);
          switchTo('ocean');
          renderTo(40);
          switchTo('waterfall');
          renderTo(60);
          for (var i = 0; i < 10; i++) {
            switchTo(playing == 'waterfall' ? 'ocean' : 'waterfall');
            renderTo(60.5 + 0.5 * i);
          }
          run.master.stop(playing, fade: _stopFade);
          renderTo(80);
          sampleVoices();
          return run;
        }

        final run = script(createSoundscape);
        expectCleanRender(run, 'switch script', clicks: false);
        expect(run.master.isSilent, isTrue);
        expect(maxVoices, lessThanOrEqualTo(kMaxVoices));

        expectCleanRender(
          script(
            (id) => id == 'ocean' ? oceanWithoutGrains() : createSoundscape(id),
          ),
          'switch script (ocean without grains)',
        );
      });
    }
  });
}
