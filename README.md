# fiatsonus

Ambient sound for Android with no audio files. Your phone makes every wave,
cricket and passing car with code while you listen, so you can reshape each
soundscape as it plays, and the app works fully offline.

![The Waterfall and Forest soundscapes playing, and the sliders for Ocean](docs/images/screenshots.png)

## Features

- **Five soundscapes:** Waterfall, Ocean, Stream, Forest and City.
- **Sliders** that shape each one while it plays, and a reset to the defaults.
- **Sleep timer** from 15 minutes to 3 hours, with a one-minute fade at the
  end.
- **Background playback** with the screen off, and a Stop button in the
  notification.
- **Private:** no account, ads or analytics, and no internet permission. See
  the [privacy policy](PRIVACY.md).

## How it works

The engine is pure Dart with no Flutter dependency. It builds every sound from
noise, filters and oscillators, in its own isolate, and the app plays the
result through [flutter_soloud](https://pub.dev/packages/flutter_soloud). The
same seed and settings always give the same output, so the sound can be tested
on a desktop.

- [Engine design](docs/procedural-ambient-sound-engine-design.md): recipes,
  interfaces and sound rules.
- [Decision records](docs/decisions/fiatsonus.md): what was built, measured
  and decided, unit by unit.

## Layout

- `packages/fiatsonus_engine`: the engine and its render and measuring tools.
- `apps/fiatsonus`: the Android app and its phone scripts.
- `docs`: the design, the decision records and the development guide.

## Build and run

You need Flutter (releases use 3.50.1), the Android SDK with an NDK, and an
Android phone or emulator.

```sh
flutter pub get
cd apps/fiatsonus
flutter run --release
```

[docs/development.md](docs/development.md) covers the checks, the phone
scripts and the engine tools.

## Release

Pushing a `v*` tag builds a signed Android App Bundle in GitHub Actions
(`.github/workflows/release.yml`). To release:

1. Set `version: <name>+<code>` in `apps/fiatsonus/pubspec.yaml` and merge it.
   Google Play rejects a code it has seen, so the number after `+` must go up
   with every upload.
2. Tag that commit with the same version and push the tag:

   ```sh
   git tag -m "Release 1.0.0+1" v1.0.0+1 && git push origin v1.0.0+1
   ```

   A pushed `v*` tag cannot be moved or deleted. If a run fails because of a
   secret or the network, correct that and re-run it. If the fix changes the
   repository, raise the code and push a new tag.
3. Download the `fiatsonus-<tag>-aab` artifact from the workflow run and upload
   the `.aab` to Google Play by hand.

The workflow signs with the upload key from four repository secrets:
`KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS` and `KEY_PASSWORD`. A local
release build is debug-signed unless `KEYSTORE_PATH` is set; then it needs the
last three as environment variables too, and a missing or wrong key fails the
build.

The Play listing links to the privacy policy, [PRIVACY.md](PRIVACY.md).

## License

MIT. See [LICENSE](LICENSE). The licences of the libraries and fonts are in the
app, under About, Credits and licences.
