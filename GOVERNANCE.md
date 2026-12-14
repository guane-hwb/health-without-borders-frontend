# Governance

This page says who owns Health Without Borders (HWB), who does what, and how decisions are made. HWB
is one project in two repositories, this Flutter app and the
[backend](https://github.com/guane-hwb/health-without-borders), and both follow the same
governance ([backend GOVERNANCE.md](https://github.com/guane-hwb/health-without-borders/blob/develop/GOVERNANCE.md)).

## Owner

**GUANE ENTERPRISES S.A.S.** (guane) owns HWB. It holds the copyright of the source code
([LICENSE](LICENSE)) and the "Health Without Borders" and "HWB" marks
([PROJECT_CHARTER.md](PROJECT_CHARTER.md#trademark-identification)), and it builds and maintains
the project. guane does not provide health care and does not see patients: the health
organizations that use HWB do.

## Roles

| Role | Who | What they do |
|---|---|---|
| Owner | GUANE ENTERPRISES S.A.S. | Decides the license, the marks, the roadmap and what is submitted on the project's behalf, such as an application to the Digital Public Goods Alliance. Appoints the technical lead. |
| Technical lead | The person at guane who leads HWB | Leads the maintainers, decides on architecture, data model and security, and moderates the community spaces ([Content and Harassment Policy](https://guane-hwb.github.io/health-without-borders/compliance/content-and-harassment-policy/)). |
| Maintainers | guane team members with write access to the repositories | Review and merge pull requests, triage issues, and answer in GitHub Discussions. The code owners in [.github/CODEOWNERS](.github/CODEOWNERS) are asked to review every pull request. |
| Contributors | Anyone | Open issues, take part in Discussions and send pull requests ([CONTRIBUTING.md](CONTRIBUTING.md)). |
| Health organizations | The organizations that deploy or use HWB | Register and treat the patients, manage their staff's accounts, and report problems and needs to the maintainers. |

## How decisions are made

- **Day-to-day changes** go through a pull request to `develop`. A maintainer reviews it, and it is
  merged when the review approves it and the CI checks pass
  ([QA plan](docs/development/qa-plan.md)). App releases are published from `main`.
- **Larger changes**, such as architecture, the NFC format, offline storage, or anything that
  changes what personal data the app collects, stores or shares, start as an issue or a
  discussion. The technical lead decides, and the decision is written down in the issue, the pull
  request or an architecture decision record (`docs/architecture/adr-*.md`).
- **Privacy and legal texts** (the privacy notice shown in the app, consent, terms of use, data
  retention) change only after the project's documented legal review. The repositories describe
  what the software does; they do not give legal opinions.
- **Security reports** are handled privately, as [SECURITY.md](SECURITY.md) explains.
- **Conduct** is governed by the [Code of Conduct](CODE_OF_CONDUCT.md), which names how to report a
  problem and who enforces it.

## Becoming a maintainer

A contributor with a record of accepted pull requests can be invited by the technical lead to become
a maintainer, with the owner's agreement.

## Changing this page

Changes to this page go through a pull request approved by the owner, and are made in both
repositories.
