// lib/src/features/nfc/domain/document_types.dart

import 'dart:math';

/// Types for a patient nobody can identify with a document (Res. 866/2021):
/// a minor and an adult. The backend does not look for duplicates in them.
const Set<String> kUnidentifiedPatientDocTypes = <String>{'MS', 'AS'};

/// The guardian has no document, or does not have it at hand.
const String kNoDocumentType = 'SI';

/// Documents a guardian can have. The privacy policy (§2.2) makes the document
/// optional, hence [kNoDocumentType].
const List<String> kGuardianDocTypes = <String>[
  'CC',
  'CE',
  'PT',
  'PA',
  'PE',
  'SC',
  'DE',
  kNoDocumentType,
];

/// Without 0, O, 1, I or L, which are misread when copied by hand.
const String _codeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

final RegExp _provisionalPattern = RegExp(r'^SIN-[A-Z2-9]{6}$');

/// The code given to a patient without a document, for example `SIN-7K3M9Q`.
///
/// It says nothing about the person. It is written down for the family and
/// typed in the patient search if the patient device is lost.
String newProvisionalDocumentNumber([Random? random]) {
  final Random r = random ?? Random.secure();
  final String code = List<String>.generate(
    6,
    (_) => _codeAlphabet[r.nextInt(_codeAlphabet.length)],
  ).join();
  return 'SIN-$code';
}

bool isProvisionalDocumentNumber(String value) =>
    _provisionalPattern.hasMatch(value.trim());
