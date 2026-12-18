# Procedural Ambient Sound Engine — Design Contract

Living recipe reference for fiatsonus. Imported 2026-11-20 from the original design contract. It changes only together with the code it describes.

## Purpose and scope

The app makes ambient sounds with code only: no recorded audio files. It is for any use: sleep, study, work, commute, focus. One shared engine produces five soundscapes (stream, waterfall, distant city, night forest, ocean), plus the parked rain soundscape. This document is the contract between the design and the code. A coding agent should be able to build the engine and each soundscape from it.

**Goals**

- Every sound is generated live from random numbers, filters, and envelopes.
- Every layer has live controls with smooth changes (no clicks, no jumps).
- No audible loop, even after 8 hours.
- App audio size close to zero. The only stored data is code and presets.
- Low battery use, so the app can play for hours on a phone.
- Deterministic output for tests: the same seed gives the same audio.

**Non-goals (for version 1)**

- Birds, human voices, and other sounds that code imitates badly (see the prototype findings).
- Full HRTF (head-related transfer function) binaural rendering. Simple stereo placement is enough for version 1.
- Recorded samples. A hybrid mode with short one-shot samples is a later option, not part of this contract.

**Terms**

| Term | Meaning |
| --- | --- |
| Bed | A continuous layer, such as filtered noise that never stops |
| Grain | A very short sound event (1–200 ms), such as one drop or one bubble |
| Event | A longer one-off sound (1–15 s), such as a car passing or a wave |
| Layer | One part of a soundscape, made from beds, grains, or events |
| Soundscape | A full scene made of several layers, with user controls |
| Param | A user control, always a number from 0 to 1 |

## Engine architecture

The engine is a pure DSP (digital signal processing) core with no Flutter dependency. It renders float samples into buffers. A thin platform layer sends those buffers to the speaker. This keeps the core testable on a desktop without a phone.

```text
Platform layer (Flutter)
  UI sliders  --setParam()-->  Engine (runs in a separate isolate)
                                 |
  AudioSink  <-- Int16 PCM --  Master: sum -> limiter -> float-to-int16
                                 |
                               Soundscape[] (each with its own gain)
                                 |
                               Layer[] (beds, grain clouds, event schedulers)
                                 |
                               Primitives (noise tables, filters, envelopes,
                                           modulators, panner, reverb, voice pool)
```

Rules for the layers:

1. **Primitives** know nothing about soundscapes. Each primitive is a small class with a `process` method that works on a block of samples.
2. **Layers** combine primitives. A layer owns its own random number generator, seeded from the soundscape seed.
3. **Soundscapes** own layers and map user params (0 to 1) to internal layer values. All the "recipe" numbers in this document live here.
4. **The master** mixes soundscapes, applies one limiter, and converts to 16-bit integers.
5. **The audio sink** is an interface. The engine never calls a plugin directly, so the backend can change later.

The engine renders in blocks of 256 frames. Grain and event start times are scheduled with sample accuracy inside a block. Timers (`setTimeout`, `Timer`) are never used to schedule sounds. The prototype used timers and that is fine in a browser demo, but timers drift and bunch up on a phone.

## Engine primitives contract

Every soundscape is built only from these primitives. Add a new primitive only when a soundscape cannot be built without it.

| Primitive | What it does | Contract |
| --- | --- | --- |
| `NoiseTable` | Pre-generated stereo noise: white, pink, brown | Generated once at startup from a seed. Length 4–6 s. Left and right channels are independent (decorrelated). Readers start at a random offset and loop. |
| `Biquad` | Low-pass, high-pass, band-pass, peaking, high-shelf filter | Standard biquad (RBJ cookbook formulas). Frequency and Q can change per block, smoothed. Frequency clamped to 20 Hz – 0.45 × sample rate. Q clamped to 0.1–50. |
| `Envelope` | Volume shape over time | Segments of linear or exponential ramps. Exponential ramps never start or end at exactly 0 (use 0.0001). |
| `Smoother` | Moves a value toward a target | One-pole smoothing, time constant set per param (default 200 ms). Every user param goes through one. |
| `Modulator` | Slow change over time | Two kinds: sine LFO (low-frequency oscillator), and random walk. Depth is always relative to the base value (see safety rules). A rate scale (clamped to 0.1–10) speeds it up or slows it down at once; Forest's Wind uses it on the wind walk. |
| `GrainCloud` | Fires many short grains | Poisson timing: gap = −ln(random) / rate. Each grain gets random values inside the ranges the layer gives it. |
| `EventScheduler` | Fires longer events | Random gap between a min and a max, in seconds, drawn when the previous event fires. A scale factor converts the pending wait at once (rate-free, independent of the sample rate). Events may overlap. |
| `Voice` / `VoicePool` | Plays one grain or event | Fixed pool, allocated at startup. No memory allocation in the audio loop. When full, steal the quietest voice. A voice reads a noise table through one filter, or plays a sine with a linear pitch rise and no filter; both through one envelope. |
| `Panner` | Places a sound left to right | Equal-power stereo pan, −1 to +1. Distance = volume drop + low-pass + more reverb send. |
| `Reverb` | Outdoor space | Cheap algorithmic reverb (for example a small feedback delay network). One shared instance per soundscape, fed by send levels. |
| `Limiter` | Stops clipping | On the master only. Ceiling −1 dBFS (decibels relative to full scale). Soft knee. |
| `Delay` | Echo taps | Used for thunder and valley echoes. Max delay 4 s. |

**Noise colors used in this document**

- **White:** equal energy at all frequencies. Bright hiss.
- **Pink:** energy falls 3 dB per octave. Balanced, "natural" noise.
- **Brown:** energy falls 6 dB per octave. Deep rumble. The prototype used `last = (last + 0.02 × white) / 1.02`, then × 3.5 for level.

**Grain recipes shared across soundscapes**

- **Noise burst:** a noise reader → one or two biquads → envelope (attack 0.8–2 ms, exponential decay). This is the building block for drops, splashes, crackles, and ticks.
- **Bubble:** a noise burst through a narrow band-pass (Q 12–35), with the band-pass frequency rising ×1.03–1.25 over the grain. Tried for Stream and dropped: the narrow band-pass does not ring up within a 10–60 ms grain, and the grain came out 36 LU quieter than the sine bubble at equal gain.
- **Sine bubble (ocean foam, stream gurgle and plops):** a decaying sine whose pitch rises linearly, `f0·(1 + ξ·d·t)`, with the damping `d` of a real bubble of that pitch, `Bubble.damping(f0)` = `0.0433·f0 + 0.001386·f0^1.5` per second (f0 clamped to 20–20,000 Hz); Ocean's foam uses `0.7 × d`. No filter. Chosen by listening on a phone speaker (unit 4). Stream uses `d` as is (scale 1.0), caps the length at 0.15 s and caps the gurgle centres at 1,635 Hz, so a bubble at the top of its pitch range with the largest rise reaches at most 2,400 Hz at its −20 dB point.

**Shared layer helpers** live in `lib/src/soundscapes/common/`. They are built only from the primitives above and are not exported from the barrel.

- **`Bubble`:** `damping(hz)` as above; `seconds(hz, scale, maxSeconds)` is the time for a decay at `scale × damping(hz)` to reach −80 dB (the envelope floor 0.0001), capped at `maxSeconds`. Used by Ocean's foam and Stream's gurgle and plop bubbles.
- **`FlutterBand`:** one additive stereo noise band (noise table → band-pass → gain). Gain = level × (1 + slow depth × slow walk) × (1 + fast depth × fast walk); level clamped to 0..4 (NaN counts as 0), depths to 0..1 (rule S3). Each walk is a `Modulator` with its own Hz range, drawn from the band's own `Rng` in the order table position, slow walk, fast walk. Both walks advance once per render call, so a band is rendered exactly once per engine block, also while silent. While the gain is 0 at both ends of a block nothing is read, filtered or added. `reset` clears only the filter; `setBand` comes after `prepare`, which leaves the filter a passthrough. Used by Stream's rush (three bands).

## Soundscape and parameter interface

Each soundscape implements one interface. The UI only sees param specs and calls `setParam`.

```dart
final class ParamSpec {
  final String id;
  final String label;
  final double defaultValue;
  final Duration smoothing;
  const ParamSpec(this.id, this.label, this.defaultValue,
      {this.smoothing = const Duration(milliseconds: 200)});
}

abstract interface class Soundscape {
  String get id;
  List<ParamSpec> get params;
  void prepare(int sampleRate, int seed, NoiseBank noise);   // called once; may allocate
  void setParam(String id, double value);                    // stores a target only; clamp 0..1; NaN and unknown id ignored
  void render(Float32List left, Float32List right, int frames); // ADDS; 1 <= frames <= kBlockFrames; no allocation; no throw
  void reset();                          // S8: zero filter and reverb memory, silence voices; no allocation
  int get activeVoices;
}

abstract interface class AudioSink {
  Future<void> start({required int sampleRate, required int channels});
  Future<void> write(Int16List interleaved);   // interleaved 16-bit samples
  Future<void> stop();
}
```

**Rules**

- A param maps to internal values only inside the soundscape. Use a curve where it helps, for example `rate = 3 + pow(p, 1.5) * 80`.
- Every mapping is written as a table in that soundscape's section of this document. When code and document disagree, fix one of them in the same change.
- Start and stop always fade (default 2 s in, 3 s out). Never cut audio at a non-zero sample. The master owns the fades; a soundscape never fades itself.
- Messages from the UI isolate to the engine isolate are only `['start', soundscapeId, fadeMs]`, `['stop', soundscapeId, fadeMs]` and `['param', soundscapeId, paramId, value]`. No closures, no objects.
- Mixing several soundscapes (for example rain + wind) is done by the master. Soundscapes do not know about each other.

## Safety rules

Each rule below comes from a real bug or a bad sound found in the rain prototype. They apply to every soundscape.

| # | Rule | Why (prototype finding) |
| --- | --- | --- |
| S1 | Clamp every computed value before it reaches a filter, envelope, or gain: time, frequency, Q, gain, pan. | Thunder went silent. A power function got a negative base, returned NaN (not a number), and the audio call threw. |
| S2 | Never raise a value that can go negative to a fractional power. Clamp the base to 0..1 first. | Same thunder bug. |
| S3 | A modulator's depth is a fraction of the base value it modulates, never a fixed amount. | Rain faded in and out at low levels. A fixed-depth LFO was larger than the rain level itself. |
| S4 | Check every layer at default settings and at each slider's minimum. A global filter must not hide a whole layer. | Drops were inaudible. A "window" low-pass at 1 kHz plus distance fade removed nearly all of them. |
| S5 | Distance fade must stay gentle: full volume up to about 3 m, and no less than about 30% at the farthest source. | Same drops bug: far drops fell to about 14% volume. |
| S6 | Scheduling loops carry a session id. A loop stops when its id is not the current one. | Fast pause/play doubled the drip loops. |
| S7 | Every envelope ends at a value of 0 before its voice stops. | A voice stopping mid-sound makes a click. |
| S8 | After rendering each block, check the master for NaN or infinity. If found: replace the block with silence, reset all filter states, and log it. | One bad filter state can poison all later output. |
| S9 | Flush denormals (tiny numbers near zero) in filter states to 0. | Denormals can make the CPU (central processing unit) many times slower on some devices. |

**Sound-quality rules from the prototype**

- **No pure sine sweeps for water.** A plain sine that sweeps up sounds like a bird chirp. A sine bubble with the damping of a real bubble may reach 2,400 Hz at its −20 dB point; picked by ear on the phone speaker (stream, sound-quality pass). Ocean foam uses such bubbles at 400–900 Hz with a small rise, chosen by listening (unit 4); the waterfall's pool uses decaying sine bubbles at 300–1,200 Hz under the roar, chosen by listening (waterfall-sound).
- **No resonant band-pass on impact sounds.** A resonant filter on a drop sounds like a tap on a tent or fabric.
- **No instant, bright attacks for soft impacts.** Attack under 1 ms plus energy above 5 kHz sounds like glass. Use 1.5–2 ms attack and a top frequency of 1.5–3.5 kHz.
- **Randomize every event, but inside a type.** Thunder only sounded varied once it had distinct types (distant rumble, close crack, rolling, multi-strike, echo) with random values inside each type. Pure randomness sounded "the same each time".
- **Fixed source positions sound more real than random positions.** Drips at fixed spots with their own rhythm were a strong realism cue.

## Performance budget

These are starting targets, not measured numbers. Measure on a low-end Android phone early and adjust.

| Item | Target |
| --- | --- |
| Sample rate | 44,100 Hz or 48,000 Hz, stereo. Pick whatever the device prefers. |
| Render block | 256 frames |
| Output buffer | 100–200 ms. Latency does not matter for ambient playback, except slider response. A big buffer saves battery and survives UI jank. |
| Battery per soundscape | The engine's share of the phone's screen-off playback drain, E = (A − S)/A, measured as in unit 2c on the reference phone: under 10 %. Engine CPU (`render_ratio_pct`) stays a diagnostic. |
| Active voices per soundscape | 64 max (grains + events). Steal the quietest when full. |
| Filters per grain | 2 max |
| Memory allocation in the audio loop | None |
| Noise tables | Shared by all soundscapes. About 4–6 s each, stereo float. |
| Reverb | One per soundscape, cheap algorithm. No convolution with long impulses on mobile. |

