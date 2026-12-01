# Third-Party Notices

The source code of the Health Without Borders Flutter client is licensed under
the MIT License (see [LICENSE](LICENSE)).

## Bundled assets

| File | Content | Owner and license |
|---|---|---|
| `assets/images/app-icon.png` | App icon | Original work of guane emerging technologies, distributed with the source under the MIT License. As a Health Without Borders brand asset, its use is also subject to the trademark policy in [PROJECT_CHARTER.md](PROJECT_CHARTER.md#trademark-identification). |

The client bundles no custom fonts. The Material Icons font comes with the
Flutter SDK (`uses-material-design: true`) under the Apache License 2.0, and
`cupertino_icons` is MIT.

## Software dependencies

Dart and Flutter dependencies are listed in `pubspec.yaml` and pinned in
`pubspec.lock`, each under its own license. All 93 locked packages are under
OSI-approved licenses:

| License | Packages |
|---|---|
| BSD | 73: 65 BSD-3-Clause, including the Flutter SDK packages (`flutter`, `flutter_localizations`, `flutter_test`, `flutter_web_plugins`); 7 BSD-2-Clause (`idb_shim` and the `sqflite` packages); and `vector_math` (BSD-3-Clause and Zlib) |
| MIT | 13: `cbor`, `cupertino_icons`, `flutter_dotenv`, `hex`, `mocktail`, `ndef_record`, `nfc_manager`, `petitparser`, `sqlite3`, `synchronized`, `uuid`, `xml`, `yaml` |
| Apache-2.0 | 4: `clock`, `cryptography`, `fake_async`, `material_color_utilities` |
| MPL-2.0 | 2: `dbus`, `nm` (transitive, Linux only) |
| Several | 1: `sky_engine`, the Flutter engine's Dart libraries, whose license file bundles Apache-2.0, BSD-3-Clause, ISC, MIT, MPL-2.0, Unlicense and Zlib |

79 of them ship in the app; the rest are development tools (`flutter_test`,
`mocktail`, `fake_async`, `flutter_lints` and what they pull in). The SBOM
attached to each release lists the 79 with their versions, hashes and licenses
(see [docs/compliance/sbom.md](docs/compliance/sbom.md)).

The counts were taken from the license file of each package in the pub cache
on 2026-12-01, with `scripts/generate_sbom.py`. `pubspec.lock` is the
authoritative list of versions.
