// test/unit/brigade_stats_screen_test.dart
//
// Unit tests for the brigade statistics domain models and the country catalog.
//
// The previous version of this file re-implemented the screen's formatting
// helpers locally and asserted against hard-coded mock constants. Those copies
// could — and did — drift from the widgets they claimed to cover. The models
// are public now, so these tests exercise the real code.

import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/features/admin/domain/brigade_stats.dart';
import 'package:health_without_borders_frontend/src/features/admin/presentation/brigade_stats_screen.dart';
import 'package:health_without_borders_frontend/src/shared/country_display.dart';

// ============================================================================
// FIXTURES
// ============================================================================

Map<String, dynamic> _payload({
  Object? deltaPct = 11.8,
  String period = 'month',
  int patients = 1284,
  List<Map<String, dynamic>>? vaccines,
  List<Map<String, dynamic>>? allergies,
  List<Map<String, dynamic>>? nationalities,
}) => <String, dynamic>{
  'scope': {'organization_id': null, 'organization_name': null},
  'generated_at': '2026-07-09T14:22:01-05:00',
  'window': {'date_from': null, 'date_to': null},
  'totals': {
    'patients': patients,
    'patients_with_birth_date': 1240,
    'minors': 384,
    'minors_pct': 30.97,
    'vaccine_doses': 847,
    'allergies': 203,
    'encounters': 512,
  },
  'trend': {
    'period': period,
    'patients': {'current': 142, 'previous': 127, 'delta_pct': deltaPct},
    'vaccine_doses': {'current': 98, 'previous': 0, 'delta_pct': null},
    'encounters': {'current': 61, 'previous': 55, 'delta_pct': 10.9},
  },
  'vaccines':
      vaccines ??
      [
        {'code': '141', 'name': 'Influenza Trivalente', 'count': 312},
        {'code': '208', 'name': 'COVID-19 (ARNm)', 'count': 228},
      ],
  'allergies':
      allergies ??
      [
        {'allergen': 'Ibuprofeno', 'category': '01', 'count': 41},
        {'allergen': 'Mariscos', 'category': '02', 'count': 29},
        {'allergen': 'Polen', 'category': '03', 'count': 18},
      ],
  'allergies_others': 7,
  'nationalities':
      nationalities ??
      [
        {'code': 'COL', 'count': 542},
        {'code': 'VEN', 'count': 489},
      ],
  'nationalities_others': 12,
};

// ============================================================================
// BrigadeStats.fromJson
// ============================================================================

