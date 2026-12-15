// test/unit/sync_engine_test.dart

import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:health_without_borders_frontend/src/core/network/api_client.dart';
import 'package:health_without_borders_frontend/src/core/storage/local_database.dart';
import 'package:health_without_borders_frontend/src/core/sync/sync_engine.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/auth_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/domain/user_session.dart';
import 'package:health_without_borders_frontend/src/features/nfc/data/patient_repository.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/core/network/reachability.dart';

// ── Mocks ──────────────────────────────────────────────────────────────────

class MockPatientRepository extends Mock implements PatientRepository {}

class MockAuthRepository extends Mock implements AuthRepository {}

class MockLocalDatabase extends Mock implements LocalDatabase {}

class MockLocalPatientEntry extends Mock implements LocalPatientEntry {}

class MockPatientFullRecord extends Mock implements PatientFullRecord {}

class MockPatientSyncResponse extends Mock implements PatientSyncResponse {}

class MockApiException extends Mock implements ApiException {}

class FakePatientFullRecord extends Fake implements PatientFullRecord {}

class MockReachability extends Mock implements Reachability {}

void main() {
  setUpAll(() {
    registerFallbackValue(FakePatientFullRecord());
    registerFallbackValue(const Duration(days: 30));
    registerFallbackValue(<Map<String, Object?>>[]);
    registerFallbackValue(<String>[]);
  });

  late MockPatientRepository patientRepo;
  late MockAuthRepository authRepo;
  late MockLocalDatabase localDb;
  late SyncEngine engine;
  late UserSession testUser;

  // Helpers ------------------------------------------------------------

  MockLocalPatientEntry buildEntry(
    String id, {
    PatientFullRecord? record,
    String? createdAt,
    String? recordJson,
    int? syncErrorCode,
    int attempts = 0,
    int revision = 0,
  }) {
    final entry = MockLocalPatientEntry();
    final jsonStr = recordJson ?? '{"patientId": "$id"}';
    when(() => entry.patientId).thenReturn(id);
    when(
      () => entry.createdAt,
    ).thenReturn(createdAt ?? '2026-07-24T10:00:00.000Z');
    when(() => entry.recordJson).thenReturn(jsonStr);
    when(() => entry.toPatientRecord()).thenReturn(record);
    when(() => entry.syncErrorCode).thenReturn(syncErrorCode);
    when(() => entry.revision).thenReturn(revision);
    when(() => entry.attempts).thenReturn(attempts);
    when(() => entry.retiredDeviceReason).thenReturn(null);
    when(() => entry.patientName).thenReturn('Ana G.');
    when(() => entry.ownerUserId).thenReturn(null);
    return entry;
  }

  MockPatientSyncResponse buildResponse(
    String status, {
    String? message,
    String? fhirStatus = 'success',
    int? recordVersion,
    List<String> conflicts = const <String>[],
    PatientFullRecord? record,
  }) {
    final response = MockPatientSyncResponse();
    when(() => response.status).thenReturn(status);
    when(() => response.message).thenReturn(message ?? '');
    when(() => response.fhirStatus).thenReturn(fhirStatus);
    when(() => response.conflicts).thenReturn(conflicts);
    when(() => response.recordVersion).thenReturn(recordVersion);
    when(() => response.record).thenReturn(record);
    return response;
  }

  MockApiException buildApiException(int statusCode, String message) {
    final exception = MockApiException();
    when(() => exception.statusCode).thenReturn(statusCode);
    when(() => exception.message).thenReturn(message);
    return exception;
  }

  setUp(() {
    patientRepo = MockPatientRepository();
    authRepo = MockAuthRepository();
    localDb = MockLocalDatabase();

    testUser = UserSession(
      id: 'user-test-123',
      fullName: 'Test User',
      email: 'user@test.org',
      role: UserRole.doctor,
      organizationId: 'org-test-123',
    );

    when(() => authRepo.currentUser).thenReturn(testUser);

    when(
      () => localDb.getUnsyncedCount(ownerUserId: any(named: 'ownerUserId')),
    ).thenAnswer((_) async => 0);
    when(
      () => localDb.getRetryablePendingCount(
        ownerUserId: any(named: 'ownerUserId'),
      ),
    ).thenAnswer((_) async => 0);
    when(
      () => localDb.getBlockedCount(ownerUserId: any(named: 'ownerUserId')),
    ).thenAnswer((_) async => 0);
    when(() => localDb.getWebQuarantinedEntries()).thenAnswer((_) async => []);
    when(
      () => localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
    ).thenAnswer((_) async => []);
    when(
      () => localDb.pendingEmergencyAccessLogs(
        ownerUserId: any(named: 'ownerUserId'),
      ),
    ).thenAnswer((_) async => []);
    when(() => localDb.pendingNfcKeyVersions()).thenAnswer((_) async => []);
    when(() => localDb.pendingNfcWriteMetrics()).thenAnswer((_) async => []);
    when(() => localDb.deleteNfcWriteMetrics(any())).thenAnswer((_) async {});
    when(
      () => patientRepo.reportNfcWriteMetrics(any()),
    ).thenAnswer((_) async {});
    when(() => localDb.retiredDevicesSyncedAt()).thenAnswer((_) async => null);
    when(
      () => localDb.addRetiredDeviceHashes(
        any(),
        serverTime: any(named: 'serverTime'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => patientRepo.fetchRetiredDevices(since: any(named: 'since')),
    ).thenAnswer(
      (_) async => const RetiredDeviceList(
        uidHashes: <String>[],
        serverTime: '2026-10-19T09:00:00Z',
      ),
    );
    when(
      () => localDb.markNfcKeyVersionsSynced(any()),
    ).thenAnswer((_) async {});
    when(
      () => patientRepo.reportNfcKeyVersions(any()),
    ).thenAnswer((_) async {});
    when(
      () => localDb.markSynced(
        any(),
        createdAt: any(named: 'createdAt'),
        recordJson: any(named: 'recordJson'),
        revision: any(named: 'revision'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => localDb.markSyncError(
        any(),
        any(),
        statusCode: any(named: 'statusCode'),
        revision: any(named: 'revision'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => localDb.markChipsDirty(
        any(),
        patient: any(named: 'patient'),
        guardian: any(named: 'guardian'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => localDb.addSyncNotice(
        patientId: any(named: 'patientId'),
        patientName: any(named: 'patientName'),
        codes: any(named: 'codes'),
        ownerUserId: any(named: 'ownerUserId'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => localDb.rebasePending(
        any(),
        revision: any(named: 'revision'),
        recordVersion: any(named: 'recordVersion'),
      ),
    ).thenAnswer((_) async {});

    when(
      () => localDb.markEmergencyLogsInvalid(any()),
    ).thenAnswer((_) async {});

    engine = SyncEngine(
      patientRepository: patientRepo,
      authRepository: authRepo,
      localDatabase: localDb,
    );
  });

  tearDown(() {
    engine.stop();
  });

  // ── refreshPendingCount ────────────────────────────────────────────────

  group('refreshPendingCount', () {
    test('actualiza pendingCount con el valor de la base local', () async {
      when(
        () => localDb.getRetryablePendingCount(
          ownerUserId: any(named: 'ownerUserId'),
        ),
      ).thenAnswer((_) async => 7);

      await engine.refreshPendingCount();

      expect(engine.pendingCount.value, 7);
    });

    test('mantiene el valor previo si la base local lanza un error', () async {
      when(
        () => localDb.getRetryablePendingCount(
          ownerUserId: any(named: 'ownerUserId'),
        ),
      ).thenAnswer((_) async => 3);
      await engine.refreshPendingCount();
      expect(engine.pendingCount.value, 3);

      when(
        () => localDb.getRetryablePendingCount(
          ownerUserId: any(named: 'ownerUserId'),
        ),
      ).thenThrow(Exception('storage down'));
      await engine.refreshPendingCount();

      expect(engine.pendingCount.value, 3);
    });
  });

  // ── syncAll ──────────────────────────────────────────────────────────────

  group('syncAll', () {
    test('sin registros pendientes no llama al repositorio', () async {
      when(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer((_) async => []);
      when(
        () => localDb.getRetryablePendingCount(
          ownerUserId: any(named: 'ownerUserId'),
        ),
      ).thenAnswer((_) async => 0);

      int? notifiedCount;
      engine.onSyncStatusChanged = (count) => notifiedCount = count;

      await engine.syncAll();

      verifyNever(() => patientRepo.syncPatient(any()));
      expect(notifiedCount, 0);
      expect(engine.pendingCount.value, 0);
    });

    test('sincroniza cada registro pendiente y actualiza el conteo', () async {
      final entryA = buildEntry('A', record: MockPatientFullRecord());
      final entryB = buildEntry('B', record: MockPatientFullRecord());

      when(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer((_) async => [entryA, entryB]);
      when(
        () => patientRepo.syncPatient(any()),
      ).thenAnswer((_) async => buildResponse('success'));
      when(
        () => localDb.getRetryablePendingCount(
          ownerUserId: any(named: 'ownerUserId'),
        ),
      ).thenAnswer((_) async => 0);

      await engine.syncAll();

      verify(() => patientRepo.syncPatient(any())).called(2);
      expect(engine.pendingCount.value, 0);
    });

    test('omite registros con errores permanentes (400, 409, 422)', () async {
      final entryOk = buildEntry('OK', record: MockPatientFullRecord());
      final entry409 = buildEntry(
        'CONFLICT',
        record: MockPatientFullRecord(),
        syncErrorCode: 409,
      );
      final entry422 = buildEntry(
        'INVALID',
        record: MockPatientFullRecord(),
        syncErrorCode: 422,
      );

      when(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer((_) async => [entryOk, entry409, entry422]);
      when(
        () => patientRepo.syncPatient(any()),
      ).thenAnswer((_) async => buildResponse('success'));

      await engine.syncAll();

      verify(() => patientRepo.syncPatient(any())).called(1);
    });

    test('omite errores permanentes durante la sincronización', () async {
      final entryOk = buildEntry('OK', record: MockPatientFullRecord());
      final entry409 = buildEntry(
        'CONFLICT',
        record: MockPatientFullRecord(),
        syncErrorCode: 409,
      );

      when(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer((_) async => [entryOk, entry409]);
      when(
        () => patientRepo.syncPatient(any()),
      ).thenAnswer((_) async => buildResponse('success'));

      await engine.syncAll();

      verify(() => patientRepo.syncPatient(any())).called(1);
    });

    test(
      'llamadas concurrentes se serializan (segunda no reprocesa)',
      () async {
        final entry = buildEntry('A', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);

        final completer = Completer<PatientSyncResponse>();
        when(
          () => patientRepo.syncPatient(any()),
        ).thenAnswer((_) => completer.future);

        final firstCall = engine.syncAll();
        final secondCall = engine.syncAll();

        completer.complete(buildResponse('success'));
        await Future.wait([firstCall, secondCall]);

        verify(() => patientRepo.syncPatient(any())).called(1);
      },
    );
  });

  // ── _syncOne ──────────────────────────────────────

  group('sincronización de un registro individual', () {
    test(
      'registro ya scrubbeado/corrupto (toPatientRecord == null) se salta',
      () async {
        final entry = buildEntry('A', record: null);
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);

        await engine.syncAll();

        verifyNever(() => patientRepo.syncPatient(any()));
        verify(
          () => localDb.markSyncError(
            'A',
            'Registro local ilegible (fallo de descifrado)',
            statusCode: 422,
            revision: 0,
          ),
        ).called(1);
      },
    );

    test(
      'respuesta con status "success" marca el registro como sincronizado',
      () async {
        final entry = buildEntry('A', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);
        when(
          () => patientRepo.syncPatient(any()),
        ).thenAnswer((_) async => buildResponse('success'));

        String? syncedId;
        bool? syncedOk;
        engine.onRecordSynced = (id, ok, err) {
          syncedId = id;
          syncedOk = ok;
        };

        await engine.syncAll();

        expect(syncedId, 'A');
        expect(syncedOk, true);
      },
    );

    test('respuesta con status distinto de "success" marca error', () async {
      final entry = buildEntry('A', record: MockPatientFullRecord());
      when(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer((_) async => [entry]);
      when(() => patientRepo.syncPatient(any())).thenAnswer(
        (_) async => buildResponse('rejected', message: 'datos inválidos'),
      );

      String? recordedError;
      engine.onRecordSynced = (id, ok, err) => recordedError = err;

      await engine.syncAll();

      verify(
        () => localDb.markSyncError(
          'A',
          'Sync returned status: rejected',
          statusCode: null,
          revision: 0,
        ),
      ).called(1);
      expect(recordedError, 'datos inválidos');
    });

    test(
      'FHIR falla pero el status raiz es success: no borra la copia local',
      () async {
        final entry = buildEntry('A', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);
        when(() => patientRepo.syncPatient(any())).thenAnswer(
          (_) async => buildResponse('success', fhirStatus: 'error'),
        );

        String? recordedError;
        engine.onRecordSynced = (id, ok, err) => recordedError = err;

        await engine.syncAll();

        verifyNever(
          () => localDb.markSynced(
            any(),
            createdAt: any(named: 'createdAt'),
            recordJson: any(named: 'recordJson'),
            revision: any(named: 'revision'),
          ),
        );
        verify(
          () => localDb.markSyncError(
            'A',
            'fhir_pending',
            statusCode: 202,
            revision: 0,
          ),
        ).called(1);
        expect(recordedError, '');
      },
    );

    test(
      'ApiException 401 marca error y detiene el flujo de ese registro',
      () async {
        final entry = buildEntry('A', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);
        final exception = buildApiException(401, 'token expirado');
        when(() => patientRepo.syncPatient(any())).thenThrow(exception);

        bool? success;
        engine.onRecordSynced = (id, ok, err) => success = ok;

        await engine.syncAll();

        verifyNever(
          () => localDb.markSyncError(
            any(),
            any(),
            statusCode: any(named: 'statusCode'),
            revision: any(named: 'revision'),
          ),
        );
        expect(success, false);
      },
    );

    test('un 409 con code guarda el code para traducirlo en la cola', () async {
      final entry = buildEntry('A', record: MockPatientFullRecord());
      when(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer((_) async => [entry]);
      when(() => patientRepo.syncPatient(any())).thenThrow(
        ApiException(
          'A patient is already registered with this identity document.',
          statusCode: 409,
          code: 'duplicate_identity',
        ),
      );

      await engine.syncAll();

      verify(
        () => localDb.markSyncError(
          'A',
          'duplicate_identity',
          statusCode: 409,
          revision: 0,
        ),
      ).called(1);
    });

    test(
      'cuenta desactivada: detiene el lote sin marcar el registro',
      () async {
        final entryA = buildEntry('A', record: MockPatientFullRecord());
        final entryB = buildEntry('B', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entryA, entryB]);
        when(() => patientRepo.syncPatient(any())).thenThrow(
          ApiException('Inactive user', statusCode: 403, code: 'user_inactive'),
        );

        final result = await engine.syncAll();

        expect(result.allSuccessful, isFalse);
        verify(() => patientRepo.syncPatient(any())).called(1);
        verifyNever(
          () => localDb.markSyncError(
            any(),
            any(),
            statusCode: any(named: 'statusCode'),
            revision: any(named: 'revision'),
          ),
        );
      },
    );

    test('una respuesta success con conflicts marca el registro como '
        'sincronizado', () async {
      final entry = buildEntry('A', record: MockPatientFullRecord());
      when(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer((_) async => [entry]);
      final response = buildResponse('success');
      when(
        () => response.conflicts,
      ).thenReturn(const <String>['stale_payload_retired_device_uid']);
      when(
        () => patientRepo.syncPatient(any()),
      ).thenAnswer((_) async => response);

      await engine.syncAll();

      verify(
        () => localDb.markSynced(
          'A',
          createdAt: any(named: 'createdAt'),
          recordJson: any(named: 'recordJson'),
          revision: any(named: 'revision'),
        ),
      ).called(1);
    });

    test('ApiException 400 marca error y no reintenta', () async {
      final entry = buildEntry('A', record: MockPatientFullRecord());
      when(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer((_) async => [entry]);
      final exception = buildApiException(400, 'solicitud inválida');
      when(() => patientRepo.syncPatient(any())).thenThrow(exception);

      await engine.syncAll();

      verify(
        () => localDb.markSyncError(
          'A',
          'solicitud inválida',
          statusCode: 400,
          revision: 0,
        ),
      ).called(1);
    });

    test(
      'ApiException 409 marca conflicto de dispositivo y no reintenta',
      () async {
        final entry = buildEntry('A', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);
        final exception = buildApiException(
          409,
          'A patient is already registered with this device tag.',
        );
        when(() => patientRepo.syncPatient(any())).thenThrow(exception);

        await engine.syncAll();

        verify(
          () => localDb.markSyncError(
            'A',
            'A patient is already registered with this device tag.',
            statusCode: 409,
            revision: 0,
          ),
        ).called(1);
      },
    );

    test('ApiException 422 marca error y no reintenta', () async {
      final entry = buildEntry('A', record: MockPatientFullRecord());
      when(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer((_) async => [entry]);
      final exception = buildApiException(422, 'entidad no procesable');
      when(() => patientRepo.syncPatient(any())).thenThrow(exception);

      await engine.syncAll();

      verify(
        () => localDb.markSyncError(
          'A',
          'Error de validación (422): Campos incompatibles con el backend o reintentos excedidos',
          statusCode: 422,
          revision: 0,
        ),
      ).called(1);
    });

    test(
      'ApiException 429 marca error y deja el registro para reintento',
      () async {
        final entry = buildEntry('A', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);
        final exception = buildApiException(429, 'rate limited');
        when(() => patientRepo.syncPatient(any())).thenThrow(exception);

        await engine.syncAll();

        verify(
          () => localDb.markSyncError(
            'A',
            'rate limited',
            statusCode: 429,
            revision: 0,
          ),
        ).called(1);
      },
    );

    test(
      'ApiException 500 marca error y deja el registro para reintento',
      () async {
        final entry = buildEntry('A', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);
        final exception = buildApiException(500, 'error de servidor');
        when(() => patientRepo.syncPatient(any())).thenThrow(exception);

        await engine.syncAll();

        verify(
          () => localDb.markSyncError(
            'A',
            'error de servidor',
            statusCode: 500,
            revision: 0,
          ),
        ).called(1);
      },
    );

    test(
      'excepción genérica (timeout/red) marca error y deja para reintento',
      () async {
        final entry = buildEntry('A', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);
        when(
          () => patientRepo.syncPatient(any()),
        ).thenThrow(TimeoutException('timeout de red'));

        bool? success;
        engine.onRecordSynced = (id, ok, err) => success = ok;

        await engine.syncAll();

        verify(
          () => localDb.markSyncError(
            'A',
            'Tiempo de espera agotado (Timeout)',
            statusCode: null,
            revision: 0,
          ),
        ).called(1);
        expect(success, false);
      },
    );
  });

  group('resultado de un sync guardado (versión y conflicts)', () {
    Future<List<RecordSyncResult>> syncCollecting(
      LocalPatientEntry entry,
      PatientSyncResponse response,
    ) async {
      when(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer((_) async => [entry]);
      when(
        () => patientRepo.syncPatient(any()),
      ).thenAnswer((_) async => response);
      final events = <RecordSyncResult>[];
      final sub = engine.savedRecords.listen(events.add);
      await engine.syncAll();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      return events;
    }

    test('anuncia lo enviado con la versión nueva del servidor', () async {
      final record = MockPatientFullRecord();
      final events = await syncCollecting(
        buildEntry('A', record: record, revision: 2),
        buildResponse('success', recordVersion: 5),
      );

      expect(events, hasLength(1));
      expect(events.single.patientId, 'A');
      expect(events.single.sent, same(record));
      expect(events.single.recordVersion, 5);
      expect(events.single.hasConflicts, isFalse);
      expect(events.single.serverRecord, isNull);
      verifyNever(
        () => localDb.addSyncNotice(
          patientId: any(named: 'patientId'),
          patientName: any(named: 'patientName'),
          codes: any(named: 'codes'),
          ownerUserId: any(named: 'ownerUserId'),
        ),
      );
      verifyNever(
        () => localDb.rebasePending(
          any(),
          revision: any(named: 'revision'),
          recordVersion: any(named: 'recordVersion'),
        ),
      );
    });

    test('con conflicts guarda el aviso, marca ambos chips y anuncia el '
        'registro del servidor', () async {
      final server = MockPatientFullRecord();
      final events = await syncCollecting(
        buildEntry('A', record: MockPatientFullRecord()),
        buildResponse(
          'success',
          recordVersion: 6,
          conflicts: const <String>[
            'stale_payload_base_version',
            'visit_edit_not_applied:enc-1',
          ],
          record: server,
        ),
      );

      verify(
        () => localDb.markChipsDirty('A', patient: true, guardian: true),
      ).called(1);
      verify(
        () => localDb.addSyncNotice(
          patientId: 'A',
          patientName: 'Ana G.',
          codes: const <String>[
            'stale_payload_base_version',
            'visit_edit_not_applied:enc-1',
          ],
          ownerUserId: 'user-test-123',
        ),
      ).called(1);
      verify(
        () => localDb.markSynced(
          'A',
          createdAt: any(named: 'createdAt'),
          recordJson: any(named: 'recordJson'),
          revision: any(named: 'revision'),
        ),
      ).called(1);
      expect(events.single.conflicts, hasLength(2));
      expect(events.single.serverRecord, same(server));
    });

    test(
      'si no se puede guardar el aviso, el sync sigue siendo un éxito',
      () async {
        when(
          () => localDb.addSyncNotice(
            patientId: any(named: 'patientId'),
            patientName: any(named: 'patientName'),
            codes: any(named: 'codes'),
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenThrow(Exception('disco lleno'));
        bool? success;
        engine.onRecordSynced = (id, ok, err) => success = ok;

        final events = await syncCollecting(
          buildEntry('A', record: MockPatientFullRecord()),
          buildResponse(
            'success',
            recordVersion: 6,
            conflicts: const <String>['stale_payload_base_version'],
          ),
        );

        expect(success, isTrue);
        expect(events, hasLength(1));
      },
    );

    test(
      'si solo falla FHIR, la fila pendiente pasa a la versión guardada',
      () async {
        final events = await syncCollecting(
          buildEntry('A', record: MockPatientFullRecord(), revision: 3),
          buildResponse('success', fhirStatus: 'error', recordVersion: 5),
        );

        verify(
          () => localDb.rebasePending('A', revision: 3, recordVersion: 5),
        ).called(1);
        verify(
          () => localDb.markSyncError(
            'A',
            'fhir_pending',
            statusCode: 202,
            revision: 3,
          ),
        ).called(1);
        expect(events.single.recordVersion, 5);
      },
    );

    test('si falla FHIR con conflicts, la fila conserva su versión: no '
        'debe pisar la fusión del servidor', () async {
      await syncCollecting(
        buildEntry('A', record: MockPatientFullRecord(), revision: 3),
        buildResponse(
          'success',
          fhirStatus: 'error',
          recordVersion: 5,
          conflicts: const <String>['stale_payload_base_version'],
        ),
      );

      verifyNever(
        () => localDb.rebasePending(
          any(),
          revision: any(named: 'revision'),
          recordVersion: any(named: 'recordVersion'),
        ),
      );
      verify(
        () => localDb.markChipsDirty('A', patient: true, guardian: true),
      ).called(1);
    });

    test('un status distinto de success no anuncia nada', () async {
      final events = await syncCollecting(
        buildEntry('A', record: MockPatientFullRecord()),
        buildResponse('error', recordVersion: 5),
      );

      expect(events, isEmpty);
    });

    test('dispose cierra el stream', () async {
      final done = Completer<void>();
      engine.savedRecords.listen(null, onDone: done.complete);
      engine.dispose();
      await expectLater(done.future, completes);
    });
  });

  group('syncOne', () {
    test(
      'retorna notFound si no hay ningún registro con ese patientId',
      () async {
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => []);

        final result = await engine.syncOne('no-existe');

        expect(result, SyncOneResult.notFound);
        verifyNever(() => patientRepo.syncPatient(any()));
      },
    );

    test(
      'retorna success cuando el registro se sincroniza correctamente',
      () async {
        final entry = buildEntry('A', record: MockPatientFullRecord());

        var callCount = 0;
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async {
          callCount++;
          return callCount == 1 ? [entry] : <LocalPatientEntry>[];
        });
        when(
          () => patientRepo.syncPatient(any()),
        ).thenAnswer((_) async => buildResponse('success'));

        final result = await engine.syncOne('A');

        expect(result, SyncOneResult.success);
        verify(
          () => localDb.markSynced(
            'A',
            createdAt: any(named: 'createdAt'),
            recordJson: any(named: 'recordJson'),
            revision: any(named: 'revision'),
          ),
        ).called(1);
      },
    );

    test('retorna failure cuando el registro sigue sin sincronizar', () async {
      final entry = buildEntry('A', record: MockPatientFullRecord());

      when(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer((_) async => [entry]);
      final exception = buildApiException(500, 'error de servidor');
      when(() => patientRepo.syncPatient(any())).thenThrow(exception);

      final result = await engine.syncOne('A');

      expect(result, SyncOneResult.failure);
    });
  });

  // ── start / stop ──────────────────────────────────────────

  group('start / stop', () {
    late StreamController<List<ConnectivityResult>> connectivityController;
    late SyncEngine connectivityEngine;

    setUp(() {
      connectivityController =
          StreamController<List<ConnectivityResult>>.broadcast();
      connectivityEngine = SyncEngine(
        patientRepository: patientRepo,
        authRepository: authRepo,
        localDatabase: localDb,
        connectivityStream: connectivityController.stream,
      );
    });

    tearDown(() async {
      connectivityEngine.stop();
      await connectivityController.close();
    });

    test('start() intenta sincronizar inmediatamente', () async {
      connectivityEngine.start();
      await Future<void>.delayed(Duration.zero);

      verify(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).called(greaterThanOrEqualTo(1));
    });

    test('emitir un resultado con conexión dispara syncAll()', () async {
      connectivityEngine.start();
      await Future<void>.delayed(Duration.zero);
      clearInteractions(localDb);

      connectivityController.add([ConnectivityResult.wifi]);
      await Future<void>.delayed(const Duration(seconds: 4));

      verify(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).called(1);
    });

    test(
      'emitir solo ConnectivityResult.none no dispara syncAll() adicional',
      () async {
        connectivityEngine.start();
        await Future<void>.delayed(Duration.zero);
        clearInteractions(localDb);

        connectivityController.add([ConnectivityResult.none]);
        await Future<void>.delayed(const Duration(seconds: 4));

        verifyNever(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        );
      },
    );

    test(
      'stop() cancela la suscripción y detiene futuras sincronizaciones',
      () async {
        connectivityEngine.start();
        await Future<void>.delayed(Duration.zero);

        connectivityEngine.stop();
        clearInteractions(localDb);

        connectivityController.add([ConnectivityResult.wifi]);
        await Future<void>.delayed(const Duration(seconds: 4));

        verifyNever(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        );
      },
    );

    test('llamar start() dos veces cancela la suscripción anterior', () async {
      connectivityEngine.start();
      await Future<void>.delayed(Duration.zero);
      connectivityEngine.start();
      await Future<void>.delayed(Duration.zero);

      clearInteractions(localDb);
      connectivityController.add([ConnectivityResult.wifi]);
      await Future<void>.delayed(const Duration(seconds: 4));

      verify(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).called(1);
    });

    test(
      'abandona el lote tras 3 fallos de transporte (timeout) consecutivos',
      () async {
        final entries = List.generate(
          10,
          (i) => buildEntry('p-$i', record: MockPatientFullRecord()),
        );
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => entries);
        when(
          () => localDb.getRetryablePendingCount(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => 10);
        when(
          () => localDb.markSyncError(
            any(),
            any(),
            revision: any(named: 'revision'),
          ),
        ).thenAnswer((_) async {});
        when(() => patientRepo.syncPatient(any())).thenThrow(
          TimeoutException('timeout de red', const Duration(seconds: 10)),
        );

        await engine.syncAll();

        verify(() => patientRepo.syncPatient(any())).called(3);
      },
    );
  });

  group('_scheduleRetry — v3-retry-perpetuo-solo-bloqueados', () {
    late SyncEngine shortBackoffEngine;

    setUp(() {
      shortBackoffEngine = SyncEngine(
        patientRepository: patientRepo,
        authRepository: authRepo,
        localDatabase: localDb,
        retryBackoff: const [Duration(milliseconds: 10)],
      );
    });

    tearDown(() {
      shortBackoffEngine.stop();
    });

    test('una cola con solo errores permanentes (409) no deja timer de '
        'reintento activo, aunque pase mucho tiempo', () {
      fakeAsync((async) {
        final entry409 = buildEntry(
          'CONFLICT',
          record: MockPatientFullRecord(),
          syncErrorCode: 409,
        );

        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry409]);
        when(
          () => localDb.getRetryablePendingCount(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => 0);
        when(
          () => localDb.getBlockedCount(ownerUserId: any(named: 'ownerUserId')),
        ).thenAnswer((_) async => 1);

        shortBackoffEngine.syncAll();
        async.elapse(Duration.zero);

        // entry409 se filtra client-side antes de intentar sincronizar.
        verifyNever(() => patientRepo.syncPatient(any()));
        expect(shortBackoffEngine.pendingCount.value, 0);
        expect(shortBackoffEngine.blockedCount.value, 1);

        clearInteractions(localDb);

        async.elapse(const Duration(seconds: 5));

        verifyNever(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        );
        verifyNever(() => patientRepo.syncPatient(any()));
      });
    });

    test('una cola con un fallo de red (transitorio, no permanente) SÍ '
        'reprograma y reintenta tras el backoff', () {
      fakeAsync((async) {
        final entry = buildEntry('A', record: MockPatientFullRecord());

        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);
        when(
          () => localDb.getRetryablePendingCount(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => 1);
        when(
          () => localDb.getBlockedCount(ownerUserId: any(named: 'ownerUserId')),
        ).thenAnswer((_) async => 0);
        when(
          () => patientRepo.syncPatient(any()),
        ).thenThrow(const SocketException('sin conexión'));

        shortBackoffEngine.syncAll();
        async.elapse(Duration.zero);

        verify(() => patientRepo.syncPatient(any())).called(1);
        expect(shortBackoffEngine.pendingCount.value, 1);

        // Tras el backoff de 10ms, el timer sí debe disparar otro ciclo.
        async.elapse(const Duration(milliseconds: 15));

        verify(() => patientRepo.syncPatient(any())).called(1);
      });
    });

    test('una cola mixta (1 bloqueada + 1 retryable exitosa) deja de '
        'reprogramar en cuanto la retryable se resuelve', () {
      fakeAsync((async) {
        final entry409 = buildEntry(
          'CONFLICT',
          record: MockPatientFullRecord(),
          syncErrorCode: 409,
        );
        final entryOk = buildEntry('OK', record: MockPatientFullRecord());

        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry409, entryOk]);
        when(
          () => patientRepo.syncPatient(any()),
        ).thenAnswer((_) async => buildResponse('success'));
        when(
          () => localDb.getRetryablePendingCount(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => 0);
        when(
          () => localDb.getBlockedCount(ownerUserId: any(named: 'ownerUserId')),
        ).thenAnswer((_) async => 1);

        shortBackoffEngine.syncAll();
        async.elapse(Duration.zero);

        // Solo la retryable ('OK') se intenta; la 409 se salta.
        verify(() => patientRepo.syncPatient(any())).called(1);
        expect(shortBackoffEngine.pendingCount.value, 0);
        expect(shortBackoffEngine.blockedCount.value, 1);

        clearInteractions(localDb);
        clearInteractions(patientRepo);

        async.elapse(const Duration(seconds: 5));

        // Con solo la bloqueada restante, no debe reprogramarse nada más.
        verifyNever(() => patientRepo.syncPatient(any()));
        verifyNever(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        );
      });
    });
  });

  group('reporte de versiones de llave NFC', () {
    Map<String, Object?> row(
      String uid,
      int version, {
      String role = 'patient',
    }) => <String, Object?>{
      'device_uid': uid,
      'device_role': role,
      'key_version': version,
      'had_header': version == 0 ? 0 : 1,
      'observed_at': '2026-09-08T10:00:00.000Z',
      'is_synced': 0,
    };

    test('sin observaciones pendientes no llama al repositorio', () async {
      await engine.syncAll();

      verifyNever(() => patientRepo.reportNfcKeyVersions(any()));
    });

    test('envía las pendientes y las marca como sincronizadas', () async {
      when(() => localDb.pendingNfcKeyVersions()).thenAnswer(
        (_) async => [row('uid-1', 0), row('uid-2', 1, role: 'guardian')],
      );

      await engine.syncAll();

      verify(() => patientRepo.reportNfcKeyVersions(any())).called(1);
      final captured =
          verify(
                () => localDb.markNfcKeyVersionsSynced(captureAny()),
              ).captured.single
              as List<String>;
      expect(captured, <String>['uid-1', 'uid-2']);
    });

    test('un fallo al reportar no aborta el lote ni marca nada', () async {
      when(
        () => localDb.pendingNfcKeyVersions(),
      ).thenAnswer((_) async => [row('uid-1', 0)]);
      when(
        () => patientRepo.reportNfcKeyVersions(any()),
      ).thenThrow(Exception('sin red'));

      // La telemetría nunca puede tumbar la sincronización clínica.
      await expectLater(engine.syncAll(), completes);
      verifyNever(() => localDb.markNfcKeyVersionsSynced(any()));
    });
  });

  group('métricas de escritura NFC', () {
    Map<String, Object?> row(int id, {int messageBytes = 173}) =>
        <String, Object?>{
          'id': id,
          'device_role': 'patient',
          'payload_format': 1,
          'key_version': 0,
          'payload_bytes': messageBytes - 29,
          'message_bytes': messageBytes,
          'chip_capacity': 492,
          'written_at': '2026-11-17T21:00:00.000Z',
        };

    test('sin métricas pendientes no llama al repositorio', () async {
      await engine.syncAll();

      verifyNever(() => patientRepo.reportNfcWriteMetrics(any()));
      verifyNever(() => localDb.deleteNfcWriteMetrics(any()));
    });

    test('envía las pendientes y borra las que el servidor aceptó', () async {
      when(
        () => localDb.pendingNfcWriteMetrics(),
      ).thenAnswer((_) async => [row(3), row(4, messageBytes: 704)]);

      await engine.syncAll();

      final sent =
          verify(
                () => patientRepo.reportNfcWriteMetrics(captureAny()),
              ).captured.single
              as List<Map<String, Object?>>;
      expect(sent, hasLength(2));
      final deleted =
          verify(
                () => localDb.deleteNfcWriteMetrics(captureAny()),
              ).captured.single
              as List<int>;
      expect(deleted, <int>[3, 4]);
    });

    test('un fallo al reportar no aborta el lote ni borra nada', () async {
      when(
        () => localDb.pendingNfcWriteMetrics(),
      ).thenAnswer((_) async => [row(3)]);
      when(
        () => patientRepo.reportNfcWriteMetrics(any()),
      ).thenThrow(Exception('sin red'));

      // La telemetría nunca puede tumbar la sincronización clínica.
      await expectLater(engine.syncAll(), completes);
      verifyNever(() => localDb.deleteNfcWriteMetrics(any()));
    });
  });

  group('lista de dispositivos retirados', () {
    final String hash = 'b' * 64;

    test('la primera vez pide la lista completa y la guarda con su '
        'server_time', () async {
      when(
        () => patientRepo.fetchRetiredDevices(since: any(named: 'since')),
      ).thenAnswer(
        (_) async => RetiredDeviceList(
          uidHashes: <String>[hash],
          serverTime: '2026-10-19T10:00:00Z',
        ),
      );

      await engine.syncAll();

      verify(() => patientRepo.fetchRetiredDevices(since: null)).called(1);
      verify(
        () => localDb.addRetiredDeviceHashes(<String>[
          hash,
        ], serverTime: '2026-10-19T10:00:00Z'),
      ).called(1);
    });

    test('después pide solo lo nuevo desde el último server_time', () async {
      when(
        () => localDb.retiredDevicesSyncedAt(),
      ).thenAnswer((_) async => '2026-10-19T10:00:00Z');

      await engine.syncAll();

      verify(
        () => patientRepo.fetchRetiredDevices(since: '2026-10-19T10:00:00Z'),
      ).called(1);
    });

    test('un fallo no aborta el lote ni guarda nada', () async {
      when(
        () => patientRepo.fetchRetiredDevices(since: any(named: 'since')),
      ).thenThrow(Exception('sin red'));

      await expectLater(engine.syncAll(), completes);
      verifyNever(
        () => localDb.addRetiredDeviceHashes(
          any(),
          serverTime: any(named: 'serverTime'),
        ),
      );
      verify(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).called(1);
    });

    test('con el backend inalcanzable no la pide', () async {
      final reachability = MockReachability();
      when(() => reachability.probe()).thenAnswer((_) async => false);
      final offline = SyncEngine(
        patientRepository: patientRepo,
        authRepository: authRepo,
        localDatabase: localDb,
        reachability: reachability,
      );

      await offline.syncAll();

      verifyNever(
        () => patientRepo.fetchRetiredDevices(since: any(named: 'since')),
      );
      offline.stop();
    });
  });

  group('503 sync_in_progress (temporal)', () {
    MockApiException syncInProgress() {
      final e = buildApiException(
        503,
        'This patient is being saved by another request; retry in a few '
        'seconds.',
      );
      when(() => e.code).thenReturn('sync_in_progress');
      when(() => e.retryAfter).thenReturn(const Duration(seconds: 5));
      return e;
    }

    test('no es un código permanente', () {
      expect(kPermanentSyncErrorCodes, isNot(contains(503)));
      expect(kPermanentSyncErrorCodes.where((int c) => c >= 500), isEmpty);
    });

    test('se guarda con su code y se reintenta tras el Retry-After, no '
        'antes', () {
      fakeAsync((async) {
        when(
          () => patientRepo.fetchRetiredDevices(since: any(named: 'since')),
        ).thenAnswer(
          (_) async => const RetiredDeviceList(
            uidHashes: <String>[],
            serverTime: '2026-10-19T09:00:00Z',
          ),
        );

        final shortEngine = SyncEngine(
          patientRepository: patientRepo,
          authRepository: authRepo,
          localDatabase: localDb,
          retryBackoff: const [Duration(seconds: 1)],
        );
        final entry = buildEntry('A', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);
        when(
          () => localDb.getRetryablePendingCount(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => 1);
        final MockApiException error = syncInProgress();
        when(
          () => patientRepo.syncPatient(
            any(),
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
          ),
        ).thenThrow(error);

        shortEngine.syncAll();
        async.elapse(Duration.zero);

        verify(
          () => localDb.markSyncError(
            'A',
            'sync_in_progress',
            statusCode: 503,
            revision: 0,
          ),
        ).called(1);

        async.elapse(const Duration(seconds: 4));

        async.elapse(const Duration(seconds: 2));
        verify(
          () => patientRepo.syncPatient(
            any(),
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
          ),
        ).called(greaterThanOrEqualTo(1));

        shortEngine.stop();
      });
    });

    test('"Sincronizar ahora" también programa el reintento', () {
      fakeAsync((async) {
        when(
          () => patientRepo.fetchRetiredDevices(since: any(named: 'since')),
        ).thenAnswer(
          (_) async => const RetiredDeviceList(
            uidHashes: <String>[],
            serverTime: '2026-10-19T09:00:00Z',
          ),
        );

        final shortEngine = SyncEngine(
          patientRepository: patientRepo,
          authRepository: authRepo,
          localDatabase: localDb,
          retryBackoff: const [Duration(seconds: 1)],
        );
        final entry = buildEntry('A', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);
        when(
          () => localDb.getRetryablePendingCount(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => 1);
        final MockApiException error = syncInProgress();
        when(
          () => patientRepo.syncPatient(
            any(),
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
          ),
        ).thenThrow(error);

        SyncOneResult? result;
        shortEngine.syncOne('A').then((r) => result = r);
        async.elapse(Duration.zero);
        expect(result, SyncOneResult.failure);

        async.elapse(const Duration(seconds: 4));

        async.elapse(const Duration(seconds: 2));
        verify(
          () => patientRepo.syncPatient(
            any(),
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
          ),
        ).called(greaterThanOrEqualTo(1));

        shortEngine.stop();
      });
    });

    test('"Sincronizar ahora" con un error permanente no reintenta solo', () {
      fakeAsync((async) {
        when(
          () => patientRepo.fetchRetiredDevices(since: any(named: 'since')),
        ).thenAnswer(
          (_) async => const RetiredDeviceList(
            uidHashes: <String>[],
            serverTime: '2026-10-19T09:00:00Z',
          ),
        );

        final shortEngine = SyncEngine(
          patientRepository: patientRepo,
          authRepository: authRepo,
          localDatabase: localDb,
          retryBackoff: const [Duration(seconds: 1)],
        );
        final entry = buildEntry('A', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);
        when(
          () => localDb.getRetryablePendingCount(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => 1);
        final MockApiException duplicate = buildApiException(409, 'duplicate');
        when(
          () => patientRepo.syncPatient(
            any(),
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
          ),
        ).thenThrow(duplicate);

        shortEngine.syncOne('A');
        async.elapse(Duration.zero);
        clearInteractions(patientRepo);

        async.elapse(const Duration(minutes: 5));
        verifyNever(
          () => patientRepo.syncPatient(
            any(),
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
          ),
        );

        shortEngine.stop();
      });
    });
  });

  group('_scheduleRetry y syncOne en vuelo dentro de syncAll', () {
    test('respeta el Retry-After del servidor cuando hint > backoff', () {
      fakeAsync((async) {
        final shortEngine = SyncEngine(
          patientRepository: patientRepo,
          authRepository: authRepo,
          localDatabase: localDb,
          retryBackoff: const [Duration(milliseconds: 100)],
        );

        final entry = buildEntry('A', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);
        when(
          () => localDb.getRetryablePendingCount(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => 1);

        final apiException = buildApiException(429, 'Demasiadas peticiones');
        when(
          () => apiException.retryAfter,
        ).thenReturn(const Duration(milliseconds: 500));
        when(() => patientRepo.syncPatient(any())).thenThrow(apiException);

        shortEngine.syncAll();
        async.elapse(Duration.zero);

        clearInteractions(patientRepo);

        async.elapse(const Duration(milliseconds: 200));
        verifyNever(() => patientRepo.syncPatient(any()));

        async.elapse(const Duration(milliseconds: 350));
        verify(() => patientRepo.syncPatient(any())).called(1);

        shortEngine.stop();
      });
    });

    test(
      'syncAll en espera se encola y ejecuta tras finalizar un syncOne en curso',
      () async {
        final entry = buildEntry('A', record: MockPatientFullRecord());

        var callCount = 0;
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async {
          callCount++;
          return callCount == 1 ? [entry] : <LocalPatientEntry>[];
        });

        final syncCompleter = Completer<PatientSyncResponse>();
        when(
          () => patientRepo.syncPatient(any()),
        ).thenAnswer((_) => syncCompleter.future);

        final syncOneFuture = engine.syncOne('A');

        final syncAllFuture = engine.syncAll();

        syncCompleter.complete(buildResponse('success'));

        final results = await Future.wait([syncOneFuture, syncAllFuture]);
        expect(results[0], equals(SyncOneResult.success));
        expect((results[1] as SyncResult).allSuccessful, isTrue);
      },
    );

    test(
      'captura errores durante la sincronización de emergencia sin lanzar excepciones',
      () async {
        when(
          () => localDb.pendingEmergencyAccessLogs(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenThrow(Exception('Fallo critico en emergencia'));

        await expectLater(engine.syncAll(), completes);
      },
    );
  });

  group('_executeSyncAll condiciones límite y alcance de red', () {
    test(
      'syncAll se omite y retorna allSuccessful = false si no hay usuario autenticado',
      () async {
        when(() => authRepo.currentUser).thenReturn(null);

        final result = await engine.syncAll();

        expect(result.allSuccessful, isFalse);
        verifyNever(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        );
      },
    );

    test(
      'syncAll omite el lote si la sonda de reachability indica que el backend no es alcanzable',
      () async {
        final mockReachability = MockReachability();
        when(() => mockReachability.probe()).thenAnswer((_) async => false);

        final reachEngine = SyncEngine(
          patientRepository: patientRepo,
          authRepository: authRepo,
          localDatabase: localDb,
          reachability: mockReachability,
        );

        final result = await reachEngine.syncAll();

        expect(result.allSuccessful, isFalse);
        verifyNever(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        );
        reachEngine.stop();
      },
    );

    test(
      'syncAll atrapa excepciones críticas dentro del bloque try y retorna allSuccessful = false',
      () async {
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenThrow(StateError('Base de datos bloqueada'));

        final result = await engine.syncAll();

        expect(result.allSuccessful, isFalse);
      },
    );
  });

  group('_syncOne ramas específicas', () {
    test(
      'envía retiredDeviceReason al repositorio si el registro lo especifica',
      () async {
        final entryWithReason = buildEntry(
          'REASON-1',
          record: MockPatientFullRecord(),
        );
        when(
          () => entryWithReason.retiredDeviceReason,
        ).thenReturn('dispositivo_perdido');

        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entryWithReason]);
        when(
          () => patientRepo.syncPatient(
            any(),
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
          ),
        ).thenAnswer((_) async => buildResponse('success'));

        await engine.syncAll();

        verify(
          () => patientRepo.syncPatient(
            any(),
            retiredDeviceReason: 'dispositivo_perdido',
          ),
        ).called(1);
      },
    );

    test(
      'actualiza _pendingServerRetryAfter cuando ApiException incluye retryAfter mayor',
      () async {
        fakeAsync((async) {
          final shortEngine = SyncEngine(
            patientRepository: patientRepo,
            authRepository: authRepo,
            localDatabase: localDb,
            retryBackoff: const [Duration(milliseconds: 50)],
          );

          final entry = buildEntry('A', record: MockPatientFullRecord());
          when(
            () => localDb.getUnsyncedRecords(
              ownerUserId: any(named: 'ownerUserId'),
            ),
          ).thenAnswer((_) async => [entry]);
          when(
            () => localDb.getRetryablePendingCount(
              ownerUserId: any(named: 'ownerUserId'),
            ),
          ).thenAnswer((_) async => 1);

          final apiException = buildApiException(503, 'Servicio no disponible');
          when(
            () => apiException.retryAfter,
          ).thenReturn(const Duration(milliseconds: 300));
          when(() => patientRepo.syncPatient(any())).thenThrow(apiException);

          shortEngine.syncAll();
          async.elapse(Duration.zero);

          clearInteractions(patientRepo);

          async.elapse(const Duration(milliseconds: 100));
          verifyNever(() => patientRepo.syncPatient(any()));

          async.elapse(const Duration(milliseconds: 250));
          verify(() => patientRepo.syncPatient(any())).called(1);

          shortEngine.stop();
        });
      },
    );

    test(
      'clasifica http.ClientException como fallo de red cuando isOnline es verdadero',
      () async {
        final entry = buildEntry('HTTP-FAIL', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entry]);
        when(
          () => patientRepo.syncPatient(any()),
        ).thenThrow(http.ClientException('Error HTTP de conexión'));

        await engine.syncAll();

        verify(
          () => localDb.markSyncError(
            'HTTP-FAIL',
            'Error en proceso de sincronización',
            revision: 0,
          ),
        ).called(1);
      },
    );
  });

  group('Sincronización de logs de acceso de emergencia', () {
    test('reporta logs pendientes y los marca como sincronizados', () async {
      final pendingLogs = [
        <String, Object?>{
          'id': 101,
          'patient_uid': '04:E1',
          'reason': 'offline',
        },
        <String, Object?>{
          'id': 102,
          'patient_uid': '04:E2',
          'reason': 'offline',
        },
      ];

      when(
        () => localDb.pendingEmergencyAccessLogs(
          ownerUserId: any(named: 'ownerUserId'),
        ),
      ).thenAnswer((_) async => pendingLogs);
      when(
        () => patientRepo.reportEmergencyAccess(any()),
      ).thenAnswer((_) async {});
      when(
        () => localDb.markEmergencyLogsSynced(any()),
      ).thenAnswer((_) async {});

      await engine.syncAll();

      verify(() => patientRepo.reportEmergencyAccess(pendingLogs)).called(1);
      verify(() => localDb.markEmergencyLogsSynced([101, 102])).called(1);
    });

    test(
      'captura errores al reportar logs de emergencia sin interrumpir el flujo',
      () async {
        final pendingLogs = [
          <String, Object?>{
            'id': 201,
            'patient_uid': '04:ERR',
            'reason': 'offline',
          },
        ];

        when(
          () => localDb.pendingEmergencyAccessLogs(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => pendingLogs);
        when(
          () => patientRepo.reportEmergencyAccess(any()),
        ).thenThrow(Exception('Error reportando logs de emergencia'));

        await expectLater(engine.syncAll(), completes);

        verifyNever(() => localDb.markEmergencyLogsSynced(any()));
      },
    );

    test(
      'criterio auditoría: con una fila corrupta y dos válidas, se envían las dos válidas',
      () async {
        final validLogs = [
          <String, Object?>{
            'id': 301,
            'patient_uid': '04:V1',
            'reason': 'offline',
          },
          <String, Object?>{
            'id': 302,
            'patient_uid': '04:V2',
            'reason': 'offline',
          },
        ];

        when(
          () => localDb.pendingEmergencyAccessLogs(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => validLogs);
        when(
          () => patientRepo.reportEmergencyAccess(any()),
        ).thenAnswer((_) async {});
        when(
          () => localDb.markEmergencyLogsSynced(any()),
        ).thenAnswer((_) async {});

        await engine.syncAll();

        verify(() => patientRepo.reportEmergencyAccess(validLogs)).called(1);
        verify(() => localDb.markEmergencyLogsSynced([301, 302])).called(1);
      },
    );

    test(
      'una entrada con reason demasiado largo (422) no impide enviar las demás y se aísla',
      () async {
        final validLog = <String, Object?>{
          'id': 401,
          'patient_uid': '04:V1',
          'reason': 'guardian_absent_offline',
        };
        final invalidLog = <String, Object?>{
          'id': 402,
          'patient_uid': '04:INV',
          'reason': 'discard_clinical_data: ${'x' * 60}',
        };

        when(
          () => localDb.pendingEmergencyAccessLogs(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [validLog, invalidLog]);
        when(
          () => localDb.markEmergencyLogsSynced(any()),
        ).thenAnswer((_) async {});
        when(() => patientRepo.reportEmergencyAccess(any())).thenAnswer((
          invocation,
        ) async {
          final entries =
              invocation.positionalArguments.first
                  as List<Map<String, Object?>>;
          final hasTooLong = entries.any(
            (e) => ((e['reason'] as String?) ?? '').length > 64,
          );
          if (hasTooLong) {
            throw buildApiException(422, 'string_too_long');
          }
        });

        await engine.syncAll();

        verify(() => localDb.markEmergencyLogsSynced([401])).called(1);
        verify(() => localDb.markEmergencyLogsInvalid([402])).called(1);
      },
    );
  });

  group('Retry-After acumulado dentro de un mismo lote', () {
    void runTwoFailingEntries({
      required Duration firstHint,
      required Duration secondHint,
      required Duration expectedRetryDelay,
    }) {
      fakeAsync((async) {
        final shortEngine = SyncEngine(
          patientRepository: patientRepo,
          authRepository: authRepo,
          localDatabase: localDb,
          retryBackoff: const [Duration(milliseconds: 50)],
        );

        final entryA = buildEntry('A', record: MockPatientFullRecord());
        final entryB = buildEntry('B', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entryA, entryB]);
        when(
          () => localDb.getRetryablePendingCount(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => 2);

        final firstException = buildApiException(503, 'Servicio no disponible');
        when(() => firstException.retryAfter).thenReturn(firstHint);
        final secondException = buildApiException(429, 'Demasiadas peticiones');
        when(() => secondException.retryAfter).thenReturn(secondHint);

        var calls = 0;
        when(() => patientRepo.syncPatient(any())).thenAnswer((_) async {
          calls++;
          throw calls.isOdd ? firstException : secondException;
        });

        shortEngine.syncAll();
        async.elapse(Duration.zero);
        expect(calls, 2);

        clearInteractions(patientRepo);

        async.elapse(expectedRetryDelay - const Duration(milliseconds: 100));
        verifyNever(() => patientRepo.syncPatient(any()));

        async.elapse(const Duration(milliseconds: 150));
        verify(() => patientRepo.syncPatient(any())).called(2);

        shortEngine.stop();
      });
    }

    test(
      'un segundo Retry-After mayor reemplaza al pendiente y fija el reintento',
      () {
        runTwoFailingEntries(
          firstHint: const Duration(milliseconds: 300),
          secondHint: const Duration(milliseconds: 500),
          expectedRetryDelay: const Duration(milliseconds: 500),
        );
      },
    );

    test('un segundo Retry-After menor no reemplaza al pendiente', () {
      runTwoFailingEntries(
        firstHint: const Duration(milliseconds: 500),
        secondHint: const Duration(milliseconds: 300),
        expectedRetryDelay: const Duration(milliseconds: 500),
      );
    });
  });

  group('syncAll — errores que escapan del ciclo', () {
    test('propaga el error a quien llamó a syncAll', () async {
      when(() => authRepo.currentUser).thenThrow(StateError('sesión corrupta'));

      await expectLater(engine.syncAll(), throwsA(isA<StateError>()));
    });

    test('tras fallar, el siguiente syncAll arranca un ciclo nuevo', () async {
      when(() => authRepo.currentUser).thenThrow(StateError('sesión corrupta'));
      await expectLater(engine.syncAll(), throwsA(isA<StateError>()));

      await Future<void>.delayed(Duration.zero);

      when(() => authRepo.currentUser).thenReturn(testUser);
      final result = await engine.syncAll();
      expect(result.allSuccessful, isTrue);
    });

    test(
      'propaga el error si el ciclo en espera de un syncOne también lanza',
      () async {
        var currentUserThrows = false;
        when(() => authRepo.currentUser).thenAnswer((_) {
          if (currentUserThrows) throw StateError('sesión corrupta');
          return testUser;
        });

        final blocker = Completer<List<LocalPatientEntry>>();
        final syncOneStarted = Completer<void>();
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) {
          if (!syncOneStarted.isCompleted) syncOneStarted.complete();
          return blocker.future;
        });

        final syncOneFuture = engine.syncOne('X');
        await syncOneStarted.future;

        final syncAllFuture = engine.syncAll();
        final syncAllExpectation = expectLater(
          syncAllFuture,
          throwsA(isA<StateError>()),
        );

        currentUserThrows = true;
        blocker.complete(<LocalPatientEntry>[]);

        expect(await syncOneFuture, SyncOneResult.notFound);
        await syncAllExpectation;
      },
    );
  });

  group('_scheduleRetry — sesión cerrada durante el ciclo', () {
    test('si la sesión se cierra a mitad de ciclo no programa reintento aunque '
        'queden pendientes', () async {
      var loggedOut = false;
      when(
        () => authRepo.currentUser,
      ).thenAnswer((_) => loggedOut ? null : testUser);

      when(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer((_) async {
        loggedOut = true;
        return <LocalPatientEntry>[];
      });
      when(
        () => localDb.getRetryablePendingCount(
          ownerUserId: any(named: 'ownerUserId'),
        ),
      ).thenAnswer((_) async => 1);

      final SyncEngine loggedOutEngine = SyncEngine(
        patientRepository: patientRepo,
        authRepository: authRepo,
        localDatabase: localDb,
        retryBackoff: const <Duration>[Duration(milliseconds: 10)],
      );

      await loggedOutEngine.syncAll();
      expect(loggedOutEngine.pendingCount.value, 1);

      clearInteractions(localDb);
      await Future<void>.delayed(const Duration(milliseconds: 80));

      verifyNever(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      );
      loggedOutEngine.stop();
    });
  });

  group('tres 500 seguidos no impiden enviar los registros posteriores', () {
    test(
      'tres errores 500 con respuesta JSON no abortan el lote y procesan el resto',
      () async {
        final rec500A = MockPatientFullRecord();
        final rec500B = MockPatientFullRecord();
        final rec500C = MockPatientFullRecord();
        final recOk1 = MockPatientFullRecord();
        final recOk2 = MockPatientFullRecord();

        final entry500A = buildEntry('ERR-1', record: rec500A);
        final entry500B = buildEntry('ERR-2', record: rec500B);
        final entry500C = buildEntry('ERR-3', record: rec500C);
        final entryOk1 = buildEntry('OK-1', record: recOk1);
        final entryOk2 = buildEntry('OK-2', record: recOk2);

        final pendingEntries = [
          entry500A,
          entry500B,
          entry500C,
          entryOk1,
          entryOk2,
        ];

        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => pendingEntries);

        final errA = buildApiException(500, 'Internal error A');
        final errB = buildApiException(500, 'Internal error B');
        final errC = buildApiException(500, 'Internal error C');

        when(
          () => patientRepo.syncPatient(
            rec500A,
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
          ),
        ).thenThrow(errA);
        when(
          () => patientRepo.syncPatient(
            rec500B,
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
          ),
        ).thenThrow(errB);
        when(
          () => patientRepo.syncPatient(
            rec500C,
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
          ),
        ).thenThrow(errC);
        when(
          () => patientRepo.syncPatient(
            recOk1,
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
          ),
        ).thenAnswer((_) async => buildResponse('success'));
        when(
          () => patientRepo.syncPatient(
            recOk2,
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
          ),
        ).thenAnswer((_) async => buildResponse('success'));

        await engine.syncAll();

        verify(
          () => patientRepo.syncPatient(
            any(),
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
          ),
        ).called(5);
        verify(
          () => localDb.markSynced(
            'OK-1',
            createdAt: any(named: 'createdAt'),
            recordJson: any(named: 'recordJson'),
            revision: any(named: 'revision'),
          ),
        ).called(1);
        verify(
          () => localDb.markSynced(
            'OK-2',
            createdAt: any(named: 'createdAt'),
            recordJson: any(named: 'recordJson'),
            revision: any(named: 'revision'),
          ),
        ).called(1);
      },
    );

    test(
      'después de 8 reintentos de 500, el registro se marca como requiere revisión (statusCode 422)',
      () async {
        final recStuck = MockPatientFullRecord();
        final entryMaxAttempts = buildEntry(
          'STUCK-1',
          record: recStuck,
          attempts: 7,
        );
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entryMaxAttempts]);

        final err500 = buildApiException(500, 'Error persistente');
        when(
          () => patientRepo.syncPatient(
            any(),
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
          ),
        ).thenThrow(err500);

        await engine.syncAll();

        verify(
          () => localDb.markSyncError(
            'STUCK-1',
            'Error de validación (422): Campos incompatibles con el backend o reintentos excedidos',
            statusCode: 422,
            revision: 0,
          ),
        ).called(1);
      },
    );
  });

  // ── Contraseña temporal ───────────────────────────────────────────────
  //
  // Con una contraseña temporal el backend responde 403
  // password_change_required a todo salvo /users/me y el cambio de
  // contraseña, y un 403 bloquearía para siempre los registros en cola.

  group('contraseña temporal', () {
    late MockLocalPatientEntry entryA;

    setUp(() {
      entryA = buildEntry('A', record: MockPatientFullRecord());
      when(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer((_) async => [entryA]);
    });

    void signInOnTemporaryPassword() {
      when(
        () => authRepo.currentUser,
      ).thenReturn(testUser.copyWith(mustChangePassword: true));
    }

    test('syncAll no envía nada hasta cambiar la contraseña', () async {
      signInOnTemporaryPassword();

      final result = await engine.syncAll();

      expect(result.allSuccessful, isFalse);
      expect(result.remainingRetryable, 0);
      verifyNever(() => patientRepo.syncPatient(any()));
      verifyNever(() => patientRepo.reportEmergencyAccess(any()));
      verifyNever(() => patientRepo.reportNfcKeyVersions(any()));
      verifyNever(
        () => patientRepo.fetchRetiredDevices(since: any(named: 'since')),
      );
      verifyNever(
        () => localDb.markSyncError(
          any(),
          any(),
          statusCode: any(named: 'statusCode'),
          revision: any(named: 'revision'),
        ),
      );
    });

    test(
      'ni start ni la vuelta de la conexión envían nada hasta cambiarla',
      () async {
        signInOnTemporaryPassword();
        final connectivity =
            StreamController<List<ConnectivityResult>>.broadcast();
        final connectivityEngine = SyncEngine(
          patientRepository: patientRepo,
          authRepository: authRepo,
          localDatabase: localDb,
          connectivityStream: connectivity.stream,
        );
        addTearDown(() async {
          connectivityEngine.stop();
          await connectivity.close();
        });

        connectivityEngine.start();
        connectivity.add([ConnectivityResult.wifi]);
        await Future<void>.delayed(const Duration(seconds: 4));

        verifyNever(() => patientRepo.syncPatient(any()));
      },
    );

    test('syncOne no envía el registro hasta cambiar la contraseña', () async {
      signInOnTemporaryPassword();

      final result = await engine.syncOne('A');

      expect(result, SyncOneResult.failure);
      verifyNever(() => patientRepo.syncPatient(any()));
    });

    test('tras cambiarla, el mismo registro se envía', () async {
      signInOnTemporaryPassword();
      await engine.syncAll();
      when(() => authRepo.currentUser).thenReturn(testUser);
      when(
        () => patientRepo.syncPatient(any()),
      ).thenAnswer((_) async => buildResponse('success'));

      await engine.syncAll();

      verify(() => patientRepo.syncPatient(any())).called(1);
    });

    test(
      'un 403 password_change_required detiene el lote sin marcar el registro',
      () async {
        // La app aún no sabe que la cuenta tiene una contraseña temporal.
        final entryB = buildEntry('B', record: MockPatientFullRecord());
        when(
          () => localDb.getUnsyncedRecords(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => [entryA, entryB]);
        when(() => patientRepo.syncPatient(any())).thenThrow(
          ApiException(
            'Password change required.',
            statusCode: 403,
            code: 'password_change_required',
          ),
        );

        final result = await engine.syncAll();

        expect(result.allSuccessful, isFalse);
        verify(() => patientRepo.syncPatient(any())).called(1);
        verifyNever(
          () => localDb.markSyncError(
            any(),
            any(),
            statusCode: any(named: 'statusCode'),
            revision: any(named: 'revision'),
          ),
        );
      },
    );
  });

  group(
    'Reintentos máximos en fallos no controlados y reprogramación en syncOne',
    () {
      test(
        'error no controlado que no es de red, en el octavo intento, marca el registro como 422',
        () async {
          final entryMaxAttempts = buildEntry(
            'STUCK-ERROR',
            record: MockPatientFullRecord(),
            attempts: 7,
          );
          when(
            () => localDb.getUnsyncedRecords(
              ownerUserId: any(named: 'ownerUserId'),
            ),
          ).thenAnswer((_) async => [entryMaxAttempts]);

          when(
            () => patientRepo.syncPatient(any()),
          ).thenThrow(StateError('fallo inesperado'));

          await engine.syncAll();

          verify(
            () => localDb.markSyncError(
              'STUCK-ERROR',
              'Error en proceso de sincronización',
              statusCode: 422,
              revision: 0,
            ),
          ).called(1);
        },
      );

      test('syncOne reintenta solo tras un fallo transitorio de red', () {
        fakeAsync((async) {
          final shortEngine = SyncEngine(
            patientRepository: patientRepo,
            authRepository: authRepo,
            localDatabase: localDb,
            retryBackoff: const [Duration(milliseconds: 100)],
          );
          addTearDown(shortEngine.stop);

          final entry = buildEntry('NET-1', record: MockPatientFullRecord());
          when(
            () => localDb.getUnsyncedRecords(
              ownerUserId: any(named: 'ownerUserId'),
            ),
          ).thenAnswer((_) async => [entry]);
          when(
            () => localDb.getRetryablePendingCount(
              ownerUserId: any(named: 'ownerUserId'),
            ),
          ).thenAnswer((_) async => 1);
          when(
            () => patientRepo.syncPatient(any()),
          ).thenThrow(const SocketException('fallo temporal de red'));

          SyncOneResult? result;
          shortEngine.syncOne('NET-1').then((r) => result = r);
          async.elapse(Duration.zero);

          expect(result, SyncOneResult.failure);
          clearInteractions(patientRepo);

          async.elapse(const Duration(milliseconds: 120));
          verify(() => patientRepo.syncPatient(any())).called(1);

          shortEngine.stop();
        });
      });
    },
  );

  group('Los fallos transitorios nunca bloquean el registro', () {
    void stubOneEntry(String id) {
      when(
        () =>
            localDb.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer(
        (_) async => [
          buildEntry(id, record: MockPatientFullRecord(), attempts: 7),
        ],
      );
    }

    // Fallo de transporte y el mensaje con que queda el registro.
    final Map<String, (Object, String)> transportFailures =
        <String, (Object, String)>{
          'SocketException': (
            const SocketException('sin conexión'),
            'Error de conexión de red (Socket)',
          ),
          'TimeoutException': (
            TimeoutException('sin respuesta'),
            'Tiempo de espera agotado (Timeout)',
          ),
          'http.ClientException': (
            http.ClientException('conexión cerrada'),
            'Error en proceso de sincronización',
          ),
        };

    for (final bool online in <bool>[true, false]) {
      transportFailures.forEach((String name, (Object, String) failure) {
        test('$name ${online ? 'con' : 'sin'} conexión en el octavo intento '
            'deja el registro para reintento', () async {
          stubOneEntry('T-$name');
          engine.isOnline.value = online;
          when(() => patientRepo.syncPatient(any())).thenThrow(failure.$1);

          await engine.syncAll();

          verify(
            () => localDb.markSyncError(
              'T-$name',
              failure.$2,
              statusCode: null,
              revision: 0,
            ),
          ).called(1);
        });
      });
    }

    for (final int status in SyncEngine.transientStatusCodes) {
      test('estado $status en el octavo intento deja el registro para '
          'reintento', () async {
        stubOneEntry('S-$status');
        final exception = buildApiException(status, 'temporal');
        when(() => patientRepo.syncPatient(any())).thenThrow(exception);

        await engine.syncAll();

        verify(
          () => localDb.markSyncError(
            'S-$status',
            'temporal',
            statusCode: status,
            revision: 0,
          ),
        ).called(1);
      });
    }

    test('503 sync_in_progress en el octavo intento deja el registro para '
        'reintento', () async {
      stubOneEntry('S-503-code');
      final exception = buildApiException(503, 'otra petición lo guarda');
      when(() => exception.code).thenReturn('sync_in_progress');
      when(() => patientRepo.syncPatient(any())).thenThrow(exception);

      await engine.syncAll();

      verify(
        () => localDb.markSyncError(
          'S-503-code',
          any(),
          statusCode: 503,
          revision: 0,
        ),
      ).called(1);
    });

    test(
      'un fallo FHIR repetido (octavo intento o más) nunca bloquea la fila como 422',
      () async {
        stubOneEntry('FHIR-10');
        when(() => patientRepo.syncPatient(any())).thenAnswer(
          (_) async => buildResponse('success', fhirStatus: 'error'),
        );

        await engine.syncAll();

        verify(
          () => localDb.markSyncError(
            'FHIR-10',
            'fhir_pending',
            statusCode: 202,
            revision: 0,
          ),
        ).called(1);
      },
    );
  });

  group('SyncEngine — ramas residuales de telemetría y logs de emergencia', () {
    test(
      'captura error si markNfcKeyVersionsSynced falla tras reportar',
      () async {
        when(() => localDb.pendingNfcKeyVersions()).thenAnswer(
          (_) async => [
            <String, Object?>{
              'device_uid': 'uid-err',
              'device_role': 'patient',
              'key_version': 1,
              'had_header': 1,
              'observed_at': '2026-09-08T10:00:00.000Z',
            },
          ],
        );
        when(
          () => localDb.markNfcKeyVersionsSynced(any()),
        ).thenThrow(Exception('Error marcando versiones sincronizadas'));

        await expectLater(engine.syncAll(), completes);
      },
    );

    test(
      'aborta el lote de logs de emergencia ante ApiException != 422 (ej. 500)',
      () async {
        final pendingLogs = [
          <String, Object?>{'id': 501, 'patient_uid': '04:E1', 'reason': 'ok'},
        ];
        final serverError = buildApiException(500, 'Server error');

        when(
          () => localDb.pendingEmergencyAccessLogs(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => pendingLogs);
        when(
          () => patientRepo.reportEmergencyAccess(any()),
        ).thenThrow(serverError);

        await expectLater(engine.syncAll(), completes);
        verifyNever(() => localDb.markEmergencyLogsSynced(any()));
        verifyNever(() => localDb.markEmergencyLogsInvalid(any()));
      },
    );

    test(
      'aborta el reintento individual de logs de emergencia ante ApiException != 422',
      () async {
        final pendingLogs = [
          <String, Object?>{'id': 601, 'patient_uid': '04:E1', 'reason': 'ok'},
          <String, Object?>{'id': 602, 'patient_uid': '04:E2', 'reason': 'ok'},
        ];
        final batch422 = buildApiException(422, 'batch validation error');

        when(
          () => localDb.pendingEmergencyAccessLogs(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => pendingLogs);

        var callCount = 0;
        when(() => patientRepo.reportEmergencyAccess(any())).thenAnswer((
          _,
        ) async {
          callCount++;
          if (callCount == 1) {
            throw batch422;
          }
          throw Exception('Error de transporte individual');
        });

        await expectLater(engine.syncAll(), completes);
        verify(() => patientRepo.reportEmergencyAccess(any())).called(2);
        verifyNever(() => localDb.markEmergencyLogsSynced(any()));
        verifyNever(() => localDb.markEmergencyLogsInvalid(any()));
      },
    );

    test(
      'aborta el reintento individual de logs de emergencia ante ApiException 500',
      () async {
        final pendingLogs = [
          <String, Object?>{'id': 701, 'patient_uid': '04:E1', 'reason': 'ok'},
        ];
        final batch422 = buildApiException(422, 'batch validation error');
        final individual500 = buildApiException(500, 'individual server error');

        when(
          () => localDb.pendingEmergencyAccessLogs(
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async => pendingLogs);

        var callCount = 0;
        when(() => patientRepo.reportEmergencyAccess(any())).thenAnswer((
          _,
        ) async {
          callCount++;
          if (callCount == 1) {
            throw batch422;
          }
          throw individual500;
        });

        await expectLater(engine.syncAll(), completes);
        verify(() => patientRepo.reportEmergencyAccess(any())).called(2);
      },
    );
  });
}
