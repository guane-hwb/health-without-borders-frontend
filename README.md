# Health Without Borders - Frontend

![Flutter](https://img.shields.io/badge/Flutter-3.41.5-blue.svg)
![Dart](https://img.shields.io/badge/Dart-3.11.3-0175C2.svg)
![License](https://img.shields.io/badge/license-MIT-green)
[![CI](https://github.com/guane-hwb/health-without-borders-frontend/actions/workflows/ci.yml/badge.svg)](https://github.com/guane-hwb/health-without-borders-frontend/actions/workflows/ci.yml)
[![codecov](https://codecov.io/gh/guane-hwb/health-without-borders-frontend/graph/badge.svg)](https://codecov.io/gh/guane-hwb/health-without-borders-frontend)

Cross-platform mobile and web client for the Health Without Borders initiative.

## Core Principles

- Offline-first UX for constrained connectivity environments.
- Strong API contract discipline with `health-without-borders` backend.
- Open-source governance and review standards aligned with backend repo policy.

## Tech Stack

- Flutter 3.41.5 (via FVM)
- Dart 3.11.3
- Supported platforms (with local offline storage): iOS, Android, macOS, Web
- Linux and Windows: not supported yet — the local database is not initialised there

## Repository Structure

```
health-without-borders-frontend/
├── .github/
│   ├── workflows/
│   │   ├── ci.yml
│   │   └── docs.yml
│   └── PULL_REQUEST_TEMPLATE.md
├── docs/
│   ├── index.md
│   └── development/
│       ├── setup.md
│       ├── qa-plan.md
│       └── figma-to-flutter.md
├── lib/
├── test/
├── cloudbuild.pr.yaml
├── cloudbuild.yaml
├── mkdocs.yml
├── CONTRIBUTING.md
├── CODE_OF_CONDUCT.md
├── SECURITY.md
└── LICENSE
```

## Quick Start

```bash
# 1) Install pinned Flutter SDK
dart pub global activate fvm
~/.pub-cache/bin/fvm install 3.41.5
~/.pub-cache/bin/fvm use 3.41.5

# 2) Install dependencies
~/.pub-cache/bin/fvm flutter pub get

# 3) Run app (example: macOS)
~/.pub-cache/bin/fvm flutter run -d macos
```

## QA and Contribution Policy

- Open PRs against `develop`.
- Use the PR template in `.github/PULL_REQUEST_TEMPLATE.md`.
- Follow `docs/development/qa-plan.md` before requesting review.
- Tests must assert the outcome: do not accept `expect(tester.takeException(), isNull)` as the only assertion, and add a regression test for every fix.
- Backend contract fixtures and API schemas are defined in the backend repository and validated via integration tests.
## Design Source of Truth

Design work is maintained in Figma.
Implementation guidance lives in `docs/development/figma-to-flutter.md`.

## Ownership and License

Health Without Borders is owned and maintained by **GUANE ENTERPRISES S.A.S.**, which holds the copyright of the source code and the "Health Without Borders" and "HWB" marks (see [PROJECT_CHARTER.md](PROJECT_CHARTER.md#trademark-identification)).

This project is licensed under the MIT License — see [LICENSE](LICENSE). Bundled assets and dependency licenses are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Community

Questions, ideas, or feedback? Join the conversation in our public [GitHub Discussions](https://github.com/guane-hwb/health-without-borders-frontend/discussions).

* **Announcements** — project news and releases
* **Q&A** — ask the development team
* **Ideas** — propose features and improvements

Please review our [Code of Conduct](CODE_OF_CONDUCT.md) and [CONTRIBUTING.md](CONTRIBUTING.md) before participating. Who owns the project, who does what and how decisions are made: [GOVERNANCE.md](GOVERNANCE.md).