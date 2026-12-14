// test/widget/profile_tab_summary_readonly_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/tabs/profile_tab_summary.dart';

Widget _wrap(Widget child, {String locale = 'es'}) {
  return AppLocale(
    locale: locale,
    setLocale: (_) {},
    child: MaterialApp(
      locale: Locale(locale),
      home: Scaffold(body: child),
    ),
  );
}

PatientFullRecord _emergencyRecord({
  List<AllergyInfo>? allergies,
  BackgroundHistory? background,
}) {
  return PatientFullRecord(
    patientId: 'emergency-001',
    deviceUid: 'NFC-EMG-001',
    patientInfo: PatientInfo(
      identification: PatientIdentification(
        documentType: 'TI',
        documentNumber: '100200300',
      ),
      firstName: 'Valentina',
      firstLastName: 'Prueba',
      dob: '2021-08-31',
      biologicalSex: 'F',
      bloodType: 'O+',
      address: Address(city: 'Uribia', state: 'La Guajira', zone: '01'),
    ),
    guardianInfo: GuardianInfo(name: '', relationship: '', phone: ''),
    allergies:
        allergies ??
        [
          AllergyInfo(
            category: '01',
            allergen: 'Penicilina',
            reaction: 'Anafilaxia',
          ),
        ],
    backgroundHistory:
        background ??
        BackgroundHistory(
          chronicConditions: [
            ChronicConditionItem(chronicDescription: 'Epilepsia'),
            ChronicConditionItem(chronicDescription: 'Asma'),
          ],
          medications: [
            MedicationStatementItem(
              medicationName: 'Ácido valproico',
              dosage: '250 mg cada 12h',
            ),
          ],
          personalHistory: 'Hospitalización previa en 2024',
          familyHistory: [
            FamilyHistoryItem(
              conditionDescription: 'Hipertensión materna',
              relationship: '01',
            ),
          ],
        ),
  );
}

void main() {
  testWidgets(
    'solo lectura muestra crónicas, medicación y reacción sin controles de edición',
    (tester) async {
      var openedEditAllergies = false;
      var openedEditBackground = false;
      final record = _emergencyRecord();

      await tester.pumpWidget(
        _wrap(
          ProfileTabSummary(
            draft: record,
            original: record,
            canEdit: false,
            onEditVitalSigns: () {},
            onEditAddress: () {},
            onEditGuardian: (_) {},
            onOpenAllergies: () => openedEditAllergies = true,
            onOpenBackground: () => openedEditBackground = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Penicilina'), findsOneWidget);
      expect(find.textContaining('Anafilaxia'), findsOneWidget);
      expect(find.text('Epilepsia'), findsOneWidget);
      expect(find.text('Asma'), findsOneWidget);
      expect(find.text('Ácido valproico — 250 mg cada 12h'), findsOneWidget);
      expect(find.text('Hipertensión materna'), findsOneWidget);

      expect(find.textContaining('registros'), findsNothing);
      expect(find.textContaining('records'), findsNothing);
      expect(find.text('Editar'), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.byIcon(Icons.arrow_forward_ios), findsNothing);

      expect(openedEditAllergies, isFalse);
      expect(openedEditBackground, isFalse);
    },
  );

  testWidgets(
    'solo lectura abre hoja de detalle completo en antecedentes y alergias sin edición',
    (tester) async {
      var openedEditAllergies = false;
      var openedEditBackground = false;
      final record = _emergencyRecord(
        allergies: [
          AllergyInfo(
            category: '01',
            allergen: 'Penicilina',
            reaction: 'Anafilaxia',
          ),
          AllergyInfo(category: '02', allergen: 'Maní', reaction: 'Urticaria'),
          AllergyInfo(category: '03', allergen: 'Polen', reaction: 'Rinitis'),
          AllergyInfo(
            category: '04',
            allergen: 'Látex',
            reaction: 'Dermatitis',
          ),
        ],
        background: BackgroundHistory(
          chronicConditions: [
            ChronicConditionItem(
              chronicDescription: 'Epilepsia',
              chronicCie10Code: 'G40',
            ),
            ChronicConditionItem(chronicDescription: 'Asma'),
            ChronicConditionItem(chronicDescription: 'Rinitis alérgica'),
            ChronicConditionItem(chronicDescription: 'Hipotiroidismo'),
          ],
        ),
      );

      await tester.pumpWidget(
        _wrap(
          ProfileTabSummary(
            draft: record,
            original: record,
            canEdit: false,
            onEditVitalSigns: () {},
            onEditAddress: () {},
            onEditGuardian: (_) {},
            onOpenAllergies: () => openedEditAllergies = true,
            onOpenBackground: () => openedEditBackground = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Látex'), findsNothing);
      await tester.tap(find.textContaining('Ver todo').first);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Látex'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Látex'), findsOneWidget);
      expect(find.text('Dermatitis'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      expect(openedEditAllergies, isFalse);

      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();

      expect(find.text('Hipotiroidismo'), findsNothing);
      await tester.tap(find.byIcon(Icons.history_edu_outlined));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Hipotiroidismo'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Hipotiroidismo'), findsOneWidget);
      expect(find.textContaining('G40'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      expect(openedEditBackground, isFalse);
    },
  );
}
