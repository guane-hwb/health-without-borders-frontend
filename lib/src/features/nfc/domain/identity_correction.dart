// lib/src/features/nfc/domain/identity_correction.dart

import 'document_types.dart';
import 'muac.dart';
import 'patient_record.dart';

/// Who the patient is: what the server never changes once it has the record.
class PatientIdentity {
  const PatientIdentity({
    required this.documentType,
    required this.documentNumber,
    required this.firstName,
    required this.firstLastName,
    required this.dob,
    required this.biologicalSex,
    this.secondName,
    this.secondLastName,
  });

  final String documentType;
  final String documentNumber;
  final String firstName;
  final String? secondName;
  final String firstLastName;
  final String? secondLastName;

  /// `YYYY-MM-DD`.
  final String dob;
  final String biologicalSex;
}

/// Whether the identity of [record], waiting to be sent, can still be corrected
/// here: the server has never had it. A record read from the server, or saved
/// there, carries its version.
bool canCorrectIdentity(PatientFullRecord record) =>
    record.recordVersion == null;

/// [record] about [identity]. Everything else stays: visits, vaccines,
/// measurements, guardians and their consent.
///
/// The arm circumference goes when the new age is outside its table, as in the
/// registration: it would be read with a table that does not apply.
PatientFullRecord withIdentity(
  PatientFullRecord record,
  PatientIdentity identity, {
  DateTime? now,
}) {
  final Map<String, dynamic> json = record.toJson();
  final Map<String, dynamic> info =
      (json['patientInfo'] as Map<String, dynamic>)
        ..['identification'] = PatientIdentification(
          documentType: identity.documentType,
          documentNumber: identity.documentNumber,
        ).toJson()
        ..['firstName'] = identity.firstName
        ..['secondName'] = identity.secondName
        ..['firstLastName'] = identity.firstLastName
        ..['secondLastName'] = identity.secondLastName
        ..['dob'] = identity.dob
        ..['biologicalSex'] = identity.biologicalSex;
  if (!muacApplies(tryParsePatientDate(identity.dob), now ?? DateTime.now())) {
    info.remove('muac');
  }
  return PatientFullRecord.fromJson(json);
}

/// The document types to choose from. [kUnidentifiedPatientDocTypes] get a
/// provisional code instead of a number.
const List<String> kPatientDocTypes = <String>[
  'RC',
  'TI',
  'CC',
  'CE',
  'PA',
  'PE',
  'PT',
  'SC',
  'MS',
  'AS',
  'CN',
  'DE',
];