**Cost tips**

- Grains are the main cost. Keep each grain to one noise reader, at most 2 biquads, and one envelope.
- Compute filter coefficients once per grain, not per sample. Only recompute per block when a value is moving.
- Group far, quiet grains: send them through one shared low-pass instead of one low-pass each.
- The rain prototype used 14 HRTF panners for drops. On mobile, use the simple stereo panner plus a distance low-pass instead. Add HRTF only if testing shows it's worth the cost.

## Soundscape: stream / creek

A stream is a brook: sine bubbles ringing at a few fixed places carry it, each place with its own rhythm and pitch. A soft, fluttering rush only fills the gaps between them, and now and then water drops over a rock with a plop. Difficulty: medium. It uses the sine bubble grain and the shared `Bubble` and `FlutterBand` helpers.

**Layers**

| Layer | Recipe | Notes |
| --- | --- | --- |
| Gurgle | Sine bubbles (the sine bubble grain), emitted spot by spot. A spot's centre is 600·(1,800/600)^p Hz for its pitch position p, so the centres span 600–1800 Hz before the Size shift 1.5·(0.55/1.5)^s (×1.5 → ×0.55), and are capped at 1,635 Hz (2,400 / (1.15·(1 + ln 10·0.12))), so no bubble passes the 2,400 Hz pitch cap. Pitch: centre × e^x, with x drawn uniformly in ±ln 1.15 for each bubble on its own (−13 % to +15 % of the centre); no pitch runs. Rise: 40 % of bubbles none, the rest ξ uniform 0–0.12; pitch f0·(1 + ξ·d·t). Damping d = `Bubble.damping(f0)`; length `Bubble.seconds(f0, 1, 0.15)` (the decay to −80 dB, at most 150 ms); attack: the whole number of half periods nearest 1 ms (at least one), at most a third of the length; then exponential decay. Level 10·√U dB below the top (U uniform), × min(1.5, √(700/f0)), × the spot's gain, Bubble gain 0.26. Rate 15 + 105·Flow^1.5 per second in all (52.12 at default Flow), shared by spot activity; each spot's rate walks with depth 0.3·(0.6 + Rockiness) on its own random walk at 0.2–1.0 Hz. Timing: each spot is its own Poisson stream, so a spot's gaps are exponential (bubbles at random times). | Main layer. Bubbles at fixed places carry the stream. |
| Rush | Three `FlutterBand`s. Low: pink noise → band-pass 900·r Hz, Q 0.9. Mid: pink noise → band-pass 2,400·√r Hz, Q 0.8. High: white noise → band-pass 5,000 Hz, Q 0.7. r = 1.3·(0.7/1.3)^Size (low 1,170 → 630 Hz, mid 2,736 → 2,008 Hz). Each band's level follows a slow walk (0.1–0.5 Hz, depth 0.25) and a fast walk (3–9 Hz, depth 0.35). Low and mid level Rush gain 0.14 × (0.5 + 0.5·Flow) × 5·(Size − 0.4) dB; high band that level × 0.5 × 3·(Rockiness − 0.4) dB. No further low-pass. | At least 3 LU under the gurgle. Too loud and it becomes a waterfall. |
| Plops | Gaps 1–5 s × (1/3)^Rockiness (mean gap 3 s → 1 s), each plop at a spot picked by activity. Slap: white noise → band-pass 400·3^r Hz (400–1,200 Hz), Q 0.7–1.0, 60–150 ms (attack 6–10 ms, exponential decay), level 0.5–1.0 × Plop gain 0.378 × the spot's gain. Then a chain of sine bubbles at the same spot: the first 15–40 ms after the slap at (400 + 300·r) × the Size shift Hz, level Plop gain × 0.4; 1–3 followers, each 25–60 ms after the previous, pitch × 1.15–1.4 and level × 0.6 per step. Every plop bubble rises with ξ 0.1 and is lowered, if needed, to 2,400 / (1 + ln 10·0.1) = 1,951 Hz so it stays under the pitch cap; damping, length and attack as the gurgle's. | Water dropping over a rock. Gives rhythm. |
| Placement | 6–10 fixed spots per seed, drawn from the seed: pans in strata from −0.9 to +0.9; activity 0.2·5^r in strata (the shares sum to 1); distance 2–6 m coupled to activity, the most active spot nearest; grain gain min(1, 3 / metres) (rule S5); pitch position in strata. Each spot has its own Poisson bubble timer and rate walk. | Fixed spots make the stream feel like a real place (see safety rules). At Size 0 the higher spots meet at the centre cap. |
| Distance stage | Whole mix → low-pass (Distance) → reverb send (RT60 1.6 s, damping 4 kHz, wet 0.5) → level. | One low-pass and one reverb for the soundscape. |
| Output | Output trim 2.4 × the distance level, ramped per sample. | The trim sets about −20 LUFS at default params (seed 1, 10–70 s: −20.05 at 48 kHz, −19.98 at 44.1 kHz). |

The pitch cap is judged where a bubble has decayed 20 dB: a bubble rising with factor ξ has then reached f0·(1 + ln 10·ξ), and no gurgle or plop bubble may pass 2,400 Hz there.

Voice budget: one pool of 64 voices for gurgle and plops; sine bubbles use no filter, slaps one band-pass. With every slider at 1 the expected active voices are 120 bubbles per second × 0.15 s + 10 plop voices (two overlapping plops of a slap and four bubbles each) = 28 ≤ 0.6 × 64 = 38.4. Over 600 s (seed 1) no voice is stolen; the largest active count is 39 with every slider at 1 and 19 / 20 at defaults (44.1 / 48 kHz).

Balance targets at default params, relative to the gurgle alone (LUFS, seed 1, 48 kHz, 10–120 s): rush 4 LU under (and at least 3 LU under at Size 0, 0.4 and 1), plops 15 LU under (measured at lock: 3.976 and 14.953; phone-weighted 3.975 and 15.130). Levels are tuned by listening and changed here and in the code together.

**Params**

| Param | Default | Maps to |
| --- | --- | --- |
| Flow | 0.5 | Gurgle rate 15 + 105·f^1.5 per second (15 → 120). Rush low and mid level × (0.5 + 0.5·f) (−6 dB at 0). |
| Size | 0.4 | Small brook → river. Bubble pitch shift 1.5·(0.55/1.5)^s (×1.5 → ×0.55) on the gurgle centres (capped at 1,635 Hz) and the plop bubbles; lower bubbles ring longer. Rush shift 1.3·(0.7/1.3)^s on the low band centre, its square root on the mid. Rush low and mid level 5·(s − 0.4) dB (−2 → +3 dB). |
| Rockiness | 0.4 | Plop gaps × (1/3)^k (mean gap 3 s → 1 s). Spot rate walk depth 0.3·(0.6 + k) (0.18 → 0.48). High rush band × 0.5 at 3·(k − 0.4) dB. |
| Distance | 0.3 | Master low-pass 12 kHz → 2.5 kHz. Reverb send 0.1 → 0.5. Level 0 → −9 dB. |

**Acceptance**

- [x] No single bubble sounds like a bird or a whistle at any setting.
- [x] At Flow 0.1 you hear separate bubbles. At Flow 1.0 they blend into a busy flow.
- [x] Moving Size from 0 to 1 sounds like a brook turning into a river, not a pitch shift.
- [x] With headphones you can point to where the stream is loud and where it is quiet.
- [x] It does not sound like boiling water, a dripping tap, a metronome, static or a waterfall.
- [x] No cracks or snaps.
- [x] No audible repeat in the 10-minute file.

**Done means**

* [x] All automatic checks pass. The engine tests (837 passed at `a6ace19`, 827 at `5013b33` after the unused pitch-run and timer classes and their tests were deleted), the 8-hour soak (6 of 6), the app tests (375 passed), the bench gate, and `DIGEST MATCH cases=28` with Ocean's render hashes unchanged at every engine task through `5013b33`; `c8184d9` renames one constant and adds a seed-1 golden test, and the Stream and doc tests pass there (100) (see "Unit decisions: stream (unit 5)").
* [x] The soundscape's own acceptance list passes. The user signed it off on the vivo on 2026-12-16 at `c8184d9`: all seven lines yes, on the phone speaker except the headphone line, and the crossfade to and from Stream without click or level jump (`.flow/evidence/c8184d9/listening/answers.txt`; lines 1–5 carry the round 2 answers of `.flow/evidence/6f78c2f/ab/round2/answers.txt`, because the locked code renders the accepted state byte for byte).
* [x] Its param mapping table in this document matches the code. `test/docs/stream_doc_test.dart` compares the param names and defaults, the gains and the gurgle row with `StreamRecipe` and pins the seven acceptance lines; `test/tooling/listening_set_test.dart` checks the listening set's sign-off against them.

## Soundscape: waterfall

A waterfall is a thick, steady roar with a deep body and fine spray. It's the easiest soundscape: mostly beds. The one risk is that it sounds like plain static, so it needs a dense texture layer. Difficulty: easy.

**Layers**

| Layer | Recipe | Notes |
| --- | --- | --- |
| Roar | Pink + white noise (70/30) → high-pass 80 Hz → low-pass 6–10 kHz (Height). Gain 1.0. Very slow random walk on level (depth 4% of base, 0.02–0.05 Hz). | Main layer. Very stable. |
| Body | Brown noise → low-pass 250–120 Hz (Height). Gain 1.0 × body level. | The "weight" of falling water. Scales with height. |
| Spray | White noise → high-pass 4 kHz. Gain 1.0 × Spray. Random walk on level (depth 15%, 0.1–0.4 Hz). | Gusts of mist. Off at Spray 0. |
| Texture | Dense noise-burst grains from white noise: band-pass 800–4,000 Hz (log-uniform), Q 0.7–1.2, 5–30 ms (attack 1.5–2 ms, exponential decay), 100–400 per second, level 0.6–1.0, pan −0.9 to +0.9. Texture gain 1.4. Its rate follows a random walk (0.5–3 Hz, depth 0.5), so grains come in clumps. Pool of 35 voices. | Stops the roar from sounding like static. Spread wide. |
| Motion | Three moving noise bands added over the roar: pink 500 Hz, pink 1,600 Hz and white 4,500 Hz, Q 1.0, relative gains 1.0 / 1.0 / 0.7. Motion gain 0.298. Gain rides a slow random walk (0.3–2 Hz, depth 0.6) and a fast one (4–12 Hz, depth 0.3). | Makes the roar move like falling water instead of a steady hiss. |
| Weight | Pink noise → band-pass 380 Hz, Q 0.7. Weight gain 0.829 × weight level. Slow random walk on level (0.3–1 Hz, depth 0.2). | Low-mid mass that grows with Height. |
| Pool | Decaying sine bubbles: pitch 300–1,200 Hz (log-uniform), damping of a real bubble, length to −80 dB capped at 0.12 s, rise up to 0.1 × damping × pitch per second, attack the whole number of half periods nearest 1 ms, level 0.6–1.0, pan −0.9 to +0.9, 30–70 per second (Height). Pool gain 0.263, fading with Distance like the texture. Own pool of 29 voices. | Water landing in the plunge pool, under the roar. |
| Distance stage | Whole mix → low-pass (Distance) → reverb send (RT60 1.6 s, damping 4 kHz, wet 0.5) → level. | One low-pass and one reverb for the soundscape. |
| Output | Output trim 0.687 → width (mid/side). | The trim sets −20 LUFS at default params. |
| Placement | Roar, body and spray use decorrelated left and right noise (independent channels) for width. Width control blends the whole output toward mono. | No moving sources. |

**Params**

| Param | Default | Maps to |
| --- | --- | --- |
| Height | 0.5 | Body level 0.3 + 0.7·h. Body low-pass 250 − 130·h Hz. Roar low-pass 6,000 + 4,000·h Hz. Texture rate 100 + 300·h per second. Weight level 0.3 + 0.7·h. Pool rate 30 + 40·h per second. |
| Spray | 0.4 | Spray level = s (linear). 0 switches the layer off. |
| Width | 0.7 | Side signal × w: mono (0) to fully decorrelated (1). No loudness compensation. |
| Distance | 0.4 | Low-pass 12,000 × 0.125^d Hz (12 kHz → 1.5 kHz). Reverb send 0.1 + 0.5·d. Level −12·d dB. Texture a further −12·d dB, so it fades out faster than the roar. Pool a further −12·d dB, like the texture. |

The doc's first texture level (about −30 dB under the roar per grain) measured about 47 dB under the roar as a layer and was inaudible; the gain above puts the texture about 14 LU under the roar at default params. Balance at default params, LU under the roar alone (seed 1, 48 kHz, 10–120 s): motion 9.0, weight 8.0, pool 12.0; phone-weighted 8.4, 8.9, 11.7. Levels are tuned by listening and changed here and in the code together.

**Acceptance**

