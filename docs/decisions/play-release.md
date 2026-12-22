# play-release: decisions

## Summary

Pushing a tag `v<name>+<code>` builds an Android App Bundle signed with the upload key and keeps it as a workflow artifact (`.github/workflows/release.yml`). The user uploads it to Google Play by hand. The first release is `v1.0.0+1`. The steps are in the README, section Release.

## Decisions and why

- **R1 — Upload by hand.** The same way as `gbikudus-app` and Kuwot. An automatic upload would need a Google Play service account in the repository's secrets.
- **R2 — Signing depends on `KEYSTORE_PATH`.** Without it a release build is debug-signed, so the device scripts install over adb without the upload key. With it, a missing or wrong key fails the build and never falls back: a debug-signed bundle must not look like a release.
- **R3 — The upload key is an existing key of the user, not a new one for this app.** The repository secrets hold a copy; the key itself is never in the repository.
- **R4 — Flutter 3.50.1 and JDK 21 are pinned.** The phone measurements hold for a known Flutter version, and the runner's default JDK changes with its image. Raise the pin on purpose, with a phone check.
- **R5 — The tag decides the version.** The workflow does not compare it with `pubspec.yaml`.

## Traps

- **A `v*` tag cannot be moved or deleted** (repository ruleset, no bypass). A fix in the repository needs a new code, for example `v1.0.0+2`; a wrong secret only needs a re-run.
- **The runner compiles `flutter_soloud` with its own NDK** (27.3 when checked, from `ANDROID_NDK_HOME`), not the one local builds use. Listen to the build from Google Play on a phone before promoting it.
- **A build from Google Play does not install over an adb build:** the signatures differ. Uninstall first, which clears the settings.

## Open

- The trademark search in [fiatsonus.md](fiatsonus.md), before public use of the name.
