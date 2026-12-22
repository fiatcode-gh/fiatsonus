# about-page: decisions

## Summary

The app has an About page, opened from an info icon at the right of the main screen's header. It shows the lockup, one paragraph, the installed version, a "Buy me a coffee" button, links to the source code and the privacy policy, and Flutter's licence page. It was added before the first Google Play release. Playback, sound, settings and permissions did not change; the release build still has no `INTERNET` permission.

The work is on `chore/play-release` from `ca025ee`. New dependencies: `url_launcher` and `package_info_plus`.

## Decisions and why

- **A1 — Tips go through the browser and give nothing back.** The button opens `buymeacoffee.com/fiatcode`. No Google Play billing, badge, feature or thank-you state: Google Play's payments policy depends on the tip unlocking nothing, and the message says so. The app never asks for a tip outside this page.
- **A2 — Web pages open in the external browser.** An in-app web view would need the `INTERNET` permission. The app launches the address without asking first (`canLaunchUrl` would need a `<queries>` entry); when that fails, a message names the address, so the user can type it.
- **A3 — The coffee button looks like Play.** A dark stadium with an amber ring and amber text. It is the page's main action, so amber fits V2 of [visual-polish.md](visual-polish.md), and a solid amber button had been too loud there (V4).
- **A4 — About is a full page, not a sheet.** It covers the main screen, so the wave and the level stop as V10 asks, while playback goes on. The hidden debug page stays behind the long press on the title.
- **A5 — The licence page adds only what Flutter does not collect.** Flutter lists its packages' `LICENSE` files. `registerBundledLicenses` adds the fonts, the notices that native code compiled into `flutter_soloud`'s Android library requires in binary form, and SoLoud, whose licence appreciates a credit but does not require one.

## Native code in `flutter_soloud` 5.3.1

Read from the sources that `hook/build.dart` compiles for Android with `no_xiph_libs: true`, and the headers they include.

| Code | Licence | Listed | Why |
|---|---|---|---|
| Signalsmith Stretch, Signalsmith Linear | MIT, two copyright lines | yes | The notice must be in all copies. |
| PFFFT (with FFTPACK) | BSD-like | yes | Binary redistributions must reproduce the notice. |
| SoLoud, with its sfxr and VIC modules | zlib/libpng | yes | Courtesy; not required. |
| miniaudio, dr_flac, dr_mp3, dr_wav | public domain or MIT-0 | no | No notice required. |
| minimp4, and minimp3 inside dr_mp3 | CC0 | no | No notice required. |
| Speech synthesiser (rsynth), AY emulator, Freeverb | public domain | no | No notice required. |
| TED/SID emulator (tedplay) | Unlicense | no | No notice required. |
| WELL512 generator and zx7 decompressor in SoLoud | public domain | no | No notice required. |
| libc++, linked statically from the NDK | Apache 2.0 with the LLVM exception | no | The exception waives the notice for embedded object code. |
| vizsn, and fftreal in SoLoud's FFT | WTFPL | no | No notice required. |
| Ooura's FFT in SoLoud's FFT | own permissive terms | no | Asks for a reference only when the code is modified. |
| smbPitchShift in SoLoud's FFT filter | Wide Open License | no | The notice is required in source copies only. |

Not compiled for Android here: the Xiph libraries, the VST3 host, OpenMPT and the other audio backends. `stb_vorbis` is not in the package.

## Checked on the phone

On the vivo I2219 (Android 16) with the release APK of `c6c9c73`, 2026-12-22: the page shows version 1.0.0 (1), playback continues while the coffee page opens in Chrome, the links open their addresses, the licence page lists SoLoud, Signalsmith and PFFFT, and the long press still opens the debug page. The privacy link answered 404 because `PRIVACY.md` was not on `main` yet. TalkBack was not tried.

## Traps

- **The texts in `assets/licenses/` are copies.** When `flutter_soloud` is upgraded, compare them with the new sources and check the table again. `PFFFT.txt` is the first comment of `pffft.h` without its comment marks.
- **The privacy link opens `PRIVACY.md` on `main`.** Moving or renaming the file breaks it in every installed version.
- **`rootBundle` caches texts across widget tests.** A text cached by an earlier test never completes in a later one, and the licence page loads forever; the tests call `rootBundle.clear()` first.
