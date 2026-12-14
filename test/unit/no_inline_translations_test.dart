// test/unit/no_inline_translations_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';

void main() {
  group('i18n — sin traducciones inline fuera de core/i18n', () {
    test('AppStrings tiene exactamente las mismas claves en ES y EN', () {
      final esKeys = AppStrings.keysForTesting('es');
      final enKeys = AppStrings.keysForTesting('en');

      expect(
        esKeys.difference(enKeys),
        isEmpty,
        reason: 'Claves presentes en _es pero faltantes en _en',
      );
      expect(
        enKeys.difference(esKeys),
        isEmpty,
        reason: 'Claves presentes en _en pero faltantes en _es',
      );
    });

    test('los archivos ya migrados tienen 0 ternarios isEs ?', () {
      final pattern = RegExp(r'\bisEs\s*\?');
      const migratedFiles = <String>[
        'lib/src/features/home/presentation/home_screen.dart',
        'lib/src/core/routes/app_routes.dart',
      ];

      for (final path in migratedFiles) {
        final content = File(path).readAsStringSync();
        final matches = pattern.allMatches(content).length;
        expect(
          matches,
          0,
          reason: '$path no debe contener traducciones inline (isEs ?)',
        );
      }
    });

    test('no se agregan nuevos ternarios isEs ? fuera de lib/src/core/i18n', () {
      // Tope decreciente: bajar este número conforme se migren carpetas a AppStrings.
      const int maxAllowedInlineTranslations = 262;

      final pattern = RegExp(r'\bisEs\s*\?');
      final srcDir = Directory('lib/src');
      final violations = <String>[];

      for (final entity in srcDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final normalized = entity.path.replaceAll('\\', '/');
        if (normalized.contains('/core/i18n/')) continue;

        final lines = entity.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (pattern.hasMatch(lines[i])) {
            violations.add('$normalized:${i + 1}');
          }
        }
      }

      expect(
        violations.length,
        lessThanOrEqualTo(maxAllowedInlineTranslations),
        reason:
            'Se encontraron ${violations.length} líneas con "isEs ?" fuera de '
            'core/i18n (límite actual: $maxAllowedInlineTranslations). '
            'Usa AppStrings en lugar de traducciones inline.\n'
            'Últimas ocurrencias:\n${violations.take(10).join('\n')}',
      );
    });
  });
}
