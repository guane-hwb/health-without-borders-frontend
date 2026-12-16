# DPG Compliance Checklist — Health Without Borders (Flutter client)

This is a **self-assessment** of the Flutter client against the
[Digital Public Goods Standard](https://github.com/DPGAlliance/DPG-Standard/blob/main/standard.md).
It is not a DPGA decision and not a legal opinion. Items marked *legal review* must be confirmed by
the project's lawyer or the privacy & security mentor.

- **Assessed:** 2026-12-15, client `develop` at `bb23e7c`. First version 2026-11-30.
- **Standard version:** 1.1.7 (2025-06-26), the latest entry in the
  [DPG Standard changelog](https://github.com/DPGAlliance/DPG-Standard/blob/main/CHANGELOG.md).
- **Scope:** HWB is one solution in two repositories, and an application to the DPGA should cover
  both. Several indicators are decided in the backend (platform independence, data extraction,
  privacy policy, standards). The backend checklist is the main assessment:
  [health-without-borders › DPG checklist](https://github.com/guane-hwb/health-without-borders/blob/develop/docs/compliance/dpg-checklist.md).
  This file scores what the client itself does.
- **Status legend:** ✅ Met · 🟡 Partial · 🔴 Not met · ⚪ Evidence missing · — Not applicable

| #  | Indicator | Status | Evidence in this repository | Gap |
|----|-----------|--------|-----------------------------|-----|
| 1  | Relevance to the SDGs | ✅ Met | <ul><li>Field tool for brigades: registers migrant children and adolescents, records visits and vaccines offline, and writes the patient device and guardian device</li><li>[SDG targets](https://guane-hwb.github.io/health-without-borders/compliance/sdg-targets/) 3.8, 10.7 and 2.2, for the whole solution</li></ul> | — |
| 2  | Use of approved open licenses | ✅ Met | <ul><li>Source code: MIT ([LICENSE](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/LICENSE))</li><li>All packages in `pubspec.lock` under OSI-approved licenses ([THIRD_PARTY_NOTICES.md](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/THIRD_PARTY_NOTICES.md), [license-inventory.md](license-inventory.md))</li><li>The app icon is an original work of GUANE ENTERPRISES S.A.S.</li></ul> | — |
| 3  | Clear ownership | ✅ Met | <ul><li>Copyright: **GUANE ENTERPRISES S.A.S.** ([LICENSE](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/LICENSE)), stated in the README</li><li>Trademarks: [PROJECT_CHARTER.md](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/PROJECT_CHARTER.md)</li><li>Contributions licensed under the MIT License, inbound = outbound</li><li>Roles and decision-making: [GOVERNANCE.md](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/GOVERNANCE.md)</li></ul> | — |
| 4  | Platform independence | ✅ Met | <ul><li>One Flutter codebase with open dependencies only</li><li>SQLite on mobile and desktop, IndexedDB on the web; the web build has an NFC stub instead of failing</li><li>Speech-to-text runs on the device's own engine (`onDevice: true`)</li><li>The backend has no mandatory closed component: open FHIR store alternative, and the LLM is optional ([backend checklist](https://github.com/guane-hwb/health-without-borders/blob/develop/docs/compliance/dpg-checklist.md))</li><li>[SBOM](sbom.md) attached to each release since v1.4.0; CI fails on a dependency without a recognizable license</li><li>Releases: signed Android APK/AAB and the web build; the unsigned iOS IPA is a CI artifact for testing</li></ul> | The backend ships no LLM backend for an open model, so automatic ICD coding uses Gemini. **Plan:** tracked in the backend checklist. |
| 5  | Documentation | ✅ Met | <ul><li>[Documentation site](https://guane-hwb.github.io/health-without-borders-frontend/): setup, architecture, ADR 001–006, offline sync, NFC encryption, user guide</li><li>Releases v1.1.0–v1.4.0 with APK, AAB, web build and checksums</li></ul> | The releases have no release notes. **Plan:** write release notes from the next release. |
| 6  | Mechanism for extracting non-PII data | — | <ul><li>The statistics API lives in the backend ([Extracting non-PII data](https://guane-hwb.github.io/health-without-borders/compliance/non-pii-data-extraction/))</li><li>The app shows the statistics, shows suppressed counts as «menos de 5», and on the web downloads them as CSV (v1.4.0)</li></ul> | — |
| 7  | Adherence to privacy & applicable laws | 🟡 Partial | <ul><li>Guardian consent required to register a patient, with a signature and the policy version (`step2_guardian.dart`, `GuardianConsent`)</li><li>Android backup and device transfer exclude app data (`data_extraction_rules.xml`); on iOS and macOS the database is excluded from backups and its key is device-only</li><li>[Technical privacy facts](https://guane-hwb.github.io/health-without-borders/compliance/privacy-facts/) for the whole solution</li><li>Team privacy documents, corrected on 2026-12-15, listed in the [backend checklist](https://github.com/guane-hwb/health-without-borders/blob/develop/docs/compliance/dpg-checklist.md)</li></ul> | The app shows its own v1.1 privacy notice, which names no controller and promises things the code does not do, and two screens say «Cumple Ley 1581/2012». **Plan, after the legal review:**<ul><li>Show the published policy in the app, with a downloadable PDF and its version, instead of the v1.1 notice</li><li>Show the terms of use at sign-in and record their acceptance</li><li>Remove the «Cumple Ley 1581/2012» text unless the lawyer backs it</li></ul> |
| 8  | Adherence to standards & best practices | 🟡 Partial | <ul><li>`patient_record.dart` mirrors the backend's FHIR R4 / RDA schemas</li><li>CI on every PR: `flutter analyze` with fatal infos and warnings, tests with coverage, assertion check, Android and web builds, web smoke test ([ci.yml](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/.github/workflows/ci.yml))</li><li>Branch protection versioned in `.github/rulesets/protect-develop-main.json`</li></ul> | GitHub does not enforce approving reviews or code-owner review, and there is no accessibility (WCAG) evidence. **Plan:**<ul><li>Turn on one required approval and code-owner review in the GitHub ruleset</li><li>Run an accessibility review of the main screens and document it</li></ul> |
| 9a | Data privacy & security | ✅ Met | <ul><li>Clinical records encrypted at rest with AES-256-GCM, key in the OS keychain/keystore (`LocalDatabase`); a few metadata columns stay unencrypted</li><li>Patient device and guardian device payloads encrypted with AES-256-GCM under a versioned key ring (`NfcKeyring`, `NfcPayloadCodec`); the web build receives no NFC keys</li><li>Tokens in OS secure storage (in memory on the web); role-gated UI</li><li>Emergency access logged locally and synced for audit</li><li>GitHub private vulnerability reporting (2026-12-11)</li></ul> | A restored iPad backup has not been tested on a physical device. **Plan:** run that test before real patients. |
| 9b | Inappropriate & illegal content | 🟡 Partial | <ul><li>No public posting; free text is entered by clinicians (notes, optionally dictated); consent signatures are images</li><li>[Content and harassment policy](https://guane-hwb.github.io/health-without-borders/compliance/content-and-harassment-policy/), shared with the backend (2026-12-11)</li></ul> | Redacting a record is manual, in the backend, and two points are open with the lawyer. **Plan:** tracked in the backend checklist. |
| 9c | Protection from harassment | ✅ Met | <ul><li>[Code of Conduct](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/CODE_OF_CONDUCT.md), enforcement contact support@guane.com.co</li><li>Users are health workers; minors are data subjects, not users; the app has no messaging</li><li>Under the [policy](https://guane-hwb.github.io/health-without-borders/compliance/content-and-harassment-policy/#harassment), the HWB technical lead moderates Discussions, and patients and guardians complain in person to the organization that treated them</li></ul> | — |

## Action plan for open gaps
- [x] Add a short "no user-generated content" note covering the clinical free-text/voice-dictation fields: the shared [Content and Harassment Policy](https://guane-hwb.github.io/health-without-borders/compliance/content-and-harassment-policy/). *(indicator 9b)*
- [x] Cross-link this checklist and the backend's checklist for indicator 6, so a reader of either one knows the extraction mechanism itself is documented on the backend side.
- [ ] Have the privacy & security mentor review indicator 7 and 9a specifically against `data_extraction_rules.xml`, `NfcPayloadCodec`, and `LocalDatabase`'s key-handling.
- [x] Version the `protect-develop-main` ruleset in `.github/rulesets/protect-develop-main.json` gating `develop` and `main` with required status checks and reviews. *(indicator 8)*
- [x] Enforce on-device-only speech recognition in `VoiceTextArea`: iOS enforces `requiresOnDeviceRecognition = true` (`onDevice: true`), Android verifies `SpeechRecognizer.isOnDeviceRecognitionAvailable` (API 31+) via a native `MethodChannel` and disables dictation when unavailable, and Web hides the microphone button because `webkitSpeechRecognition` cannot guarantee local processing. *(indicators 7 and 9a)*
- [ ] Verify on a physical iPad that an encrypted backup restored onto another device cannot read pending records, and that upgrading from a build that predates the keychain/backup fix preserves existing local data (see the iOS/macOS group in `test/unit/local_database_test.dart` for the automated part).
## What changed since the 2026-12-14 version

- **3:** the backend now states the same contribution licensing as the app (inbound = outbound),
  and the funder contract is no longer listed as a gap.
- **4:** 🟡 → ✅. The backend meets indicator 4 too: the FHIR store has an open alternative and the
  LLM is optional. The unsigned iOS IPA and the desktop platforms are distribution notes, not
  closed dependencies.
- **Table:** the evidence is a list per indicator; each gap is one short sentence followed by the
  plan.
- **4, 5:** v1.4.0 was released on 2026-12-14 with an SBOM. Its release no longer includes the
  unsigned iOS IPA, which is now a CI artifact for testing only.
- **6:** «menos de 5» and the CSV download are in v1.4.0.
- **7:** the team's privacy documents were corrected on 2026-12-15 to match the software. The
  policy PDF and accepting the terms of use at sign-in are now decided software changes, waiting
  for the legal review of the texts.

## What changed since the 2026-12-11 version

- **2, 3:** the owner's legal name is GUANE ENTERPRISES S.A.S. (confirmed by the team on
  2026-12-14). The LICENSE, README, charter, third-party notices, SBOM and this checklist use it.
  [GOVERNANCE.md](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/GOVERNANCE.md)
  describes roles and decision-making.
- **7:** links the team's privacy documents and adds two gaps from them: the PDF of the policy in
  the app, and accepting the terms of use at login.

## What changed since the 2026-11-30 version

- **1:** the SDG targets are chosen: 3.8, 10.7 and 2.2.
- **6:** links the backend's page on extracting non-PII data.
  The statistics screen shows suppressed counts as «menos de 5» and, on the web, downloads the
  CSV (2026-12-11).
- **7:** links the [Technical Privacy Facts](https://guane-hwb.github.io/health-without-borders/compliance/privacy-facts/) and adds the "Cumple Ley
  1581/2012" text on the login and lost-device search screens to the gaps.
- **9a:** private vulnerability reporting is on.
- **9b:** ⚪ → 🟡, with the shared content and harassment policy.
- **9c:** 🟡 → ✅, with the same policy.

## What changed since the 2026-11-10 version

- **4:** the previous version said the client ships to iOS, Android, macOS, Linux, Windows and the
  web, and marked the indicator as met. Only Android, the web and an unsigned iOS build are
  released, and the backend it depends on meets indicator 4 only in part. Since 2026-12-01 the
  releases carry an [SBOM](sbom.md).
- **7:** the previous version said PHI never leaves the device outside the app's own sync path.
  That path takes it to Google Cloud in the United States and to the LLM. The consent notice also
  has the gaps listed above.
- **9a:** wording now says *patient device* and *guardian device*.
- **2:** the bundled icon and the dependency licenses are now documented in THIRD_PARTY_NOTICES.

## Action plan

- [ ] Once the legal review approves the corrected texts: show the policy in the app, with the
      downloadable PDF and its version, instead of the v1.1 notice (the corrected policy no longer
      promises an emailed copy), and show the terms of use at sign-in and record their acceptance. *(7)*
- [ ] Physical iPad backup-restore test. *(9a)*
- [x] [Content and harassment policy](https://guane-hwb.github.io/health-without-borders/compliance/content-and-harassment-policy/), shared with the backend (2026-12-11). *(9b, 9c)*
- [x] Enable GitHub private vulnerability reporting (2026-12-11). *(9a)*
- [x] Attach an [SBOM](sbom.md) to each release and check dependency licenses in CI. *(2, 4)*
- [x] Decide whether to build an ICD picker: not for now; without a model the backend codes new
      diagnoses as R69 (2026-12-15). *(4)*
