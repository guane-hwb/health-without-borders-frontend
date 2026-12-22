// lib/src/features/nfc/domain/vaccine_catalog.dart

/// A vaccine offered as a button in "Add vaccine", with its CVX code.
class VaccineOption {
  const VaccineOption({required this.code, required this.es, String? en})
    : en = en ?? es;

  /// The CVX code: what another system reads to know what was given.
  final String code;
  final String es;
  final String en;

  String name({required bool isEs}) => isEs ? es : en;
}

/// The frequent vaccines. This is a clinical catalogue: a change here needs
/// someone responsible for immunisation, and its test in
/// test/unit/vaccine_catalog_test.dart.
const List<VaccineOption> frequentVaccines = <VaccineOption>[
  VaccineOption(code: '19', es: 'BCG (Tuberculosis)'),
  VaccineOption(code: '08', es: 'Hepatitis B'),
  // 102 is DTP-Hib-Hep B. Until December 2026 this sent 01, plain DTP.
  VaccineOption(
    code: '102',
    es: 'Pentavalente (DPT+HB+Hib)',
    en: 'Pentavalent (DPT+HB+Hib)',
  ),
  VaccineOption(code: '02', es: 'Polio oral (VOP)', en: 'Oral Polio (OPV)'),
  VaccineOption(
    code: '10',
    es: 'Polio inactivada (VIP)',
    en: 'Inactivated Polio (IPV)',
  ),
  VaccineOption(
    code: '03',
    es: 'Triple Viral (SRP)',
    en: 'MMR (Measles, Mumps, Rubella)',
  ),
  VaccineOption(code: '21', es: 'Varicela', en: 'Varicella (Chickenpox)'),
  VaccineOption(
    code: '141',
    es: 'Influenza pediátrica',
    en: 'Pediatric Influenza',
  ),
  VaccineOption(code: '140', es: 'Influenza adulto', en: 'Adult Influenza'),
  VaccineOption(
    code: '133',
    es: 'Neumococo (PCV13)',
    en: 'Pneumococcal (PCV13)',
  ),
  VaccineOption(code: '116', es: 'Rotavirus'),
  VaccineOption(code: '108', es: 'Meningococo', en: 'Meningococcal'),
  VaccineOption(code: '37', es: 'Fiebre amarilla', en: 'Yellow fever'),
  VaccineOption(code: '213', es: 'COVID-19'),
];

/// The dose number that the form's "Booster" button stores.
const int boosterDose = 5;
