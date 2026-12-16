# Stream sound diagnosis (unit 5, paused)

Written 2026-12-14 at `c15bba4` on `feat/stream`. It records what the listening tests found and what the measurements behind them say, so a reviewer can judge what the soundscapes lack. Stream is unfinished; Waterfall and Ocean are on `main` and accepted.

Every listening judgement was made on the phone speaker of a vivo I2219 (Android 16) at low and normal volume.

## Where to look

| Soundscape | Code | Recipe | Listening history |
|---|---|---|---|
| Waterfall | `packages/fiatsonus_engine/lib/src/soundscapes/waterfall/` | design doc, "Soundscape: waterfall" | design doc, waterfall acceptance |
| Ocean | `packages/fiatsonus_engine/lib/src/soundscapes/ocean/` | design doc, "Soundscape: ocean" | `docs/decisions/ocean.md` (first run failed: thunder, static wind, static foam, pebble crackle; fixed by A/B picks) |
| Stream | `packages/fiatsonus_engine/lib/src/soundscapes/stream/` | design doc, "Soundscape: stream / creek" (the code at `c15bba4` follows it) | this report |

Shared primitives: `packages/fiatsonus_engine/lib/src/primitives/` (`VoicePool` plays noise grains through one fixed biquad, or rising sine grains with no filter; one envelope per grain).

## Stream as built at `c15bba4`

- Bed: stereo pink noise, band-pass 600–2,500 Hz (lower with Size), centre random walk ±20 % at 0.05–0.2 Hz, two gain walks (10 %, 6 %), low-pass 4 kHz; 8 LU under the gurgle.
- Gurgle: sine bubbles, pitch 250–700 Hz × a Size shift (×1.4 → ×0.6) × ±15 % per spot, pitch rising ×1.1–1.3 over the grain, length 10–30 ms (Size 0) to 30–60 ms (Size 1), attack ≤ 1 ms, exponential decay to −80 dB at the end of the length; 20–200 per second (Flow); level uniform 0.5–1.
- Clusters: every 0.5–3 s (scaled by Flow), 3–12 bubbles (Rockiness) within 50–200 ms at one spot.
- Splashes: white noise, band-pass 1–6 kHz, Q 0.7–1.5, 20–80 ms, attack 1.5–2 ms, 0.5–3 per second (Rockiness); 12 LU under the gurgle.
- 6–10 fixed spots across pan −0.9..0.9; busier spots are nearer (2 m) and louder, quieter ones farther (6 m).

## What was heard