- [ ] At Distance 0, it does not sound like TV static or a fan.
- [ ] At Distance 1, it sounds like a waterfall heard across a valley.
- [ ] Changing Height sounds like a bigger fall, not just louder bass.
- [ ] The roar moves like falling water; it does not pump or flutter.
- [ ] No single bubble stands out; it does not sound like boiling.
- [ ] No thunder or boom at Height 1.

## Soundscape: distant city / traffic

A distant city is a low rumble with cars passing now and then. Distance is the key: far away, synthetic engines are hidden by the low-pass and reverb. Up close, they sound fake. So the Distance param has a floor. Difficulty: medium, with the highest risk of sounding synthetic.

**Layers**

| Layer | Recipe | Notes |
| --- | --- | --- |
| Rumble | Brown noise → low-pass, Q 0.7071. One slow random walk w (−1..1, 0.01–0.05 Hz) moves the cutoff across 80–250 Hz on a log scale, 80·(250/80)^((1 + w)/2) Hz, and the level by depth 0.25 (± 25 %) for "traffic waves". Level Rumble gain 0.0714 × the Traffic and Time of night factors × (1 + 0.25·w), ramped per sample. | Always on. |
| Hum | Pink noise → band-pass 400 Hz, Q 0.7. Level Hum gain 0.176 × (1 + 0.3·w), its own slow walk w (0.02–0.1 Hz) at depth 0.3, so the hum swells and fades by ± 30 % over 10–50 s. | City air, distant machines. No param changes it. |
| Car pass-by | 3–10 s long. Level 0.7–1.0 × the road's gain × the road norm. Tires: pink noise → band-pass, centre 548–1096 Hz (log-uniform) × the road's brightness, Q 0.46–0.7; Tire gain 1.0. Engine: 2 or 3 sawtooth oscillators at a base of 40–120 Hz, each detuned within ± 1 % and wobbling ± 1 % at its own 0.5–4 Hz, summed → low-pass 400–900 Hz × the road's brightness, Q 0.7071; Engine gain 0.0883. Envelope: a bell, 0.5·(1 + cos(π·u)) with u from −1 (start) to +1 (end), exactly 0 at both ends. Pan sweeps along the road. Pitch falls by 3–8 % in all from start to end, fastest around the midpoint and faster on a near road (Doppler); the fall moves the tire band, the engine pitch and the engine low-pass. | Tires carry most of the sound: the engine sits 10 LU under them. |
| Motorbike | Same as a car, engine base 80–200 Hz, engine level × 2.0 (6 dB louder), shorter (2–5 s). | 10 % of the pass-bys at Time of night 0, 55 % at 1. Common in Indonesian cities. |
| Bus/truck | Same as a car, engine base 30–60 Hz, longer (6–14 s). | 15 % of the pass-bys at Time of night 0, 5 % at 1. |
| Placement | Two or three roads, drawn from the seed and fixed for the session: each road in its own distance band within 20–150 m (log scale) and at an angle within ± 30°. A road's gain falls 1.0 → 0.3 and its brightness 1.0 → 0.7 from 20 m to 150 m (log scale); the road norm, 1/√(mean of the roads' gain²), keeps seeds equally loud. Every pass-by comes from one event timeline and takes its road from a shuffled bag that holds every road twice, so each road gets its share; the direction is random. Pan ±0.9 × sin(angle + direction·atan(u·120 m / distance)). At most 16 slots of vehicles at once; a pass-by that finds no free slot is skipped. | Fixed roads make the scene believable. |

**Whole mix:** rumble, hum and the pass-bys go through one stereo low-pass (Q 0.7071) and the reverb (wet 0.5), both set by Distance.

Output trim 1.84. The trim sets −20 LUFS as the mean of seeds 1 to 10 at default params (10–600 s): −20.028 at 48 kHz and −19.984 at 44.1 kHz.

Balance at default params, LU under the tires alone (seed 1, 48 kHz, 10–600 s): hum 4.0, rumble 9.9, engines 9.9. Levels are tuned by listening and changed here and in the code together.

**Params**

| Param | Default | Maps to |
| --- | --- | --- |
| Traffic | 0.4 | Mean gap between pass-bys 30·(2/30)^t s: one per 30 s → one per 2 s at the default Time of night (one per 10.2 s at 0.4); gaps vary 0.5–1.5 × the mean. Rumble level × (0.5 + 1.25·t): × 0.5 → × 1.75. |
| Distance | 0.6 | The slider covers the distance range d = 0.3 + 0.7·slider (0.3 → 1.0, 0.72 at the default). Mix low-pass 3,000 × (800/3,000)^d Hz: 2,018 Hz → 800 Hz (1,158 Hz at the default). Reverb send 0.1 + 0.5·d: 0.25 → 0.6. No level change. |
| Time of night | 0.5 | Pass-by rate × (1.5 − n): × 1.5 → × 0.5. Motorbikes 10 % → 55 %, buses 15 % → 5 %, cars the rest. Rumble × (1.25 − 0.5·n): × 1.25 → × 0.75. |

**Acceptance**

- [ ] At default settings it sounds like a city at night, not a synth (phone speaker).
- [ ] A single car pass-by has a clear approach, peak and fade, with a pitch drop.
- [ ] No two consecutive pass-bys sound the same, and a 10-minute file never sounds like a loop.

## Horns (parked)

Horns are parked. The first City recipe had an optional horn event, off by default: two tones at 300–500 Hz, 0.2–0.6 s, under a heavy low-pass and reverb, switched by a Horns toggle (0 or 1 only). Many listeners do not want horns in a background sound, and the user parked them for unit 7 on 2026-12-17, so City has no horn layer and no Horns param.

## Air-brake hiss (parked)

The air-brake hiss is parked. The City recipe had an optional hiss on bus and truck pass-bys: a burst of white noise through a 2,000 Hz high-pass, 0.5–1.5 s long, on half of the buses. As first built it sat about 28 LU under the tires and nobody heard it. Raised to 11 LU under the tires, every hiss was heard at the right level on the vivo I2219's speaker, but it sounded like "hitting a thin trash can with a wood stick firmly", not like air, and the user dropped it on 2026-12-18. So City has no hiss layer. A noise burst with a fast attack and a decaying tail, behind the distance low-pass, reads as something struck; a hiss that reads as air would need its own shape, which is a new design and not a level change.

## Soundscape: night insects / forest

A night forest is a quiet air bed, leaves moving in the wind, and a few insects that each keep their own rhythm. Insects are tonal, so this is the one soundscape that uses oscillators as a main sound. Each insect is a fixed "individual" with its own place, pitch and tempo. There is no reverb and no Distance param: distance acts only through each individual's own gain. Difficulty: medium.

**Layers**

