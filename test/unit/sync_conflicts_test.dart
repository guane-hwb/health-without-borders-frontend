// test/unit/sync_conflicts_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/core/sync/sync_conflicts.dart';

void main() {
  group('SyncConflictCode.describe', () {
    test('una línea por cada código conocido, en su orden', () {
      final lines = SyncConflictCode.describe(const <String>[
        'stale_payload_retired_device_uid',
        'stale_payload_base_version',
        'guardians_not_changed_by_tag_resolved_sync',
      ], isEs: true);

      expect(lines, hasLength(3));
      expect(lines[0], contains('dispositivo ya retirado'));
      expect(lines[1], contains('ya había cambiado en el servidor'));
      expect(lines[2], contains('Los cuidadores no se cambiaron'));
    });

    test('las ediciones de consultas y vacunas se cuentan, no se listan', () {
      final lines = SyncConflictCode.describe(const <String>[
        'visit_edit_not_applied:enc-1',
        'visit_edit_not_applied:enc-2',
        'vaccination_edit_not_applied:vac-1',
      ], isEs: true);

      expect(lines, <String>[
        'Las correcciones de 2 consultas ya registradas NO se guardaron en '
            'el servidor: conservan su versión anterior.',
        'La corrección de una vacuna ya registrada NO se guardó en el '
            'servidor: conserva su versión anterior.',
      ]);
    });

    test('datos del paciente conservados: una línea con los grupos', () {
      final lines = SyncConflictCode.describe(const <String>[
        'patient_info_kept:weight',
        'stale_payload_base_version',
        'patient_info_kept:muac',
        'patient_info_kept:address',
      ], isEs: true);

      expect(lines, <String>[
        'Esta copia era anterior a cambios hechos en el servidor: se '
            'conservaron los datos del servidor de peso, circunferencia de '
            'brazo y dirección. El resto se guardó.',
        lines[1],
      ]);
      expect(lines[1], contains('ya había cambiado en el servidor'));
    });

    test('datos del paciente conservados en inglés, y un grupo nuevo', () {
      expect(
        SyncConflictCode.describe(const <String>[
          'patient_info_kept:height',
        ], isEs: false),
        <String>[
          "This copy was older than changes made on the server: the server's "
              'height was kept. The rest was saved.',
        ],
      );
      expect(
        SyncConflictCode.describe(const <String>[
          'patient_info_kept:somethingNew',
        ], isEs: true).single,
        contains('de otros datos.'),
      );
    });

    test('tipo de sangre certificado tiene su propio texto', () {
      final es = SyncConflictCode.describe(const <String>[
        'blood_type_certified_not_changed',
      ], isEs: true);
      final en = SyncConflictCode.describe(const <String>[
        'blood_type_certified_not_changed',
      ], isEs: false);

      expect(es.single, contains('certificado por examen'));
      expect(en.single, contains('certified by an exam'));
    });

    test('en inglés', () {
      final lines = SyncConflictCode.describe(const <String>[
        'stale_payload_base_version',
        'visit_edit_not_applied:enc-1',
        'vaccination_edit_not_applied:vac-1',
        'vaccination_edit_not_applied:vac-2',
      ], isEs: false);

      expect(lines[0], contains('had already changed on the server'));
      expect(lines[1], contains('The correction to a visit'));
      expect(lines[2], contains('The corrections to 2 vaccines'));
    });

    test('copia sin versión y edición de identidad tienen su propia línea', () {
      final lines = SyncConflictCode.describe(const <String>[
        'missing_base_version',
        'identity_edit_not_applied',
      ], isEs: true);

      expect(lines, hasLength(2));
      expect(lines[0], contains('no indicaba sobre qué versión'));
      expect(lines[0], contains('lo que se quitó aquí sigue en el servidor'));
      expect(lines[1], contains('no se cambian al sincronizar'));
      expect(
        lines,
        isNot(
          contains(
            'El servidor no aplicó parte de los cambios; el resto se guardó.',
          ),
        ),
      );
    });

    test('copia sin versión y edición de identidad en inglés', () {
      final lines = SyncConflictCode.describe(const <String>[
        'identity_edit_not_applied',
        'missing_base_version',
      ], isEs: false);

      expect(lines[0], contains('is not changed by a sync'));
      expect(
        lines[1],
        contains('anything removed here is still on the server'),
      );
    });

    test('un código desconocido da una sola línea genérica', () {
      final lines = SyncConflictCode.describe(const <String>[
        'something_new',
        'something_else:42',
      ], isEs: true);

      expect(lines, <String>[
        'El servidor no aplicó parte de los cambios; el resto se guardó.',
      ]);
    });

    test('sin códigos no hay líneas', () {
      expect(SyncConflictCode.describe(const <String>[], isEs: true), isEmpty);
    });
  });

  group('SyncConflictCode.nextStep', () {
    test('con la versión del servidor en pantalla, pide actualizar chips', () {
      expect(
        SyncConflictCode.nextStep(serverCopyShown: true, isEs: true),
        startsWith('Lo que ve es la versión del servidor'),
      );
      expect(
        SyncConflictCode.nextStep(serverCopyShown: true, isEs: false),
        startsWith("What you see is the server's version"),
      );
    });

    test('sin ella, pide escanear de nuevo el dispositivo del paciente', () {
      expect(
        SyncConflictCode.nextStep(serverCopyShown: false, isEs: true),
        startsWith('Escanee de nuevo el dispositivo del paciente'),
      );
      expect(
        SyncConflictCode.nextStep(serverCopyShown: false, isEs: false),
        startsWith('Scan the patient device again'),
      );
    });
  });
}
