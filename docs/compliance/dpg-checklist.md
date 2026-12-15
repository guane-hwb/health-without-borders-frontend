# DPG Compliance Checklist — Health Without Borders (Flutter client)

This is a **self-assessment** of the Flutter client against the
[Digital Public Goods Standard](https://github.com/DPGAlliance/DPG-Standard/blob/main/standard.md).
It is not a DPGA decision and not a legal opinion. Items marked *legal review* must be confirmed by
the project's lawyer or the privacy & security mentor.

- **Assessed:** 2026-12-15, client `develop` at `6d64c84`. First version 2026-11-30.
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
| 1  | Relevance to the SDGs | ✅ Met | The field tool brigades use to register migrant children and adolescents, record consultations and vaccines offline, and write the patient device and guardian device. | None: the [SDG targets](https://guane-hwb.github.io/health-without-borders/compliance/sdg-targets/) 3.8, 10.7 and 2.2 were chosen on 2026-12-11, for the whole solution. |
| 2  | Use of approved open licenses | ✅ Met | Source code: MIT ([LICENSE](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/LICENSE)). All packages in `pubspec.lock` are under OSI-approved licenses (including two Linux-only transitive MPL-2.0 dependencies, `dbus` and `nm`, compatible with MIT). The only bundled image, the app icon, is an original work of GUANE ENTERPRISES S.A.S. See [THIRD_PARTY_NOTICES.md](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/THIRD_PARTY_NOTICES.md) and [license-inventory.md](license-inventory.md). | — |
| 3  | Clear ownership | ✅ Met | [PROJECT_CHARTER.md](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/PROJECT_CHARTER.md) names GUANE ENTERPRISES S.A.S. as owner of the "Health Without Borders" and "HWB" marks, and the [LICENSE](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/LICENSE) names it as copyright holder. Contributions are licensed under the project's MIT License (inbound = outbound). The README states the owner. Roles and decision-making: [GOVERNANCE.md](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/GOVERNANCE.md). | What the UNICEF Innovation Fund contract says about ownership is a pending decision, tracked in the backend checklist. |
| 4  | Platform independence | 🟡 Partial | A single Flutter codebase with open dependencies only. SQLite on mobile and desktop, IndexedDB on the web, and an NFC stub on the web instead of a failure. Speech-to-text runs on the device's own engine (`onDevice: true`). An [SBOM](sbom.md) of the packages the app ships is attached to each release, and CI fails if a new dependency has no recognizable license. | The client needs the HWB backend, whose indicator 4 is also partial ([backend checklist](https://github.com/guane-hwb/health-without-borders/blob/develop/docs/compliance/dpg-checklist.md)): the FHIR store has an open alternative (HAPI FHIR), and the LLM is not tied to a model, but HWB ships no backend for an open model. Without a model, the diagnoses of new visits become R69, since the app has no ICD picker. Releases up to v1.3.0 have no SBOM; v1.4.0 (2026-12-14) is the first with one. Releases ship a signed Android APK/AAB and the web build. Since v1.4.0 the unsigned iOS IPA is no longer in the release: it is a CI artifact for testing only, until the app is signed for iOS. CI builds only the Android debug APK and the web build. macOS, Linux and Windows are not built or tested. |
| 5  | Documentation | ✅ Met | [Documentation site](https://guane-hwb.github.io/health-without-borders-frontend/): setup, architecture, ADR 001–006, offline sync, NFC encryption, user guide. Releases v1.1.0–v1.4.0 with APK, AAB, web build and checksums (and an unsigned IPA up to v1.3.0). | The releases have no release notes. |
| 6  | Mechanism for extracting non-PII data | — | The aggregated statistics API lives in the backend. The client shows it (brigade metrics screen), shows the counts the backend suppresses (1 to 4) as «menos de 5», and on the web downloads the same figures as CSV (2026-12-11, released in v1.4.0). | Covered by the backend: [Extracting Non-PII Data](https://guane-hwb.github.io/health-without-borders/compliance/non-pii-data-extraction/). |
| 7  | Adherence to privacy & applicable laws | 🟡 Partial | Guardian consent is required to register a patient, with a signature and the accepted policy version (`step2_guardian.dart`, `GuardianConsent`). Android backup and device transfer exclude app data (`data_extraction_rules.xml`). On iOS and macOS the database is excluded from backups and its key is device-only. What the whole solution collects, where it is stored and who processes it: [Technical Privacy Facts](https://guane-hwb.github.io/health-without-borders/compliance/privacy-facts/). The team's privacy documents (privacy policy v1.0, retention policy v1.0, draft terms of use, impact assessment), corrected on 2026-12-15 to match the software, are listed in the [backend checklist](https://github.com/guane-hwb/health-without-borders/blob/develop/docs/compliance/dpg-checklist.md). | The in-app privacy notice (`edit_guardian_sheet.dart`) needs legal review. It does not identify the data controller or its contact. It speaks of "ARCO rights". It promises an emailed copy of the consent, which no code sends. Its stated purpose omits the RDA report, AI-assisted coding and statistics. It does not say that synced records are stored and processed in the United States. No published policy matches `policyVersion` `v1.1`: the team's corrected policy is not published yet and waits for legal review. It says the policy can be downloaded as a PDF from the app, and the terms of use say a health worker accepts them at sign-in; the app does neither yet. The team decided to build both once the legal review approves the texts. The login screen and the lost-device search screen say "Cumple Ley 1581/2012", a claim no legal review backs yet. |
| 8  | Adherence to standards & best practices | 🟡 Partial | `patient_record.dart` mirrors the backend's FHIR R4 / RDA schemas. Every PR runs `flutter analyze --fatal-infos --fatal-warnings`, the test suite with coverage, `scripts/check_test_assertions.py`, Android and web builds, and a web smoke test ([ci.yml](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/.github/workflows/ci.yml)). Branch protection policy is versioned in `.github/rulesets/protect-develop-main.json`. | The active GitHub ruleset enforces required status checks, but approving reviews (`required_approving_review_count: 1`) and code-owner review are not yet enabled on GitHub (tracked in `fe-nov26-ruleset-github-sin-revision-obligatoria`). No accessibility (WCAG) evidence. |
| 9a | Data privacy & security | ✅ Met | Clinical payloads (`record_json` in `local_patients`) are encrypted at rest with AES-256-GCM (`LocalDatabase`), with the key stored in the OS keychain/keystore; non-clinical metadata columns (`device_uid`, abbreviated `patient_name`, `organization_id`, `emergency_access_log.patient_uid`, and `nfc_key_version_observations` UIDs) are stored unencrypted in SQLite (`lib/src/core/storage/local_database.dart`). Patient device and guardian device payloads are encrypted with AES-256-GCM under a versioned key ring (`NfcKeyring`, `NfcPayloadCodec`). The web build receives no NFC keys. Tokens live in OS secure storage (in memory on Web). Role-gated UI. Emergency access is logged locally and synced for audit. GitHub private vulnerability reporting on since 2026-12-11. | Pending: test on a physical iPad that a restored backup cannot read pending records. |
| 9b | Inappropriate & illegal content | 🟡 Partial | No public posting. Free text is entered by clinicians (clinical notes, optionally dictated). Consent signatures are images. The [Content and Harassment Policy](https://guane-hwb.github.io/health-without-borders/compliance/content-and-harassment-policy/), shared with the backend and approved 2026-12-11, says what content is not allowed, how it is reported and reviewed, and how it is redacted. | Redacting content from a patient record is manual, in the backend. Whether a clinical record may be deleted entirely, and which authority receives illegal content, are for the lawyer. |
| 9c | Protection from harassment | ✅ Met | Same [Code of Conduct](https://github.com/guane-hwb/health-without-borders-frontend/blob/develop/CODE_OF_CONDUCT.md) and enforcement contact (support@guane.com.co) as the backend. Users are health workers; minors are data subjects, not users. The app has no messaging. Under the [policy](https://guane-hwb.github.io/health-without-borders/compliance/content-and-harassment-policy/#harassment), the HWB technical lead moderates Discussions, and patients and guardians complain in person to the health organization that treated them. | — |

## Action plan for open gaps
- [x] Add a short "no user-generated content" note covering the clinical free-text/voice-dictation fields: the shared [Content and Harassment Policy](https://guane-hwb.github.io/health-without-borders/compliance/content-and-harassment-policy/). *(indicator 9b)*
- [x] Cross-link this checklist and the backend's checklist for indicator 6, so a reader of either one knows the extraction mechanism itself is documented on the backend side.
- [ ] Have the privacy & security mentor review indicator 7 and 9a specifically against `data_extraction_rules.xml`, `NfcPayloadCodec`, and `LocalDatabase`'s key-handling.
- [x] Version the `protect-develop-main` ruleset in `.github/rulesets/protect-develop-main.json` gating `develop` and `main` with required status checks and reviews. *(indicator 8)*
- [x] Enforce on-device-only speech recognition in `VoiceTextArea`: iOS enforces `requiresOnDeviceRecognition = true` (`onDevice: true`), Android verifies `SpeechRecognizer.isOnDeviceRecognitionAvailable` (API 31+) via a native `MethodChannel` and disables dictation when unavailable, and Web hides the microphone button because `webkitSpeechRecognition` cannot guarantee local processing. *(indicators 7 and 9a)*
- [ ] Verify on a physical iPad that an encrypted backup restored onto another device cannot read pending records, and that upgrading from a build that predates the keychain/backup fix preserves existing local data (see the iOS/macOS group in `test/unit/local_database_test.dart` for the automated part).
## What changed since the 2026-12-14 version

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
- [ ] Decide whether to build an ICD picker, so a deployment without a model does not send R69.
      *(4, decision tracked in the backend checklist)*