| Layer | Recipe | Notes |
| --- | --- | --- |
| Air | Pink noise → low-pass 2000 Hz, Q 0.7071. Air gain 0.0386. | Fills silence. Always on. |
| Leaves | White noise → band-pass, Q 0.5, its centre moved by a slow wind walk w (−1..1, 0.05–0.3 Hz × the Wind walk speed) across 2000–6000 Hz on a log scale: 2000·3^((1 + w)/2) Hz. Level Leaves gain 0.299 × Wind × (1 + 0.8·w), ramped per sample. | Wind drives the leaves. Silent at Wind 0. |
| Rustle | Short white-noise grains in gusts, from a pool of 16 voices: band-pass 3000–7000 Hz (log-uniform), Q 0.7–1.2, 20–100 ms, attack 5 ms (at most a third of the grain), then an exponential decay; level 0.5–1.0 × Rustle gain 2.69, pan −0.9 to +0.9. Poisson timing at 10 × (g − 0.5)/0.5 grains per second (clamped to 0–10), with the gust g = Wind × (1 + 0.8·w)/1.8. | Part of the leaves. Only when the gust passes 0.5, so never at Wind 0.5 or below. |
| Crickets | 12 individuals, 3–12 of them sounding. Each: a sine carrier at 3500–5500 Hz (fixed per individual, a 0.5–2 Hz wobble of ±0.5 % taken at each chirp's start) plus band noise at the carrier (Q 8) at noise share 0.1 of the sine's RMS. A chirp is 3–6 raised-cosine pulses of 10–25 ms, each starting 1.8 × the pulse length after the last; a chirp fills at most half the shortest gap between chirps (pulses are dropped down to 3, then shortened). Chirp rate 1–3 per second, the individual's own tempo, gaps jittered ±5 %. Level Cricket gain 0.2 × the individual's distance gain. | The noise part stops the "electronic beep" sound. |
| Katydids | 4 individuals, 0–4 of them sounding. Each: white noise → band-pass 6000–9000 Hz, Q 3–6, brought to RMS 1, shaped by raised-cosine pulses at 30–80 Hz, each pulse lasting its whole period, in bursts of 0.3–1.5 s every 2–6 s (start to start). Level Katydid gain 0.158 × the individual's distance gain. | Buzzier, rarer. |
| Placement | Each individual has a fixed spot drawn from the seed in strata: equal-power pan ±0.9, distance 2–20 m (log). Distance is one gain per individual: min(1, 3 / metres) / √(1 + (hz · metres / 48,000)²), with floor 0.3. The first factor is the volume drop, the second an air tilt, so far and high insects are also duller. | Fixed spots are the key realism cue. |

Output trim 1.1. The trim sets −20 LUFS as the mean of seeds 1 to 10 at default params (10–600 s): −19.996 at 48 kHz (seeds from −20.32 to −19.62) and −19.971 at 44.1 kHz (−20.30 to −19.60).

Balance at default params, LU under the crickets alone (seed 1, 48 kHz, 10–120 s): katydids 9.02, air 18.00, leaves 9.01; the rustle sits 8.19 LU under the leaves alone at Wind 1. Levels are tuned by listening and changed here and in the code together.

**Group behaviour**

- Pauses: at each chirp (or burst) an individual may go quiet instead, with a chance of 0.01 per second of the cricket's own tempo. With Warmth that is 0.01 × (0.6 + 0.9·Warmth) per second: 0.006 to 0.015, about 0.0105 at the default. The pause lasts 2–10 s.
- Group hush: the first comes 12–30 s after the start, later ones every 40–120 s. Every insect pauses at once and returns after its own 2–10 s, so they restart one by one.
- Tempo drift: each cricket's tempo moves toward the mean of its two nearest neighbours by pan, at most 2 % of its own tempo per minute, and never more than ±6 % from it. A cricket keeps a steady tempo you can follow.
- Warmth changes the cricket chirp rate only. Katydids keep their bursts.

**Params**

| Param | Default | Maps to |
| --- | --- | --- |
| Insects | 0.5 | Crickets that sound 3 + ⌊9·i + 0.5⌋ (3 → 12, 8 at 0.5), katydids ⌊4·i + 0.5⌋ (0 → 4, 2 at 0.5), by slot order. Every individual keeps its timeline; a change takes effect at an insect's next chirp or burst. |
| Warmth | 0.5 | Cricket chirp rate × (0.6 + 0.9·w) (× 0.6 → × 1.5). |
| Wind | 0.3 | Leaves level × w (silent at 0). Wind walk speed × (0.5 + 1.5·w) (× 0.5 → × 2). Rustle grains only when the gust passes 0.5, so only above Wind 0.5. |

**Acceptance**

- [ ] No insect sounds like an alarm, a beep, or a phone tone.
- [ ] With headphones you can follow one cricket for a minute at a fixed spot.
- [ ] The scene never sounds like a loop: the pattern of pauses and restarts keeps changing.

**Excluded:** owls and night birds. Code-made birds sound like toys (see safety rules).

## Frogs (parked)

Frogs are parked. The first Forest recipe had an optional frog layer, off by default: each call 2–4 pulses of a 300–800 Hz tone through a band-pass (formant), 30–80 ms each, at 1 call per 3–15 s per frog, with a Frogs toggle. It had a high risk of sounding fake, and the user dropped it for unit 6, so Forest has no Frogs layer and no Frogs param.

## Soundscape: ocean

The ocean is a series of overlapping wave events over a constant low swell. Each wave has three phases: build, break, and wash. The wave timing must never feel regular. Difficulty: easy to medium.

**Wave event (the core)**

Each wave plays pink and white stereo noise through one stereo low-pass (Q 0.7071), shaped as below. `t` is the time from the wave's start; `B`, `K` and `W` are the build, break and wash lengths; `R = min(0.12 s, K/2)` is the break rise, `min(3 × 0.12 s, K/2)` for spilling waves; `s = smoothstep(min((t − B)/R, 1))` and `x = (t − B − K)/W`. `bump(x)` is the raised cosine centred at x = 0.68 with half width 0.22, `0.5·(1 + cos(π·(x − 0.68)/0.22))` inside it and 0 outside, so it is 0 at the wash end. Level, pink amount, white amount and low-pass are block-end values, ramped per sample.

| Phase | Length | Recipe |
| --- | --- | --- |
| Build | 1.5–4 s | Level 0.3·(t/B)². Low-pass 300·5^(t/B) Hz (300 Hz → 1.5 kHz). Pink only (pink amount 1, white amount 0). |
| Break | 0.3–1 s | Level 0.3 + 0.7·s. Low-pass 1,500·(breakHz/1,500)^s Hz. Pink amount 1 + (0.5 − 1)·s, white amount 0.5·s, so the surf turns from pink to an even pink and white mix. Roughness: the pink and white amounts are each × (1 + Rough depth 0.15·e·walk), with `walk` its own random walk per wave slot (5–15 Hz, one for pink and one for white) and `e = s` in the break, `1 − x` in the wash, so the surf churns fastest at the break and smooths out as it fades. Peak amplitude Wave gain 1.0 × size. Foam drive size·Foam break 1.0·s, so the bubbles start with the break. Thump under it, for plunging (non-spilling) waves only: brown noise (one random channel) → low-pass 90 Hz → envelope (linear rise to 1 in 30 ms, exponential decay over 0.5–1.0 s), Thump gain 0.4 × size, starting at the break start. |
| Wash | 3–7 s | Level (1 − x)^1.6 + Backwash level 0.35·bump(x): after the uprush the water swells once more as it draws back, and still ends on 0. Low-pass breakHz·(washEndHz/breakHz)^x Hz. Pink amount 0.5 + (Wash pink end 0.25 − 0.5)·x, white amount 0.5 to the end, so the tail thins to a hiss. Foam drive size·(1 − x)². Pebble drive size·(uprush weight·(1 − x)² + backwash weight·bump(x)) (weights in the Pebble drag row), so the stones rattle as the water draws back. |

Every wave draws its own values: size = kind draw × (0.25 + 0.75·Wave size), the kind draw normal 0.4–0.8, set 0.8–1.0, calm 0.4–0.55; build, break and wash lengths; break low-pass breakHz log-uniform 3–8 kHz (3,000 × (8/3)^r); wash end low-pass washEndHz 2000.0–3000.0 Hz, never above the wave's break low-pass, so the wash low-pass never rises; pan centre ±0.4 (balance gains √2 × the equal-power left and right gains); its own pink, white and brown table positions; the thump roll, decay and channel; and its type, plunging or spilling, from its own generator (drawn for every wave, also when no slot is free). Only waves whose kind draw is at least 0.8 may thump: a wave thumps when its kind draw is at least 0.8 and the roll is under the thump chance. The thump values are drawn for every wave, so the sequence of wave values never depends on Wave size. A wave starts sample-accurately, its thump at the break start. Foam grains spread wider than the wave (±0.9).

A wave is spilling when its type draw is under Spill share 0.35, otherwise plunging. A spilling wave rises three times slower (the `R` above), breaks with its low-pass at 0.7 × breakHz (the wash end low-pass still never above it) and never thumps: a gentle crumbling wave between the plunging ones.

**Wave timing**

- The first wave starts 0.5–3 s after play. Each later wave starts 6–14 s after the previous start, × gapScale (Wave rhythm). The gap after a calm wave is ×1.25 (7.5–17.5 s). Each gap is drawn when the previous wave starts; a Wave rhythm change rescales the pending wait at once.
- Waves come in sets: a cycle of normal × 4–8, set × 2–3, calm × 2–3, each count drawn when its run begins, starting with a normal run. Size draws per kind are listed above. This is how real swell behaves and it prevents a regular "metronome" feel.
- Waves overlap: a new build can start during the previous wash. Three wave slots are enough: the longest wave is 4 + 1 + 7 = 12 s and the shortest gap 6 × 0.7 = 4.2 s, so a fourth start comes at least 12.6 s after the first.

**Other layers**

| Layer | Recipe |
| --- | --- |
| Swell bed | Brown stereo noise → low-pass 150 Hz. Constant: Swell gain 0.0268. |
| Foam | Bubble grains (the sine bubble): a decaying sine, pitch f0 log-uniform 400–900 Hz, damping d = 0.7 × (0.0433·f0 + 0.001386·f0^1.5) per second (a real bubble of that pitch), length the time the decay takes to reach −80 dB, capped at 0.18 s, pitch rising linearly as f0·(1 + 0.15·d·t), attack 0.5 ms then exponential decay. 160 × D per second, level Foam gain 0.137 × 0.6–1.0 × D, pan −0.9 to +0.9, no filter. D = min(sum of the waves' foam drives, 1), the break drive and the wash drive both, so the foam starts at the break and fades with the wash. |
| Pebble drag | Click grains from white noise during the wash: band-pass 800–2,000 Hz (800 × 2.5^r, log-uniform), Q 1.5–2.5, 5–12 ms (attack 2 ms, at most a third of the length, exponential decay), pebble rate × P per second, level Pebble gain 3.27 × Beach × 0.5–1.0 × P, pan −0.9 to +0.9. P = min(sum of the waves' pebble drives, 1), each wave's drive weighted uprush weight 0.5 on (1 − x)² and backwash weight 1.0 on bump(x) (Wash row). Pebble beach instead of sand. |
| Wind | The forest Leaves recipe without the rustle grains: white stereo noise → band-pass 500·(1 + 0.4·walk) Hz, Q 1.4 → level Wind gain 0.36 × Wind on a random walk (depth 95%, 0.015–0.06 Hz). Off at Wind 0. |
| Far surf | Pink stereo noise → band-pass 600 Hz, Q 0.5 → level Far surf gain 0.0193 on a slow random walk (depth 30 %, 0.05–0.15 Hz): the sea breaking far off, so the gaps between waves are not silent. Always on, its own generator; it joins the mix before the distance stage. |
| Distance stage | Whole mix → low-pass (Distance) → shared reverb send (RT60 1.6 s, damping 4 kHz, wet 0.5) → level. Foam and pebble render into one grain bus that takes a further distance gain before it joins the mix. |
| Output | Output trim 5.13 × the distance level, ramped per sample. No width control. The trim sets about −20 LUFS at default params (seed 1, 10–600 s: −19.99 at 48 kHz, −19.85 at 44.1 kHz). |

Voice budget: 3 wave slots with 2 filters each (the wave low-pass and the thump low-pass), and one pool of 61 grain voices (64 − 3) shared by foam and pebble, so the active voices never exceed 64. Bubble voices play a sine and use no filter; pebble voices use one band-pass.

Balance targets at default params, relative to the waves alone (LUFS, seed 1, 48 kHz, 10–120 s): swell 16 ± 3 LU under, foam 13 ± 3 LU under, wind 17 ± 3 LU under; pebble at Beach 1 15 ± 3 LU under; far surf 18 ± 3 LU under (its level picked by ear). Measured at the sound-pass lock, standard (phone-weighted in brackets): swell 15.84 (28.01), foam 12.98 (12.22), wind 16.84 (16.13), pebble 15.00 (13.98), far surf 18.03 (17.86). Levels are tuned by listening and changed here and in the code together.

**Params**

| Param | Default | Maps to |
| --- | --- | --- |
| Wave size | 0.5 | Size scale 0.25 + 0.75·s on every wave's kind draw; peak amplitude Wave gain × size. Thump chance 0.2 + 0.6·s for waves whose kind draw is at least 0.8. |
| Wave rhythm | 0.5 | gapScale 1.4 × 0.5^r on every gap: ×1.4 (calm) → ×0.7 (busy). |
| Distance | 0.3 | Beach (0) to cliff top (1). Low-pass 12,000 × 0.125^d Hz (12 kHz → 1.5 kHz). Reverb send 0.1 + 0.5·d. Level −12·d dB. Foam and pebble a further −18·d dB, so the foam fades first. |
| Beach | 0 | 0 = sand, 1 = pebbles. Pebble rate 100 + 400·b per second at full wash drive (none at 0). Pebble level Pebble gain × b. |
| Wind | 0.2 | Wind level Wind gain × w. 0 switches the layer off. |

**Acceptance**

- [x] After 10 minutes, a listener cannot predict when the next wave will come.
- [x] Each wave has an audible build, break, and wash.
- [x] Foam fizz sounds like bubbles, not like radio static.
- [x] After the uprush the water audibly draws back, and it does not sound like a second wave.
- [x] The end of the wash is a thin hiss, not static.
- [x] No thunder; no boiling under the break.
- [x] Between waves there is a far sea, not silence and not a steady hiss.

**Done means**

* [x] All automatic checks pass. After the sound pass (ocean-sound): the engine tests (696 passed) and the app tests (373 passed) at `e0527f8`, whose follow-up `4c30bc4` changes only Ocean tests; Ocean's 8-hour soak at both rates (2 of 2) at `085018b`; `DIGEST MATCH cases=28`, and Ocean's 12 render hashes equal the `085018b` baseline (`.flow/checkpoints/4c30bc4.md`, `.flow/evidence/085018b/lock/`). Unit 4: 626 engine and 373 app tests, the soak 4 of 4, at `7969e59`.
* [x] The soundscape's own acceptance list passes. The user signed off all seven lines on the vivo's phone speaker on 2026-12-16 at `4c30bc4`, with switching Waterfall → Ocean → Waterfall while playing without click or level jump. The 10-minute line and the switch were asked on the release build; lines 2–7 are the user's round 2 answers, given on the same sound byte for byte (`.flow/evidence/4c30bc4/listening/answers.txt`). The first three lines were first signed off on 2026-12-01 at `0ab065a` (`.flow/evidence/0ab065a/listening/answers.txt`).
* [x] Its param mapping table in this document matches the code. `test/docs/ocean_doc_test.dart` compares the param names and defaults, the gains and the foam row with `OceanRecipe`.

## Rain (parked)

Rain is parked. The prototype (v6, browser Web Audio) is the reference and is "good enough". This section records its final recipe so it can be ported to the engine later.

| Layer | Final prototype recipe |
| --- | --- |
| Main rain | White noise → high-pass 400 Hz → low-pass 1.5–10.5 kHz (Tone param). Plus brown noise at 25% for body. Gain modulated by two sine LFOs at 0.071 Hz and 0.023 Hz, depth 10% and 8% of base. |
| Ground drop | Noise burst: high-pass 150–350 Hz + low-pass 1.5–3.5 kHz, attack 1.5 ms, decay 6–18 ms. 35% chance of a low thump (low-pass 250–550 Hz, 15–35 ms). 10% chance of 1–2 tiny splatter grains. |
| Water drop | Low "plop": low-pass 600–1,600 Hz, Q 1–3, decay 12–30 ms. 30% chance of a bubble grain at 5–11 kHz, Q 12–30, sweep ×1.03–1.1. |
| Drop placement | 16 fixed spots, 1.5–9 m, all around. Distance fade starts at 3 m. |
| Gutter drips | Up to 4 fixed drips, 1.5–3.5 m. Own period 0.45–1.6 s, drifting ±3% per drip, ±15% jitter. 70% fall into puddles (plop + 55% bubble + small tail). |
| Thunder | Five types: distant rumble, close crack, rolling across the sky, multi-strike (2–4), echoing valley (2–4 echoes). 2–3 brown-noise rumble layers with falling low-pass, own pan paths. Crack + crackle bursts + sub thump for close strikes. |
| Params | Main rain, Tone, Drops, Gutter drips, Ground ↔ water, Thunder, Space (reverb). |

**Tried and dropped:** an indoor "through the window" mode. The idea is fine, but the first try hid the drops (safety rule S4). Revisit with a gentler window filter if wanted.

## Flutter platform notes

Flutter has no built-in way to play generated audio, so the app needs a plugin that accepts raw PCM (pulse-code modulation) samples. Unit 2 probed three on the phone (`flutter_soloud`, `flutter_pcm_sound`, `mp_audio_stream`) and chose `flutter_soloud` 5.3.1. The numbers and the reasons are in `docs/decisions/platform-spike.md`.

**What was built**

- The engine runs in one spawned Dart isolate, alive for the process. It owns the master, the sink pump and the sink, and uses no platform channel.
- The sink is `flutter_soloud`'s pull stream: its demand callback (`onMoreDataIsNeeded`) arrives in the engine isolate. The pump renders a chunk and awaits `write`, which waits for demand; no timer schedules audio. `flutter_pcm_sound` was rejected because its callback reaches only the UI isolate, so a UI stall starves it; `mp_audio_stream` has no demand signal and needs a timer.
- The master converts to 16-bit integers; the sink hands interleaved stereo to the stream.
- `audio_service` 0.18.19 runs the foreground service (`mediaPlayback`) with a Stop-only notification; `audio_session` 0.2.4 handles audio focus.
- The `AudioSink` interface still separates the engine from the plugin, so a native core can replace the Dart DSP without changing the recipes.
- Desktop Linux plays nothing; use the offline WAV renderer there.

**Checked in unit 2 (details in `docs/decisions/platform-spike.md`)**

- [x] Background playback with the screen off on Android: one hour screen off on a vivo (Android 16) through the foreground service, zero underruns. iOS is not built.
- [x] The feed in the background: the pull-stream callback kept the feed going with the screen off for the whole hour; the counters and the session's lead line show no gap.
- [x] CPU cost of the Dart DSP core: 17.35 % of one core on a mid-range phone in unit 2, and 15.95 % after unit 2b's byte-identical fixes; over the 5 % budget; a low-end phone was not measured.
- [x] Other PCM plugins: `flutter_pcm_sound` and `mp_audio_stream` were probed beside `flutter_soloud`; neither meets the constraints.

## Testing and acceptance

The engine core is pure Dart, so most testing runs offline on a desktop: render to a WAV file, check numbers, then listen. A soundscape is done when it passes every automatic check below plus its own acceptance list.

**Offline renderer**

A small command-line tool renders any soundscape with a seed, a duration, and param values to a WAV file. From `packages/fiatsonus_engine`: `dart run tool/render.dart --scape waterfall --seed 42 --secs 120 --param height=0.8` (options: `--rate`, `--sweep <param>`, `--out`). The same seed always gives the same file.

**Texture metrics**

A second tool renders a soundscape in memory and prints one line of texture numbers. From `packages/fiatsonus_engine`: `dart run tool/metrics.dart --scape stream` (options: `--seed` default 1, `--rate` default 48000, `--secs` default 74, `--from` default 10, `--param id=value`). It measures the window `[from, secs − 4)`, by default 10–70 s, which ends before the fade-out. Output, one line on stdout:

`FMETRIC v=1 scape=<id> seed=<n> rate=<n> lufs=<x.xx> phone_lufs=<x.xx> below500=<x.xxx> above2k=<x.xxx> gap=<x.xxx> crack_s=<x.xx> pop_s=<x.xx> crest99=<x.x>`

Every value except the two loudnesses is measured on the mono mix `(L + R)/2`. The 500 Hz and 2 kHz high-passes are two cascaded biquad high-passes at Q 0.7071. A frame level is `10·log10(mean power + 1e-12)` over 2, 5 or 10 ms frames.

| Value | Definition |
| --- | --- |
| `lufs` | Ungated BS.1770 loudness of the stereo window. |
| `phone_lufs` | The same loudness after one second-order 300 Hz high-pass (Q 0.7071) on each channel, in double precision: the phone-speaker weighting of parent rule P8. |
| `below500` | Share of the energy below 500 Hz: 1 − (energy after a 500 Hz high-pass) / energy. |
| `above2k` | Share of the energy kept by a 2 kHz high-pass. |
| `gap` | Share of 10 ms frames more than 10 dB under the power mean of their 1 s block (100 frames). |
| `crack_s` | 2 ms frames per second whose 2 kHz high-passed level exceeds the median full-band level of the previous 100 frames; 50 ms (25 frames) refractory after each crack. |
| `pop_s` | 5 ms frames per second more than 10 dB above the median of the previous 100 frames; 50 ms (10 frames) refractory after each pop. |
| `crest99` | 99th percentile of the 5 ms frame levels minus their median, in dB. |

These are the definitions of the code behind the numbers of the stream diagnosis report (`docs/reports/stream-sound-diagnosis.md`, which arrives with Stream); where the report's prose summary differs, the code's definition is meant. The crack count also fires on broadband noise (about 15–17 per second on 20 s of full-scale uniform white noise at 48 kHz, the higher figure with independent channels), so compare it only between renders of the same soundscape.

**Automatic checks (run on every soundscape and preset)**

| Check | Pass condition |
| --- | --- |
| No NaN or infinity | Zero bad samples in a 10-minute render |
| No clipping | Master peak ≤ −1 dBFS |
| Level | Long-term loudness within a target band per soundscape (set the band once, then keep it) |
| No DC offset | Mean of samples close to 0 (absolute value under 0.001) |
| No clicks on param changes | Sweep every param 0 → 1 → 0 over 30 s. The largest sample-to-sample jump stays under a threshold. |
| Edge values | Every param at 0 and at 1, alone and together: no NaN, no silence unless intended |
| Long run | Simulated 8 hours, rendered as fast as possible: voice count stays bounded, memory stays flat, no slow level drift |
| Determinism | Two renders with the same seed are identical, byte for byte |
| Pause/play stress | 100 fast start/stop cycles: no doubled schedulers (rule S6), no clicks |

**Listening checks**

- Listen with headphones and with a phone speaker. Many people listen on a phone speaker.
- Listen at low volume. Ambient sound is often played quietly, and bad textures stand out more there.
- Listen for 10 minutes without watching the screen. Note anything that repeats or sticks out.

**Done means**

- [ ] All automatic checks pass.
- [ ] The soundscape's own acceptance list passes.
- [ ] Its param mapping table in this document matches the code.

## Open questions

- [x] Which audio plugin? `flutter_soloud` (pull stream in the engine isolate); see `docs/decisions/platform-spike.md`.
- [x] Dart DSP or a native core? Dart, no engine work: unit 2c measured the engine at 4.40 % of the phone's screen-off playback drain, under the 10 % battery target; see docs/decisions/battery-measurement.md (unit 2b's CPU rule had chosen a native core; see docs/decisions/engine-profiling.md).
- [x] Build order: engine primitives + waterfall first (unit 1), then ocean, stream, forest, city.
- [ ] Scene mixing: can users stack soundscapes (for example ocean + forest)? The master supports it. The UI needs a design.
- [x] Timer and fade-out length: Off, 15, 30, 45, 60, 90 min, 2 h, 3 h; wall-clock countdown; a 60 s fade at the end; see "Unit decisions: app-shell (unit 3)".
- [ ] Presets: named param sets per soundscape (for example "Light drizzle", "Storm"), stored as small JSON files.
- [ ] Should the app also offer plain white, pink, and brown noise? They are nearly free, since the noise tables already exist.
- [ ] App name (working name: fiatsonus).
- [x] License: MIT.

## Unit decisions: engine-core (unit 1)

- Numbers: Float32List buffers, double arithmetic and filter state. Engine block 256 frames; block-rate values advance once per block, gains ramp per sample, filter coefficients change at block boundaries.
- Random numbers: an explicit xoshiro128** generator with 32-bit operations only, never dart:math Random. Seeds are derived per consumer from the master seed.
- Determinism: same build mode and platform, seed, params, sample rate and call sequence give byte-identical output, independent of how the caller chunks render calls. Bit identity across platforms is not promised, because sin, cos, exp, log and pow come from the platform maths library.
- Master: owns start/stop fades (gain = u², u linear), per-soundscape gain, summing, the S8 check, the limiter and Int16 conversion. A stopped soundscape is not rendered.
- S8: a block with NaN or infinity, or a soundscape that throws, becomes silence; every soundscape and the limiter are reset; playing soundscapes fade in again; a counter (faultBlocks) reports it. The master itself never logs.
- S6: the core has no timers and no scheduling loop outside render. The one asynchronous loop, the sink pump, carries a session id and stops when it is superseded.
- Limiter: stereo-linked, knee at 0.5, ceiling 0.8912 (just under −1 dBFS), instant attack, 150 ms release. Largest legal Int16 magnitude: 29203.
- Noise tables: white 4.37 s, pink 5.23 s, brown 5.81 s, stereo, each channel normalised to RMS 0.25 with zero mean; pink and brown are high-passed at 20 Hz; the loop seam is crossfaded over 100 ms. The brown coefficient is scaled by 44100 / sample rate. Different lengths keep layers from looping together.
- Biquad in this unit: low-pass, high-pass, band-pass. Peaking and high-shelf arrive with the first soundscape that needs them. Smoothing is done by the caller's Smoother; the biquad recomputes coefficients only when its inputs change.
- Voices: one noise reader, one biquad, one envelope, one pan per voice; 64 at most. A stolen voice fades out over 64 frames before the new grain starts, also when the caller renders in calls shorter than that.
- Grain timing: the wait for the next grain is kept as a rate-free random value and converted with the current rate, so a rate change takes effect at once, also after a rate near zero.
- Reverb: four-line feedback delay network (29.7, 37.1, 41.1, 43.7 ms), RT60 1.6 s, damping 4 kHz, mono send, stereo return.
- Not built in this unit: EventScheduler, Delay, sine LFO.
- Loudness measure for the Level check: ungated BS.1770 K-weighted stereo loudness (LUFS). Waterfall band: −21 to −19 LUFS at default params.
- Click check: the largest sample-to-sample jump divided by the RMS of the jumps in the 2048 samples before it must stay at or below 12. Fades and param steps are also proven exactly against a twin render.
- Long run: 8 simulated hours on the AOT build with the VM's GC log on. Pass: no garbage collection during the run, memory spread within 4 MiB, at most 64 voices, the loudness of the first 60 s of every ten-minute window within ±0.5 LU of the first window's.
- CPU: the benchmark reports the realtime factor on the AOT build. Unit 1 target: waterfall defaults at 48 kHz render at 150× realtime or faster on one desktop core.

## Unit decisions: platform-spike (unit 2)

- App: `apps/fiatsonus`, application id `dev.fiatcode.fiatsonus`, Android only. One `Isolate.spawn` engine isolate, spawned at app start with `[SendPort events, int sampleRate, int seed, String tempDirPath]`; it answers `['port', SendPort commands]`, then `ready`.
- Protocol (plain lists; malformed or unknown messages are ignored without an event):

| Direction | Message |
| --- | --- |
| UI → engine | `['start', soundscapeId, fadeMs]` |
| UI → engine | `['stop', soundscapeId, fadeMs]` |
| UI → engine | `['param', soundscapeId, paramId, value]` |
| engine → UI | `['ready', sampleRate, sinkId]` |
| engine → UI | `['state', playing]` (`true` when a session opens the sink, `false` after it closes it) |
| engine → UI | `['stats', playMicros, renderMicros, maxRenderMicros, frames, underruns, starvedMicros, overlaps, faults, sessions]` |
| engine → UI | `['error', message]` |

- Sizes: chunk 2048 frames; sink buffer 8192 frames (171 ms at 48 kHz, 186 ms at 44.1 kHz); `bufferTriggerPosition` 0.1.
- Fades: play 2000 ms, stop 3000 ms, interruption 200 ms; a sink failure stops every soundscape with a 5 ms fade.
- Drain: 500 ms of silence after the master is silent, then the sink closes.
- Sample rate: the device's output rate when it is 44100 or 48000 Hz, otherwise 48000 Hz. Seed: the current time in microseconds, masked to 31 bits.
- Sessions (S6 across isolates): every start appends one session to a single future chain with a generation number; a superseded session returns, so one pump loop runs at a time.
- Underruns: the lead (pull-buffer end minus voice position) is sampled at each demand; the maximum per block of 64 demands is compared with the reference set by the second block, and a drop of more than one chunk counts as one underrun.
- Statistics: a `stats` event every second of audio and at session end; a log line every 10 s of audio and at session end:

```text
FSTAT v=1 sink=<id> rate=<hz> play_us=<n> render_us=<n> max_render_us=<n> frames=<n> underruns=<n> starved_us=<n> overlaps=<n> faults=<n> sessions=<n>
FSTATE phase=<idle|playing|interrupted|stopping>
FLEAD sink=soloud ref_us=<n> jitter_us=<n> underruns=<n> starved_us=<n>      (once, when the sink stops)
```

- Engine CPU = `render_us / play_us`, render time measured from the pump's chunk start to the entry of `write`.
- Focus: `audio_session` with media/music attributes, gain type `gain`, pause when ducked. A transient loss stops the engine with the 200 ms fade and keeps `playing: true` with `processingState: buffering`; a gain resumes only from `interrupted`. A permanent loss, a notification stop and an in-app stop end with `playing: false` and idle together, the service leaves the foreground and focus is abandoned; only a tap in the app starts again. The finish step abandons focus except while a request is in flight, then the request's caller decides; a denied request is abandoned.
- Notification: Stop only; `pause` acts as stop. After idle the app polls its own notifications every 50 ms for at most 5 s and cancels notification 1124 once its foreground flag is gone.
- Measured (vivo, Android 16, release, screen off, speaker): engine CPU 17.35 % of one core, process CPU 19.71 %, zero underruns over 1 h 48 min, about 80 mAh/h for the whole phone with the screen off.

## Unit decisions: engine-profiling (unit 2b)

- Measured after the unit (vivo, Android 16, normal release, 10 minutes screen off): engine CPU 15.95 % of one core (17.31 % before), process CPU 18.30 %, zero underruns. The engine thread ran on a little core at 691.2 MHz for 98.4 % of the run. Decision: a native core; see `docs/decisions/engine-profiling.md`.
- A speed change must keep the digest set identical: `digest` renders 28 scripted cases, and their hashes at the new code must equal the baseline's on the desktop and on the phone. A change that alters one sample is a recipe change and goes through this document.
- Allowed fix classes: A, code shape only (safe pragmas, fields into locals, loop splits at a wrap point, unrolls that keep every floating-point operation and its order, `setRange` for pure copies and zero fills, length guards before a loop); B, exact identities, each with its own edge-value tests; C, skipped work whose result is unused bit for bit. Unsafe VM pragmas need the user's approval.
- Tools: `tool/digest.dart` (the 28 render hashes, `--check` and `--compare`), `tool/stage_bench.dart` (each stage's cost and the shares by subtraction), and the app's bench target, built with `--target=lib/bench_main.dart`, which runs both on the phone. A normal build holds none of the bench code.

## Unit decisions: app-shell (unit 3)

- Layout: one dark scrolling main screen: soundscape chips, sleep-timer chips, one slider per `ParamSpec`, "Reset to defaults"; Play/Stop (tonal, full width, 72 dp) pinned at the bottom with a status line above it. A long-press on the title opens the hidden debug page: phase, engine counters, last error, the timer's end time and its own Play/Stop.
- Picker: one chip per entry of `soundscapeIds`. The choice changes only while playback is idle; switching while playing waits for unit 4. On every accepted choice the app sends each of the soundscape's params to the engine, so its targets match the sliders before Play.
- Settings: `shared_preferences` 2.5.6 (`SharedPreferencesAsync`), one key `settings` holding one JSON string, for example `{"v":1,"soundscape":"waterfall","timerMinutes":0,"params":{"waterfall":{"height":0.5,"spray":0.4,"width":0.7,"distance":0.4}}}`, every catalog soundscape and param in catalog order. Decoding never throws: unparseable, not a map, `v` other than 1 or a read error give the defaults; an unknown soundscape gives the first catalog id; a `timerMinutes` that is not a choice gives Off; unknown soundscape or param ids are dropped; a non-number gives the default; numbers are clamped to 0..1.
- Write rate: one write per user action (picker change, slider drag end or tap or accessibility step, reset, timer chip), never per drag frame. Writes run one at a time; a failed write is logged and ignored.
- Sleep timer: choices Off, 15, 30, 45, 60, 90 min, 2 h, 3 h. The choice is a remembered setting; a countdown exists only while playing or interrupted. Play arms a fresh countdown from the choice; a change while playing or interrupted re-arms it from now (Off cancels); a change while idle only stores the choice. Every end of playback (stop in the app or the notification, pause, permanent focus loss, engine error) cancels the countdown and keeps the choice. One Dart `Timer` in `PlaybackHandler` on the UI isolate counts wall-clock time; a focus gain never re-arms it.
- Timer end: from playing, the engine gets `stop` with `kTimerFade` (60 s) and playback then ends exactly like a user stop. From interrupted, it ends at once like any stop from interrupted, without waiting for the interruption. A stop or a focus loss during the 60 s fade ends it with the normal fade; Play during the fade resumes and arms a fresh countdown.
- Notification: title `soundscapeName(<id>)`, text `until HH:MM` through `MediaItem.artist` while a countdown runs (Android ignores `displaySubtitle` without `displayTitle`). 12/24 h follows the phone's setting at publish time, minutes truncated: `23:40`, `07:05`; `11:40 PM`, `12:05 AM`. No per-minute updates. The media item is published only at construction, when playback starts and by a timer change while playing or interrupted, never at stop, while idle or from a picker change: after the service has left the foreground, `audio_service` 0.18.19 would post the notification again.
- Log lines: `FTIMER arm s=<seconds> until=<clock text>`, `FTIMER cancel`, `FTIMER end`, `FSETTINGS loaded <json>`, `FSETTINGS saved <json>`, `FSETTINGS read failed: <error type>`, `FSETTINGS write failed: <error type>`.
- The last error is cleared when playback reaches `playing`.
- Theme: dark-only Material 3; colour roles, text styles, spacing and sizes only in `lib/src/ui/app_theme.dart` (`ColorScheme.fromSeed` with seed `0xFF2F6F7E`, dark). The Android launch and normal window themes are `Theme.Black.NoTitleBar` with a black launch background, so no white flash at launch.
- Battery target: the Performance budget row "Battery per soundscape" above replaces the CPU row (unit 2c, parent contract amended 2026-11-30).
- Measured on the phone (vivo, Android 16, release, screen off, forced Doze): a 15-minute timer ended after `countdown_s=900.002` with a `fade_s=60.607` fade, zero underruns, overlaps and faults, the notification "Waterfall" / "until 17:41", and no service, notification or wake lock left. Settings survived a force stop and relaunch, and nothing played on its own. See `docs/decisions/app-shell.md`.

## Unit decisions: ocean (unit 4)

- `EventScheduler` (engine primitive, not exported from the barrel): a gap is a uniform draw in `[min, max)` seconds, drawn lazily at the first `nextStart` after an event or after `prepare`, so a `setGap` between events shapes only the next gap. Bounds are clamped to 0.05..600 s, swapped when reversed, a NaN bound ignored. The pending wait is kept as unscaled seconds and converted with `sampleRate × scale` when consumed, so event times do not depend on the sample rate (to one frame) and a `scale` change (0.1..10) rescales the remaining wait at once. `nextStart(frames)` returns the next offset in the block or −1; no timers, no allocation.
- Wave timing: one scheduler drives every wave; a separate `WaveSets` generator walks the cycle normal × 4–8, set × 2–3, calm × 2–3, each count drawn when its run begins. Three wave slots (`OceanRecipe.maxWaves`): a recipe test pins the longest wave (12 s) under three of the shortest gaps (4.2 s); a spawn takes the first free slot.
- Voice budget: 3 wave slots + one `VoicePool` of 61 voices shared by foam and pebble; each wave uses 2 filters (its low-pass and the thump low-pass), a bubble voice none, a pebble voice one. A recipe test pins `foamMaxRate × bubbleMaxSeconds + pebbleRate(1) × pebbleMaxSeconds ≤ 0.6 × 61` (160 × 0.18 + 500 × 0.012 = 34.8, derived), so the pool does not steal; `stolenVoices` stays 0 over 10 minutes at every param at 1.
- Ocean check config: level band −21..−19 LUFS, edge band −50..−8, the seed 2 and 3 level renders over 600 s (`levelSeconds`; one minute of Ocean depends on where the waves fall), `stressGain` 0.49 (the "100 fast cycles" slot gain, kept under the check's 16000 peak). The soak meters the full 600 s of each window and judges hours: the power mean of six windows, the first hour in −21..−19, every hour within ±0.5 LU of it. The 20-cycle stop/start test compares its last 10 s with a baseline rendered to the same soundscape time (`CountingSoundscape`), for the waterfall and Ocean alike, within the same 0.5 LU.
- Click split (plan amendment A1, user decision 2026-12-01): foam and pebble grains are short bursts over a quiet bed, and the click metric scores their own onsets 25–39 in the full mix, while Ocean without them peaks at 5.8 (task 04 receipt). The limit 12 stays and judges Ocean without foam and pebble (`makeClickScape: oceanWithoutGrains`) in the param sweeps, the 0/1 toggle, the edge renders, the 20-cycle test and the crossfade switch; the full mix keeps every other assertion. The grains get a relative check: each sweep of the grains-only render must score `maxJumpZ` at most 1.25 × the largest of five static grains-only renders at 0, 0.25, 0.5, 0.75 and 1; a permanent negative test adds a −20 dBFS click at the rise of `size` through 0.5 and must exceed 1.25. With the waterfall `makeClickScape` is null, so its checks render and assert as before.
- Digests stay the 28 waterfall cases; Ocean's determinism is proven by the twin-render check, and `stage_bench` stays waterfall-only. `bench` and its `--min-factor 150` gate cover every soundscape.
- Switching while playing (app): the engine is unchanged; the switch is `stop(old)` and `start(new)` through the master's per-slot fades. While playing: the old id fades out with `kSwitchOutFade` (4 s), the new one fades in with `kSwitchInFade` (1 s), the media item is republished with the new title and the same "until", the timer runs on. While interrupted: only the choice and the media item change; a focus gain starts the new id. During a stop or timer fade and while idle: only the choice is stored and nothing is published; Play during such a fade stops the old id with the stop fade and starts the new one. Stops always target the id the engine was started with, and a quick stop also stops every id still fading out. Under the master's `u²` law two equal uncorrelated soundscapes sum to −1.9..+1.2 dB through the crossfade (derived in the plan, D5); 2 s in and 3 s out would dip −5.9 dB (derived; the app's level test probe found −6.05 dB). Every accepted change logs `FSWITCH from=<id> to=<id> phase=<phase>`. Each soundscape keeps its own slider values in the unit-3 settings.
- Measured before the sound pass, at the first recipe: grain sweep ratios (seed 1) size 0.719, rhythm 0.997, distance 0.453, beach 0.776 at 44.1 kHz and 0.953, 0.605, 0.559, 0.693 at 48 kHz, the negative 3.670 and 3.505; bench medians Ocean 423.0×, waterfall 284.8× (task 04 receipt).
- Sound pass (plan amendment A2, after the first listening run failed: foam not bubbles, waves like thunder, wind like static, pebble crackle; `.flow/evidence/7c37e33/listening/answers.txt`):
  - `VoicePool.spawnTone(freqHz, riseHzPerSecond, attack, decay, level, pan, offset)`: a sine whose frequency rises linearly, no filter, no table; a polynomial sine within 0.0011 of `sin`; the rise stops at 0.45 × the rate. Claim, stealing, clamps and envelope are those of `spawn`; a reused voice plays as a fresh one; the noise path is unchanged (`DIGEST MATCH cases=28`).
  - Foam bubble: pitch f0 log-uniform 400–900 Hz, damping `0.7 × (0.0433·f0 + 0.001386·f0^1.5)` per second, length to −80 dB capped at 0.18 s, pitch `f0·(1 + 0.15·d·t)`, attack 0.5 ms, 160 × D per second. For about 95 % of the bubbles (f0 under about 868 Hz) the 0.18 s cap is shorter than the time to −80 dB, so the cap sets their decay and the damping mainly sets the rise (A2 closure review).
  - Waves: pink amount 1 in the build, falling to 0.5 through the break; white 0.5 from the break to the wash end; wash level `(1 − x)^1.6`; wash end low-pass 2–3 kHz, never above the break low-pass; thump gain 0.4, only for kind draws ≥ 0.8.
  - Pebble: band-pass 800–2,000 Hz, Q 1.5–2.5, 5–12 ms, attack 2 ms. Wind: 500 Hz centre, walk span 0.4, Q 1.4, depth 0.95, 0.015–0.06 Hz.
  - A/B loop: per layer the user chose on the phone speaker from loudness-matched renders (the recipe heard before as the anchor, candidates A, B, C), every file normalized to −20 LUFS, each layer's stem scaled to its balance target. Round 1 picked waves B, foam C, pebble B, wind C with no level nudge; round 2 (the combined picks) was accepted (`.flow/evidence/b0df014/ab/picks.txt`).
  - Final balance targets, LU under the waves solo (seed 1, 48 kHz, 10–120 s): swell 16 ± 3, foam 13 ± 3, pebble 15 ± 3 at Beach 1, wind 17 ± 3.
- Measured after the sound pass (host receipts of tasks 13 and 15, summarised in the plan's in-scope amendments):
  - Provisional B levels under the waves: swell 15.45, foam 12.35, pebble 14.48, wind 16.48 LU (task 13). At the lock the A/B scales measured about 0.63 LU loud through `renderMaster`, so all four gains were trimmed once: swell 16.02, foam 12.97, pebble 14.98, wind 17.01 LU with gains 0.0268, 0.197, 3.94, 0.36 and output trim 4.86 (task 15).
  - Full mix at defaults, seed 1, 10–600 s: −20.11 LUFS at 48 kHz, −19.99 at 44.1 kHz (task 15).
  - Grain sweep ratios with pebbles on: size 1.00 / 0.52, rhythm 1.00 / 1.00, distance 0.65 / 1.01, beach 0.87 / 0.80 at 44.1 / 48 kHz, negative 8.19 / 5.32; bubbles only (Beach 0): size 1.04 / 1.04, rhythm 0.93 / 0.94, distance 0.64 / 0.64, negative 14.03 / 14.96 (task 15).
  - Soak: the hourly loudness stayed within 0.2 LU of the first hour, at most 36 voices, no steady-phase GC (task 15). Bench medians: Ocean 360.0×, waterfall 280.4× (task 15).
- Measured on the phone (vivo, Android 16, release `0ab065a`, campaign of 2026-12-01): Ocean `render_ratio_pct` 13.66 and the waterfall's 16.16 in one session, ratio 0.845 against the 1.5 limit, so the battery target counts as met without a stage-1 session (`.flow/evidence/0ab065a/cpu-proxy/proxy.txt`); Ocean's 10-minute screen-off run had zero underruns and a clean stop. The switch run: `switches=2 underruns=0 overlaps=0 faults=0 sessions=1 starved_us=0`, titles "Ocean" then "Waterfall" (`.flow/evidence/0ab065a/switch-playing/console.txt`). See `docs/decisions/ocean.md`.

## Unit decisions: sound-common (sound quality pass, unit 1)

- Two shared layer helpers, `Bubble` and `FlutterBand`, live in `lib/src/soundscapes/common/` and are not exported from the barrel (see "Shared layer helpers" under the primitives contract). Nothing audible changed.
- Ocean's bubble formula moved into `Bubble`: `OceanRecipe.bubbleDamping` is `0.7 × Bubble.damping(hz)` and `bubbleSeconds` is `Bubble.seconds(hz, 0.7, 0.18)`, the same operations in the same order. Ocean's output is byte-identical: its 12 render hashes match the `0d4e546` baseline (`OCEAN MATCH lines=12`), and `DIGEST MATCH cases=28`.
- `FlutterBand` advances both walks on every render call, also while silent, so it is rendered exactly once per engine block; a band at level 0 adds nothing.
- `tool/metrics.dart` prints texture metrics and a phone-weighted loudness (BS.1770 after a 300 Hz high-pass, parent P8) as one `FMETRIC` line; definitions under "Texture metrics".
- Before numbers for the coming passes, at defaults (seed 1, 48 kHz, 10–70 s): waterfall `lufs=-19.88 phone_lufs=-21.75 below500=0.682 above2k=0.127 gap=0.000 crack_s=0.00 pop_s=0.00 crest99=5.0`; Ocean `lufs=-19.59 phone_lufs=-20.72 below500=0.596 above2k=0.128 gap=0.003 crack_s=0.00 pop_s=0.15 crest99=16.6`. See `docs/decisions/sound-common.md`.

## Unit decisions: stream (unit 5)

- Stream is a brook in three layers on one 64-voice pool: a gurgle of sine bubbles emitted spot by spot, a rush of three `FlutterBand`s at least 3 LU under it, and plops (a band-pass slap, then one to three rising sine bubbles). No fizz: a 2–5 kHz fizz failed the crack gate at every planned level (9 and 12 LU under the gurgle) and was removed by measurement (contract amendment 2026-12-15). Since 2026-12-15 Stream is also unit 2 of the sound quality pass; the first recipe (`c15bba4`), heard as "boiling water with wood snapping", is diagnosed in `docs/reports/stream-sound-diagnosis.md`.
- Spots: each fixed spot has its own Poisson bubble timer (`GrainCloud`) at its share of the Flow rate, moved by its own rate walk, and each bubble's pitch is drawn on its own within the spot's range. The user picked no pitch runs and no regularity by ear (pick U-A), so the run and timer classes built for the choice were deleted (plan amendment A7, contract item 1 amended 2026-12-16). Every bubble still draws its six random values in the old order and discards two, so every seed keeps its bubbles; a seed-1 golden test pins it.
- Pitch cap: a spot's centre is capped at 1,635 Hz, which folds the ±ln 1.15 spread and the largest rise (ξ 0.12) into the 2,400 Hz cap at the −20 dB point, so the cap holds by construction and a capped spot keeps its spread; a per-bubble clip would turn a capped spot into one repeated pitch. Plop bubbles are lowered to 1,951 Hz by the same rule.
- Window by measurement (plan amendment A2): with centres at 500–2,200 Hz the trimmed mix failed below500 (0.347), cracks (1.35 per second) and the rush at Size 0 (2.32 LU under) together, because a bubble's energy rises steeply as its pitch falls (a 500 Hz bubble carries about 14 × the energy of a 2 kHz one). The user chose centres 600–1,800 Hz, cap 2,400 Hz, a rush Size slope of 5 dB per unit and no fizz; the pitch ladder was redrawn inside the gates.
- Bubble level spread 10 dB and spot walk depth 0.3, by measurement (plan amendment A1): the −18·√U dB law put most of a sparse spot's energy in a few loud bubbles, so 9 of 88 spots over 10 seeds (17 at Rockiness 1) spread more than 2 LU over five 30 s windows; at 10 dB and 0.3, none did. `bubbleGain` 0.260 kept the gurgle's loudness.
- Picks by ear (task 15, vivo speaker, files normalised to −20 LUFS): round 1 picked pitch B (600–1,800 Hz, cap 2,400), runs A, rush B (4 LU under), plops B (15 LU under); round 2 accepted the combination with no nudge (`.flow/evidence/6f78c2f/ab/picks.txt`). Candidates were balanced by rule T (repeated gain steps, at most three, each to within 0.2 LU, because the plop solo is not linear in its gain) and screened against the automatic gates before they were offered. The lock proved the code renders the accepted state byte for byte before any trim.
- Bubble attack (plan amendment A3): `spawnTone` starts every sine at phase 0, and a bubble with a linear attack then a decay keeps a mean of about (1/ω)·sin(ωTa)/(ωTa); with the 1 ms attack, low bubbles at Size 1 summed to a DC of 0.00125 at Flow 1 / Size 1 / Distance 0, over the 0.001 limit, and nothing downstream removes DC. The attack is now the whole number of half periods nearest 1 ms (at least one, at most a third of the length), which cancels that mean: worst corner 0.00028, seeds 1–10 0.00031, no CPU cost, every texture value within its tolerance. A 20 Hz DC filter on the bus (B20) or on the grains (G20) also fixed it, but changed the soundscape's structure and cost about 3.5 % and 5 % of the bench; whole periods moved the rush balance out of tolerance.
- Checks: the generic checks at both rates, with Ocean's click split (the limit 12 judges Stream without its grains, the rush alone; the grains get the relative sweep check). The grain negative runs on the full mix at Distance 1, because on the grains alone sparse bubbles near silence mask the click (contract settled decision 2026-12-16; the click, detector and thresholds are unchanged). A spot check proves the spots fixed and distinct (five 30 s windows per spot: pan within 0.03, level within 2 LU, pan order, gaps and level span), with two negatives on real audio. The soak meters 60 s of each 600 s window.
- Voices (DN1-B): the formula 120 × 0.15 + 10 = 28 ≤ 0.6 × 64; over 600 s no voice is stolen, and the largest active count, 39 with every slider at 1, is recorded.
- CPU (parent P9): the vivo's `render_ratio_pct` over a 10-minute screen-off run must be at most 20.0 with zero underruns, else a stage-1 battery session decides. On the host the gate is `build/bench --min-factor 150`; the factor against the unit's start (`e3fd488`) is recorded only (0.680 at the lock).
- App: the soundscape picker is one row that scrolls sideways (contract item 3 amended 2026-12-16), so every real soundscape's sliders, reset and Play fit 393 × 780 dp; with three chips the wrapped picker hid Ocean's reset under the bottom bar.
- Measured: the full mix at defaults −20.05 LUFS at 48 kHz and −19.98 at 44.1 kHz, gap 0.021, energy below 500 Hz 0.267, 0.25 cracks per second; rush 3.976 and plops 14.953 LU under the gurgle; rush at least 3.48 LU under at Size 0, 0.4 and 1 at both rates; worst spot spread 1.87 LU; phone-weighted loudness Stream −20.16, waterfall −21.75, Ocean −20.72 (spread 1.59 LU, parent P8). The waterfall's 28 digests and Ocean's 12 render hashes match the `0d4e546` baselines.
- Measured on the phone (vivo, Android 16, release `c8184d9`, campaign of 2026-12-16): `render_ratio_pct` 16.03 with zero underruns over a 10-minute screen-off run, so no battery session ran; two switches while playing with zero underruns; settings restart, notification stop, stop loop and timer with the screen off pass. See `docs/decisions/stream.md`.

## Unit decisions: ocean-sound (sound quality pass, unit 4)

- Backwash: the wash level gains `Backwash level × bump(x)`, a raised cosine centred at x = 0.68 with half width 0.22, fixed so `bump(1) = 0` and every wave still ends on 0. Picked 0.35 (ladder 0, 0.15, 0.25, 0.35).
- Pebble drag moved into the backwash: each wave's pebble drive is `size·(uprush weight·(1 − x)² + backwash weight·bump(x))`, picked (0.5, 1.0) from (1.0, 0.0), (0.5, 1.0), (0.3, 1.0), (0.15, 1.0). Planning probes found the mixture form `(1 − m)·(1 − x)² + m·bump(x)` loses 1.3–4.8 LU at m 0.5–0.9 and would need a Pebble gain of 4.5–7.0, above `VoicePool`'s level cap of 4; the separate weights keep it at 3.27, and a recipe test pins `pebbleGain × pebbleMaxLevel ≤ 4`. The drives are clamped to 1 before they set a rate, so the voice budget (34.8 ≤ 0.6 × 61) still holds.
- Thinning tail: the wash pink amount falls from 0.5 to Wash pink end 0.25 while white stays 0.5, so the tail ends as a thin hiss. Picked from 0.35, 0.25, 0.15.
- Foam in the break: the foam drive rises with the break as `size·Foam break·s`, so the bubbles start at the break instead of after it. Foam break 1.0 untrimmed raised the foam +2.8 LU, so the foam was re-trimmed (Foam gain 0.197 → 0.137) to its 13 LU target.
- Roughness: the pink and white amounts each take `1 + Rough depth·e·walk` with their own 5–15 Hz walks per wave slot (salts 10–15), `e` the break rise in the break and `1 − x` in the wash. Rough depth 0.15 (the ladder's largest, 0.25, keeps the factor within 0.75–1.25). Picked with Foam break as one group (1.0, 0.15).
- Far surf: an always-on `FlutterBand` of pink noise at 600 Hz, Q 0.5, slow walk only (depth 0.3, 0.05–0.15 Hz), its own generator (salt 9), rendered exactly once per block before the distance stage. Picked 18 LU under the waves (from 20, 18, 15), Far surf gain 0.0193 by rule T.
- Spilling waves: a type draw from its own generator (salt 8), made for every wave; under Spill share 0.35 the wave spills: rise × 3, break low-pass × 0.7, no thump. Picked from 0.2, 0.35, 0.5. Timing, sets, the three slots and every older draw order are unchanged.
- Neutral first: every change sits behind a constant whose neutral value multiplies by exactly 1 or adds exactly 0. The structure landed at neutral values with Ocean's 12 render hashes equal to the `0d4e546` baseline (`OCEAN MATCH lines=12`), and the neutral set re-applied to the starting-values and lock commits reproduces them (`NEUTRAL MATCH lines=12`); `DIGEST MATCH cases=28` throughout.
- The Ocean render hashes were replaced once, after the listening lock: the baseline is `.flow/evidence/085018b/baseline/ocean.sha256`, replacing the `0d4e546` one; any later change to Ocean's output needs the user's approval.
- Picks (vivo speaker, round 2 accepted, no nudges): backwash C, tail B, break B, far surf B, types B, pebbles A (`.flow/evidence/b39f67f/ab/picks.txt`). Gains after rule T: swell 0.0268, foam 0.137, pebble 3.27, wind 0.36, far surf 0.0193, output trim 5.13. The decision record is `docs/decisions/ocean.md` (written after the device sign-off).

## Unit decisions: waterfall-sound (sound quality pass, unit 3)

- Four additions over the unchanged roar, body, spray, texture, distance and width: motion (three `FlutterBand`s at 500, 1,600 and 4,500 Hz, Motion gain 0.298, slow walk depth 0.6, fast 0.3), weight (a 380 Hz band, Weight gain 0.829 × (0.3 + 0.7·Height)), a plunge pool (sine bubbles at 300–1,200 Hz, 30–70 per second, Pool gain 0.263, fading with Distance like the texture) and clumps (a 0.5–3 Hz walk at depth 0.5 on the texture rate). Params unchanged; Output trim 0.687.
- Neutral first: every new consumer has its own generator (salts 5–11) and every new gain or depth at 0 adds exactly nothing, so the structure landed with `DIGEST MATCH cases=28` against the `0d4e546` baseline.
- Two fixed voice pools, texture 35 and pool 29: the planned 40 + 24 let the pool reach 23 of 24 voices. The budgets hold by formula (20.4 ≤ 21 at the largest clump depth offered, 8.4 ≤ 17.4); over 600 s at most 37 of 64 voices were active, none stolen. The pool path runs only while its bus gain is above 0, so a pool at gain 0 claims no voice.
- Pool bubble attack: the whole number of half periods nearest 1 ms, so a phase-0 sine bubble keeps its mean near zero (planning probe: worst edge DC 0.00088 with a flat 0.5 ms attack, 0.00010 with the rule; limit 0.001).
- Picks by ear (vivo speaker, files at −20 LUFS, each group against the anchor): motion B (9 LU under the roar), weight C (8 LU), pool level C (12 LU), pool pitch B (1,200 Hz top), clumps B (0.5); round 2 accepted with no nudge, and its answers are the sign-off. Weight A and pool A sat at 13 and 17 LU, not 14 and 18, to stay inside the checks' 22 LU floor.
- The waterfall's digest baseline was replaced once, at the listening lock (parent P10): `.flow/evidence/71f22e2/baseline/digests.txt` replaces `0d4e546`'s for the waterfall; 26 of 28 cases changed, the two `poolSteal-*` cases did not.
- CPU and battery (parent P9): host ratio 0.596 against the unit's start (recorded), `build/bench --min-factor 150` PASS. On the vivo `render_ratio_pct` 27.49 with zero underruns, above the 20.0 proxy; the stage-1 session was skipped with the user's agreement after a 3-hour screen-off night on a second phone measured about 92 mAh per hour above idle (about 1.45 % of the battery per hour). The battery share E was not measured; about 7.5 % is an estimate scaled from unit 2c.
- Measured: the full mix at −20.01 LUFS (48 kHz) and −19.97 (44.1 kHz); phone-weighted loudness at defaults waterfall −21.70, Ocean −20.41, Stream −20.16 (spread 1.54 LU, parent P8). See `docs/decisions/waterfall-sound.md`.

## Unit decisions: forest (unit 6)

- Voices per individual: each of the 12 crickets and 4 katydids owns one persistent voice (`CricketVoice`, `KatydidVoice`) for the whole run, and only the rustle uses `VoicePool` grains. An insect is a train of raised-cosine pulses with whole-sample counters, crossing block edges freely; `VoicePool`'s attack and exponential decay cannot make that shape, and no shared primitive got a new envelope for it. A voice per individual also keeps its place, pitch and noise reader fixed and can never be stolen. Every individual always simulates; Insects only decides which slots sound, as a prefix of the slot order, read when a chirp or burst starts.
- Fixed strata: every trait of an individual comes from its own stratum of the trait's range (12 strata for crickets, 4 for katydids), at a position inside the stratum drawn from the seed (0.25–0.75 of it). The seed rotates the pan strata (and the cricket pitch strata); the strata that set loudness (distance, tempo, pulses, pulse length) stay with the slot, so seeds differ in where the insects sit, not in how loud the chorus is.
- Click split (as Ocean and Stream): an insect pulse after silence scores far above the limit 12, so the limit judges Forest without its grains (`forestWithoutGrains`, air and leaves); judged on the full mix, every click assertion failed except the insects sweeps. Rustle, crickets and katydids get the relative sweep check, `grainSweepRatio` ≤ 1.25 per param. The negative's host is Insects 0 and Warmth 0 (the fewest insects at the slowest chirp rate, so the click can land in a gap) with the click on a Wind change through 0.25, where the rustle stays silent: ratio 5.35 / 4.06 at 44.1 / 48 kHz at the lock, at least 2.0 required. Through Wind 0.5 the click landed on a pulse at 44.1 kHz and passed the comparison.
- Fixed-spot check: one cricket alone at defaults, ten 60 s windows over 610 s. Each window's balance within 0.03 of the mean and the mean within 0.02 of `sin(pan·π/2)`; each window's pitch within 1 % of the median and the median within 2.5 % of the cricket's; each window's median gap within 10 % of the median over windows and that within 12 % of the nominal gap; at least 5 pauses, no two windows with one pause list, pause lengths spanning at least 2 s. Cases: cricket 0 at both rates and seed 2, crickets 1 and 2. Every cricket and katydid also holds its pan within 0.03 at Insects 1. Four negatives on real audio fail it: a window of another cricket, one paused window repeated, one window without pauses repeated, and cricket 0 judged as cricket 1.
- S4 (a layer at most 22 LU under the mix) is checked at defaults, Insects 0, Warmth 0 and Wind 0, with exemptions where the contract makes a layer silent: the katydids at Insects 0, the leaves at Wind 0, and the rustle at every one of those settings (no grain spawns at Wind 0.5 or below). The rustle and the leaves are judged at Wind 1 instead.
- Output trim reference: the mean of seeds 1 to 10 at defaults (48 kHz, 10–600 s), −20.00 ± 0.10. Seed 1 is one of the quietest seeds; a trim on it alone left the scene about 0.4 LU loud on average and one seed outside the −21..−19 level band. The layer balances stay on seed 1. Rule T, `new = old × 10^((−20.00 − mean)/20)`, at most three steps; the lock needed none (`.flow/evidence/2624f6a/lock/trim.txt`).
- Picks by ear (vivo I2505, the user's choice; phone speaker, headphones for the follow-one-cricket question; files at −20 LUFS): round 1 picked A in all three groups, the doc recipe: crickets noise share 0.10 with plain pulses, katydids with pulses filling their whole period, leaves 2000–6000 Hz at Q 0.5 (`.flow/evidence/2624f6a/ab/round1/answers.txt`). Round 2 asked for the katydids 3 LU quieter and the leaves 3 LU louder (`.flow/evidence/2624f6a/ab/round2/answers.txt`); the nudged run was accepted (`.flow/evidence/2624f6a/ab/round2n1/answers.txt`). The lock proved the code renders the accepted state byte for byte, then removed the three levers left at their neutral values (chirp level ramp, carrier droop, katydid duty) with the hashes unchanged.
- Balance, LU under the crickets alone (seed 1, 48 kHz, 10–120 s, defaults): katydids 9.02, air 18.00, leaves 9.01 (targets 9, 18, 9); rustle 8.19 under the leaves alone at Wind 1 (target 8). Final gains: Cricket 0.2, Katydid 0.158, Air 0.0386, Leaves 0.299, Rustle 2.69, Output trim 1.1.
- `bandNoiseNorm` uses the band-pass's exact white-noise gain, `1 / (0.25·√(α/(1 + α)))` with `α = sin(2π·hz/rate)/(2q)`; the first, analytic form overstated it by 0.94–1.60 dB at the katydid bands. The chorus keeps its per-individual state in typed lists, so no double is boxed per block and the soak sees no steady-phase GC.
- Measured on the host: the full mix at defaults, mean of seeds 1 to 10 (10–600 s), −19.996 LUFS at 48 kHz (lowest seed −20.32, highest −19.62) and −19.971 at 44.1 kHz (−20.30, −19.60). Phone-weighted loudness at defaults (10–70 s): Forest −20.17 as the mean of seeds 1 to 10, waterfall −21.70, Ocean −20.41, Stream −20.16, spread 1.54 LU (limit 2.0, parent P8). Bench medians (five runs, `--min-factor 150` PASS): Forest 517.7×, waterfall 168.7×, Ocean 311.5×, Stream 288.3×. Soak, 8 hours at both rates: no fault block, no steady-phase GC, every 10-minute window at about −20.1 to −20.4 LUFS, at most 9 active voices.
- Measured on the phone (vivo I2505 by the user's choice, over wireless adb; the earlier units' I2219 was not available, so the numbers do not compare directly with theirs; release `2ef3a19`, campaign and sign-off on 2026-12-17): `render_ratio_pct` 10.47 with zero underruns over a 10-minute screen-off run (limit 20.0), so no battery session ran; the script exited 1 only at its post-run unlock step on the PIN keyguard and the user waived it (plan amendment A3). Two switches while playing with zero underruns; settings restart, notification stop and the stop loop pass; the sleep-timer run was not needed (parent shared decision 10). The user signed the three acceptance lines and the slider ends off. See `docs/decisions/forest.md`.

## Unit decisions: city (unit 7)

- One timeline: every pass-by of every road and type comes from one event scheduler and takes the lowest free of 16 fixed vehicle slots; its road comes from a shuffled bag that holds every road twice, so over any `2 × roads` pass-bys each road gets the same number. Every event draws all its values in one fixed order whether or not it is heard, and slot activity does not depend on what sounds, so layer solos sum to the mix and a road solo plays the same pass-bys the mix plays. A slot per vehicle keeps each pass-by's bell, pan and pitch fall whole: no pass-by is stolen mid-way. The engine's saw oscillators are inline in `CityVehicle`; no shared primitive changed.
- What the seed moves: the roads (two or three, their distances and angles) and every pass-by (type, length, level, road, direction, tire band, engine pitch and cutoff, pitch fall). What it does not move: loudness. The road norm, 1/√(mean of the roads' gain²), keeps a near-road seed and a far-road seed equally loud, so seeds differ in place, not in level.
- Loudness windows: City is event-driven, so a short window's loudness depends on how many pass-bys happen to land in it. Every City loudness (balance, trim, the S4 floor, phone loudness) is measured over 10–600 s, and the trim on the mean of seeds 1 to 10. The 8-hour soak meters every 10-minute window whole and judges the power mean of each group of six (one hour), because a single window is too uneven to compare with the next.
- Click metric on the full mix: no click split. The absolute limit 12 judges the full mix, and the largest `maxJumpZ` measured is far under it: static 600 s 5.06 / 5.47 (44.1 / 48 kHz), sweeps 4.61–4.87, the param toggle 4.50 / 4.70, edges 4.98 / 5.24. The test prints these numbers and holds each under 12, so the click split that Ocean, Stream and Forest needed is not used.
- Fixed-road check: tire-only road solos at Traffic 0 (pass-bys at least 15 s apart, longer than the longest pass-by) and Distance 0 (least reverb), 1810 s, seed 1 (three roads) and seed 9 (two roads), both rates. The tire layer alone is measured, since the tires carry the pass-by and the road placement; the engine's envelope, pan and pitch fall are pinned by the vehicle's own tests on engine-only renders. Per road: at least 8 pass-bys (C); each rises to its middle and falls away, the 1st and 8th of 8 segments at least 8 dB under the loudest (E); every pass-by's whole balance within 0.08 of the road's median and that within 0.06 of the balance the recipe predicts for the road's place (A); each sweeps one way, with a span of at least 0.6, and both directions occur (W); the median early/late pitch ratio 1.01–1.10 with at least 70 % above 1 (H); no two consecutive pass-bys with the same length within 2 % and the same early pitch within 1 % (V); and per seed, road levels follow their gains within 2 dB (D). Permanent negatives on real audio fail it: a road judged at another road's place (A2), every pass-by reversed in time (H), windows of the rumble and hum bed (E2), every road summed to mono (W2), and the nearest and farthest gains swapped (D).
- S4 floor without exemptions: rumble, hum and the pass-bys (tires and engines as one layer) are each within 22 LU of the full mix at defaults, Traffic 0, Distance 0, Time of night 0 and the corner Traffic 0 with Time of night 1. No City layer is silent at any setting, so none is exempt. Traffic 0 starts 14 to 26 pass-bys in 600 s.
- Picks by ear (vivo I2219, the user's choice because the I2505 was unreachable; wired adb; phone speaker, headphones for the rumble; files at −20 LUFS; the questions in a simplified form at the user's request, one pick per group, asked open with nothing preselected): round 1 picked E=A, the oscillator engine 10 LU under the tires (no candidate was ticked as a synth or drone); T=A, the doc's broad tire band, Q 0.46–0.7 (on the phone speaker the user heard A and B as almost the same, so the doc recipe stayed); H=B, the hum walking by ± 30 % (`.flow/evidence/27bb4b4/ab/round1/answers.txt`). Round 2 accepted the combination with no nudge (`.flow/evidence/27bb4b4/ab/round2/answers.txt`). The lock proved the code renders the accepted state byte for byte (`.flow/evidence/27bb4b4/lock/identity.txt`); the trim needed no step; then the brown-noise engine the picks left unused was removed with the hashes unchanged (its value draw stays in the event's draw order, so the timeline does not move).
- Balance, LU under the tires alone (seed 1, 48 kHz, 10–600 s, defaults): hum 4.007, rumble 9.923, engines 9.911 (targets 4, 10, 10; the motorbike's engine sits 6 dB above that). Final gains: Rumble 0.0714, Hum 0.176, Engine 0.0883, Tire 1.0 (not tuned), Output trim 1.84.
- Measured on the host: the full mix at defaults, mean of seeds 1 to 10 (10–600 s), −20.028 LUFS at 48 kHz (lowest seed −20.35, highest −19.68) and −19.984 at 44.1 kHz (−20.31, −19.71). Phone-weighted loudness at defaults: City −21.86 as the mean of seeds 1 to 10 (10–600 s), waterfall −21.70, Ocean −20.41, Stream −20.16, Forest −20.79; spread 1.70 LU (limit 2.0, parent P8). Bench medians (five runs, `--min-factor 150` PASS): City 467.0×, waterfall 168.6×, Ocean 310.8×, Stream 287.3×, Forest 518.1×. The busiest corner (Traffic 1, Time of night 0) starts 442 pass-bys in 600 s, drops none, and has at most 10 vehicles at once at 44.1 kHz and 9 at 48 kHz, of 16 slots. Soak, 8 hours at both rates: no fault block, no steady-phase GC, every hour (six 10-minute windows) at −19.88 to −20.10 LUFS.
- Air-brake hiss, dropped: the first build had an optional hiss on half of the buses, about 28 LU under the tires. Round 2 did not hear one, and the acceptance review found it inaudible, so it was raised to 11 LU under the tires in its own half-second windows (gain 0.5 to 3.73, on the pool's bus). On the vivo I2219's speaker the user heard all four hisses of the check file at a level that was "about right", but as "hitting a thin trash can with a wood stick firmly", and dropped it on 2026-12-18. The layer, its voice pool, its constants and its tests were removed. Its four random draws per pass-by stay in the draw order as unused draws, so no pass-by moved: renders without a hiss kept their bytes, and renders that held one equal the old render of every other layer. Evidence: `.flow/evidence/27bb4b4/hiss-tune/`, `.flow/evidence/27bb4b4/ab/hiss/`, `.flow/evidence/27bb4b4/unhiss/`. See `## Air-brake hiss (parked)`.
- Measured on the phone (vivo I2219, wired, no screen lock; the contract first named the I2505, which became unreachable; release `63fedc0`, campaign and sign-off on 2026-12-18): `render_ratio_pct` 10.05 with zero underruns over a 10-minute screen-off run (limit 20.0), so no battery session ran. The release hash read back from the phone matches; the City chip is reached by swiping the picker row; two switches while playing with zero underruns. The notification-stop, stop-loop, settings-restart and sleep-timer runs were not needed (the app changed only by City's name). The user signed the three acceptance lines and the slider ends off on 2026-12-18. See `docs/decisions/city.md`.
