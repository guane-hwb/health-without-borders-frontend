// test/unit/patient_repository_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:health_without_borders_frontend/src/core/network/api_client.dart';
import 'package:health_without_borders_frontend/src/core/network/api_error_codes.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/auth_repository.dart';
import 'package:health_without_borders_frontend/src/features/nfc/data/patient_repository.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';

// ─────────────────────────────────────────────────────────────────────────
// Mocks
// ─────────────────────────────────────────────────────────────────────────
class MockApiClient extends Mock implements ApiClient {}

class MockAuthRepository extends Mock implements AuthRepository {}

class _FakePatientFullRecord implements PatientFullRecord {
  const _FakePatientFullRecord(this._json);
  final Map<String, dynamic> _json;

  @override
  Map<String, dynamic> toJson() => _json;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() {
    registerFallbackValue(const Duration(seconds: 1));
  });

  late MockApiClient apiClient;
  late MockAuthRepository authRepository;
  late PatientRepository repository;

  const String fakeToken = 'fake-jwt-token';
  final Map<String, String> expectedAuthHeader = <String, String>{
    'Authorization': 'Bearer $fakeToken',
  };

  setUp(() {
    apiClient = MockApiClient();
    authRepository = MockAuthRepository();
    repository = PatientRepository(
      apiClient: apiClient,
      authRepository: authRepository,
    );

    when(
      () => authRepository.getAccessToken(),
    ).thenAnswer((_) async => fakeToken);
  });

  group('syncPatient', () {
    test('POSTs to /api/v1/patients/sync with auth header and returns '
        'PatientSyncResponse on success (201)', () async {
      final record = const _FakePatientFullRecord(<String, dynamic>{
        'last_name': 'Gomez',
      });

      final Map<String, dynamic> responseJson = <String, dynamic>{
        'id': 'patient-001',
        'status': 'synced',
      };

      when(
        () => apiClient.postJson(
          path: any(named: 'path'),
          body: any(named: 'body'),
          headers: any(named: 'headers'),
          timeout: any(named: 'timeout'),
        ),
      ).thenAnswer((_) async => responseJson);

      final result = await repository.syncPatient(record as PatientFullRecord);

      expect(result, isA<PatientSyncResponse>());
      verify(
        () => apiClient.postJson(
          path: '/api/v1/patients/sync',
          body: record.toJson(),
          headers: expectedAuthHeader,
          // The server takes up to ~68 s in production (LLM + FHIR Store).
          timeout: const Duration(seconds: 90),
        ),
      ).called(1);
      verify(() => authRepository.getAccessToken()).called(1);
    });

    test('injects retiredDeviceReason into the body when provided, '
        'preserving the record fields', () async {
      final record = const _FakePatientFullRecord(<String, dynamic>{
        'device_uid': 'TAG-NEW',
      });

      when(
        () => apiClient.postJson(
          path: any(named: 'path'),
          body: any(named: 'body'),
          headers: any(named: 'headers'),
          timeout: any(named: 'timeout'),
        ),
      ).thenAnswer((_) async => <String, dynamic>{'status': 'synced'});

      await repository.syncPatient(
        record as PatientFullRecord,
        retiredDeviceReason: 'lost',
      );

      final captured =
          verify(
                () => apiClient.postJson(
                  path: '/api/v1/patients/sync',
                  body: captureAny(named: 'body'),
                  headers: any(named: 'headers'),
                  timeout: any(named: 'timeout'),
                ),
              ).captured.single
              as Map<String, dynamic>;
      expect(captured['retiredDeviceReason'], 'lost');
      expect(captured['device_uid'], 'TAG-NEW');
    });

    test('propagates ApiException on 401 (expired token)', () async {
      const record = _FakePatientFullRecord(<String, dynamic>{});

      when(
        () => apiClient.postJson(
          path: any(named: 'path'),
          body: any(named: 'body'),
          headers: any(named: 'headers'),
          timeout: any(named: 'timeout'),
        ),
      ).thenThrow(ApiException('Token expired', statusCode: 401));

      expect(
        () => repository.syncPatient(record as PatientFullRecord),
        throwsA(isA<ApiException>()),
      );
    });

    test(
      'propagates ApiException on 403 (nurse adding medical history)',
      () async {
        const record = _FakePatientFullRecord(<String, dynamic>{});

        when(
          () => apiClient.postJson(
            path: any(named: 'path'),
            body: any(named: 'body'),
            headers: any(named: 'headers'),
            timeout: any(named: 'timeout'),
          ),
        ).thenThrow(
          ApiException('Nurse cannot add medical history', statusCode: 403),
        );

        expect(
          () => repository.syncPatient(record as PatientFullRecord),
          throwsA(isA<ApiException>()),
        );
      },
    );

    test('propagates ApiException on 422 (validation error)', () async {
      const record = _FakePatientFullRecord(<String, dynamic>{});

      when(
        () => apiClient.postJson(
          path: any(named: 'path'),
          body: any(named: 'body'),
          headers: any(named: 'headers'),
          timeout: any(named: 'timeout'),
        ),
      ).thenThrow(ApiException('Validation failed', statusCode: 422));

      expect(
        () => repository.syncPatient(record as PatientFullRecord),
        throwsA(isA<ApiException>()),
      );
    });

    test('propagates ApiException on 500', () async {
      const record = _FakePatientFullRecord(<String, dynamic>{});

      when(
        () => apiClient.postJson(
          path: any(named: 'path'),
          body: any(named: 'body'),
          headers: any(named: 'headers'),
          timeout: any(named: 'timeout'),
        ),
      ).thenThrow(ApiException('Internal error', statusCode: 500));

      expect(
        () => repository.syncPatient(record as PatientFullRecord),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('scanDevice', () {
    const String deviceUid = 'abc-123';

    void stubScan(Map<String, dynamic> response) {
      when(
        () => apiClient.postJson(
          path: any(named: 'path'),
          body: any(named: 'body'),
          headers: any(named: 'headers'),
          timeout: any(named: 'timeout'),
        ),
      ).thenAnswer((_) async => response);
    }

    ({String path, Map<String, dynamic> body, Map<String, String> headers})
    capturedScan() {
      final captured = verify(
        () => apiClient.postJson(
          path: captureAny(named: 'path'),
          body: captureAny(named: 'body'),
          headers: captureAny(named: 'headers'),
          timeout: any(named: 'timeout'),
        ),
      ).captured;
      return (
        path: captured[0] as String,
        body: captured[1] as Map<String, dynamic>,
        headers: captured[2] as Map<String, String>,
      );
    }

    test('POSTs both UIDs in the body, none in the URL or headers', () async {
      stubScan(<String, dynamic>{'patientId': 'patient-001'});

      final result = await repository.scanDevice(
        '  04:AA:BB  ',
        guardianDeviceUid: '  guardian-xyz  ',
      );

      expect(result.patientId, 'patient-001');
      final call = capturedScan();
      expect(call.path, '/api/v1/patients/scan');
      expect(call.body, <String, dynamic>{
        'device_uid': '04:AA:BB',
        'guardian_device_uid': 'guardian-xyz',
      });
      expect(call.headers, expectedAuthHeader);
      verifyNever(
        () => apiClient.getJson(
          path: any(named: 'path'),
          headers: any(named: 'headers'),
        ),
      );
    });

    test('sends guardian_device_uid null without a guardian device', () async {
      stubScan(<String, dynamic>{'patientId': 'patient-001'});

      await repository.scanDevice(deviceUid);

      expect(capturedScan().body, <String, dynamic>{
        'device_uid': deviceUid,
        'guardian_device_uid': null,
      });
    });

    test('sends guardian_device_uid null for a blank guardian UID', () async {
      stubScan(<String, dynamic>{'patientId': 'patient-001'});

      await repository.scanDevice(deviceUid, guardianDeviceUid: '   ');

      expect(capturedScan().body['guardian_device_uid'], isNull);
    });

    test('reads recordVersion from the response', () async {
      stubScan(<String, dynamic>{
        'patientId': 'patient-001',
        'recordVersion': 12,
      });

      final result = await repository.scanDevice(deviceUid);

      expect(result.recordVersion, 12);
    });

    test('propagates ApiException with "Guardian device scan required '
        'for minors." on 403', () async {
      when(
        () => apiClient.postJson(
          path: any(named: 'path'),
          body: any(named: 'body'),
          headers: any(named: 'headers'),
          timeout: any(named: 'timeout'),
        ),
      ).thenThrow(
        ApiException(
          'Guardian device scan required for minors.',
          statusCode: 403,
        ),
      );

      expect(
        () => repository.scanDevice(deviceUid),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('searchPatient', () {
    const String documentNumber = '12345678';
    const String birthDate = '1990-05-12';
    const String firstName = 'Ana';
    const String lastName = 'Gomez';

    test('POSTs required fields only when guardianName is null', () async {
      final Map<String, dynamic> responseJson = <String, dynamic>{
        'id': 'patient-010',
      };

      when(
        () => apiClient.postJson(
          path: '/api/v1/patients/search',
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => responseJson);

      final result = await repository.searchPatient(
        documentNumber: documentNumber,
        birthDate: birthDate,
        firstName: firstName,
        lastName: lastName,
      );

      expect(result, isA<PatientFullRecord>());

      final captured = verify(
        () => apiClient.postJson(
          path: '/api/v1/patients/search',
          headers: captureAny(named: 'headers'),
          body: captureAny(named: 'body'),
        ),
      ).captured;

      final Map<String, dynamic> capturedHeaders =
          captured.firstWhere((c) => (c as Map).containsKey('Authorization'))
              as Map<String, dynamic>;
      final Map<String, dynamic> capturedBody =
          captured.firstWhere((c) => (c as Map).containsKey('document_number'))
              as Map<String, dynamic>;

      expect(capturedHeaders, expectedAuthHeader);
      expect(capturedBody, <String, dynamic>{
        'document_number': documentNumber,
        'birth_date': birthDate,
        'first_name': firstName,
        'last_name': lastName,
      });
      expect(capturedBody.containsKey('guardian_name'), isFalse);
    });

    test('includes guardian_name in body when guardianName is provided '
        'and non-empty', () async {
      const String guardianName = 'Maria Gomez';
      final Map<String, dynamic> responseJson = <String, dynamic>{
        'id': 'patient-011',
      };

      when(
        () => apiClient.postJson(
          path: '/api/v1/patients/search',
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => responseJson);

      final result = await repository.searchPatient(
        documentNumber: documentNumber,
        birthDate: birthDate,
        firstName: firstName,
        lastName: lastName,
        guardianName: guardianName,
      );

      expect(result, isA<PatientFullRecord>());

      final capturedBody =
          verify(
                () => apiClient.postJson(
                  path: '/api/v1/patients/search',
                  headers: any(named: 'headers'),
                  body: captureAny(named: 'body'),
                ),
              ).captured.single
              as Map<String, dynamic>;

      expect(capturedBody['guardian_name'], guardianName);
    });

    test('omits guardian_name when guardianName is an empty string', () async {
      final Map<String, dynamic> responseJson = <String, dynamic>{
        'id': 'patient-012',
      };

      when(
        () => apiClient.postJson(
          path: '/api/v1/patients/search',
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => responseJson);

      await repository.searchPatient(
        documentNumber: documentNumber,
        birthDate: birthDate,
        firstName: firstName,
        lastName: lastName,
        guardianName: '',
      );

      final capturedBody =
          verify(
                () => apiClient.postJson(
                  path: '/api/v1/patients/search',
                  headers: any(named: 'headers'),
                  body: captureAny(named: 'body'),
                ),
              ).captured.single
              as Map<String, dynamic>;

      expect(capturedBody.containsKey('guardian_name'), isFalse);
    });

    test('includes access_reason in body when accessReason is provided '
        'and non-empty', () async {
      when(
        () => apiClient.postJson(
          path: '/api/v1/patients/search',
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => <String, dynamic>{'id': 'patient-013'});

      await repository.searchPatient(
        documentNumber: documentNumber,
        birthDate: birthDate,
        firstName: firstName,
        lastName: lastName,
        accessReason: 'emergency',
      );

      final capturedBody =
          verify(
                () => apiClient.postJson(
                  path: '/api/v1/patients/search',
                  headers: any(named: 'headers'),
                  body: captureAny(named: 'body'),
                ),
              ).captured.single
              as Map<String, dynamic>;

      expect(capturedBody['access_reason'], 'emergency');
      expect(capturedBody['document_number'], documentNumber);
      expect(capturedBody.containsKey('guardian_name'), isFalse);
    });

    test('sends guardian_name and access_reason together when both are '
        'provided', () async {
      when(
        () => apiClient.postJson(
          path: '/api/v1/patients/search',
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => <String, dynamic>{'id': 'patient-014'});

      await repository.searchPatient(
        documentNumber: documentNumber,
        birthDate: birthDate,
        firstName: firstName,
        lastName: lastName,
        guardianName: 'Maria Gomez',
        accessReason: 'lost_wristband',
      );

      final capturedBody =
          verify(
                () => apiClient.postJson(
                  path: '/api/v1/patients/search',
                  headers: any(named: 'headers'),
                  body: captureAny(named: 'body'),
                ),
              ).captured.single
              as Map<String, dynamic>;

      expect(capturedBody['guardian_name'], 'Maria Gomez');
      expect(capturedBody['access_reason'], 'lost_wristband');
    });

    test('omits access_reason when accessReason is null or an empty '
        'string', () async {
      when(
        () => apiClient.postJson(
          path: '/api/v1/patients/search',
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => <String, dynamic>{'id': 'patient-015'});

      await repository.searchPatient(
        documentNumber: documentNumber,
        birthDate: birthDate,
        firstName: firstName,
        lastName: lastName,
      );
      await repository.searchPatient(
        documentNumber: documentNumber,
        birthDate: birthDate,
        firstName: firstName,
        lastName: lastName,
        accessReason: '',
      );

      final List<dynamic> bodies = verify(
        () => apiClient.postJson(
          path: '/api/v1/patients/search',
          headers: any(named: 'headers'),
          body: captureAny(named: 'body'),
        ),
      ).captured;

      expect(bodies, hasLength(2));
      for (final dynamic body in bodies) {
        expect(
          (body as Map<String, dynamic>).containsKey('access_reason'),
          isFalse,
        );
      }
    });

    test('propagates ApiException on 404 (no match found)', () async {
      when(
        () => apiClient.postJson(
          path: '/api/v1/patients/search',
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenThrow(ApiException('Patient not found', statusCode: 404));

      expect(
        () => repository.searchPatient(
          documentNumber: documentNumber,
          birthDate: birthDate,
          firstName: firstName,
          lastName: lastName,
        ),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('reportEmergencyAccess', () {
    test(
      'no hace ninguna petición si la lista de entradas está vacía',
      () async {
        await repository.reportEmergencyAccess(<Map<String, Object?>>[]);

        verifyNever(
          () => apiClient.postJson(
            path: any(named: 'path'),
            body: any(named: 'body'),
            headers: any(named: 'headers'),
            timeout: any(named: 'timeout'),
          ),
        );
      },
    );

    test(
      'envía POST a /api/v1/patients/emergency-access con las entradas sanitizadas',
      () async {
        final List<Map<String, Object?>> entries = <Map<String, Object?>>[
          <String, Object?>{
            'client_event_id': 'evt-123',
            'patient_uid': '04:AA:BB',
            'patient_name': 'Nombre Cifrado Omitido',
            'user_id': 'user-456',
            'reason': 'guardian_absent_offline',
            'occurred_at': '2026-10-15T10:00:00Z',
            'owner_user_id': 'owner-789',
          },
        ];

        when(
          () => apiClient.postJson(
            path: '/api/v1/patients/emergency-access',
            body: any(named: 'body'),
            headers: expectedAuthHeader,
          ),
        ).thenAnswer((_) async => <String, dynamic>{'received': 1});

        await repository.reportEmergencyAccess(entries);

        final capturedBody =
            verify(
                  () => apiClient.postJson(
                    path: '/api/v1/patients/emergency-access',
                    body: captureAny(named: 'body'),
                    headers: expectedAuthHeader,
                  ),
                ).captured.single
                as Map<String, dynamic>;

        final List<dynamic> sentEntries =
            capturedBody['entries'] as List<dynamic>;

        expect(sentEntries, hasLength(1));
        expect(sentEntries.first['client_event_id'], 'evt-123');
        expect(sentEntries.first['patient_uid'], '04:AA:BB');
        expect(sentEntries.first['user_id'], 'user-456');
        expect(sentEntries.first['reason'], 'guardian_absent_offline');
        expect(sentEntries.first['occurred_at'], '2026-10-15T10:00:00Z');
        expect(sentEntries.first.containsKey('patient_name'), isFalse);
        expect(sentEntries.first.containsKey('owner_user_id'), isFalse);
      },
    );

    test(
      'trunca reason a 64 caracteres cuando excede maxEmergencyReasonLength',
      () async {
        final String longReason = 'A' * 80;
        final List<Map<String, Object?>> entries = <Map<String, Object?>>[
          <String, Object?>{
            'client_event_id': 'evt-long',
            'patient_uid': '04:AA:BB',
            'user_id': 'user-456',
            'reason': longReason,
            'occurred_at': '2026-10-15T10:00:00Z',
          },
        ];

        when(
          () => apiClient.postJson(
            path: '/api/v1/patients/emergency-access',
            body: any(named: 'body'),
            headers: expectedAuthHeader,
          ),
        ).thenAnswer((_) async => <String, dynamic>{'received': 1});

        await repository.reportEmergencyAccess(entries);

        final capturedBody =
            verify(
                  () => apiClient.postJson(
                    path: '/api/v1/patients/emergency-access',
                    body: captureAny(named: 'body'),
                    headers: expectedAuthHeader,
                  ),
                ).captured.single
                as Map<String, dynamic>;

        final List<dynamic> sentEntries =
            capturedBody['entries'] as List<dynamic>;
        expect((sentEntries.first['reason'] as String).length, 64);
        expect(sentEntries.first['reason'], 'A' * 64);
      },
    );
  });

  group('reportNfcKeyVersions', () {
    test(
      'no hace ninguna petición si la lista de entradas está vacía',
      () async {
        await repository.reportNfcKeyVersions(<Map<String, Object?>>[]);

        verifyNever(
          () => apiClient.postJson(
            path: any(named: 'path'),
            body: any(named: 'body'),
            headers: any(named: 'headers'),
            timeout: any(named: 'timeout'),
          ),
        );
      },
    );

    test(
      'formatea los campos y envía POST a /api/v1/patients/nfc-key-versions',
      () async {
        final List<Map<String, Object?>> entries = <Map<String, Object?>>[
          <String, Object?>{
            'device_uid': '04:11:22:33',
            'device_role': 'patient',
            'key_version': 1,
            'had_header': 1,
            'observed_at': '2026-09-18 10:00:00',
          },
          <String, Object?>{
            'device_uid': '04:44:55:66',
            'device_role': 'guardian',
            'key_version': 0,
            'had_header': 0,
            'observed_at': '',
          },
          <String, Object?>{
            'device_uid': '04:77:88:99',
            'device_role': 'patient',
            'key_version': 2,
            'had_header': null,
            'observed_at': 'NOT_A_DATE',
          },
        ];

        when(
          () => apiClient.postJson(
            path: '/api/v1/patients/nfc-key-versions',
            body: any(named: 'body'),
            headers: any(named: 'headers'),
          ),
        ).thenAnswer((_) async => <String, dynamic>{});

        await repository.reportNfcKeyVersions(entries);

        final capturedBody =
            verify(
                  () => apiClient.postJson(
                    path: '/api/v1/patients/nfc-key-versions',
                    body: captureAny(named: 'body'),
                    headers: expectedAuthHeader,
                  ),
                ).captured.single
                as Map<String, dynamic>;

        final List<dynamic> mappedEntries =
            capturedBody['entries'] as List<dynamic>;

        expect(mappedEntries, hasLength(3));

        expect(mappedEntries[0]['device_uid'], '04:11:22:33');
        expect(mappedEntries[0]['device_role'], 'patient');
        expect(mappedEntries[0]['key_version'], 1);
        expect(mappedEntries[0]['had_header'], isTrue);
        expect(mappedEntries[0]['observed_at'], endsWith('Z'));

        expect(mappedEntries[1]['device_uid'], '04:44:55:66');
        expect(mappedEntries[1]['had_header'], isFalse);
        expect(mappedEntries[1]['observed_at'], isNull);

        expect(mappedEntries[2]['device_uid'], '04:77:88:99');
        expect(mappedEntries[2]['had_header'], isFalse);
        expect(mappedEntries[2]['observed_at'], 'NOT_A_DATE');
      },
    );
  });

  group('reportNfcWriteMetrics', () {
    test('no hace ninguna petición si no hay métricas pendientes', () async {
      await repository.reportNfcWriteMetrics(<Map<String, Object?>>[]);

      verifyNever(
        () => apiClient.postJson(
          path: any(named: 'path'),
          body: any(named: 'body'),
          headers: any(named: 'headers'),
          timeout: any(named: 'timeout'),
        ),
      );
    });

    test('envía a /api/v1/patients/nfc-write-metrics sólo los campos del '
        'endpoint', () async {
      when(
        () => apiClient.postJson(
          path: '/api/v1/patients/nfc-write-metrics',
          body: any(named: 'body'),
          headers: any(named: 'headers'),
        ),
      ).thenAnswer((_) async => <String, dynamic>{});

      await repository.reportNfcWriteMetrics(<Map<String, Object?>>[
        <String, Object?>{
          'id': 7,
          'device_role': 'guardian',
          'payload_format': 1,
          'key_version': 0,
          'payload_bytes': 700,
          'message_bytes': 734,
          'chip_capacity': 872,
          'consultations_kept': 0,
          'consultations_total': 2,
          'vaccines_kept': 3,
          'vaccines_total': 3,
          'written_at': '2026-11-17T21:05:00.000Z',
        },
        <String, Object?>{
          'id': 8,
          'device_role': 'patient',
          'payload_format': 1,
          'key_version': 0,
          'payload_bytes': 144,
          'message_bytes': 173,
          'chip_capacity': 492,
          'consultations_kept': null,
          'consultations_total': null,
          'vaccines_kept': null,
          'vaccines_total': null,
          // Una hora ilegible no puede tumbar el lote: va la del envío.
          'written_at': 'NOT_A_DATE',
        },
      ]);

      final body =
          verify(
                () => apiClient.postJson(
                  path: '/api/v1/patients/nfc-write-metrics',
                  body: captureAny(named: 'body'),
                  headers: expectedAuthHeader,
                ),
              ).captured.single
              as Map<String, dynamic>;
      final entries = body['entries'] as List<dynamic>;

      expect(entries, hasLength(2));
      final first = entries[0] as Map<String, Object?>;
      expect(first.containsKey('id'), isFalse);
      expect(first['device_role'], 'guardian');
      expect(first['message_bytes'], 734);
      expect(first['consultations_total'], 2);
      expect(first['written_at'], '2026-11-17T21:05:00.000Z');
      final second = entries[1] as Map<String, Object?>;
      expect(second['consultations_kept'], isNull);
      expect(second['written_at'] as String, endsWith('Z'));
    });
  });

  group('contrato de errores: se conservan statusCode y code', () {
    const record = _FakePatientFullRecord(<String, dynamic>{});

    void stubSyncThrows(ApiException e) {
      when(
        () => apiClient.postJson(
          path: any(named: 'path'),
          body: any(named: 'body'),
          headers: any(named: 'headers'),
          timeout: any(named: 'timeout'),
        ),
      ).thenThrow(e);
    }

    for (final String code in <String>[
      ApiErrorCode.deviceUidConflict,
      ApiErrorCode.duplicateIdentity,
      ApiErrorCode.identityMismatch,
      ApiErrorCode.deviceRetired,
    ]) {
      test('/sync 409 "$code" llega con su code y tiene mensaje', () async {
        stubSyncThrows(ApiException('x', statusCode: 409, code: code));

        await expectLater(
          repository.syncPatient(record as PatientFullRecord),
          throwsA(
            isA<ApiException>()
                .having((ApiException e) => e.statusCode, 'statusCode', 409)
                .having((ApiException e) => e.code, 'code', code),
          ),
        );
        expect(ApiErrorCode.describe(code, isEs: true), isNotNull);
        expect(ApiErrorCode.describe(code, isEs: false), isNotNull);
      });
    }

    test(
      '/sync 403 de rol llega como 403 sin code de cuenta inactiva',
      () async {
        stubSyncThrows(ApiException('Forbidden', statusCode: 403));

        await expectLater(
          repository.syncPatient(record as PatientFullRecord),
          throwsA(
            isA<ApiException>()
                .having((ApiException e) => e.statusCode, 'statusCode', 403)
                .having(
                  (ApiException e) => ApiErrorCode.isAccountInactive(e.code),
                  'isAccountInactive',
                  isFalse,
                ),
          ),
        );
      },
    );

    for (final MapEntry<String, int> c in <String, int>{
      ApiErrorCode.guardianRequired: 403,
      ApiErrorCode.guardianMismatch: 403,
      ApiErrorCode.deviceRetired: 410,
      ApiErrorCode.storedRecordInvalid: 500,
    }.entries) {
      test('/scan ${c.value} "${c.key}" llega con su code', () async {
        when(
          () => apiClient.postJson(
            path: any(named: 'path'),
            body: any(named: 'body'),
            headers: any(named: 'headers'),
            timeout: any(named: 'timeout'),
          ),
        ).thenThrow(ApiException('x', statusCode: c.value, code: c.key));

        await expectLater(
          repository.scanDevice('04:AA:BB'),
          throwsA(
            isA<ApiException>()
                .having((ApiException e) => e.statusCode, 'statusCode', c.value)
                .having((ApiException e) => e.code, 'code', c.key),
          ),
        );
        expect(ApiErrorCode.describe(c.key, isEs: true), isNotNull);
      });
    }

    test('/sync 201 con status "success" conserva el estado que evalúa el '
        'motor', () async {
      when(
        () => apiClient.postJson(
          path: any(named: 'path'),
          body: any(named: 'body'),
          headers: any(named: 'headers'),
          timeout: any(named: 'timeout'),
        ),
      ).thenAnswer((_) async => <String, dynamic>{'status': 'success'});

      final PatientSyncResponse result = await repository.syncPatient(
        record as PatientFullRecord,
      );

      expect(result.status, 'success');
    });
  });

  group('fetchRetiredDevices', () {
    final String hash = 'a' * 64;

    void stubGet(Map<String, dynamic> data) {
      when(
        () => apiClient.getJson(
          path: any(named: 'path'),
          headers: any(named: 'headers'),
          queryParams: any(named: 'queryParams'),
        ),
      ).thenAnswer((_) async => data);
    }

    Map<String, String>? capturedQuery() =>
        verify(
              () => apiClient.getJson(
                path: '/api/v1/patients/retired-devices',
                headers: expectedAuthHeader,
                queryParams: captureAny(named: 'queryParams'),
              ),
            ).captured.single
            as Map<String, String>?;

    test('sin since pide la lista completa y descarta entradas mal '
        'formadas', () async {
      stubGet(<String, dynamic>{
        'uid_hashes': <Object?>[hash, 'ABC', 7, null],
        'server_time': '2026-10-19T10:00:00Z',
      });

      final list = await repository.fetchRetiredDevices();

      expect(capturedQuery(), isNull);
      expect(list.uidHashes, <String>[hash]);
      expect(list.serverTime, '2026-10-19T10:00:00Z');
    });

    test('con since lo envía como parámetro', () async {
      stubGet(<String, dynamic>{
        'uid_hashes': <String>[],
        'server_time': '2026-10-19T11:00:00Z',
      });

      await repository.fetchRetiredDevices(since: '2026-10-19T10:00:00Z');

      expect(capturedQuery(), <String, String>{
        'since': '2026-10-19T10:00:00Z',
      });
    });

    test('una respuesta sin server_time o sin lista es un error', () async {
      stubGet(<String, dynamic>{
        'uid_hashes': <String>[hash],
      });
      await expectLater(
        repository.fetchRetiredDevices(),
        throwsFormatException,
      );

      stubGet(<String, dynamic>{'server_time': '2026-10-19T10:00:00Z'});
      await expectLater(
        repository.fetchRetiredDevices(),
        throwsFormatException,
      );
    });
  });
}
