# Software Bill of Materials (SBOM)

An SBOM lists every third-party component that ships with the software. The client's SBOM is a
CycloneDX 1.6 JSON file, `hwb-sbom-<version>.cdx.json`, attached to each
[GitHub Release](https://github.com/guane-hwb/health-without-borders-frontend/releases) next to the
APK, the AAB, the web build and the IPA, and listed in its `SHA256SUMS.txt`. Releases published
before 2026-12-01 (up to v1.3.0) have none: the first one is in the next release.

The backend publishes its own SBOM with its documentation:
[backend.cdx.json](https://guane-hwb.github.io/health-without-borders/sbom/backend.cdx.json).
Together they support DPG indicator 4 (platform independence) and the license review of
indicator 2.

## What it contains

- **Scope:** the Dart and Flutter packages the app needs at run time, the ones reachable from the
  `dependencies` of `pubspec.yaml`: 79 of the 93 packages in `pubspec.lock` on 2026-12-01. The
  `dev_dependencies` (`flutter_test`, `mocktail`, `fake_async`, `flutter_lints`) and what only they
  pull in are left out. The list covers every platform: the plugin packages for Android, iOS, the
  web, Linux, macOS and Windows are all included.
- **For each package:** name, exact version, package URL (for example `pkg:pub/cbor@6.5.1`), the
  SHA-256 of the archive pinned in `pubspec.lock`, and a link to the version on pub.dev.
- **Licenses:** the ones whose text is in the package's own `LICENSE` file, for that exact version.
  The Flutter SDK packages that have no file of their own get the SDK's (BSD-3-Clause). A file that
  bundles several licenses gives an `AND` expression: `sky_engine`, the Flutter engine's Dart
  libraries, lists seven.
- **The dependency graph:** which package requires which.

The Flutter SDK packages (`flutter`, `flutter_localizations`, `flutter_web_plugins`, `sky_engine`)
are not published on pub.dev: their version is the Flutter SDK's, and they have no package URL or
hash.

## What it does not contain

- **Native code outside pub packages:** the Android and iOS platform libraries, the Gradle and
  CocoaPods dependencies of the plugins, and the Flutter engine binary itself.
- **Bundled assets:** the app icon and the Material Icons font, described in
  [THIRD_PARTY_NOTICES.md](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/THIRD_PARTY_NOTICES.md).

## How it is generated

[`scripts/generate_sbom.py`](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/scripts/generate_sbom.py)
uses only the Python standard library. It reads:

- the dependency graph from `flutter pub deps --json`;
- the hashes from `pubspec.lock`;
- the license files from the local pub cache and the Flutter SDK, through
  `.dart_tool/package_config.json`.

The output has no timestamp, so the same lockfile and Flutter version give the same file.

- **CI** runs it on every pull request with `--strict`: if a new dependency has no license the
  script recognizes, the job fails and the license has to be reviewed by hand.
- **The release pipeline** runs it in the Android and web job and attaches the file to the release.

To generate it locally, after `flutter pub get`:

```bash
python3 scripts/generate_sbom.py --strict --output sbom.cdx.json
```

The licenses are found by matching the standard text of MIT, BSD-2-Clause, BSD-3-Clause,
Apache-2.0, MPL-2.0, ISC, Zlib and the Unlicense. It is a check, not a legal review: a license
written another way is reported as not recognized.