void main() {
  group('BrigadeStats.fromJson', () {
    test('parses the full payload', () {
      final stats = BrigadeStats.fromJson(_payload());

      expect(stats.totals.patients, 1284);
      expect(stats.totals.patientsWithBirthDate, 1240);
      expect(stats.totals.minors, 384);
      expect(stats.totals.minorsPct, closeTo(30.97, 0.001));
      expect(stats.totals.vaccineDoses, 847);
      expect(stats.totals.encounters, 512);
      expect(stats.trend.period, 'month');
      expect(stats.trend.isMonthly, isTrue);
      expect(stats.vaccines, hasLength(2));
      expect(stats.allergiesOthers, 7);
      expect(stats.nationalitiesOthers, 12);
      expect(stats.generatedAt, isNotNull);
    });

    test('a null delta_pct stays null and is not coerced to zero', () {
      final stats = BrigadeStats.fromJson(_payload(deltaPct: null));

      expect(stats.trend.patients.deltaPct, isNull);
      expect(stats.trend.patients.hasNoBaseline, isTrue);
      // The vaccine metric has previous = 0 in the fixture.
      expect(stats.trend.vaccineDoses.deltaPct, isNull);
      // A real delta is preserved.
      expect(stats.trend.encounters.deltaPct, closeTo(10.9, 0.001));
      expect(stats.trend.encounters.hasNoBaseline, isFalse);
    });

    test('a negative delta survives parsing', () {
      final json = _payload(deltaPct: -50.0);
      expect(
        BrigadeStats.fromJson(json).trend.patients.deltaPct,
        closeTo(-50.0, 0.001),
      );
    });

    test('period "custom" is reported as non-monthly', () {
      final stats = BrigadeStats.fromJson(_payload(period: 'custom'));
      expect(stats.trend.isMonthly, isFalse);
    });

    test('integers arriving as doubles are truncated, not dropped', () {
      final json = _payload();
      (json['totals'] as Map<String, dynamic>)['patients'] = 1284.0;
      expect(BrigadeStats.fromJson(json).totals.patients, 1284);
    });

    test('a missing or malformed payload degrades to zeros, not a crash', () {
      final stats = BrigadeStats.fromJson(<String, dynamic>{});

      expect(stats.totals.patients, 0);
      expect(stats.totals.minorsPct, 0.0);
      expect(stats.vaccines, isEmpty);
      expect(stats.allergies, isEmpty);
      expect(stats.nationalities, isEmpty);
      expect(stats.trend.period, 'month');
      expect(stats.trend.patients.deltaPct, isNull);
      expect(stats.generatedAt, isNull);
      expect(stats.isEmpty, isTrue);
    });

    test('non-list breakdowns are ignored rather than throwing', () {
      final json = _payload();
      json['vaccines'] = 'not-a-list';
      json['nationalities'] = <Object>[42, 'nope'];

      final stats = BrigadeStats.fromJson(json);
      expect(stats.vaccines, isEmpty);
      expect(stats.nationalities, isEmpty);
    });
  });

  // ==========================================================================
  // Derived values
  // ==========================================================================

  group('small counts (suppressed by the backend)', () {
    test('a null count stays null; a missing key still reads as 0', () {
      final json = _payload();
      final totals = Map<String, dynamic>.of(
        json['totals'] as Map<String, dynamic>,
      );
      json['totals'] = totals;
      totals['minors'] = null;
      totals['minors_pct'] = null;
      totals.remove('encounters');
      json['allergies_others'] = null;
      json['vaccines_others'] = null;
      json['small_cell_threshold'] = 5;
      (json['trend'] as Map<String, dynamic>)['patients'] = <String, dynamic>{
        'current': null,
        'previous': 6,
        'delta_pct': null,
      };

      final stats = BrigadeStats.fromJson(json);

      expect(stats.totals.minors, isNull);
      expect(stats.totals.minorsPct, isNull);
      expect(stats.totals.encounters, 0);
      expect(stats.allergiesOthers, isNull);
      expect(stats.vaccinesOthers, isNull);
      expect(stats.smallCellThreshold, 5);
      expect(stats.trend.patients.current, isNull);
      expect(stats.trend.patients.isSuppressed, isTrue);
      expect(stats.trend.vaccineDoses.isSuppressed, isFalse);
      expect(stats.hasSuppressed, isTrue);
      expect(stats.isEmpty, isFalse);
    });

    test('a payload from before the suppression has none', () {
      final stats = BrigadeStats.fromJson(_payload());

      expect(stats.hasSuppressed, isFalse);
      expect(stats.vaccinesOthers, 0);
      expect(stats.smallCellThreshold, BrigadeStats.defaultSmallCellThreshold);
    });

    test('each hidden figure is reported as suppressed', () {
      for (final key in <String>[
        'patients',
        'patients_with_birth_date',
        'minors',
        'vaccine_doses',
        'allergies',
        'encounters',
      ]) {
        final json = _payload();
        json['totals'] = Map<String, dynamic>.of(
          json['totals'] as Map<String, dynamic>,
        )..[key] = null;
        expect(BrigadeStats.fromJson(json).hasSuppressed, isTrue, reason: key);
      }
      for (final key in <String>[
        'vaccines_others',
        'allergies_others',
        'nationalities_others',
      ]) {
        final json = _payload()..[key] = null;
        expect(BrigadeStats.fromJson(json).hasSuppressed, isTrue, reason: key);
      }
    });
  });

  group('BrigadeStats derived values', () {
    test('isEmpty is true only when every headline count is zero', () {
      final json = _payload(patients: 0);
      final totals = json['totals'] as Map<String, dynamic>;
      totals['patients'] = 0;
      totals['vaccine_doses'] = 0;
      totals['encounters'] = 0;
      totals['allergies'] = 0;

      expect(BrigadeStats.fromJson(json).isEmpty, isTrue);

      totals['encounters'] = 1;
      expect(BrigadeStats.fromJson(json).isEmpty, isFalse);
    });

    test('maxVaccineCount does not assume the backend sorted the list', () {
      final stats = BrigadeStats.fromJson(
        _payload(
          vaccines: [
            {'code': 'A', 'name': 'A', 'count': 5},
            {'code': 'B', 'name': 'B', 'count': 90},
            {'code': 'C', 'name': 'C', 'count': 12},
          ],
        ),
      );
      expect(stats.maxVaccineCount, 90);
    });

    test(
      'maxVaccineCount is zero for an empty list, so bars never divide by 0',
      () {
        final stats = BrigadeStats.fromJson(
          _payload(vaccines: <Map<String, dynamic>>[]),
        );
        expect(stats.maxVaccineCount, 0);
      },
    );

    test('allergyCategoryCount counts distinct categories, not entries', () {
      final stats = BrigadeStats.fromJson(
        _payload(
          allergies: [
            {'allergen': 'Ibuprofeno', 'category': '01', 'count': 41},
            {'allergen': 'Penicilina', 'category': '01', 'count': 38},
            {'allergen': 'Mariscos', 'category': '02', 'count': 29},
          ],
        ),
      );
      expect(stats.allergies, hasLength(3));
      expect(stats.allergyCategoryCount, 2);
    });
  });

  // ==========================================================================
  // Sentinels
  // ==========================================================================

  group('backend sentinels', () {
    test('a vaccine with no CVX code is flagged as uncoded', () {
      final stats = BrigadeStats.fromJson(
        _payload(
          vaccines: [
            {'code': 'UNCODED', 'name': '', 'count': 4},
            {'code': '141', 'name': 'Influenza', 'count': 9},
          ],
        ),
      );
      expect(stats.vaccines.first.isUncoded, isTrue);
      expect(stats.vaccines.last.isUncoded, isFalse);
    });

    test('a patient with no nationality is flagged as unknown', () {
      final stats = BrigadeStats.fromJson(
        _payload(
          nationalities: [
            {'code': 'UNK', 'count': 3},
            {'code': 'COL', 'count': 7},
          ],
        ),
      );
      expect(stats.nationalities.first.isUnknown, isTrue);
      expect(stats.nationalities.last.isUnknown, isFalse);
    });

    test('an allergy with no category defaults to "otra"', () {
      final stat = AllergyStat.fromJson(<String, dynamic>{
        'allergen': 'Látex',
        'count': 2,
      });
      expect(stat.category, '06');
    });
  });

  // ==========================================================================
  // Country catalog
  // ==========================================================================

  group('countryDisplay', () {
    test('resolves the nationalities the registration form offers', () {
      for (final code in ['COL', 'VEN', 'ECU', 'PER', 'HTI', 'CUB']) {
        expect(isKnownCountry(code), isTrue, reason: code);
        expect(countryDisplay(code).flag, isNot('🌍'), reason: code);
      }
    });

    test('is case and whitespace insensitive', () {
      expect(countryDisplay(' col ').nameEs, 'Colombia');
      expect(countryDisplay('ven').nameEn, 'Venezuela');
    });

    test('localizes the name', () {
      expect(countryDisplay('PER').name(isEs: true), 'Perú');
      expect(countryDisplay('PER').name(isEs: false), 'Peru');
    });

    test('"UNK" reads as another or unknown nationality, not as the '
        'aggregated others bucket', () {
      final unknown = countryDisplay('UNK');
      expect(unknown.nameEs, 'Otra / desconocida');
      expect(unknown.nameEn, 'Other / unknown');
      expect(unknown.nameEs, isNot(othersDisplay.nameEs));
    });

    test('an empty code and the legacy "OTHER" read as UNK', () {
      expect(countryDisplay('').nameEs, 'Otra / desconocida');
      expect(countryDisplay('other').nameEs, 'Otra / desconocida');
    });

    test(
      'an unrecognised code falls back to the globe rather than vanishing',
      () {
        expect(isKnownCountry('ZZZ'), isFalse);
        expect(countryDisplay('ZZZ').flag, '🌍');
        expect(countryDisplay('ZZZ').nameEs, 'Otros');
      },
    );

    test('the others bucket is the globe', () {
      expect(othersDisplay.flag, '🌍');
      expect(othersDisplay.name(isEs: true), 'Otros');
      expect(othersDisplay.name(isEs: false), 'Other');
    });
  });

  group('generatedAt time zone handling', () {
    test('convierte correctamente cadenas UTC (Z) a hora local', () {
      final json = _payload();
      json['generated_at'] = '2026-07-09T19:22:01Z';
      final stats = BrigadeStats.fromJson(json);

      expect(stats.generatedAt, isNotNull);
      final local = stats.generatedAt!.toLocal();
      expect(local.isUtc, isFalse);
    });

    test(
      'convierte correctamente cadenas con offset (-05:00) a hora local',
      () {
        final json = _payload();
        json['generated_at'] = '2026-07-09T14:22:01-05:00';
        final stats = BrigadeStats.fromJson(json);

        expect(stats.generatedAt, isNotNull);
        final local = stats.generatedAt!.toLocal();
        expect(local.isUtc, isFalse);
      },
    );
  });
  group('formatGeneratedAt — texto renderizado', () {
    final es = AppStrings.forTesting('es');

    test('"Z" y "-05:00" para el MISMO instante producen exactamente el '
        'mismo texto (ambos son las 19:22 UTC = 14:22 en Bogotá)', () {
      final viaZ = formatGeneratedAt(
        DateTime.parse('2026-07-09T19:22:01Z'),
        es,
      );
      final viaOffset = formatGeneratedAt(
        DateTime.parse('2026-07-09T14:22:01-05:00'),
        es,
      );
      expect(viaZ, viaOffset);
    });

    test('el texto usa la hora LOCAL del dispositivo, no los componentes UTC '
        'crudos del DateTime parseado', () {
      final instant = DateTime.parse('2026-07-09T19:22:01Z');
      final local = instant.toLocal();
      final rendered = formatGeneratedAt(instant, es);

      final localHhMm =
          '${local.hour.toString().padLeft(2, '0')}:'
          '${local.minute.toString().padLeft(2, '0')}';
      expect(
        rendered,
        contains(localHhMm),
        reason:
            'formatGeneratedAt debe mostrar la hora local ($localHhMm), '
            'no la hora UTC cruda del DateTime.',
      );

      if (local.hour != instant.hour || local.minute != instant.minute) {
        final rawUtcHhMm =
            '${instant.hour.toString().padLeft(2, '0')}:'
            '${instant.minute.toString().padLeft(2, '0')}';
        expect(
          rendered,
          isNot(contains(rawUtcHhMm)),
          reason:
              'formatGeneratedAt no debe filtrar la hora UTC cruda '
              '($rawUtcHhMm) cuando difiere de la hora local.',
        );
      }
    });

    test('el texto incluye el offset UTC explícito entre paréntesis', () {
      final rendered = formatGeneratedAt(
        DateTime.parse('2026-07-09T19:22:01Z'),
        es,
      );
      expect(rendered, matches(RegExp(r'\(UTC[+-]\d{2}:\d{2}\)$')));
    });

    test('utcOffsetLabel formatea signo, horas y minutos con cero a la '
        'izquierda', () {
      final label = utcOffsetLabel(DateTime.now());
      expect(label, matches(RegExp(r'^UTC[+-]\d{2}:\d{2}$')));
    });
  });

  group('monthAbbrev', () {
    final es = AppStrings.forTesting('es');

    test('resuelve cada mes de agosto a diciembre', () {
      expect(monthAbbrev(es, 8), es.monAgo);
      expect(monthAbbrev(es, 9), es.monSep);
      expect(monthAbbrev(es, 10), es.monOct);
      expect(monthAbbrev(es, 11), es.monNov);
      expect(monthAbbrev(es, 12), es.monDic);
    });

    test('cualquier mes fuera de rango cae en el mismo valor por defecto '
        'que diciembre', () {
      expect(monthAbbrev(es, 13), es.monDic);
    });

    test('monthAbbrev evaluates every month from 1 to 12', () {
      for (var month = 1; month <= 12; month++) {
        expect(monthAbbrev(es, month).isNotEmpty, isTrue);
      }
    });
  });
}
