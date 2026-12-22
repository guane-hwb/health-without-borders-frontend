// test/unit/identity_correction_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/features/nfc/domain/identity_correction.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';

PatientFullRecord _record({int? version}) => PatientFullRecord(
  patientId: 'p-1',
  deviceUid: 'HWB-1',
  recordVersion: version,
  patientInfo: PatientInfo(
    identification: PatientIdentification(
      documentType: 'RC',
      documentNumber: '1001',
    ),
    firstName: 'Nina',
    secondName: 'Sobra',
    firstLastName: 'Prueba',
    dob: '2022-03-10',
    biologicalSex: 'F',
    weight: 12.345,
    muac: 13.2,
    address: Address(city: 'Uribia', state: 'La Guajira'),
  ),
  guardianInfo: GuardianInfo(
    name: 'Abuela Prueba',
    relationship: '04',
    phone: '3000000000',
    consent: GuardianConsent(
      accepted: true,
      acceptedAt: '2026-12-01T10:00:00Z',
      signatureBase64: 'eA==',
    ),
  ),
  allergies: <AllergyInfo>[AllergyInfo(category: '02', allergen: 'Mani')],
  medicalHistory: <MedicalHistoryItem>[
    MedicalHistoryItem.fromJson(<String, dynamic>{'encounterIdentifier': 'v'}),
  ],
);

PatientIdentity _identity(String dob) => PatientIdentity(
  documentType: 'TI',
  documentNumber: '1002',
  firstName: 'Nora',
  firstLastName: 'Ejemplo',
  dob: dob,
  biologicalSex: 'M',
);

void main() {
  final DateTime now = DateTime(2026, 12, 22);

  test('cambia la identidad y conserva todo lo demás', () {
    final PatientFullRecord before = _record();
    final PatientFullRecord after = withIdentity(
      before,
      _identity('2023-03-10'),
      now: now,
    );
    expect(after.patientInfo.identification.documentType, 'TI');
    expect(after.patientInfo.identification.documentNumber, '1002');
    expect(after.patientInfo.firstName, 'Nora');
    expect(after.patientInfo.secondName, isNull);
    expect(after.patientInfo.firstLastName, 'Ejemplo');
    expect(after.patientInfo.dob, '2023-03-10');
    expect(after.patientInfo.biologicalSex, 'M');

    expect(after.patientId, before.patientId);
    expect(after.deviceUid, before.deviceUid);
    expect(after.patientInfo.weight, 12.345);
    expect(after.patientInfo.muac, 13.2);
    expect(after.guardianInfo, before.guardianInfo);
    expect(after.allergies.single.allergen, 'Mani');
    expect(after.medicalHistory, hasLength(1));
  });

  test('quita la circunferencia del brazo si la nueva edad queda fuera de su '
      'tabla', () {
    final PatientFullRecord after = withIdentity(
      _record(),
      _identity('2015-03-10'),
      now: now,
    );
    expect(after.patientInfo.muac, isNull);
    expect(after.patientInfo.weight, 12.345);
  });

  test('solo mientras el servidor no tiene al paciente', () {
    expect(canCorrectIdentity(_record()), isTrue);
    expect(canCorrectIdentity(_record(version: 1)), isFalse);
  });
}