- First A/B (sine bubble vs the design doc's noise bubble, narrow band-pass noise with a rising centre): "what I heard is more like a boiling water with wood snapping sound". Both candidates; the sine was closer. The snapping: "occasional sharp cracks, about one to three per second".
- The noise bubble at the doc's Q 8–25 and 10–60 ms came out 36 LU quieter than the sine at equal gain: a narrow band-pass passes only a thin slice of white noise, and the filter does not ring up within so short a grain.

## Metrics

Seed 1, 48 kHz, default sliders, 10–70 s of the full mix unless named.

- `crack/s`: 2 ms frames whose energy above 2 kHz exceeds the median full-band 2 ms energy of the previous 200 ms (50 ms refractory).
- `pop/s`: 5 ms frames 10 dB over the previous 500 ms median.
- `gap`: share of 10 ms frames 10 dB under their 1 s power mean.
- `>2 kHz`, `<500 Hz`: share of energy in that band.
- `sd10`: standard deviation of 10 ms frame levels. `crest99`: 99th-percentile frame level over the mean, in dB.

## Measured at `c15bba4`

| Render | LUFS | >2 kHz | <500 Hz | crack/s | pop/s | gap | crest99 |
|---|---|---|---|---|---|---|---|
| full mix | −19.94 | 2.0 % | 76.5 % | 1.32 | 6.62 | 17.0 % | 12.4 dB |
| without splashes | −20.10 | 0.8 % | 78.1 % | 0.00 | 7.08 | 17.0 % | 12.5 dB |
| without clusters | −20.05 | 2.1 % | 76.4 % | 1.32 | 6.91 | 16.8 % | 12.4 dB |
| gurgle solo | −20.86 | 0.0 % | 81.5 % | 0.00 | 8.81 | 27.8 % | 13.4 dB |
| clusters solo | −35.73 | 0.0 % | 78.3 % | 1.19 | 2.86 | 74.9 % | 54.9 dB |
| splashes solo | −33.35 | 58.8 % | 2.6 % | 3.56 | 4.47 | 81.6 % | 51.0 dB |
| bed solo | −28.79 | 13.3 % | 21.2 % | 0.00 | 0.00 | 0.0 % | 2.8 dB |

Readings:

- **Wood snapping is the splashes.** The cracks vanish without them, their rate (1.32/s) matches what was heard, and they put 59 % of their energy above 2 kHz into a mix that has 0.8 % there. While one lasts, a splash is about as loud as the whole gurgle.
- **Boiling is bubbles on near-silence.** 17 % of 10 ms frames are gaps, and 76.5 % of the energy sits under 500 Hz (closer to a pot than a brook).
- **Each bubble dies too fast.** Decaying to −80 dB within 10–60 ms gives a time constant of 1.8–4.4 ms at Size 0.4. A 500 Hz bubble then rings like a resonance with Q ≈ π·f·τ ≈ 5; a real bubble of that pitch has Q ≈ 40. A low-Q decaying sine at 250–700 Hz is a knock, the design doc's own warning that a resonant impact sounds like a tap.

## Levers, one at a time

| Change | Effect |
|---|---|
| Bed +3 dB / +6 dB | gap 17 % → 3.1 % / 0.0 % |
| Bubble length ×2 | pop/s 6.62 → 2.30, crest 12.4 → 10.1 dB |
| Splashes in the doc's lower range, −6 dB | crack/s 1.32 → 0.59 |
| Splashes as a low slap (400–1200 Hz, 6–10 ms attack), −4 dB | crack/s → 0.30 (0.22 with the bed +3 dB) |
| Bubble centre 350–775 Hz | <500 Hz share 76.5 % → 65.1 % |
| Log-uniform bubble levels (14–20 dB spread) | pop/s 4.96–7.18: no help |
| Slow surge of the gurgle rate and bed level | pop/s up and gap up (mA below), as expected for a quieter phase |

## Candidate mixes rendered for the second A/B (full mix, gains as built, not yet balanced)

| State | Change from `c15bba4` | LUFS | <500 Hz | crack/s | pop/s | gap | crest99 |
|---|---|---|---|---|---|---|---|
| anchor | none | −19.94 | 76.5 % | 1.32 | 6.62 | 17.0 % | 12.4 dB |
| gA | bubble ring ×2 (20–60 → 60–120 ms) | −17.70 | 79.4 % | 1.12 | 2.30 | 13.4 % | 10.1 dB |
| gB | bubble ring ×3 (30–90 → 90–120 ms) | −16.78 | 80.2 % | 1.00 | 1.41 | 10.7 % | 9.4 dB |
| gC | ring ×2, centre 350–775 Hz, rise ×1.1–1.2 | −17.65 | 67.9 % | 1.12 | 2.47 | 13.2 % | 10.0 dB |
| sA | splashes 1–2.5 kHz, Q 1–1.5, 50–80 ms, attack 2 ms | −19.95 | 76.6 % | 1.20 | 6.50 | 16.9 % | 12.3 dB |
| sB | splashes as a slap: 400–1200 Hz, Q 0.7–1, 60–150 ms, attack 6–10 ms | −19.94 | 76.7 % | 0.84 | 6.30 | 16.9 % | 12.2 dB |
| mA | global surge, depth 0.3 | −20.61 | 76.6 % | 1.32 | 9.63 | 23.7 % | 13.9 dB |
| mB | per-spot surge, depth 0.4 | −19.96 | 76.8 % | 1.30 | 6.55 | 16.9 % | 12.4 dB |
| X | gA + bed 5 LU under + sB + mA | −18.32 | 79.6 % | 0.33 | 3.55 | 18.2 % | 10.8 dB |

The bed candidates (5, 3 and 4 LU under the gurgle, the last with a faster, deeper walk) differ only in balance, which these unbalanced numbers do not show. In the listening files each layer was scaled to its balance target and the sum normalised to −20 LUFS. No voice was stolen in any state over 600 s with every slider at 1 (at most 48 of 64 active).

Spot steadiness (worst per-spot level spread over five 30 s windows; the spot check allows 2 LU): no movement 0.79 LU, per-spot surge 0.4 1.51 LU, global 0.3 + per-spot 0.3 1.37 LU, per-spot 0.8 2.22 LU.

These 14 files are on the phone; no answers were recorded before the pause.

## Open questions

- Even with a longer ring, a sine bubble at 250–775 Hz stays mostly below 500 Hz on a phone speaker; the round-1 numbers do not say whether it will read as running water or as a slower boil.
- No layer models the continuous turbulent "rush" of a stream beyond the pink-noise bed; the bed is the only broadband body, and the contract keeps it at least 3 LU under the gurgle.
- The noise bubble was dropped after one A/B at its doc settings; a longer-ringing noise bubble was not tried.

Stream was rebuilt from this report; what was built, picked and measured is recorded in `docs/decisions/stream.md`.
