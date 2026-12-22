// test/widget/optional_documents_test.dart
//
// The privacy policy says that the document of the patient and of the guardian
// is optional. Nobody should have to make a number up to register a child.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/core/validation/identity_validators.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/document_types.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/register_draft.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/sheets/edit_guardian_sheet.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/register/steps/step2_guardian.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/register/steps/step3_patient_data.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/register/steps/step5_review.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/register/steps/step6_success.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: AppLocale(
    locale: 'es',
    setLocale: (_) {},
    child: Scaffold(body: child),
  ),
);

void main() {
  final AppStrings s = AppStrings.forTesting('es');

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 4500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> choose(WidgetTester tester, String from, String to) async {
    await tester.tap(find.text(from).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(to).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(to).last);
    await tester.pumpAndSettle();
  }

  Future<void> tapContinue(WidgetTester tester) async {
    await tester.tap(find.text(s.continueBtn));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  RegisterDraft child({String type = 'RC'}) => RegisterDraft()
    ..documentType = type
    ..deviceUid = 'HWB-1'
    ..firstName = 'Nina'
    ..firstLastName = 'Prueba'
    ..dob = DateTime(2021, 3, 10)
    ..biologicalSex = 'F'
    ..nationalityCode = 'COL'
    ..addressCity = 'Uribia'
    ..addressState = 'La Guajira';

  Widget step3(RegisterDraft d, VoidCallback onContinue) =>
      _wrap(Step3PatientData(draft: d, onBack: () {}, onContinue: onContinue));

  group('código provisional', () {
    test('es corto, sin letras que se confundan y pasa la validación', () {
      final Random random = Random(1);
      final Set<String> codes = <String>{
        for (int i = 0; i < 500; i++) newProvisionalDocumentNumber(random),
      };
      expect(codes, hasLength(500));
      for (final String code in codes) {
        expect(code, matches(RegExp(r'^SIN-[ABCDEFGHJKMNPQRSTUVWXYZ2-9]{6}$')));
        expect(isProvisionalDocumentNumber(code), isTrue);
        expect(validateDocumentNumber(code), isNull);
      }
      expect(isProvisionalDocumentNumber('1098765432'), isFalse);
      expect(isProvisionalDocumentNumber(''), isFalse);
    });

    testWidgets('Menor s/ID no exige número y asigna uno, el mismo al '
        'volver', (tester) async {
      tall(tester);
      final RegisterDraft draft = child();
      int continued = 0;
      await tester.pumpWidget(step3(draft, () => continued++));
      await tester.pumpAndSettle();

      await tapContinue(tester);
      expect(continued, 0);
      expect(find.text(s.formFieldRequired), findsOneWidget);

      await choose(tester, s.docTypeRC, s.docTypeMS);
      expect(find.text(s.formFieldRequired), findsNothing);
      expect(find.text(s.provisionalCodeHint), findsOneWidget);
      await tapContinue(tester);
      expect(continued, 1);
      final String code = draft.documentNumber;
      expect(isProvisionalDocumentNumber(code), isTrue);
      expect(find.text(code), findsOneWidget);

      await tester.pumpWidget(_wrap(const SizedBox()));
      await tester.pumpWidget(step3(draft, () => continued++));
      await tester.pumpAndSettle();
      expect(find.text(code), findsOneWidget);
      await tapContinue(tester);
      expect(draft.documentNumber, code);
    });

    testWidgets('al elegir después un documento, pide su número', (
      tester,
    ) async {
      tall(tester);
      final RegisterDraft draft = child(type: 'MS')
        ..documentNumber = 'SIN-7K3M9Q';
      int continued = 0;
      await tester.pumpWidget(step3(draft, () => continued++));
      await tester.pumpAndSettle();
      await choose(tester, s.docTypeMS, s.docTypeRC);
      expect(find.text('SIN-7K3M9Q'), findsNothing);
      await tapContinue(tester);
      expect(continued, 0);
    });

    testWidgets('se ve en la revisión y al terminar', (tester) async {
      tall(tester);
      final RegisterDraft draft = child(type: 'MS')
        ..documentNumber = 'SIN-7K3M9Q';
      await tester.pumpWidget(
        _wrap(Step5Review(draft: draft, onBack: () {}, onConfirm: () async {})),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('SIN-7K3M9Q'), findsOneWidget);
      expect(find.text(s.provisionalCodeHint), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          Step6Success(
            patient: draft.toRecord(),
            onAddConsultation: () {},
            onAddVaccine: () {},
            onFinish: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('${s.provisionalCodeLabel}: SIN-7K3M9Q'),
        findsOneWidget,
      );
    });

    testWidgets('con documento no se habla de código', (tester) async {
      tall(tester);
      final RegisterDraft draft = child()..documentNumber = '1098765432';
      await tester.pumpWidget(
        _wrap(Step5Review(draft: draft, onBack: () {}, onConfirm: () async {})),
      );
      await tester.pumpAndSettle();
      expect(find.text(s.provisionalCodeHint), findsNothing);
    });
  });

  group('cuidador', () {
    RegisterDraft guardian() => RegisterDraft()
      ..guardianName = 'Madre Prueba'
      ..guardianPhone = '3000000000'
      ..guardianDeviceUid = 'HWB-G'
      ..guardianAuthAccepted = true
      ..guardianSignatureStrokes = <List<Offset>>[
        <Offset>[const Offset(1, 1), const Offset(20, 20)],
      ];

    Widget step2(RegisterDraft d, VoidCallback onContinue) => _wrap(
      Step2Guardian(
        draft: d,
        requiredForMinor: true,
        onBack: () {},
        onContinue: onContinue,
      ),
    );

    testWidgets('permite un pasaporte alfanumérico', (tester) async {
      tall(tester);
      final RegisterDraft draft = guardian();
      int continued = 0;
      await tester.pumpWidget(step2(draft, () => continued++));
      await tester.pumpAndSettle();
      await choose(tester, s.docTypeCC, s.docTypePA);

      final Finder number = find.widgetWithText(TextField, 'Ej. 1234567890');
      expect(tester.widget<TextField>(number).keyboardType, TextInputType.text);
      await tapContinue(tester);
      expect(continued, 0, reason: 'un pasaporte necesita número');

      await tester.enterText(number, 'AB123456');
      await tapContinue(tester);
      expect(continued, 1);
      expect(draft.guardianDocType, 'PA');
      expect(draft.guardianDocNumber, 'AB123456');
    });

    testWidgets('sin documento no pide número ni guarda el que se había '
        'escrito', (tester) async {
      tall(tester);
      final RegisterDraft draft = guardian()..guardianDocNumber = '12345678';
      int continued = 0;
      await tester.pumpWidget(step2(draft, () => continued++));
      await tester.pumpAndSettle();
      await choose(tester, s.docTypeCC, s.docTypeSI);
      expect(find.text(s.documentNumberLabel), findsNothing);
      await tapContinue(tester);
      expect(continued, 1);
      expect(draft.guardianDocType, kNoDocumentType);
      expect(draft.guardianDocNumber, isNull);
    });

    testWidgets('al editarlo se puede pasar a «Sin documento» y conserva su '
        'autorización', (tester) async {
      tall(tester);
      GuardianInfo? saved;
      final GuardianConsent consent = GuardianConsent(
        accepted: true,
        acceptedAt: '2026-12-01T10:00:00Z',
        signatureBase64: 'eA==',
      );
      await tester.pumpWidget(
        _wrap(
          EditGuardianSheet(
            guardian: GuardianInfo(
              name: 'Madre Prueba',
              relationship: '01',
              phone: '3000000000',
              docType: 'CE',
              docNumber: '99887766',
              deviceUid: 'HWB-G',
              consent: consent,
            ),
            guardianIndex: 1,
            onConfirm: (GuardianInfo g) => saved = g,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await choose(tester, s.docTypeCE, s.docTypeSI);
      await tester.tap(find.text(s.confirmChanges));
      await tester.pumpAndSettle();
      expect(saved!.docType ?? saved!.documentType, kNoDocumentType);
      expect(saved!.docNumber ?? saved!.documentNumber, isNull);
      expect(saved!.consent, consent);
    });

    testWidgets('uno registrado sin número se puede editar sin inventarlo', (
      tester,
    ) async {
      tall(tester);
      GuardianInfo? saved;
      await tester.pumpWidget(
        _wrap(
          EditGuardianSheet(
            guardian: GuardianInfo(
              name: 'Tia Prueba',
              relationship: '03',
              phone: '3000000000',
            ),
            guardianIndex: 2,
            onConfirm: (GuardianInfo g) => saved = g,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.text('3000000000'), '3111111111');
      await tester.tap(find.text(s.confirmChanges));
      await tester.pumpAndSettle();
      expect(saved?.phone, '3111111111');
    });
  });
}
