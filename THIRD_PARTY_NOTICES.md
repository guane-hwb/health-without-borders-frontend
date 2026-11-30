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
| BSD (mostly BSD-3-Clause) | 69, including the Flutter SDK packages (`flutter`, `flutter_localizations`, `flutter_test`, `flutter_web_plugins`, `sky_engine`) |
| MIT | 13: `cbor`, `cupertino_icons`, `flutter_dotenv`, `hex`, `mocktail`, `ndef_record`, `nfc_manager`, `petitparser`, `sqlite3`, `synchronized`, `uuid`, `xml`, `yaml` |
| Apache-2.0 | 4: `clock`, `cryptography`, `fake_async`, `material_color_utilities` |
| MPL-2.0 | 2: `dbus`, `nm` (transitive, Linux only) |

The counts were taken from the license file of each package in the pub cache
on 2026-11-30. `pubspec.lock` is the authoritative list of versions.
