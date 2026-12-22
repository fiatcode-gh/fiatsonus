# fiatsonus: decisions

## Summary

fiatsonus is an offline Android app that plays ambient soundscapes for sleep, study, work, commute or focus. Every sound is made by code at play time: no recorded audio, no audio files, no network. The goals were a natural sound that never loops audibly, and a cost low enough to play for hours with the screen off.

The app ended with five soundscapes (Waterfall, Ocean, Stream, Forest, City), each with its own sliders and a reset, switching while playing with a crossfade, a sleep timer with a 60 s fade, remembered settings, a media notification with Stop, a hidden debug page, and a finished night look built from the user's logo kit. The engine is pure Dart and runs in its own isolate; the app plays through `flutter_soloud`'s pull stream.

This record distils the parent contract. Each unit has its own record with the measurements, decisions and traps; this page links to them instead of repeating them.

## Shared decisions as they ended

1. **Procedural only.** No samples, no audio files, no network calls. The app's audio size is code plus presets. The release APK requests no `INTERNET` permission (`visual-polish.md`).
2. **A pure-Dart core.** The engine is a Dart package with no Flutter dependency. It renders on the desktop Dart VM for tests and offline renders; a thin platform layer feeds the sink.
3. **The design doc is the recipe authority.** `docs/procedural-ambient-sound-engine-design.md` holds the layers, primitives, interfaces, safety rules, sound-quality rules and per-soundscape recipes. When code and doc disagreed, one of them was fixed in the same change.
4. **Deterministic.** The same seed, params and duration give byte-identical output. Every unit that touched the engine proved the other soundscapes' output unchanged against recorded render hashes.
5. **Light by design, with a battery target.** No allocation in the audio loop, sample-accurate scheduling inside blocks, shared noise tables, coefficients recomputed only on change, inactive layers free. The first target, "under 5 % of one low-end phone core", was replaced on 2026-11-30: the engine's share of the phone's screen-off playback drain, `E = (A − S)/A`, stays under 10 % per soundscape, and `render_ratio_pct` is a diagnostic. Unit 2c measured `E = 4.40 %` for the Waterfall of that time (`battery-measurement.md`). Later soundscapes passed a CPU proxy instead of a battery session. After the waterfall sound pass, Waterfall's E was estimated at about 7.5 % from a 3-hour night, not measured (`sound-quality-pass.md`).
6. **Quality is not traded for battery silently.** A cost cut that changes the sound is a recipe change and goes through the design doc.
7. **Android first.** iOS deferred. Desktop Linux uses the offline renderer only.
8. **Primitives on demand.** Each primitive was built in the first unit whose soundscape needed it.
9. **Name fiatsonus, licence MIT.** The name was settled on 2026-12-18, lowercase as in the wordmark. Publication to `github.com/fiatcode-gh/fiatsonus` happens only after explicit approval.
10. **Phone tests per unit.** A new soundscape always runs the capsules that test the soundscape itself: release-build hash, on screen, the 10-minute screen-off run, switching while playing and the listening sign-off. The app capsules (notification stop, stop loop, settings across a restart, the sleep timer with the screen off) run only when a unit changes the app's playback, service, timer or settings code. Added 2026-12-17.

## Units

| # | Unit | Outcome | Record |
|---|---|---|---|
| 1 | `engine-core` | Pure-Dart engine, master with fades, offline renderer, automatic checks, CPU benchmark and the Waterfall, proven on the desktop. | [engine-core.md](engine-core.md) |
| 2 | `platform-spike` | `flutter_soloud` 5.3.1's pull stream chosen over two other PCM packages; the engine in its own isolate; screen-off background playback on the vivo I2219. The phone measured about 17 % of a core against the 5 % target. | [platform-spike.md](platform-spike.md) |
| 2b | `engine-profiling` | Four byte-identical Dart fixes; the paced phone figure fell from 17.31 % to 15.95 %, so the CPU rule pointed to a native core. Most of the cost came from where Android ran the engine: a little core at its lowest frequency. | [engine-profiling.md](engine-profiling.md) |
| 2c | `battery-measurement` | Battery drain measured directly: the engine is 4.40 % of screen-off playback drain. Decision: no engine work, and the battery target above. | [battery-measurement.md](battery-measurement.md) |
| 3 | `app-shell` | The usable app: soundscape picker, sliders, reset, sleep timer, remembered settings, notification text, hidden debug page. | [app-shell.md](app-shell.md) |
| 4 | `ocean` | The Ocean soundscape, the event scheduler, and switching soundscapes while playing (crossfade 4 s out, 1 s in). | [ocean.md](ocean.md) |
| 5 | `stream` | The Stream soundscape; rebuilt in the sound quality pass. | [stream.md](stream.md) |
| 6 | `forest` | The Forest soundscape: individual crickets and katydids, group hush, wind in the leaves. Frogs parked. | [forest.md](forest.md) |
| 7 | `city` | The City soundscape: traffic rumble, city hum, pass-by vehicles on fixed roads. Horns and the air-brake hiss parked. | [city.md](city.md) |
| 8 | `visual-polish` | The finished night look: serif hero picker, flowing seed wave driven by the measured output level, quiet controls in bottom sheets, launcher and notification icons, launch screen. The sound did not change. | [visual-polish.md](visual-polish.md) |
| 9 | `about-page` | An About page with the installed version, a "Buy me a coffee" button, links to the source and the privacy policy, and the licence page completed with the native code's notices. | [about-page.md](about-page.md) |
| 10 | `play-release` | A version tag builds a signed Android App Bundle in GitHub Actions; upload to Google Play is by hand. | [play-release.md](play-release.md) |

A separate sound quality pass, started on 2026-12-15 during unit 5, made Stream, Waterfall and Ocean sound like water on the phone speaker. It has its own record, [sound-quality-pass.md](sound-quality-pass.md), with [sound-common.md](sound-common.md) and [waterfall-sound.md](waterfall-sound.md).

Units 2b and 2c ran before units 3 to 7, and their answer held for the rest: neither the engine nor its audio path changed for cost. Unit 8 came after the soundscapes, and unit 9 before the first Google Play release. Unit 8 also closed two open items of earlier units: the final app name, and the picker row that clipped the selected soundscape (`forest.md`, `city.md`).

## Parked and out of scope

- Parked by the user: the Rain soundscape, Frogs in Forest, Horns and the air-brake hiss in City.
- Out of scope for this parent: presets, stacking soundscapes in the UI, a plain white, pink or brown noise mode, iOS.
- Non-goals of the design doc: birds, voices, HRTF binaural, hybrid samples.
- A native (C or Rust) core and production burst rendering: ruled out by unit 2c; either would be its own unit.
- From unit 8: a light theme, per-soundscape colours or moods, animated backdrops, a spectrum display.

## Open before publication

- The source is public at `github.com/fiatcode-gh/fiatsonus`. The first Google Play release is not out yet; the user uploads it by hand.
- The trademark search the logo kit recommends, before public use of the name and mark.

Open items that cross units (each unit record lists its own):

- Waterfall's battery share after the sound pass is estimated, not measured (`sound-quality-pass.md`).
- No low-end phone was measured; a slower phone would cost more (`engine-profiling.md`).
- A real phone call as an interruption is unproven (`platform-spike.md`).
