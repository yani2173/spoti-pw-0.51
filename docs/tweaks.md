# Working on this fork

This checkout targets the actual official **1.3.0** release (Chroma) and Spotify **9.2.8**.
The older public 0.22.0 source, Theos project, source-built extensions and their harnesses have
been removed. Git history and original upstream tags preserve their provenance.

## Layout

- `performance/`: editable Objective-C add-on, including Light mode and settings integration.
  `SGLyricWords.c` (keywords/timing), `SGLyricGlyphs.c` (particle outlines), `SGLyricEffects.m` (verified hooks) and
  `SGLyricEffectPaint.m` (UIKit drawing, iOS build only) implement sung-word effects.
- `scripts/official-release.sh`: packages the pinned kit and optional add-on into a supplied IPA.
- `scripts/fetch-official-kit.sh`: downloads the pinned kit once and checks it (`make kit`).
- `scripts/build-performance.sh`: builds the add-on with Xcode.
- `scripts/prepare-official-kit.py`, `verify-official-build.py`, `sg_macho.py`: input,
  integrity and load-command validation.
- `scripts/insert-dylib.py`, `merge-appintents.py`: widget and App Intents packaging helpers.
- `tests/`: packaging tests and the actual add-on exercised with UIKit stand-ins.
- `vendor/releases/1.3.0/`: checksum and provenance of the official kit, and the downloaded kit itself.
- `vendor/releases/1.2.0/`, `0.51.0/`, `0.50.0/`: earlier checksums and compiled assets retained only for provenance.

## Development and validation

Read [the add-on documentation](../performance/README.md) for verified 1.3.0 ABI details.
Changes to old code in upstream historical tags do not change this app. The upstream core source
for 1.3.0 is not available in this checkout. Runtime fixes must be scoped to the current binary,
use verified signatures and preserve the original core's packaged code/data sections.

Use `make release IPA="/path/to/Spotify.ipa"` for the optimized build, or
`make release-official IPA="/path/to/Spotify.ipa"` for comparison. Outputs go to `out/`.
The only local runtime compilation is the independent add-on; Theos is not needed.

Run `make test` locally. The Check 1.3.0 performance add-on workflow also compiles the iOS dylib,
runs Objective-C lifecycle tests, and checks all official/optimized and widget-presence packaging combinations using real tools and synthetic IPA fixtures.
Actual UI behavior, Sing processing and background playback require device testing.
