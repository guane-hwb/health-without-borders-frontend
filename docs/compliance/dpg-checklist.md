# DPG Compliance Checklist — Health Without Borders (Flutter client)

This is a **self-assessment** of the Flutter client against the
[Digital Public Goods Standard](https://github.com/DPGAlliance/DPG-Standard/blob/main/standard.md).
It is not a DPGA decision and not a legal opinion. Items marked *legal review* must be confirmed by
the project's lawyer or the privacy & security mentor.

- **Assessed:** 2026-12-21, client `develop` at `5e325ee` and the change that keeps dictation on the device. First version 2026-11-30.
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
| 4  | Platform independence | ✅ Met | <ul><li>One Flutter codebase with open dependencies only</li><li>SQLite on mobile and desktop, IndexedDB on the web; the web build has an NFC stub instead of failing</li><li>Dictation only where speech is recognized on the device itself (`onDevice: true`): iOS, and Android with an on-device recognizer. The web and other Android phones get no microphone</li><li>The backend has no mandatory closed component: open FHIR store alternative, and the LLM is optional ([backend checklist](https://github.com/guane-hwb/health-without-borders/blob/develop/docs/compliance/dpg-checklist.md))</li><li>[SBOM](sbom.md) attached to each release since v1.4.0; CI fails on a dependency without a recognizable license</li><li>Releases: signed Android APK/AAB and the web build; the unsigned iOS IPA is a CI artifact for testing</li></ul> | The backend ships no LLM backend for an open model, so automatic ICD coding uses Gemini. **Plan:** tracked in the backend checklist. |
| 5  | Documentation | ✅ Met | <ul><li>[Documentation site](https://guane-hwb.github.io/health-without-borders-frontend/): setup, architecture, ADR 001–006, offline sync, NFC encryption, user guide</li><li>Releases v1.1.0–v1.5.0 with APK, AAB, web build and checksums</li><li>[v1.5.0](https://github.com/guane-hwb/health-without-borders-frontend/releases/tag/v1.5.0) has release notes in Spanish and English</li></ul> | — |
| 6  | Mechanism for extracting non-PII data | — | <ul><li>The statistics API lives in the backend ([Extracting non-PII data](https://guane-hwb.github.io/health-without-borders/compliance/non-pii-data-extraction/))</li><li>The app shows the statistics, shows suppressed counts as «menos de 5», and on the web downloads them as CSV (v1.4.0)</li></ul> | — |
| 7  | Adherence to privacy & applicable laws | ✅ Met | <ul><li>The published [Privacy Policy](https://guane-hwb.github.io/health-without-borders/legal/privacy-policy/) v1.0 is shown in full in the consent step, in Spanish and English, also offline (`features/legal/privacy_policy.dart`)</li><li>Guardian consent required to register a patient, with a signature and the policy version `privacy-policy-v1.0` (`step2_guardian.dart`, `GuardianConsent`); consents given before carry `v1.1`, the earlier in-app notice</li><li>Replacing the primary guardian also requires the new guardian's own consent and signature (`edit_guardian_sheet.dart`, v1.5.0)</li><li>Android backup and device transfer exclude app data (`data_extraction_rules.xml`); on iOS and macOS the database is excluded from backups and its key is device-only</li><li>[Technical privacy facts](https://guane-hwb.github.io/health-without-borders/compliance/privacy-facts/) for the whole solution</li></ul> | The terms of use are not shown at sign-in yet. **Plan:** show them and record their acceptance once they are published. |
| 8  | Adherence to standards & best practices | ✅ Met | <ul><li>`patient_record.dart` mirrors the backend's FHIR R4 / RDA schemas</li><li>CI on every PR: `flutter analyze` with fatal infos and warnings, tests with coverage, assertion check, Android and web builds, web smoke test ([ci.yml](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/.github/workflows/ci.yml))</li><li>`develop` and `main` change only through pull requests with CI passing (Lint & Test and the HTTP negative test); force pushes and deletion are blocked</li></ul> | Not required by the standard. GitHub does not enforce approving reviews yet, and there is no accessibility (WCAG) evidence. **Plan:**<ul><li>Turn on one required approval and code-owner review: the target ruleset is versioned in `.github/rulesets/protect-develop-main.json`</li><li>Run an accessibility review of the main screens and document it</li></ul> |
| 9a | Data privacy & security | ✅ Met | <ul><li>Clinical records encrypted at rest with AES-256-GCM, key in the OS keychain/keystore (`LocalDatabase`); a few metadata columns stay unencrypted</li><li>Patient device and guardian device payloads encrypted with AES-256-GCM under a versioned key ring (`NfcKeyring`, `NfcPayloadCodec`); the web build receives no NFC keys</li><li>Tokens in OS secure storage (in memory on the web); role-gated UI</li><li>Emergency access logged locally and synced for audit</li><li>GitHub private vulnerability reporting (2026-12-11)</li></ul> | A restored iPad backup has not been tested on a physical device. **Plan:** run that test before real patients. |
| 9b | Inappropriate & illegal content | ✅ Met | <ul><li>No public posting; free text is entered by clinicians (notes, optionally dictated); consent signatures are images</li><li>[Content and harassment policy](https://guane-hwb.github.io/health-without-borders/compliance/content-and-harassment-policy/), shared with the backend (2026-12-11)</li><li>Redaction and deletion are manual by design, in the backend ([Deleting a Patient](https://guane-hwb.github.io/health-without-borders/compliance/patient-deletion/))</li></ul> | — |
| 9c | Protection from harassment | ✅ Met | <ul><li>[Code of Conduct](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/CODE_OF_CONDUCT.md), enforcement contact support@guane.com.co</li><li>Users are health workers; minors are data subjects, not users; the app has no messaging</li><li>Under the [policy](https://guane-hwb.github.io/health-without-borders/compliance/content-and-harassment-policy/#harassment), the HWB technical lead moderates Discussions, and patients and guardians complain in person to the organization that treated them</li></ul> | — |

## Action plan for open gaps
- [x] Add a short "no user-generated content" note covering the clinical free-text/voice-dictation fields: the shared [Content and Harassment Policy](https://guane-hwb.github.io/health-without-borders/compliance/content-and-harassment-policy/). *(indicator 9b)*
- [x] Cross-link this checklist and the backend's checklist for indicator 6, so a reader of either one knows the extraction mechanism itself is documented on the backend side.
- [ ] Have the privacy & security mentor review indicator 7 and 9a specifically against `data_extraction_rules.xml`, `NfcPayloadCodec`, and `LocalDatabase`'s key-handling.
- [x] Version the `protect-develop-main` ruleset in `.github/rulesets/protect-develop-main.json` gating `develop` and `main` with required status checks. *(indicator 8)*
- [x] Enforce on-device-only speech recognition in `VoiceTextArea`: iOS enforces `requiresOnDeviceRecognition = true` (`onDevice: true`), Android verifies `SpeechRecognizer.isOnDeviceRecognitionAvailable` (API 31+) via a native `MethodChannel` and disables dictation when unavailable, and Web hides the microphone button because `webkitSpeechRecognition` cannot guarantee local processing. *(indicators 7 and 9a)*
- [ ] Verify on a physical iPad that an encrypted backup restored onto another device cannot read pending records, and that upgrading from a build that predates the keychain/backup fix preserves existing local data (see the iOS/macOS group in `test/unit/local_database_test.dart` for the automated part).
## What changed since the 2026-12-18 version

- **4, 7, 9a:** from v1.4.0 to v1.5.0 the code did not do what this checklist said: on the web,
  and on Android phones without an on-device recognizer, dictation used the browser's or the
  system's speech service over the internet, after a notice asking not to dictate identifiers.
  The Privacy Policy names no such service. Since this change the app offers dictation only where
  speech is recognized on the device; elsewhere the field is typed. The statuses do not change.

## What changed since the 2026-12-17 version

- **8:** 🟡 → ✅. The standard asks for alignment with relevant standards and best practices; the
  app shows it with the FHIR R4 / RDA model shared with the backend and a strict CI on every pull
  request. Required approvals and an accessibility review are not required by the standard; they
  stay as the plan. The evidence no longer says GitHub enforces reviews: the versioned ruleset asks
  for one approval and code-owner review, but the ruleset GitHub applies does not.
- **5:** v1.5.0 was released on 2026-12-18 with release notes in Spanish and English, the first
  release that has them.
- **7:** The Privacy Policy v1.0 in the consent step reaches the phones with v1.5.0. In the same
  release, replacing the primary guardian asks the new guardian for their own consent and signature.

## What changed since the 2026-12-15 version

- **7:** 🟡 → ✅. The consent step shows the published Privacy Policy v1.0 in full, in place of
  the two v1.1 notices (one of them promised an emailed copy that no code sent), and new consents
  record `privacy-policy-v1.0`. The policy is not offered as a PDF: the DPG Standard does not ask
  for one, and the policy's §9 no longer promises it.
- **9b:** 🟡 → ✅, as in the backend: removing content and deleting a patient are manual by design
  and written down.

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

- [x] Show the published Privacy Policy v1.0 in the consent step instead of the v1.1 notice, and
      record its version with the consent (2026-12-17). *(7)*
- [ ] Show the terms of use at sign-in and record their acceptance, once they are published. *(7)*
- [ ] Physical iPad backup-restore test. *(9a)*
- [x] [Content and harassment policy](https://guane-hwb.github.io/health-without-borders/compliance/content-and-harassment-policy/), shared with the backend (2026-12-11). *(9b, 9c)*
- [x] Enable GitHub private vulnerability reporting (2026-12-11). *(9a)*
- [x] Attach an [SBOM](sbom.md) to each release and check dependency licenses in CI. *(2, 4)*
- [x] Decide whether to build an ICD picker: not for now; without a model the backend codes new
      diagnoses as R69 (2026-12-15). *(4)*
