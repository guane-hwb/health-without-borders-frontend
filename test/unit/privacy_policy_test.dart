// test/unit/privacy_policy_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/features/legal/privacy_policy.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/register_draft.dart';

String _text({required bool isEs}) => privacyPolicyText(isEs: isEs);

void main() {
  group('The policy text', () {
    for (final bool isEs in <bool>[true, false]) {
      final String lang = isEs ? 'es' : 'en';

      test('$lang: is version 1.0, in force since 2026-12-17', () {
        final String text = _text(isEs: isEs);
        expect(
          text,
          contains(
            isEs
                ? 'Versión 1.0 (edición independiente) — vigente desde el 17 de diciembre de 2026'
                : 'Version 1.0 (standalone edition) — effective 17 December 2026',
          ),
        );
      });

      test('$lang: §9 says the apps show it in full, with no PDF', () {
        final String text = _text(isEs: isEs);
        expect(
          text,
          contains(
            isEs
                ? 'la aplicación móvil y la aplicación web la muestran completa al otorgar la autorización'
                : 'the mobile and web applications show it in full when the authorization is given',
          ),
        );
        expect(text, isNot(contains('PDF')));
      });

      test('$lang: has a title, sections 1 to 11 and the retention table', () {
        final List<PolicyBlock> blocks = parsePrivacyPolicy(_text(isEs: isEs));
        expect(blocks.first.kind, PolicyBlockKind.title);
        final List<String> headings = <String>[
          for (final PolicyBlock b in blocks)
            if (b.kind == PolicyBlockKind.heading) b.text,
        ];
        expect(headings, hasLength(11));
        for (int i = 0; i < 11; i++) {
          expect(headings[i], startsWith('${i + 1}. '));
        }
        final List<PolicyBlock> tables = <PolicyBlock>[
          for (final PolicyBlock b in blocks)
            if (b.kind == PolicyBlockKind.table) b,
        ];
        expect(tables, hasLength(1));
        expect(tables.single.rows, hasLength(5));
        for (final List<String> row in tables.single.rows) {
          expect(row, hasLength(3));
        }
      });

      test('$lang: carries no Markdown link (the site-only line is out)', () {
        expect(_text(isEs: isEs), isNot(contains('](')));
      });
    }
  });

  group('parsePrivacyPolicy', () {
    test('reads headings, paragraphs and a table, skipping its separator', () {
      final List<PolicyBlock> blocks = parsePrivacyPolicy(
        '# Title\n\n**A** · b\n\n## 1. One\n\nText.\n\n| h1 | h2 |\n|---|---|\n| c1 | c2 |\n\nAfter.\n',
      );
      expect(blocks.map((PolicyBlock b) => b.kind).toList(), <PolicyBlockKind>[
        PolicyBlockKind.title,
        PolicyBlockKind.paragraph,
        PolicyBlockKind.heading,
        PolicyBlockKind.paragraph,
        PolicyBlockKind.table,
        PolicyBlockKind.paragraph,
      ]);
      expect(blocks[4].rows, <List<String>>[
        <String>['h1', 'h2'],
        <String>['c1', 'c2'],
      ]);
      expect(blocks.last.text, 'After.');
    });

    test('policySpans makes the **runs** bold', () {
      final List<TextSpan> spans = policySpans('**1.1.** Controller');
      expect(spans, hasLength(2));
      expect(spans.first.text, '1.1.');
      expect(spans.first.style?.fontWeight, FontWeight.w700);
      expect(spans.last.text, ' Controller');
      expect(spans.last.style, isNull);
    });
  });

  group('Consent version', () {
    test('a new consent records the Privacy Policy v1.0', () {
      expect(kPrivacyPolicyVersion, 'privacy-policy-v1.0');
      expect(
        GuardianConsent(accepted: true, acceptedAt: 'x').policyVersion,
        kPrivacyPolicyVersion,
      );
    });

    test('a registration records it for both guardians', () {
      final RegisterDraft draft = RegisterDraft()
        ..guardianName = 'Ana'
        ..guardianAuthAccepted = true
        ..guardian2Name = 'Luis'
        ..guardian2AuthAccepted = true;
      final PatientFullRecord record = draft.toRecord();
      expect(record.guardianInfo.consent?.policyVersion, kPrivacyPolicyVersion);
      expect(
        record.guardian2Info?.consent?.policyVersion,
        kPrivacyPolicyVersion,
      );
    });

    test('a stored consent without a version is the old v1.1 notice', () {
      expect(
        GuardianConsent.fromJson(<String, dynamic>{
          'accepted': true,
          'acceptedAt': 'x',
        }).policyVersion,
        kLegacyConsentPolicyVersion,
      );
      expect(kLegacyConsentPolicyVersion, 'v1.1');
    });
  });
}
