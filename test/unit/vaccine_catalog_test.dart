// test/unit/vaccine_catalog_test.dart
import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/features/nfc/domain/vaccine_catalog.dart';

void main() {
  test('cada vacuna del catálogo lleva su código CVX', () {
    expect(
      {for (final VaccineOption v in frequentVaccines) v.es: v.code},
      <String, String>{
        'BCG (Tuberculosis)': '19',
        'Hepatitis B': '08',
        'Pentavalente (DPT+HB+Hib)': '102',
        'Polio oral (VOP)': '02',
        'Polio inactivada (VIP)': '10',
        'Triple Viral (SRP)': '03',
        'Varicela': '21',
        'Influenza pediátrica': '141',
        'Influenza adulto': '140',
        'Neumococo (PCV13)': '133',
        'Rotavirus': '116',
        'Meningococo': '108',
        'Fiebre amarilla': '37',
        'COVID-19': '213',
      },
    );
  });

  test('ningún código se repite', () {
    final codes = frequentVaccines.map((VaccineOption v) => v.code);
    expect(codes.toSet(), hasLength(codes.length));
  });
}
