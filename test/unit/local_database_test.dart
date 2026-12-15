// test/unit/local_database_test.dart

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride, kIsWeb;
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:health_without_borders_frontend/src/core/nfc/retired_device_hash.dart';
import 'package:health_without_borders_frontend/src/core/nfc/nfc_write_metric.dart';
import 'package:health_without_borders_frontend/src/core/storage/local_database.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';

class MockSecureStorage extends Mock implements FlutterSecureStorage {}

PatientFullRecord _buildRecord({
  String patientId = 'p-100',
  String deviceUid = 'dev-100',
  String firstName = 'Ana',
  String lastName = 'García',
}) {
  return PatientFullRecord(
    patientId: patientId,
    deviceUid: deviceUid,
    patientInfo: PatientInfo(
      identification: PatientIdentification(
        documentType: 'CC',
        documentNumber: '12345678',
      ),
      firstLastName: lastName,
      firstName: firstName,
      dob: '2015-03-10',
      biologicalSex: 'F',
      address: Address(city: 'Bogotá', state: 'DC'),
    ),
    guardianInfo: GuardianInfo(
      name: 'Guardian',
      relationship: '01',
      phone: '+50688887777',
    ),
  );
}

const String _kDbKeyStorageName = 'hwb_sqlite_aes_key';

String _validKeyBase64() {
  final random = Random.secure();
  final bytes = Uint8List.fromList(
    List<int>.generate(32, (_) => random.nextInt(256)),
  );
  return base64Encode(bytes);
}

Future<Database> rawConnection() async {
  final dbPath = p.join(await getDatabasesPath(), 'hwb_patients.db');
  return openDatabase(dbPath);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockSecureStorage mockStorage;
  final Map<String, String> inMemoryStorage = {};

  setUpAll(() async {
    if (!kIsWeb) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;

      final dbPath = p.join(await getDatabasesPath(), 'hwb_patients.db');
      if (await databaseExists(dbPath)) {
        await deleteDatabase(dbPath);
      }
    }
  });

  setUp(() async {
    // On Android (the test default) the keys are first looked up in the
    // plugin's default store, to migrate them (N14). Tests that pass no
    // legacySecureStorage get the plugin's in-memory store, empty.
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    inMemoryStorage.clear();
    mockStorage = MockSecureStorage();
    when(() => mockStorage.read(key: any(named: 'key'))).thenAnswer(
      (invocation) async =>
          inMemoryStorage[invocation.namedArguments[#key] as String],
    );
    when(
      () => mockStorage.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
      ),
    ).thenAnswer((invocation) async {
      inMemoryStorage[invocation.namedArguments[#key] as String] =
          invocation.namedArguments[#value] as String;
    });
    when(() => mockStorage.delete(key: any(named: 'key'))).thenAnswer((
      invocation,
    ) async {
      inMemoryStorage.remove(invocation.namedArguments[#key] as String);
    });

    if (!kIsWeb) {
      final dbPath = p.join(await getDatabasesPath(), 'hwb_patients.db');
      if (await databaseExists(dbPath)) {
        await deleteDatabase(dbPath);
      }
    }

    LocalDatabase.setInstanceForTesting(
      LocalDatabase.forTesting(secureStorage: mockStorage),
    );
  });

  tearDown(() async {
    await LocalDatabase.instance.closeForTesting();
  });

  // ── LocalPatientEntry.fromRow ─────────────────────────────────────────────

  group('LocalPatientEntry.fromRow', () {
    Map<String, dynamic> baseRow({
      String patientId = 'p-001',
      String deviceUid = 'dev-001',
      String patientName = 'Ana García',
      String recordJson = '{"patientId":"p-001"}',
      int isSynced = 0,
      String? syncError,
      String createdAt = '2024-01-01T00:00:00.000Z',
      String? syncedAt,
    }) {
      return {
        'patient_id': patientId,
        'device_uid': deviceUid,
        'patient_name': patientName,
        'record_json': recordJson,
        'is_synced': isSynced,
        'sync_error': syncError,
        'created_at': createdAt,
        'synced_at': syncedAt,
      };
    }

    test('maps all fields correctly when isSynced = 0', () {
      final entry = LocalPatientEntry.fromRow(baseRow());
      expect(entry.patientId, equals('p-001'));
      expect(entry.deviceUid, equals('dev-001'));
      expect(entry.patientName, equals('Ana García'));
      expect(entry.isSynced, isFalse);
      expect(entry.syncError, isNull);
      expect(entry.syncedAt, isNull);
    });

    test('maps isSynced = 1 to true', () {
      final entry = LocalPatientEntry.fromRow(baseRow(isSynced: 1));
      expect(entry.isSynced, isTrue);
    });

    test('maps optional fields syncError and syncedAt when present', () {
      final entry = LocalPatientEntry.fromRow(
        baseRow(
          syncError: 'network error',
          syncedAt: '2024-06-01T12:00:00.000Z',
        ),
      );
      expect(entry.syncError, equals('network error'));
      expect(entry.syncedAt, equals('2024-06-01T12:00:00.000Z'));
    });
  });

  // ── LocalPatientEntry.toPatientRecord ─────────────────────────────────────

  group('LocalPatientEntry.toPatientRecord', () {
    test('returns null for empty recordJson', () {
      final entry = LocalPatientEntry(
        patientId: 'p-001',
        deviceUid: 'dev-001',
        patientName: 'Ana García',
        recordJson: '',
        isSynced: false,
        createdAt: '2024-01-01T00:00:00.000Z',
      );
      expect(entry.toPatientRecord(), isNull);
    });

    test('returns null for recordJson = {}', () {
      final entry = LocalPatientEntry(
        patientId: 'p-001',
        deviceUid: 'dev-001',
        patientName: 'Ana García',
        recordJson: '{}',
        isSynced: false,
        createdAt: '2024-01-01T00:00:00.000Z',
      );
      expect(entry.toPatientRecord(), isNull);
    });

    test('returns null for malformed JSON', () {
      final entry = LocalPatientEntry(
        patientId: 'p-001',
        deviceUid: 'dev-001',
        patientName: 'Ana García',
        recordJson: 'NOT_VALID_JSON{{{',
        isSynced: false,
        createdAt: '2024-01-01T00:00:00.000Z',
      );
      expect(entry.toPatientRecord(), isNull);
    });

    test('returns a PatientFullRecord for valid JSON', () {
      final validJson = '''{
        "patientId": "p-001",
        "device_uid": "dev-001",
        "patientInfo": {
          "identification": {
            "documentType": "DNI",
            "documentNumber": "12345678"
          },
          "firstLastName": "García",
          "firstName": "Ana",
          "dob": "2015-03-10",
          "biologicalSex": "F",
          "address": {
            "city": "Bogotá",
            "state": "DC"
          }
        },
        "guardianInfo": {
          "name": "Guardian",
          "relationship": "01",
          "phone": "+50688887777"
        }
      }''';
      final entry = LocalPatientEntry(
        patientId: 'p-001',
        deviceUid: 'dev-001',
        patientName: 'Ana García',
        recordJson: validJson,
        isSynced: false,
        createdAt: '2024-01-01T00:00:00.000Z',
      );
      expect(entry.toPatientRecord(), isNotNull);
    });
  });

  // ── LocalPatientEntry.maskedName ──────────────────────────────────────────

  group('LocalPatientEntry.maskedName', () {
    LocalPatientEntry entryWithName(String name) {
      return LocalPatientEntry(
        patientId: 'x',
        deviceUid: 'y',
        patientName: name,
        recordJson: '{}',
        isSynced: false,
        createdAt: '2024-01-01T00:00:00.000Z',
      );
    }

    test('masks the last name initial for a two-part name', () {
      expect(entryWithName('Ana García').maskedName, equals('Ana G.'));
    });

    test('masks only the first letter of the second part', () {
      expect(entryWithName('Juan Carlos Pérez').maskedName, equals('Juan C.'));
    });

    test('returns the original name when it has no spaces (single word)', () {
      expect(entryWithName('Mononym').maskedName, equals('Mononym'));
    });

    test('handles name with leading/trailing spaces gracefully', () {
      expect(() => entryWithName(' Ana García ').maskedName, returnsNormally);
    });
  });

  // ── NfcChipStatus ────────────────────────────────────────────────────────

  group('NfcChipStatus', () {
    test('clean() starts with both flags false', () {
      final status = NfcChipStatus.clean('p-1');
      expect(status.patientId, equals('p-1'));
      expect(status.patientChipDirty, isFalse);
      expect(status.guardianChipDirty, isFalse);
      expect(status.anyDirty, isFalse);
    });

    test('fromRow maps 1/0 integers to booleans', () {
      final status = NfcChipStatus.fromRow({
        'patient_id': 'p-1',
        'patient_chip_dirty': 1,
        'guardian_chip_dirty': 0,
      });
      expect(status.patientChipDirty, isTrue);
      expect(status.guardianChipDirty, isFalse);
    });

    test('fromRow defaults missing dirty flags to false', () {
      final status = NfcChipStatus.fromRow({'patient_id': 'p-1'});
      expect(status.patientChipDirty, isFalse);
      expect(status.guardianChipDirty, isFalse);
    });

    test('markDirty ORs new flags without clearing existing ones', () {
      final dirty = NfcChipStatus.clean(
        'p-1',
      ).markDirty(patient: true).markDirty(guardian: true).markDirty();
      expect(dirty.patientChipDirty, isTrue);
      expect(dirty.guardianChipDirty, isTrue);
      expect(dirty.anyDirty, isTrue);
    });

    test('clearDirty only clears the requested flags', () {
      const dirty = NfcChipStatus(
        patientId: 'p-1',
        patientChipDirty: true,
        guardianChipDirty: true,
      );
      final cleared = dirty.clearDirty(patient: true);
      expect(cleared.patientChipDirty, isFalse);
      expect(cleared.guardianChipDirty, isTrue);
      expect(cleared.anyDirty, isTrue);
    });

    test('toRow serializes booleans back to 1/0', () {
      final row = const NfcChipStatus(
        patientId: 'p-1',
        patientChipDirty: true,
        guardianChipDirty: false,
      ).toRow();
      expect(row['patient_id'], equals('p-1'));
      expect(row['patient_chip_dirty'], equals(1));
      expect(row['guardian_chip_dirty'], equals(0));
    });

    test('toRow -> fromRow round-trips correctly', () {
      const original = NfcChipStatus(
        patientId: 'p-9',
        patientChipDirty: true,
        guardianChipDirty: true,
      );
      final roundTripped = NfcChipStatus.fromRow(original.toRow());
      expect(roundTripped.patientChipDirty, equals(original.patientChipDirty));
      expect(
        roundTripped.guardianChipDirty,
        equals(original.guardianChipDirty),
      );
    });
  });

  // ── LocalDatabase.init() ──────────────────────────────────────────────────

  group('LocalDatabase.init()', () {
    test('completes without error (lazy init, no-op)', () async {
      await expectLater(LocalDatabase.init(), completes);
    });
  });

  // ── LocalDatabase — real sqlite-backed behaviour ──────────────────────────
  group('LocalDatabase (native/sqlite code path)', () {
    late LocalDatabase localDb;

    setUp(() async {
      localDb = LocalDatabase.instance;
      await localDb.clearAll();
      final db = await rawConnection();
      await db.delete('emergency_access_log');
    });

    // ── Break-glass audit log ───────────────────────────────────────────────

    test('logEmergencyAccess persiste una entrada sin sincronizar', () async {
      await localDb.logEmergencyAccess(
        patientUid: '04:AA:BB',
        patientName: 'Ana Pérez',
        userId: 'user-1',
        ownerUserId: 'u1',
      );

      final pending = await localDb.pendingEmergencyAccessLogs(
        ownerUserId: 'u1',
      );
      expect(pending, hasLength(1));
      expect(pending.single['patient_uid'], '04:AA:BB');
      expect(pending.single['patient_name'], 'Ana Pérez');
      expect(pending.single['user_id'], 'user-1');
      expect(pending.single['is_synced'], 0);
      expect(pending.single['reason'], 'guardian_absent_offline');
      expect(
        pending.single['occurred_at'],
        matches(
          RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}[+-]\d{2}:\d{2}$'),
        ),
      );
      expect(pending.single['client_event_id'], isNotEmpty);
    });

    test(
      'logEmergencyAccess assigns a distinct, stable client_event_id',
      () async {
        await localDb.logEmergencyAccess(
          patientUid: '04:E1',
          ownerUserId: 'u1',
        );
        await localDb.logEmergencyAccess(
          patientUid: '04:E2',
          ownerUserId: 'u1',
        );

        final first = await localDb.pendingEmergencyAccessLogs(
          ownerUserId: 'u1',
        );
        final second = await localDb.pendingEmergencyAccessLogs(
          ownerUserId: 'u1',
        );

        final ids = first.map((e) => e['client_event_id'] as String).toSet();
        expect(ids, hasLength(2));

        final byUidFirst = {
          for (final e in first) e['patient_uid']: e['client_event_id'],
        };
        final byUidSecond = {
          for (final e in second) e['patient_uid']: e['client_event_id'],
        };
        expect(byUidSecond, equals(byUidFirst));
      },
    );

    test('pendingEmergencyAccessLogs backfills a legacy row missing '
        'client_event_id', () async {
      final raw = await rawConnection();
      await raw.insert('emergency_access_log', <String, Object?>{
        'patient_uid': '04:LEGACY',
        'reason': 'guardian_absent_offline',
        'occurred_at': DateTime.now().toIso8601String(),
        'is_synced': 0,
      });

      final pending = await localDb.pendingEmergencyAccessLogs();
      final legacy = pending.firstWhere((e) => e['patient_uid'] == '04:LEGACY');
      final cid = legacy['client_event_id'] as String?;
      expect(cid, isNotNull);
      expect(cid, isNotEmpty);

      final again = await localDb.pendingEmergencyAccessLogs();
      final legacyAgain = again.firstWhere(
        (e) => e['patient_uid'] == '04:LEGACY',
      );
      expect(legacyAgain['client_event_id'], equals(cid));
    });

    test('acumula varias entradas', () async {
      await localDb.logEmergencyAccess(patientUid: '04:AA', ownerUserId: 'u1');
      await localDb.logEmergencyAccess(patientUid: '04:BB', ownerUserId: 'u1');
      expect(
        await localDb.pendingEmergencyAccessLogs(ownerUserId: 'u1'),
        hasLength(2),
      );
    });

    test('tolera campos opcionales ausentes', () async {
      await localDb.logEmergencyAccess(patientUid: '04:CC', ownerUserId: 'u1');
      final pending = await localDb.pendingEmergencyAccessLogs(
        ownerUserId: 'u1',
      );
      expect(pending.single['patient_name'], isNull);
      expect(pending.single['user_id'], isNull);
    });

    group('dueño de los accesos de emergencia', () {
      test('una fila con dueño se entrega a su dueño y a nadie más', () async {
        await localDb.logEmergencyAccess(
          patientUid: '04:OWN',
          userId: 'user-a',
          ownerUserId: 'user-a',
          organizationId: 'org-a',
        );

        final forA = await localDb.pendingEmergencyAccessLogs(
          ownerUserId: 'user-a',
        );
        expect(forA.single['patient_uid'], '04:OWN');
        expect(forA.single['owner_user_id'], 'user-a');
        expect(forA.single['organization_id'], 'org-a');

        expect(
          await localDb.pendingEmergencyAccessLogs(ownerUserId: 'user-b'),
          isEmpty,
        );
      });

      test('adopta una fila antigua sin dueño registrada por el usuario '
          'actual, y luego la marca sincronizada', () async {
        await localDb.logEmergencyAccess(
          patientUid: '04:LEG',
          userId: 'user-a',
        );

        final pending = await localDb.pendingEmergencyAccessLogs(
          ownerUserId: 'user-a',
        );
        expect(pending.single['patient_uid'], '04:LEG');
        expect(pending.single['owner_user_id'], 'user-a');

        final raw = await rawConnection();
        final stored = await raw.query('emergency_access_log');
        expect(stored.single['owner_user_id'], 'user-a');

        await localDb.markEmergencyLogsSynced([pending.single['id'] as int]);
        expect(await localDb.getUnsyncedEmergencyLogCount(), equals(0));
      });

      test('adopta una fila sin dueño y sin actor', () async {
        await localDb.logEmergencyAccess(patientUid: '04:NOACTOR');

        final pending = await localDb.pendingEmergencyAccessLogs(
          ownerUserId: 'user-a',
        );
        expect(pending.single['owner_user_id'], 'user-a');
        expect(pending.single['user_id'], isNull);
      });

      test(
        'no adopta una fila sin dueño registrada por otro usuario',
        () async {
          await localDb.logEmergencyAccess(
            patientUid: '04:OTHER',
            userId: 'user-c',
          );

          expect(
            await localDb.pendingEmergencyAccessLogs(ownerUserId: 'user-a'),
            isEmpty,
          );
          final raw = await rawConnection();
          final stored = await raw.query('emergency_access_log');
          expect(stored.single['owner_user_id'], isNull);

          final forC = await localDb.pendingEmergencyAccessLogs(
            ownerUserId: 'user-c',
          );
          expect(forC.single['patient_uid'], '04:OTHER');
          expect(forC.single['owner_user_id'], 'user-c');
        },
      );

      test('sin ownerUserId devuelve todo y no adopta nada', () async {
        await localDb.logEmergencyAccess(
          patientUid: '04:REVIEW',
          userId: 'user-a',
        );

        final all = await localDb.pendingEmergencyAccessLogs();
        expect(all.single['owner_user_id'], isNull);
        final raw = await rawConnection();
        final stored = await raw.query('emergency_access_log');
        expect(stored.single['owner_user_id'], isNull);
      });
    });

    test(
      'getUnsyncedEmergencyLogCount cuenta solo entradas sin sincronizar',
      () async {
        await localDb.logEmergencyAccess(
          patientUid: '04:D1',
          ownerUserId: 'u1',
        );
        await localDb.logEmergencyAccess(
          patientUid: '04:D2',
          ownerUserId: 'u1',
        );
        expect(
          await localDb.getUnsyncedEmergencyLogCount(ownerUserId: 'u1'),
          equals(2),
        );

        final pending = await localDb.pendingEmergencyAccessLogs(
          ownerUserId: 'u1',
        );
        final firstId = pending.first['id'] as int;
        await localDb.markEmergencyLogsSynced([firstId]);

        expect(
          await localDb.getUnsyncedEmergencyLogCount(ownerUserId: 'u1'),
          equals(1),
        );
      },
    );

    test('clearAll conserva accesos de emergencia pendientes pero borra los '
        'ya sincronizados', () async {
      await localDb.logEmergencyAccess(
        patientUid: '04:PEND',
        ownerUserId: 'u1',
      );
      await localDb.logEmergencyAccess(
        patientUid: '04:DONE',
        ownerUserId: 'u1',
      );

      final pending = await localDb.pendingEmergencyAccessLogs(
        ownerUserId: 'u1',
      );
      final doneId =
          pending.firstWhere((r) => r['patient_uid'] == '04:DONE')['id'] as int;
      await localDb.markEmergencyLogsSynced([doneId]);

      await localDb.clearAll();

      final raw = await rawConnection();
      final allRows = await raw.query('emergency_access_log');
      expect(allRows, hasLength(1));
      expect(allRows.single['patient_uid'], '04:PEND');
      expect(
        await localDb.getUnsyncedEmergencyLogCount(ownerUserId: 'u1'),
        equals(1),
      );
    });

    test(
      'la columna de índice no guarda el nombre completo en claro',
      () async {
        await localDb.savePatient(
          _buildRecord(
            patientId: 'p-mask',
            firstName: 'Ana',
            lastName: 'García',
          ),
          ownerUserId: 'u1',
        );

        final db = await rawConnection();
        final rows = await db.query(
          'local_patients',
          columns: ['patient_name'],
          where: 'patient_id = ?',
          whereArgs: ['p-mask'],
        );
        await db.close();

        expect(rows.single['patient_name'], isNot(contains('García')));
        expect(rows.single['patient_name'], equals('Ana G.'));
      },
    );

    test('el log de emergencia no guarda el nombre en claro', () async {
      await localDb.logEmergencyAccess(
        patientUid: '04:AA:BB',
        patientName: 'Ana García',
        userId: 'user-1',
        ownerUserId: 'u1',
      );

      final db = await rawConnection();
      final raw = await db.query('emergency_access_log');

      expect(raw.single['patient_name'], isNot(equals('Ana García')));
    });

    test(
      'savePatient persists a record retrievable via getAllRecords',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'p-200'),
          ownerUserId: 'u1',
        );

        final all = await localDb.getAllRecords(ownerUserId: 'u1');
        expect(all, hasLength(1));
        expect(all.first.patientId, equals('p-200'));
        expect(all.first.deviceUid, equals('dev-100'));
        expect(all.first.patientName, equals('Ana G.'));
        expect(all.first.isSynced, isFalse);
        expect(all.first.syncError, isNull);
        expect(all.first.syncedAt, isNull);
      },
    );

    test(
      'savePatient overwrites an existing row for the same patientId',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'p-201', firstName: 'Ana'),
          ownerUserId: 'u1',
        );
        await localDb.savePatient(
          _buildRecord(patientId: 'p-201', firstName: 'Bea'),
          ownerUserId: 'u1',
        );

        final all = await localDb.getAllRecords(ownerUserId: 'u1');
        expect(all, hasLength(1));
        expect(all.first.patientName, equals('Bea G.'));
      },
    );

    test('savePatient stores retiredDeviceReason and exposes it via '
        'getUnsyncedRecords', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-reason'),
        retiredDeviceReason: 'lost',
        ownerUserId: 'u1',
      );

      final pending = await localDb.getUnsyncedRecords(ownerUserId: 'u1');
      final entry = pending.firstWhere((e) => e.patientId == 'p-reason');
      expect(entry.retiredDeviceReason, equals('lost'));
    });

    test(
      'savePatient leaves retiredDeviceReason null for ordinary records',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'p-plain'),
          ownerUserId: 'u1',
        );

        final pending = await localDb.getUnsyncedRecords(ownerUserId: 'u1');
        final entry = pending.firstWhere((e) => e.patientId == 'p-plain');
        expect(entry.retiredDeviceReason, isNull);
      },
    );

    test('savePatient preserves an existing retiredDeviceReason when a later '
        'save omits it', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-keep'),
        retiredDeviceReason: 'damaged',
        ownerUserId: 'u1',
      );
      await localDb.savePatient(
        _buildRecord(patientId: 'p-keep'),
        ownerUserId: 'u1',
      );

      final pending = await localDb.getUnsyncedRecords(ownerUserId: 'u1');
      final entry = pending.firstWhere((e) => e.patientId == 'p-keep');
      expect(entry.retiredDeviceReason, equals('damaged'));
    });

    test('getAllRecords orders rows by createdAt descending', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-first'),
        ownerUserId: 'u1',
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await localDb.savePatient(
        _buildRecord(patientId: 'p-second'),
        ownerUserId: 'u1',
      );

      final all = await localDb.getAllRecords(ownerUserId: 'u1');
      expect(all.map((e) => e.patientId), equals(['p-second', 'p-first']));
    });

    test('getUnsyncedRecords excludes rows flagged as synced', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-a'),
        ownerUserId: 'u1',
      );
      await localDb.savePatient(
        _buildRecord(patientId: 'p-b'),
        ownerUserId: 'u1',
      );

      final raw = await rawConnection();
      await raw.update(
        'local_patients',
        {'is_synced': 1},
        where: 'patient_id = ?',
        whereArgs: ['p-a'],
      );

      final unsynced = await localDb.getUnsyncedRecords(ownerUserId: 'u1');
      expect(unsynced.map((e) => e.patientId), equals(['p-b']));
    });

    test('getUnsyncedRecords orders rows by createdAt ascending', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-old'),
        ownerUserId: 'u1',
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await localDb.savePatient(
        _buildRecord(patientId: 'p-new'),
        ownerUserId: 'u1',
      );

      final unsynced = await localDb.getUnsyncedRecords(ownerUserId: 'u1');
      expect(unsynced.map((e) => e.patientId), equals(['p-old', 'p-new']));
    });

    test('getUnsyncedCount reflects only rows with is_synced = 0', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-c'),
        ownerUserId: 'u1',
      );
      await localDb.savePatient(
        _buildRecord(patientId: 'p-d'),
        ownerUserId: 'u1',
      );
      expect(await localDb.getUnsyncedCount(ownerUserId: 'u1'), equals(2));

      final raw = await rawConnection();
      await raw.update(
        'local_patients',
        {'is_synced': 1},
        where: 'patient_id = ?',
        whereArgs: ['p-c'],
      );
      expect(await localDb.getUnsyncedCount(ownerUserId: 'u1'), equals(1));
    });

    group('filtrado por owner_user_id', () {
      test(
        'getAllRecords(ownerUserId: B) NO devuelve los pacientes de A',
        () async {
          await localDb.savePatient(
            _buildRecord(patientId: 'p-a1'),
            ownerUserId: 'nurse-a',
          );
          await localDb.savePatient(
            _buildRecord(patientId: 'p-a2'),
            ownerUserId: 'nurse-a',
          );

          final forDoctorB = await localDb.getAllRecords(
            ownerUserId: 'doctor-b',
          );

          expect(forDoctorB, isEmpty);
        },
      );

      test(
        'getAllRecords(ownerUserId: A) SÍ devuelve los pacientes propios',
        () async {
          await localDb.savePatient(
            _buildRecord(patientId: 'p-a3'),
            ownerUserId: 'nurse-a',
          );

          final forNurseA = await localDb.getAllRecords(ownerUserId: 'nurse-a');

          expect(forNurseA.map((e) => e.patientId), equals(['p-a3']));
        },
      );

      test(
        'getUnsyncedCount(ownerUserId: B) es 0 aunque A tenga pendientes',
        () async {
          await localDb.savePatient(
            _buildRecord(patientId: 'p-a4'),
            ownerUserId: 'nurse-a',
          );
          await localDb.savePatient(
            _buildRecord(patientId: 'p-a5'),
            ownerUserId: 'nurse-a',
          );

          expect(
            await localDb.getUnsyncedCount(ownerUserId: 'doctor-b'),
            equals(0),
          );
          expect(
            await localDb.getUnsyncedCount(ownerUserId: 'nurse-a'),
            equals(2),
          );
          expect(await localDb.getUnsyncedCount(), equals(2));
        },
      );

      test(
        'registros legados sin owner_user_id siguen siendo visibles',
        () async {
          final raw = await rawConnection();
          await raw.insert('local_patients', <String, Object?>{
            'patient_id': 'p-legacy',
            'device_uid': 'dev-legacy',
            'patient_name': 'Legacy',
            'record_json': '{}',
            'is_synced': 0,
            'created_at': DateTime.now().toIso8601String(),
          });

          final forAnyUser = await localDb.getAllRecords();

          expect(forAnyUser.map((e) => e.patientId), contains('p-legacy'));
        },
      );
    });

    test('markSynced deletes the local record entirely', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-e'),
        ownerUserId: 'u1',
      );
      await localDb.markSynced('p-e');

      expect(await localDb.getAllRecords(ownerUserId: 'u1'), isEmpty);
    });

    test(
      'markSynced con la revisión que sí se sincronizó borra el registro',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'p-rev1'),
          ownerUserId: 'u1',
        );
        final saved = (await localDb.getAllRecords(ownerUserId: 'u1')).single;
        expect(saved.revision, equals(0));

        await localDb.markSynced('p-rev1', revision: saved.revision);

        expect(await localDb.getAllRecords(ownerUserId: 'u1'), isEmpty);
      },
    );

    test('markSynced NO borra una edición hecha durante el POST', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-rev2'),
        ownerUserId: 'u1',
      );
      final original = (await localDb.getAllRecords(ownerUserId: 'u1')).single;
      expect(original.revision, equals(0));

      await localDb.savePatient(
        _buildRecord(patientId: 'p-rev2', firstName: 'Bea'),
        ownerUserId: 'u1',
      );

      await localDb.markSynced('p-rev2', revision: original.revision);

      final remaining = await localDb.getAllRecords(ownerUserId: 'u1');
      expect(remaining, hasLength(1));
      expect(remaining.single.revision, equals(1));
    });

    test('markSynced sin revisión sigue borrando por patientId', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-rev3'),
        ownerUserId: 'u1',
      );
      await localDb.markSynced('p-rev3');

      expect(await localDb.getAllRecords(ownerUserId: 'u1'), isEmpty);
    });

    test('markSyncError stores the error message on the row', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-f'),
        ownerUserId: 'u1',
      );
      await localDb.markSyncError('p-f', 'network error');

      final all = await localDb.getAllRecords(ownerUserId: 'u1');
      expect(all.single.syncError, equals('network error'));
    });

    test('markSyncError stores the HTTP status code on the row', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-f2'),
        ownerUserId: 'u1',
      );
      await localDb.markSyncError('p-f2', 'conflict', statusCode: 409);

      final all = await localDb.getAllRecords(ownerUserId: 'u1');
      final row = all.singleWhere((e) => e.patientId == 'p-f2');
      expect(row.syncError, equals('conflict'));
      expect(row.syncErrorCode, equals(409));
    });

    test('deleteRecord removes the row regardless of sync status', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-g'),
        ownerUserId: 'u1',
      );
      await localDb.deleteRecord('p-g');

      expect(await localDb.getAllRecords(ownerUserId: 'u1'), isEmpty);
    });

    test('clearAll removes every patient row', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-h'),
        ownerUserId: 'u1',
      );
      await localDb.savePatient(
        _buildRecord(patientId: 'p-i'),
        ownerUserId: 'u1',
      );
      await localDb.clearAll();

      expect(await localDb.getAllRecords(ownerUserId: 'u1'), isEmpty);
    });

    // ── Chip status ─────────────────────────────────────────────────────

    test('getChipStatus returns null for an empty patientId', () async {
      expect(await localDb.getChipStatus(''), isNull);
    });

    test('getChipStatus returns null when nothing is stale', () async {
      expect(await localDb.getChipStatus('unknown-patient'), isNull);
    });

    test('markChipsDirty is a no-op when patientId is empty', () async {
      await localDb.markChipsDirty('', patient: true);
      expect(await localDb.getChipStatus(''), isNull);
    });

    test('markChipsDirty is a no-op when no flag is requested', () async {
      await localDb.markChipsDirty('p-j');
      expect(await localDb.getChipStatus('p-j'), isNull);
    });

    test(
      'markChipsDirty creates a row with only the requested flag set',
      () async {
        await localDb.markChipsDirty('p-k', patient: true);

        final status = await localDb.getChipStatus('p-k');
        expect(status, isNotNull);
        expect(status!.patientChipDirty, isTrue);
        expect(status.guardianChipDirty, isFalse);
      },
    );

    test('markChipsDirty ORs onto existing dirty flags', () async {
      await localDb.markChipsDirty('p-l', patient: true);
      await localDb.markChipsDirty('p-l', guardian: true);

      final status = await localDb.getChipStatus('p-l');
      expect(status!.patientChipDirty, isTrue);
      expect(status.guardianChipDirty, isTrue);
    });

    test('clearChipsDirty is a no-op when patientId is empty', () async {
      await localDb.markChipsDirty('p-m', patient: true);
      await localDb.clearChipsDirty('', patient: true);

      expect(await localDb.getChipStatus('p-m'), isNotNull);
    });

    test(
      'clearChipsDirty is a no-op when there is no existing status',
      () async {
        await expectLater(
          localDb.clearChipsDirty('never-marked', patient: true),
          completes,
        );
        expect(await localDb.getChipStatus('never-marked'), isNull);
      },
    );

    test(
      'clearChipsDirty clears only the requested flag and keeps the row',
      () async {
        await localDb.markChipsDirty('p-n', patient: true, guardian: true);
        await localDb.clearChipsDirty('p-n', patient: true);

        final status = await localDb.getChipStatus('p-n');
        expect(status, isNotNull);
        expect(status!.patientChipDirty, isFalse);
        expect(status.guardianChipDirty, isTrue);
      },
    );

    test(
      'clearChipsDirty deletes the row once nothing is left dirty',
      () async {
        await localDb.markChipsDirty('p-o', patient: true, guardian: true);
        await localDb.clearChipsDirty('p-o', patient: true, guardian: true);

        expect(await localDb.getChipStatus('p-o'), isNull);
      },
    );

    test('clearAll also clears chip status rows', () async {
      await localDb.markChipsDirty('p-p', patient: true);
      await localDb.clearAll();

      expect(await localDb.getChipStatus('p-p'), isNull);
    });

    test(
      'clearAll(ownerUserId) conserva las filas pendientes de otros usuarios',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'p-u1'),
          ownerUserId: 'u1',
        );
        await localDb.savePatient(
          _buildRecord(patientId: 'p-u2'),
          ownerUserId: 'u2',
        );

        await localDb.clearAll(ownerUserId: 'u1');

        expect(await localDb.getAllRecords(ownerUserId: 'u1'), isEmpty);
        final remaining = await localDb.getAllRecords(ownerUserId: 'u2');
        expect(remaining.map((e) => e.patientId), equals(['p-u2']));
      },
    );
  });

  // ── LocalDatabase — (localStorage/sessionStorage Web path) ────────────────

  group('LocalDatabase (web code path)', () {
    late LocalDatabase localDb;
    late Map<String, String> webBackend;
    bool webSetShouldThrow = false;

    setUp(() {
      webBackend = {};
      webSetShouldThrow = false;
      localDb = LocalDatabase.forTesting(
        secureStorage: mockStorage,
        forceWeb: true,
        webGet: (key) async => webBackend[key],
        webSet: (key, value) async {
          if (webSetShouldThrow) {
            throw Exception('localStorage lleno o bloqueado');
          }
          webBackend[key] = value;
        },
        webRemove: (key) async => webBackend.remove(key),
        webClearAll: () async => webBackend.clear(),
        webList: (prefix) async => webBackend.entries
            .where((e) => e.key.startsWith(prefix))
            .toList(growable: false),
        webDeleteByPrefix: (prefix) async =>
            webBackend.removeWhere((k, _) => k.startsWith(prefix)),
      );
    });

    test(
      'savePatient guarda un registro recuperable por getAllRecords en Web',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'w-1'),
          ownerUserId: 'u1',
        );

        final all = await localDb.getAllRecords(ownerUserId: 'u1');
        expect(all, hasLength(1));
        expect(all.first.patientId, equals('w-1'));
        expect(all.first.patientName, equals('Ana G.'));
        expect(all.first.isSynced, isFalse);
        expect(all.first.revision, equals(0));
      },
    );

    test(
      'savePatient persiste el registro cifrado en el backend Web inyectado',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'w-cipher'),
          ownerUserId: 'u1',
        );

        const key = 'hwb_web_patient::w-cipher';
        expect(webBackend.containsKey(key), isTrue);
        expect(webBackend[key], isNot(contains('García')));
        expect(webBackend.containsKey('hwb_web_patients_store'), isFalse);
      },
    );

    test('savePatient incrementa la revisión en ediciones sucesivas', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'w-2', firstName: 'Ana'),
        ownerUserId: 'u1',
      );
      await localDb.savePatient(
        _buildRecord(patientId: 'w-2', firstName: 'Bea'),
        ownerUserId: 'u1',
      );

      final all = await localDb.getAllRecords(ownerUserId: 'u1');
      expect(all.single.revision, equals(1));
    });

    test('markSynced en Web respeta la guarda de revisión', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'w-3'),
        ownerUserId: 'u1',
      );
      final original = (await localDb.getAllRecords(ownerUserId: 'u1')).single;

      await localDb.savePatient(
        _buildRecord(patientId: 'w-3', firstName: 'Bea'),
        ownerUserId: 'u1',
      );
      await localDb.markSynced('w-3', revision: original.revision);

      final remaining = await localDb.getAllRecords(ownerUserId: 'u1');
      expect(remaining, hasLength(1));
      expect(remaining.single.revision, equals(1));
    });

    test('markSynced en Web borra cuando la revisión coincide', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'w-4'),
        ownerUserId: 'u1',
      );
      final saved = (await localDb.getAllRecords(ownerUserId: 'u1')).single;

      await localDb.markSynced('w-4', revision: saved.revision);

      expect(await localDb.getAllRecords(ownerUserId: 'u1'), isEmpty);
    });

    test('getUnsyncedRecords excluye filas ya sincronizadas en Web', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'w-5'),
        ownerUserId: 'u1',
      );
      await localDb.savePatient(
        _buildRecord(patientId: 'w-6'),
        ownerUserId: 'u1',
      );
      final saved = (await localDb.getAllRecords(
        ownerUserId: 'u1',
      )).firstWhere((e) => e.patientId == 'w-5');

      await localDb.markSynced('w-5', revision: saved.revision);

      final unsynced = await localDb.getUnsyncedRecords(ownerUserId: 'u1');
      expect(unsynced.map((e) => e.patientId), equals(['w-6']));
    });

    test('getUnsyncedCount cuenta solo lo pendiente en Web', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'w-7'),
        ownerUserId: 'u1',
      );
      await localDb.savePatient(
        _buildRecord(patientId: 'w-8'),
        ownerUserId: 'u1',
      );
      expect(await localDb.getUnsyncedCount(ownerUserId: 'u1'), equals(2));

      final saved = (await localDb.getAllRecords(
        ownerUserId: 'u1',
      )).firstWhere((e) => e.patientId == 'w-7');
      await localDb.markSynced('w-7', revision: saved.revision);

      expect(await localDb.getUnsyncedCount(ownerUserId: 'u1'), equals(1));
    });

    test(
      'Web: getAllRecords(ownerUserId: B) NO devuelve los pacientes de A',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'w-a1'),
          ownerUserId: 'nurse-a',
        );

        final forDoctorB = await localDb.getAllRecords(ownerUserId: 'doctor-b');

        expect(forDoctorB, isEmpty);
      },
    );

    test(
      'Web: getUnsyncedCount(ownerUserId: B) es 0 aunque A tenga pendientes',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'w-a2'),
          ownerUserId: 'nurse-a',
        );
        await localDb.savePatient(
          _buildRecord(patientId: 'w-a3'),
          ownerUserId: 'nurse-a',
        );

        expect(
          await localDb.getUnsyncedCount(ownerUserId: 'doctor-b'),
          equals(0),
        );
        expect(
          await localDb.getUnsyncedCount(ownerUserId: 'nurse-a'),
          equals(2),
        );
      },
    );

    test('markSyncError guarda el código y mensaje en Web', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'w-9'),
        ownerUserId: 'u1',
      );
      await localDb.markSyncError('w-9', 'conflict', statusCode: 409);

      final all = await localDb.getAllRecords(ownerUserId: 'u1');
      expect(all.single.syncError, equals('conflict'));
      expect(all.single.syncErrorCode, equals(409));
    });

    test('deleteRecord borra la fila en Web sin importar su estado', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'w-10'),
        ownerUserId: 'u1',
      );
      await localDb.deleteRecord('w-10');

      expect(await localDb.getAllRecords(ownerUserId: 'u1'), isEmpty);
    });

    test(
      'clearAll borra todos los registros y el chip status en Web',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'w-11'),
          ownerUserId: 'u1',
        );
        await localDb.markChipsDirty('w-11', patient: true);

        await localDb.clearAll();

        expect(await localDb.getAllRecords(ownerUserId: 'u1'), isEmpty);
        expect(await localDb.getChipStatus('w-11'), isNull);
      },
    );

    test(
      'markChipsDirty / clearChipsDirty funcionan sobre el backend Web',
      () async {
        await localDb.markChipsDirty('w-12', patient: true, guardian: true);
        var status = await localDb.getChipStatus('w-12');
        expect(status!.patientChipDirty, isTrue);
        expect(status.guardianChipDirty, isTrue);

        await localDb.clearChipsDirty('w-12', patient: true);
        status = await localDb.getChipStatus('w-12');
        expect(status!.patientChipDirty, isFalse);
        expect(status.guardianChipDirty, isTrue);
      },
    );

    test(
      'logEmergencyAccess / pendingEmergencyAccessLogs funcionan en Web',
      () async {
        await localDb.logEmergencyAccess(
          patientUid: '04:WEB',
          patientName: 'Ana Pérez',
          userId: 'user-1',
          ownerUserId: 'u1',
        );

        final pending = await localDb.pendingEmergencyAccessLogs(
          ownerUserId: 'u1',
        );
        expect(pending, hasLength(1));
        expect(pending.single['patient_uid'], '04:WEB');
        expect(pending.single['patient_name'], 'Ana Pérez');
        expect(pending.single['is_synced'], 0);
      },
    );

    test('Web: adopta la fila sin dueño del usuario actual y deja la de '
        'otro usuario', () async {
      await localDb.logEmergencyAccess(
        patientUid: '04:W-LEG',
        userId: 'user-a',
      );
      await localDb.logEmergencyAccess(
        patientUid: '04:W-OTHER',
        userId: 'user-c',
      );
      await localDb.logEmergencyAccess(
        patientUid: '04:W-OWN',
        userId: 'user-a',
        ownerUserId: 'user-a',
        organizationId: 'org-a',
      );

      final forA = await localDb.pendingEmergencyAccessLogs(
        ownerUserId: 'user-a',
      );
      expect(
        forA.map((r) => r['patient_uid']).toSet(),
        equals(<String>{'04:W-LEG', '04:W-OWN'}),
      );
      expect(forA.every((r) => r['owner_user_id'] == 'user-a'), isTrue);

      final all = await localDb.pendingEmergencyAccessLogs();
      final other = all.singleWhere((r) => r['patient_uid'] == '04:W-OTHER');
      expect(other['owner_user_id'], isNull);
      final legacy = all.singleWhere((r) => r['patient_uid'] == '04:W-LEG');
      expect(legacy['owner_user_id'], 'user-a');
    });

    test(
      'getUnsyncedEmergencyLogCount cuenta solo entradas sin sincronizar en Web',
      () async {
        await localDb.logEmergencyAccess(
          patientUid: '04:W-D1',
          ownerUserId: 'u1',
        );
        await localDb.logEmergencyAccess(
          patientUid: '04:W-D2',
          ownerUserId: 'u1',
        );
        expect(
          await localDb.getUnsyncedEmergencyLogCount(ownerUserId: 'u1'),
          equals(2),
        );

        final pending = await localDb.pendingEmergencyAccessLogs(
          ownerUserId: 'u1',
        );
        final firstId = pending.first['id'];
        await localDb.markEmergencyLogsSynced([firstId as int]);

        expect(
          await localDb.getUnsyncedEmergencyLogCount(ownerUserId: 'u1'),
          equals(1),
        );
      },
    );

    test('clearAll en Web conserva accesos de emergencia pendientes pero '
        'borra los ya sincronizados', () async {
      await localDb.logEmergencyAccess(
        patientUid: '04:W-PEND',
        ownerUserId: 'u1',
      );
      await localDb.logEmergencyAccess(
        patientUid: '04:W-DONE',
        ownerUserId: 'u1',
      );

      final pending = await localDb.pendingEmergencyAccessLogs(
        ownerUserId: 'u1',
      );
      final doneId = pending.firstWhere(
        (r) => r['patient_uid'] == '04:W-DONE',
      )['id'];
      await localDb.markEmergencyLogsSynced([doneId as int]);

      await localDb.clearAll();

      final remaining = await localDb.pendingEmergencyAccessLogs(
        ownerUserId: 'u1',
      );
      expect(remaining, hasLength(1));
      expect(remaining.single['patient_uid'], '04:W-PEND');
      expect(
        await localDb.getUnsyncedEmergencyLogCount(ownerUserId: 'u1'),
        equals(1),
      );
    });

    test('los contadores separan reintentables de bloqueados', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-ok'),
        ownerUserId: 'u1',
      );
      await localDb.savePatient(
        _buildRecord(patientId: 'p-409'),
        ownerUserId: 'u1',
      );
      await localDb.markSyncError('p-409', 'duplicada', statusCode: 409);
      await localDb.savePatient(
        _buildRecord(patientId: 'p-500'),
        ownerUserId: 'u1',
      );
      await localDb.markSyncError('p-500', 'server down', statusCode: 500);

      expect(
        await localDb.getRetryablePendingCount(ownerUserId: 'u1'),
        equals(2),
      );
      expect(await localDb.getBlockedCount(ownerUserId: 'u1'), equals(1));
      expect(await localDb.getUnsyncedCount(ownerUserId: 'u1'), equals(3));
    });
  });

  group('Clave de cifrado local', () {
    test('reutiliza una clave existente en el almacén seguro', () async {
      final existingKey = _validKeyBase64();
      inMemoryStorage[_kDbKeyStorageName] = existingKey;

      final localDb = LocalDatabase.forTesting(secureStorage: mockStorage);
      await localDb.savePatient(
        _buildRecord(patientId: 'k-1'),
        ownerUserId: 'u1',
      );

      expect(inMemoryStorage[_kDbKeyStorageName], equals(existingKey));
    });

    test(
      'si la lectura de la clave falla tras reintentos, lanza LocalKeyUnavailableException sin sobrescribir',
      () async {
        when(
          () => mockStorage.read(key: any(named: 'key')),
        ).thenThrow(Exception('secure storage read failed'));

        final localDb = LocalDatabase.forTesting(secureStorage: mockStorage);

        await expectLater(
          localDb.savePatient(
            _buildRecord(patientId: 'k-2'),
            ownerUserId: 'u1',
          ),
          throwsA(isA<LocalKeyUnavailableException>()),
        );
        expect(inMemoryStorage.containsKey(_kDbKeyStorageName), isFalse);
      },
    );

    test(
      'si no se puede persistir una clave nueva, savePatient falla con StateError',
      () async {
        when(
          () => mockStorage.write(
            key: any(named: 'key'),
            value: any(named: 'value'),
          ),
        ).thenThrow(Exception('secure storage write failed'));

        final localDb = LocalDatabase.forTesting(secureStorage: mockStorage);

        await expectLater(
          localDb.savePatient(
            _buildRecord(patientId: 'k-3'),
            ownerUserId: 'u1',
          ),
          throwsA(isA<StateError>()),
        );
      },
    );

    test('destroyEncryptionKey borra la clave del almacén seguro', () async {
      final localDb = LocalDatabase.forTesting(secureStorage: mockStorage);
      await localDb.savePatient(
        _buildRecord(patientId: 'k-4'),
        ownerUserId: 'u1',
      );
      expect(inMemoryStorage.containsKey(_kDbKeyStorageName), isTrue);

      await localDb.destroyEncryptionKey();

      verify(
        () => mockStorage.delete(key: any(named: 'key')),
      ).called(greaterThanOrEqualTo(1));
    });

    test(
      'destroyEncryptionKey no revienta si el almacén seguro falla al borrar',
      () async {
        when(
          () => mockStorage.delete(key: any(named: 'key')),
        ).thenThrow(Exception('secure storage delete failed'));

        final localDb = LocalDatabase.forTesting(secureStorage: mockStorage);
        await expectLater(localDb.destroyEncryptionKey(), completes);
      },
    );
  });

  group('_decryptPayload (vía getAllRecords, nativo)', () {
    late LocalDatabase localDb;

    Future<Database> rawConnection() async {
      final dbPath = p.join(await getDatabasesPath(), 'hwb_patients.db');
      return openDatabase(dbPath);
    }

    setUp(() async {
      localDb = LocalDatabase.instance;
      await localDb.clearAll();
    });

    test(
      'un registro heredado sin cifrar ({"..."}) se devuelve tal cual',
      () async {
        final db = await rawConnection();
        await db.insert('local_patients', <String, Object?>{
          'patient_id': 'legacy-1',
          'device_uid': 'dev-legacy',
          'patient_name': 'Legacy N.',
          'record_json': '{"patientId":"legacy-1"}',
          'is_synced': 0,
          'created_at': DateTime.now().toIso8601String(),
        });

        final all = await localDb.getAllRecords();
        final entry = all.firstWhere((e) => e.patientId == 'legacy-1');
        expect(entry.recordJson, equals('{"patientId":"legacy-1"}'));
      },
    );
  });

  group('Migraciones de esquema (nativo)', () {
    Future<String> dbPath() async =>
        p.join(await getDatabasesPath(), 'hwb_patients.db');

    test('onDowngrade: se registra y no revienta', () async {
      final path = await dbPath();

      if (!kIsWeb && await databaseExists(path)) {
        await deleteDatabase(path);
      }

      final dbInit = LocalDatabase.forTesting(secureStorage: mockStorage);
      LocalDatabase.setInstanceForTesting(dbInit);
      await dbInit.savePatient(
        _buildRecord(patientId: 'p-downgrade-init'),
        ownerUserId: 'u1',
      );

      final bump = await openDatabase(path);
      await bump.execute('PRAGMA user_version = 99');
      await bump.close();

      if (!kIsWeb && await databaseExists(path)) {
        await deleteDatabase(path);
      }

      final reinitialized = LocalDatabase.forTesting(
        secureStorage: mockStorage,
      );
      LocalDatabase.setInstanceForTesting(reinitialized);

      await expectLater(reinitialized.getAllRecords(), completes);

      await deleteDatabase(path);
      LocalDatabase.setInstanceForTesting(
        LocalDatabase.forTesting(secureStorage: mockStorage),
      );
    });

    test(
      'onUpgrade desde una v1 mínima agrega todas las columnas/tablas nuevas',
      () async {
        final path = await dbPath();
        await deleteDatabase(path);

        final v1 = await openDatabase(
          path,
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE local_patients (
                patient_id    TEXT PRIMARY KEY,
                device_uid    TEXT NOT NULL,
                patient_name  TEXT NOT NULL,
                record_json   TEXT NOT NULL,
                is_synced     INTEGER NOT NULL DEFAULT 0,
                sync_error    TEXT,
                created_at    TEXT NOT NULL,
                synced_at     TEXT
              )
            ''');
          },
        );
        await v1.insert('local_patients', <String, Object?>{
          'patient_id': 'pre-migracion',
          'device_uid': 'dev-pre',
          'patient_name': 'Pre M.',
          'record_json': '{}',
          'is_synced': 0,
          'created_at': DateTime.now().toIso8601String(),
        });
        await v1.close();

        LocalDatabase.setInstanceForTesting(
          LocalDatabase.forTesting(secureStorage: mockStorage),
        );
        final migrated = LocalDatabase.instance;
        final all = await migrated.getAllRecords();
        expect(all.map((e) => e.patientId), contains('pre-migracion'));

        final raw = await openDatabase(path);
        final columns = (await raw.rawQuery(
          'PRAGMA table_info(local_patients)',
        )).map((r) => r['name'] as String).toSet();
        expect(
          columns,
          containsAll(<String>[
            'sync_error_code',
            'revision',
            'owner_user_id',
            'organization_id',
            'pending_retired_reason',
          ]),
        );

        final tables = (await raw.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table'",
        )).map((r) => r['name'] as String).toSet();
        expect(tables, contains('nfc_chip_status'));
        expect(tables, contains('emergency_access_log'));
        expect(tables, contains('sync_notices'));
        expect(
          tables,
          containsAll(<String>['retired_devices', 'retired_devices_cursor']),
        );
        expect(tables, contains('nfc_write_metrics'));

        final emergencyColumns = (await raw.rawQuery(
          'PRAGMA table_info(emergency_access_log)',
        )).map((r) => r['name'] as String).toSet();
        expect(emergencyColumns, contains('client_event_id'));

        await deleteDatabase(path);
        LocalDatabase.setInstanceForTesting(
          LocalDatabase.forTesting(secureStorage: mockStorage),
        );
      },
    );

    test(
      'onUpgrade v14 -> v15 desbloquea filas bloqueadas por fallo FHIR',
      () async {
        final path = await dbPath();
        await deleteDatabase(path);

        final v14 = await openDatabase(
          path,
          version: 14,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE local_patients (
                patient_id    TEXT PRIMARY KEY,
                device_uid    TEXT NOT NULL,
                patient_name  TEXT NOT NULL,
                record_json   TEXT NOT NULL,
                is_synced     INTEGER NOT NULL DEFAULT 0,
                sync_error    TEXT,
                sync_error_code INTEGER,
                created_at    TEXT NOT NULL,
                attempts      INTEGER NOT NULL DEFAULT 0,
                synced_at     TEXT,
                revision      INTEGER NOT NULL DEFAULT 0,
                owner_user_id TEXT,
                organization_id TEXT,
                pending_retired_reason TEXT
              )
            ''');
          },
        );
        await v14.insert('local_patients', <String, Object?>{
          'patient_id': 'fhir-blocked',
          'device_uid': 'dev-fhir',
          'patient_name': 'Ana G.',
          'record_json': '{}',
          'is_synced': 0,
          'sync_error': 'Envío FHIR fallido: error',
          'sync_error_code': 422,
          'created_at': DateTime.now().toIso8601String(),
          'attempts': 8,
        });
        await v14.close();

        LocalDatabase.setInstanceForTesting(
          LocalDatabase.forTesting(secureStorage: mockStorage),
        );
        final migrated = LocalDatabase.instance;

        expect(await migrated.getBlockedCount(), equals(0));
        expect(await migrated.getRetryablePendingCount(), equals(1));
        final row = (await migrated.getUnsyncedRecords()).single;
        expect(row.syncError, equals('fhir_pending'));
        expect(row.syncErrorCode, equals(202));

        await deleteDatabase(path);
        LocalDatabase.setInstanceForTesting(
          LocalDatabase.forTesting(secureStorage: mockStorage),
        );
      },
    );
  });

  group('Log de emergencia — errores de base nativa', () {
    late LocalDatabase localDb;

    Future<Database> rawConnection() async {
      final dbPath = p.join(await getDatabasesPath(), 'hwb_patients.db');
      return openDatabase(dbPath);
    }

    const createEmergencyTableSql = '''
      CREATE TABLE IF NOT EXISTS emergency_access_log (
        id            INTEGER PRIMARY KEY AUTOINCREMENT,
        client_event_id TEXT,
        patient_uid   TEXT NOT NULL,
        patient_name  TEXT,
        user_id       TEXT,
        reason        TEXT NOT NULL,
        occurred_at   TEXT NOT NULL,
        is_synced     INTEGER NOT NULL DEFAULT 0
      )
    ''';

    setUp(() async {
      localDb = LocalDatabase.instance;
      await localDb.clearAll();
      final db = await rawConnection();
      await db.execute('DROP TABLE IF EXISTS emergency_access_log');
      await db.execute(createEmergencyTableSql);
    });

    tearDown(() async {
      final db = await rawConnection();
      await db.execute(createEmergencyTableSql);
    });

    test('logEmergencyAccess propaga el error si la tabla no existe', () async {
      final db = await rawConnection();
      await db.execute('DROP TABLE emergency_access_log');

      await expectLater(
        localDb.logEmergencyAccess(patientUid: '04:FAIL', ownerUserId: 'u1'),
        throwsA(anything),
      );
    });

    test(
      'pendingEmergencyAccessLogs propaga el error si la tabla no existe',
      () async {
        final db = await rawConnection();
        await db.execute('DROP TABLE emergency_access_log');

        await expectLater(
          localDb.pendingEmergencyAccessLogs(),
          throwsA(anything),
        );
      },
    );
  });

  group('Contadores nativos por owner', () {
    late LocalDatabase localDb;

    setUp(() async {
      localDb = LocalDatabase.instance;
      await localDb.clearAll();
    });

    test(
      'getRetryablePendingCount y getBlockedCount separan errores permanentes',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'n-ok'),
          ownerUserId: 'u1',
        );
        await localDb.savePatient(
          _buildRecord(patientId: 'n-409'),
          ownerUserId: 'u1',
        );
        await localDb.markSyncError('n-409', 'duplicada', statusCode: 409);
        await localDb.savePatient(
          _buildRecord(patientId: 'p-500'),
          ownerUserId: 'u1',
        );
        await localDb.markSyncError('p-500', 'server down', statusCode: 500);

        expect(
          await localDb.getRetryablePendingCount(ownerUserId: 'u1'),
          equals(2),
        );
        expect(await localDb.getBlockedCount(ownerUserId: 'u1'), equals(1));
      },
    );

    test('un 503 sync_in_progress sigue pendiente, no bloqueado', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'p-503'),
        ownerUserId: 'u1',
      );
      await localDb.markSyncError('p-503', 'sync_in_progress', statusCode: 503);

      expect(await localDb.getRetryablePendingCount(ownerUserId: 'u1'), 1);
      expect(await localDb.getBlockedCount(ownerUserId: 'u1'), 0);
    });

    test(
      'getRetryablePendingCount y getBlockedCount filtran por ownerUserId',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'n-a1'),
          ownerUserId: 'nurse-a',
        );
        await localDb.markSyncError('n-a1', 'conflict', statusCode: 409);

        await localDb.savePatient(
          _buildRecord(patientId: 'n-b1'),
          ownerUserId: 'nurse-b',
        );
        await localDb.markSyncError('n-b1', 'server error', statusCode: 500);

        expect(
          await localDb.getRetryablePendingCount(ownerUserId: 'nurse-b'),
          equals(1),
        );
        expect(
          await localDb.getRetryablePendingCount(ownerUserId: 'nurse-a'),
          equals(0),
        );
        expect(
          await localDb.getBlockedCount(ownerUserId: 'nurse-a'),
          equals(1),
        );
        expect(
          await localDb.getBlockedCount(ownerUserId: 'nurse-b'),
          equals(0),
        );
      },
    );
  });

  group('markSynced / markSyncError nativos (createdAt / revision)', () {
    late LocalDatabase localDb;

    setUp(() async {
      localDb = LocalDatabase.instance;
      await localDb.clearAll();
    });

    test(
      'markSynced con createdAt borra la fila cuyo created_at coincide',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'n-createdAt'),
          ownerUserId: 'u1',
        );
        final saved = (await localDb.getAllRecords(ownerUserId: 'u1')).single;

        await localDb.markSynced('n-createdAt', createdAt: saved.createdAt);

        expect(await localDb.getAllRecords(ownerUserId: 'u1'), isEmpty);
      },
    );

    test('markSynced con createdAt que NO coincide no borra la fila', () async {
      await localDb.savePatient(
        _buildRecord(patientId: 'n-createdAt2'),
        ownerUserId: 'u1',
      );

      await localDb.markSynced(
        'n-createdAt2',
        createdAt: '1999-01-01T00:00:00.000Z',
      );

      expect(await localDb.getAllRecords(ownerUserId: 'u1'), hasLength(1));
    });

    test(
      'markSyncError con revision actualiza el error sólo en esa revisión',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'n-rev'),
          ownerUserId: 'u1',
        );
        final saved = (await localDb.getAllRecords(ownerUserId: 'u1')).single;

        await localDb.markSyncError(
          'n-rev',
          'conflict',
          statusCode: 409,
          revision: saved.revision,
        );

        final updated = (await localDb.getAllRecords(ownerUserId: 'u1')).single;
        expect(updated.syncError, equals('conflict'));
        expect(updated.syncErrorCode, equals(409));
      },
    );
  });

  group('LocalDatabase (web) — errores de persistencia y filtros extra', () {
    late LocalDatabase localDb;
    late Map<String, String> webBackend;
    bool webSetShouldThrow = false;

    setUp(() {
      webBackend = {};
      webSetShouldThrow = false;
      localDb = LocalDatabase.forTesting(
        secureStorage: mockStorage,
        forceWeb: true,
        webGet: (key) async => webBackend[key],
        webSet: (key, value) async {
          if (webSetShouldThrow) {
            throw Exception('localStorage lleno o bloqueado');
          }
          webBackend[key] = value;
        },
        webRemove: (key) async => webBackend.remove(key),
        webClearAll: () async => webBackend.clear(),
        webList: (prefix) async => webBackend.entries
            .where((e) => e.key.startsWith(prefix))
            .toList(growable: false),
        webDeleteByPrefix: (prefix) async =>
            webBackend.removeWhere((k, _) => k.startsWith(prefix)),
      );
    });

    test('savePatient propaga el error si localStorage falla al escribir', () {
      webSetShouldThrow = true;
      expect(
        () => localDb.savePatient(
          _buildRecord(patientId: 'w-fail-save'),
          ownerUserId: 'u1',
        ),
        throwsA(anything),
      );
    });

    test(
      'logEmergencyAccess propaga el error si localStorage falla al escribir el log',
      () {
        webSetShouldThrow = true;
        expect(
          () => localDb.logEmergencyAccess(
            patientUid: '04:W-FAIL',
            ownerUserId: 'u1',
          ),
          throwsA(anything),
        );
      },
    );

    test(
      'markChipsDirty propaga el error si localStorage falla al escribir el chip status',
      () {
        webSetShouldThrow = true;
        expect(
          () => localDb.markChipsDirty('w-fail-chip', patient: true),
          throwsA(anything),
        );
      },
    );

    test(
      'un log de emergencia heredado sin client_event_id se completa y persiste',
      () async {
        webBackend['hwb_web_emergency_log'] = jsonEncode([
          {
            'id': 1,
            'patient_uid': '04:LEGACY-WEB',
            'reason': 'guardian_absent_offline',
            'occurred_at': DateTime.now().toIso8601String(),
            'is_synced': 0,
          },
        ]);

        final pending = await localDb.pendingEmergencyAccessLogs();
        final cid = pending.single['client_event_id'] as String?;
        expect(cid, isNotNull);
        expect(cid, isNotEmpty);

        final again = await localDb.pendingEmergencyAccessLogs();
        expect(again.single['client_event_id'], equals(cid));
      },
    );

    test(
      'getUnsyncedRecords(ownerUserId) en Web no incluye registros de otro owner',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'w-unsync-legacy'),
          ownerUserId: 'cualquier-usuario',
        );
        await localDb.savePatient(
          _buildRecord(patientId: 'w-unsync-other'),
          ownerUserId: 'otro-usuario',
        );

        final unsynced = await localDb.getUnsyncedRecords(
          ownerUserId: 'cualquier-usuario',
        );

        expect(unsynced.map((e) => e.patientId), contains('w-unsync-legacy'));
        expect(
          unsynced.map((e) => e.patientId),
          isNot(contains('w-unsync-other')),
        );
      },
    );

    test(
      'getRetryablePendingCount / getBlockedCount en Web excluyen registros de otro owner',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'w-owner-a'),
          ownerUserId: 'nurse-a',
        );
        await localDb.markSyncError('w-owner-a', 'conflict', statusCode: 409);

        await localDb.savePatient(
          _buildRecord(patientId: 'w-owner-b'),
          ownerUserId: 'nurse-b',
        );
        await localDb.markSyncError(
          'w-owner-b',
          'server down',
          statusCode: 500,
        );

        expect(
          await localDb.getRetryablePendingCount(ownerUserId: 'nurse-a'),
          equals(0),
        );
        expect(
          await localDb.getRetryablePendingCount(ownerUserId: 'nurse-b'),
          equals(1),
        );
        expect(
          await localDb.getBlockedCount(ownerUserId: 'nurse-a'),
          equals(1),
        );
        expect(
          await localDb.getBlockedCount(ownerUserId: 'nurse-b'),
          equals(0),
        );
      },
    );

    test(
      'markSyncError en Web ignora la actualización si la revisión no coincide',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'w-rev-mismatch'),
          ownerUserId: 'u1',
        );
        final saved = (await localDb.getAllRecords(ownerUserId: 'u1')).single;

        await localDb.markSyncError(
          'w-rev-mismatch',
          'conflict',
          statusCode: 409,
          revision: saved.revision + 99,
        );

        final unchanged = (await localDb.getAllRecords(
          ownerUserId: 'u1',
        )).single;
        expect(unchanged.syncError, isNull);
        expect(unchanged.syncErrorCode, isNull);
      },
    );

    test(
      'clearChipsDirty que limpia ambos flags borra la fila en Web',
      () async {
        await localDb.markChipsDirty(
          'w-chip-full-clear',
          patient: true,
          guardian: true,
        );
        expect(await localDb.getChipStatus('w-chip-full-clear'), isNotNull);

        await localDb.clearChipsDirty(
          'w-chip-full-clear',
          patient: true,
          guardian: true,
        );

        expect(await localDb.getChipStatus('w-chip-full-clear'), isNull);
      },
    );

    test('lectura sobre store Web corrupto lanza WebStoreCorruptionException y '
        'previene sobrescritura', () async {
      final quarantineWrites = <String, String>{};
      final db = LocalDatabase.forTesting(
        secureStorage: mockStorage,
        forceWeb: true,
        webGet: (key) async => 'NOT_VALID_JSON{{{',
        webSet: (key, val) async {
          if (!key.contains('::quarantine::')) {
            fail('No debería escribirse sobre la clave original "$key"');
          }
          quarantineWrites[key] = val;
        },
      );

      await expectLater(
        db.savePatient(_buildRecord(patientId: 'p-corrupt'), ownerUserId: 'u1'),
        throwsA(isA<WebStoreCorruptionException>()),
      );

      expect(quarantineWrites.values, contains('NOT_VALID_JSON{{{'));
    });

    test(
      'un registro Web corrupto entre varios no oculta ni pierde a los demás',
      () async {
        final webBackend = <String, String>{};
        final db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          forceWeb: true,
          webGet: (key) async => webBackend[key],
          webSet: (key, value) async => webBackend[key] = value,
          webRemove: (key) async => webBackend.remove(key),
          webList: (prefix) async => webBackend.entries
              .where((e) => e.key.startsWith(prefix))
              .toList(),
        );

        await db.savePatient(
          _buildRecord(patientId: 'w-ok-1'),
          ownerUserId: 'u1',
        );
        await db.savePatient(
          _buildRecord(patientId: 'w-ok-2'),
          ownerUserId: 'u1',
        );
        webBackend['hwb_web_patient::w-ok-1'] = 'NOT_VALID_JSON{{{';

        final all = await db.getAllRecords(ownerUserId: 'u1');

        expect(all.map((e) => e.patientId), equals(['w-ok-2']));
        expect(
          webBackend['hwb_web_patient::w-ok-1'],
          equals('NOT_VALID_JSON{{{'),
        );
        expect(
          webBackend.keys.any(
            (k) => k.startsWith('hwb_web_patient::w-ok-1::quarantine::'),
          ),
          isTrue,
        );
      },
    );
  });

  group('Métricas de escritura NFC (nativo)', () {
    NfcWriteMetric metric({int messageBytes = 173, String role = 'patient'}) =>
        NfcWriteMetric(
          deviceRole: role,
          payloadFormat: kCurrentNfcPayloadFormat,
          keyVersion: 0,
          payloadBytes: messageBytes - 29,
          messageBytes: messageBytes,
          chipCapacity: 492,
          writtenAt: DateTime.utc(2026, 11, 17, 21),
        );

    test('registra la escritura y queda pendiente, en orden', () async {
      final db = LocalDatabase.instance;

      await db.recordNfcWriteMetric(metric(messageBytes: 173));
      await db.recordNfcWriteMetric(
        metric(messageBytes: 704, role: 'guardian'),
      );

      final pending = await db.pendingNfcWriteMetrics();
      expect(pending, hasLength(2));
      expect(pending.first['message_bytes'], 173);
      expect(pending.first['device_role'], 'patient');
      expect(pending.last['device_role'], 'guardian');
      expect(pending.first['written_at'], '2026-11-17T21:00:00.000Z');
      expect(pending.first.containsKey('device_uid'), isFalse);
    });

    test('borra sólo lo que el servidor aceptó', () async {
      final db = LocalDatabase.instance;
      await db.recordNfcWriteMetric(metric(messageBytes: 100));
      await db.recordNfcWriteMetric(metric(messageBytes: 200));
      final first = (await db.pendingNfcWriteMetrics()).first['id']! as int;

      await db.deleteNfcWriteMetrics(<int>[first]);

      final pending = await db.pendingNfcWriteMetrics();
      expect(pending, hasLength(1));
      expect(pending.single['message_bytes'], 200);
    });

    test('borrar una lista vacía no toca nada', () async {
      final db = LocalDatabase.instance;
      await db.recordNfcWriteMetric(metric());

      await db.deleteNfcWriteMetrics(<int>[]);

      expect(await db.pendingNfcWriteMetrics(), hasLength(1));
    });

    test(
      'sin sincronizar nunca guarda más del tope: quedan las últimas',
      () async {
        final db = LocalDatabase.instance;
        const extra = 5;
        for (
          var i = 0;
          i < LocalDatabase.maxPendingNfcWriteMetrics + extra;
          i++
        ) {
          await db.recordNfcWriteMetric(metric(messageBytes: 100 + i));
        }

        final pending = await db.pendingNfcWriteMetrics();
        expect(pending, hasLength(LocalDatabase.maxPendingNfcWriteMetrics));
        expect(pending.first['message_bytes'], 100 + extra);
      },
    );

    test('la versión Web no guarda métricas: no escribe chips', () async {
      final webBackend = <String, String>{};
      final db = LocalDatabase.forTesting(
        secureStorage: mockStorage,
        forceWeb: true,
        webGet: (key) async => webBackend[key],
        webSet: (key, value) async => webBackend[key] = value,
        webRemove: (key) async => webBackend.remove(key),
        webList: (prefix) async =>
            webBackend.entries.where((e) => e.key.startsWith(prefix)).toList(),
      );

      await db.recordNfcWriteMetric(metric());

      expect(await db.pendingNfcWriteMetrics(), isEmpty);
      expect(webBackend, isEmpty);
    });

    test(
      'captura errores de SQLite sin lanzar si la tabla de métricas no existe',
      () async {
        final db = LocalDatabase.instance;
        final raw = await rawConnection();

        try {
          await raw.execute('DROP TABLE IF EXISTS nfc_write_metrics');

          await expectLater(db.recordNfcWriteMetric(metric()), completes);
          expect(await db.pendingNfcWriteMetrics(), isEmpty);
          await expectLater(db.deleteNfcWriteMetrics(<int>[1, 2]), completes);
        } finally {
          await raw.execute('''
            CREATE TABLE IF NOT EXISTS nfc_write_metrics (
              id                  INTEGER PRIMARY KEY AUTOINCREMENT,
              device_role         TEXT NOT NULL,
              payload_format      INTEGER NOT NULL,
              key_version         INTEGER NOT NULL,
              payload_bytes       INTEGER NOT NULL,
              message_bytes       INTEGER NOT NULL,
              chip_capacity       INTEGER NOT NULL,
              consultations_kept  INTEGER,
              consultations_total INTEGER,
              vaccines_kept       INTEGER,
              vaccines_total      INTEGER,
              written_at          TEXT NOT NULL
            )
          ''');
        }
      },
    );
  });

  group('Versiones de llave NFC observadas (nativo)', () {
    test(
      'registra la versión leída y queda pendiente de sincronizar',
      () async {
        final db = LocalDatabase.instance;

        await db.recordNfcKeyVersion(
          deviceUid: 'uid-A',
          deviceRole: 'patient',
          keyVersion: 0,
        );

        final pending = await db.pendingNfcKeyVersions();
        expect(pending, hasLength(1));
        expect(pending.first['device_uid'], 'uid-A');
        expect(pending.first['device_role'], 'patient');
        expect(pending.first['key_version'], 0);
        expect(pending.first['had_header'], 0);
      },
    );

    test('vuelve a leer el mismo chip: actualiza, no acumula', () async {
      final db = LocalDatabase.instance;

      await db.recordNfcKeyVersion(
        deviceUid: 'uid-B',
        deviceRole: 'patient',
        keyVersion: 0,
      );

      await db.recordNfcKeyVersion(
        deviceUid: 'uid-B',
        deviceRole: 'patient',
        keyVersion: 1,
        hadHeader: true,
      );

      final pending = await db.pendingNfcKeyVersions();

      expect(pending, hasLength(1));
      expect(pending.first['key_version'], 1);
      expect(pending.first['had_header'], 1);
    });

    test('distingue dispositivo de cuidador', () async {
      final db = LocalDatabase.instance;

      await db.recordNfcKeyVersion(
        deviceUid: 'uid-pac',
        deviceRole: 'patient',
        keyVersion: 1,
      );
      await db.recordNfcKeyVersion(
        deviceUid: 'uid-guard',
        deviceRole: 'guardian',
        keyVersion: 0,
      );

      final pending = await db.pendingNfcKeyVersions();
      final roles = <String?, Object?>{
        for (final r in pending) r['device_uid'] as String?: r['device_role'],
      };

      expect(roles['uid-pac'], 'patient');
      expect(roles['uid-guard'], 'guardian');
    });

    test('marcar como sincronizadas las saca de pendientes', () async {
      final db = LocalDatabase.instance;
      await db.recordNfcKeyVersion(
        deviceUid: 'uid-C',
        deviceRole: 'patient',
        keyVersion: 0,
      );
      await db.recordNfcKeyVersion(
        deviceUid: 'uid-D',
        deviceRole: 'guardian',
        keyVersion: 0,
      );

      await db.markNfcKeyVersionsSynced(<String>['uid-C']);

      final pending = await db.pendingNfcKeyVersions();
      expect(pending, hasLength(1));
      expect(pending.first['device_uid'], 'uid-D');
    });

    test('un UID vacío se ignora', () async {
      final db = LocalDatabase.instance;

      await db.recordNfcKeyVersion(
        deviceUid: '',
        deviceRole: 'patient',
        keyVersion: 0,
      );

      expect(await db.pendingNfcKeyVersions(), isEmpty);
    });

    test('marcar una lista vacía no revienta', () async {
      final db = LocalDatabase.instance;
      await db.markNfcKeyVersionsSynced(<String>[]);
      expect(await db.pendingNfcKeyVersions(), isEmpty);
    });
  });

  group('Excepciones personalizadas', () {
    test(
      'WebStoreCorruptionException.toString() formatea el mensaje correctamente',
      () {
        final exc = WebStoreCorruptionException('key_test', 'quarantine_test');
        expect(
          exc.toString(),
          equals(
            'WebStoreCorruptionException: no se pudo decodificar "key_test"; '
            'el contenido original se conservó en "quarantine_test".',
          ),
        );
      },
    );

    test(
      'AuditDecryptionException.toString() formatea el mensaje correctamente',
      () {
        final exc = AuditDecryptionException(42);
        expect(
          exc.toString(),
          equals(
            'AuditDecryptionException: no se pudo descifrar el registro de auditoría 42 por clave destruida o corrupta.',
          ),
        );
      },
    );
  });

  group('Cuarentena Web y getWebQuarantinedEntries', () {
    test(
      'getWebQuarantinedEntries devuelve vacio si no estamos en Web',
      () async {
        final db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          forceWeb: false,
        );
        final entries = await db.getWebQuarantinedEntries();
        expect(entries, isEmpty);
      },
    );

    test(
      'getWebQuarantinedEntries escanea prefijos e identifica claves en cuarentena en Web',
      () async {
        final webBackend = <String, String>{
          'hwb_web_patient::p1': '{}',
          'hwb_web_patient::p1::quarantine::2026-01-01': 'bad_json_patient',
          'hwb_web_chip::c1::quarantine::2026-01-01': 'bad_json_chip',
          'hwb_web_emlog::1::quarantine::2026-01-01': 'bad_json_log',
          'hwb_web_patient::p2': '{}',
        };

        final db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          forceWeb: true,
          webGet: (k) async => webBackend[k],
          webSet: (k, v) async => webBackend[k] = v,
          webList: (prefix) async => webBackend.entries
              .where((e) => e.key.startsWith(prefix))
              .toList(),
        );

        final quarantined = await db.getWebQuarantinedEntries();
        expect(quarantined, hasLength(3));
        expect(
          quarantined.map((e) => e.key),
          contains('hwb_web_patient::p1::quarantine::2026-01-01'),
        );
      },
    );

    test(
      'webQuarantinedKeysForTesting expone la lista de claves en cuarentena',
      () async {
        final webBackend = <String, String>{
          'hwb_web_patient::p1': 'INVALID_JSON',
        };

        final db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          forceWeb: true,
          webGet: (k) async => webBackend[k],
          webSet: (k, v) async => webBackend[k] = v,
          webList: (prefix) async => webBackend.entries
              .where((e) => e.key.startsWith(prefix))
              .toList(),
        );

        await expectLater(db.getAllRecords(), completes);

        expect(db.webQuarantinedKeysForTesting, isNotEmpty);
      },
    );

    test(
      'captura error si la escritura en cuarentena falla durante _webReadJsonRecord',
      () async {
        final db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          forceWeb: true,
          webGet: (k) async => 'CORRUPT_JSON',
          webSet: (k, v) async {
            if (k.contains('quarantine')) {
              throw Exception('Error al escribir en cuarentena');
            }
          },
        );

        await expectLater(
          db.savePatient(
            _buildRecord(patientId: 'p-corrupt-fail-quarantine'),
            ownerUserId: 'u1',
          ),
          throwsA(isA<WebStoreCorruptionException>()),
        );
      },
    );

    test(
      '_webAllLogRows maneja JSON ilegible poniendo la clave en cuarentena',
      () async {
        final webBackend = <String, String>{
          'hwb_web_emlog::10': 'JSON_CORRUPTO_LOG',
        };

        final db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          forceWeb: true,
          webGet: (k) async => webBackend[k],
          webSet: (k, v) async => webBackend[k] = v,
          webList: (prefix) async => webBackend.entries
              .where((e) => e.key.startsWith(prefix))
              .toList(),
        );

        final logs = await db.pendingEmergencyAccessLogs();
        expect(logs, isEmpty);
        expect(
          webBackend.keys.any(
            (k) => k.contains('hwb_web_emlog::10::quarantine::'),
          ),
          isTrue,
        );
      },
    );
  });

  group('Migración de cola Web heredada', () {
    test(
      'migra pacientes, chips y logs de las claves antiguas a los prefijos individuales',
      () async {
        final webBackend = <String, String>{
          'hwb_web_patients_store': jsonEncode({
            'p-leg1': {
              'patient_id': 'p-leg1',
              'device_uid': 'dev-leg1',
              'patient_name': 'Legacy Name',
              'record_json': '{}',
              'is_synced': 0,
              'created_at': '2026-01-01T00:00:00.000Z',
            },
          }),
          'hwb_web_chip_status': jsonEncode({
            'p-leg1': {'patient_id': 'p-leg1', 'patient_chip_dirty': 1},
          }),
          'hwb_web_emergency_log': jsonEncode([
            {'id': 50, 'patient_uid': '04:LEGACY', 'is_synced': 0},
          ]),
        };

        final db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          forceWeb: true,
          webGet: (k) async => webBackend[k],
          webSet: (k, v) async => webBackend[k] = v,
          webRemove: (k) async => webBackend.remove(k),
          webList: (prefix) async => webBackend.entries
              .where((e) => e.key.startsWith(prefix))
              .toList(),
        );

        await db.getAllRecords();

        expect(webBackend.containsKey('hwb_web_patient::p-leg1'), isTrue);
        expect(webBackend.containsKey('hwb_web_chip::p-leg1'), isTrue);
        expect(webBackend.containsKey('hwb_web_emlog::50'), isTrue);
        expect(webBackend.containsKey('hwb_web_patients_store'), isFalse);
        expect(webBackend.containsKey('hwb_web_chip_status'), isFalse);
        expect(webBackend.containsKey('hwb_web_emergency_log'), isFalse);
      },
    );

    test(
      'si _ensureWebMigrated ya está en ejecución, reutiliza el completer activo',
      () async {
        final webBackend = <String, String>{};
        final completer = Completer<String?>();
        int patientsStoreReads = 0;

        final db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          forceWeb: true,
          webGet: (k) async {
            if (k == 'hwb_web_patients_store') {
              patientsStoreReads++;
              return completer.future;
            }
            return webBackend[k];
          },
          webSet: (k, v) async => webBackend[k] = v,
          webList: (prefix) async => [],
        );

        final future1 = db.getAllRecords();
        final future2 = db.getAllRecords();

        completer.complete(null);
        final results = await Future.wait([future1, future2]);

        expect(patientsStoreReads, equals(1));
        expect(results[0], isEmpty);
        expect(results[1], isEmpty);
      },
    );
  });

  group('_withWebLock reentrada', () {
    test(
      'ejecuta directamente la acción si ya nos encontramos dentro de la misma Zone',
      () async {
        final webBackend = <String, String>{};

        final db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          forceWeb: true,
          webGet: (k) async => webBackend[k],
          webSet: (k, v) async => webBackend[k] = v,
          webList: (prefix) async => webBackend.entries
              .where((e) => e.key.startsWith(prefix))
              .toList(),
        );

        await expectLater(
          db.savePatient(
            _buildRecord(patientId: 'p-lock-zone'),
            ownerUserId: 'u1',
          ),
          completes,
        );
      },
    );
  });

  group('NFC Key Version en Web y tratamiento de errores', () {
    test(
      'recordNfcKeyVersion, pendingNfcKeyVersions y markNfcKeyVersionsSynced en Web',
      () async {
        final webBackend = <String, String>{};

        final db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          forceWeb: true,
          webGet: (k) async => webBackend[k],
          webSet: (k, v) async => webBackend[k] = v,
          webList: (prefix) async => webBackend.entries
              .where((e) => e.key.startsWith(prefix))
              .toList(),
        );

        await db.recordNfcKeyVersion(
          deviceUid: 'web-uid-1',
          deviceRole: 'patient',
          keyVersion: 2,
        );

        var pending = await db.pendingNfcKeyVersions();
        expect(pending, hasLength(1));
        expect(pending.first['device_uid'], equals('web-uid-1'));

        await db.markNfcKeyVersionsSynced(['web-uid-1']);
        pending = await db.pendingNfcKeyVersions();
        expect(pending, isEmpty);
      },
    );

    test('captura errores al guardar o leer versiones de llave NFC', () async {
      final db = LocalDatabase.forTesting(
        secureStorage: mockStorage,
        forceWeb: true,
        webSet: (k, v) async {
          if (k.startsWith('hwb_web_keyver::')) {
            throw Exception('Error escribiendo llave NFC');
          }
        },
        webList: (p) async {
          if (p.startsWith('hwb_web_keyver::')) {
            throw Exception('Error leyendo llave NFC');
          }
          return [];
        },
      );

      await expectLater(
        db.recordNfcKeyVersion(
          deviceUid: 'fail-uid',
          deviceRole: 'patient',
          keyVersion: 1,
        ),
        completes,
      );

      final pending = await db.pendingNfcKeyVersions();
      expect(pending, isEmpty);

      await expectLater(db.markNfcKeyVersionsSynced(['fail-uid']), completes);
    });

    test(
      'omite filas corruptas sin crashear en _webAllKeyVersionRows',
      () async {
        final webBackend = <String, String>{
          'hwb_web_keyver::u1': 'JSON_INVALIDO_KEY_VERSION',
        };

        final db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          forceWeb: true,
          webGet: (k) async => webBackend[k],
          webList: (prefix) async => webBackend.entries
              .where((e) => e.key.startsWith(prefix))
              .toList(),
        );

        final pending = await db.pendingNfcKeyVersions();
        expect(pending, isEmpty);
      },
    );
  });

  group('Cifrado y descifrado de registros de auditoría', () {
    test(
      'omite el log si el payload de auditoria está corrupto o truncado (no lanza)',
      () async {
        final localDb = LocalDatabase.instance;
        await localDb.clearAll();

        final raw = await rawConnection();
        final invalidPayload = base64Encode(Uint8List(10));

        await raw.insert('emergency_access_log', <String, Object?>{
          'patient_uid': '04:CORRUPT',
          'patient_name': invalidPayload,
          'reason': 'guardian_absent_offline',
          'occurred_at': DateTime.now().toIso8601String(),
          'is_synced': 0,
        });

        final logs = await localDb.pendingEmergencyAccessLogs();
        expect(logs, isEmpty);
      },
    );

    test(
      'omite el log si falla el descifrado del user_id en el log de auditoría (no lanza)',
      () async {
        final localDb = LocalDatabase.instance;
        await localDb.clearAll();

        final raw = await rawConnection();
        final invalidPayload = base64Encode(Uint8List(10));

        await raw.insert('emergency_access_log', <String, Object?>{
          'patient_uid': '04:CORRUPT_USER',
          'user_id': invalidPayload,
          'reason': 'guardian_absent_offline',
          'occurred_at': DateTime.now().toIso8601String(),
          'is_synced': 0,
        });

        final logs = await localDb.pendingEmergencyAccessLogs();
        expect(logs, isEmpty);
      },
    );

    test(
      'reutiliza la clave de cifrado de auditoria si ya existe en SecureStorage',
      () async {
        final existingKey = _validKeyBase64();
        inMemoryStorage['hwb_sqlite_audit_aes_key'] = existingKey;

        final localDb = LocalDatabase.forTesting(secureStorage: mockStorage);
        await localDb.logEmergencyAccess(
          patientUid: '04:KEY_EXISTS',
          patientName: 'Juan',
          ownerUserId: 'u1',
        );

        expect(
          inMemoryStorage['hwb_sqlite_audit_aes_key'],
          equals(existingKey),
        );
      },
    );

    test(
      'captura error al leer clave de auditoría y lanza LocalKeyUnavailableException sin sobrescribir',
      () async {
        when(
          () => mockStorage.read(key: 'hwb_sqlite_audit_aes_key'),
        ).thenThrow(Exception('Error de lectura SecureStorage'));

        final localDb = LocalDatabase.forTesting(secureStorage: mockStorage);
        await expectLater(
          localDb.logEmergencyAccess(
            patientUid: '04:READ_FAIL',
            patientName: 'Pedro',
            ownerUserId: 'u1',
          ),
          throwsA(isA<LocalKeyUnavailableException>()),
        );

        expect(
          inMemoryStorage.containsKey('hwb_sqlite_audit_aes_key'),
          isFalse,
        );
      },
    );

    test(
      'lanza StateError si falla la persistencia de la clave de auditoría',
      () async {
        when(
          () => mockStorage.write(
            key: 'hwb_sqlite_audit_aes_key',
            value: any(named: 'value'),
          ),
        ).thenThrow(Exception('Error de escritura SecureStorage'));

        final localDb = LocalDatabase.forTesting(secureStorage: mockStorage);
        await expectLater(
          localDb.logEmergencyAccess(
            patientUid: '04:WRITE_FAIL',
            patientName: 'Maria',
            ownerUserId: 'u1',
          ),
          throwsA(isA<StateError>()),
        );
      },
    );
  });

  group('Consultas de conteos huérfanos', () {
    test('getUnsyncedEmergencyLogCount con ownerUserId en Web', () async {
      final webBackend = <String, String>{};
      final dbWeb = LocalDatabase.forTesting(
        secureStorage: mockStorage,
        forceWeb: true,
        webGet: (k) async => webBackend[k],
        webSet: (k, v) async => webBackend[k] = v,
        webList: (prefix) async =>
            webBackend.entries.where((e) => e.key.startsWith(prefix)).toList(),
      );

      await dbWeb.logEmergencyAccess(
        patientUid: '04:L1',
        ownerUserId: 'user-A',
      );
      await dbWeb.logEmergencyAccess(
        patientUid: '04:L2',
        ownerUserId: 'user-B',
      );

      expect(
        await dbWeb.getUnsyncedEmergencyLogCount(ownerUserId: 'user-A'),
        equals(1),
      );
    });

    test(
      'destroyEncryptionKey en Web limpia el almacén con webClearAll',
      () async {
        bool clearAllCalled = false;
        final dbWeb = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          forceWeb: true,
          webClearAll: () async {
            clearAllCalled = true;
          },
        );

        await dbWeb.destroyEncryptionKey();
        expect(clearAllCalled, isTrue);
      },
    );

    test('destroyEncryptionKey captura error si webClearAll falla', () async {
      final dbWeb = LocalDatabase.forTesting(
        secureStorage: mockStorage,
        forceWeb: true,
        webClearAll: () async {
          throw Exception('Error borrando storage web');
        },
      );

      await expectLater(dbWeb.destroyEncryptionKey(), completes);
    });
  });

  group('Cobertura adicional — LocalDatabase', () {
    LocalDatabase buildWebDb(
      Map<String, String> backend, {
      Future<void> Function(String key, String value)? onSet,
    }) {
      return LocalDatabase.forTesting(
        secureStorage: mockStorage,
        forceWeb: true,
        webGet: (String key) async => backend[key],
        webSet: (String key, String value) async {
          backend[key] = value;
          if (onSet != null) await onSet(key, value);
        },
        webRemove: (String key) async => backend.remove(key),
        webClearAll: () async => backend.clear(),
        webList: (String prefix) async => backend.entries
            .where((MapEntry<String, String> e) => e.key.startsWith(prefix))
            .toList(growable: false),
        webDeleteByPrefix: (String prefix) async =>
            backend.removeWhere((String k, String _) => k.startsWith(prefix)),
      );
    }

    test('una llamada anidada desde dentro del lock reutiliza la zona y no se '
        'bloquea', () async {
      final backend = <String, String>{};
      late final LocalDatabase db;
      var reentered = false;
      db = buildWebDb(
        backend,
        onSet: (String key, String _) async {
          if (key.startsWith('hwb_web_patient::') && !reentered) {
            reentered = true;
            await db.deleteRecord('p-otro');
          }
        },
      );

      await db
          .savePatient(_buildRecord(patientId: 'p-nest'), ownerUserId: 'u1')
          .timeout(const Duration(seconds: 5));

      expect(reentered, isTrue);
      final all = await db.getAllRecords(ownerUserId: 'u1');
      expect(all.map((LocalPatientEntry e) => e.patientId), contains('p-nest'));
    });

    test(
      'omite el log si el payload de auditoría no es base64 válido',
      () async {
        final localDb = LocalDatabase.instance;
        await localDb.clearAll();

        final raw = await rawConnection();

        await raw.insert('emergency_access_log', <String, Object?>{
          'patient_uid': '04:BAD_B64',
          'user_id': 'ey!!invalido==',
          'reason': 'guardian_absent_offline',
          'occurred_at': DateTime.now().toIso8601String(),
          'is_synced': 0,
        });

        final logs = await localDb.pendingEmergencyAccessLogs();
        expect(logs, isEmpty);
      },
    );

    test('descifra un payload de auditoría sin relleno base64', () async {
      final localDb = LocalDatabase.instance;
      await localDb.clearAll();
      final raw = await rawConnection();
      await raw.delete('emergency_access_log');

      await localDb.logEmergencyAccess(
        patientUid: '04:NOPAD',
        patientName: 'Ana Ruiz',
        userId: 'doc-1',
        ownerUserId: 'u1',
      );
      final stored = await raw.query('emergency_access_log');
      expect(stored.single['user_id'], isNot(contains('=')));
      expect(stored.single['patient_name'], isNot(contains('=')));

      final pending = await localDb.pendingEmergencyAccessLogs(
        ownerUserId: 'u1',
      );
      expect(pending.single['user_id'], equals('doc-1'));
      expect(pending.single['patient_name'], equals('Ana Ruiz'));
    });

    test('deja en claro un valor heredado que no es un ciphertext', () async {
      final localDb = LocalDatabase.instance;
      await localDb.clearAll();
      final raw = await rawConnection();
      await raw.delete('emergency_access_log');
      await raw.insert('emergency_access_log', <String, Object?>{
        'patient_uid': '04:PLAIN',
        'patient_name': 'Ana Ruiz',
        'user_id': '3f2c1a9e-1111-4222-8333-944455556666',
        'reason': 'guardian_absent_offline',
        'occurred_at': DateTime.now().toIso8601String(),
        'is_synced': 0,
      });

      final pending = await localDb.pendingEmergencyAccessLogs();
      expect(pending.single['patient_name'], equals('Ana Ruiz'));
      expect(
        pending.single['user_id'],
        equals('3f2c1a9e-1111-4222-8333-944455556666'),
      );
    });

    test(
      'omite el log si el payload de auditoría no es base64 válido',
      () async {
        final localDb = LocalDatabase.instance;
        await localDb.clearAll();

        final raw = await rawConnection();

        await raw.insert('emergency_access_log', <String, Object?>{
          'patient_uid': '04:BAD_B64',
          'user_id': 'ey!!invalido==',
          'reason': 'guardian_absent_offline',
          'occurred_at': DateTime.now().toIso8601String(),
          'is_synced': 0,
        });

        final logs = await localDb.pendingEmergencyAccessLogs();
        expect(logs, isEmpty);
      },
    );

    test('web: filtra los logs pendientes por ownerUserId', () async {
      final db = buildWebDb(<String, String>{});
      await db.logEmergencyAccess(
        patientUid: '04:A',
        patientName: 'Ana Pérez',
        userId: 'doc-1',
        ownerUserId: 'owner-A',
      );
      await db.logEmergencyAccess(
        patientUid: '04:B',
        patientName: 'Beto Ruiz',
        userId: 'doc-2',
        ownerUserId: 'owner-B',
      );
      await db.logEmergencyAccess(patientUid: '04:C');

      final all = await db.pendingEmergencyAccessLogs();
      expect(
        all.map((Map<String, Object?> r) => r['patient_uid']),
        unorderedEquals(<String>['04:A', '04:B', '04:C']),
      );

      final mine = await db.pendingEmergencyAccessLogs(ownerUserId: 'owner-A');
      expect(
        mine.map((Map<String, Object?> r) => r['patient_uid']),
        unorderedEquals(<String>['04:A', '04:C']),
      );
      expect(mine.every((r) => r['owner_user_id'] == 'owner-A'), isTrue);
      final own = mine.singleWhere((r) => r['patient_uid'] == '04:A');
      expect(own['user_id'], equals('doc-1'));
      expect(own['patient_name'], equals('Ana Pérez'));

      final none = await db.pendingEmergencyAccessLogs(
        ownerUserId: 'owner-inexistente',
      );
      expect(none, isEmpty);
    });

    test(
      'web: el filtro por owner excluye los logs ya sincronizados',
      () async {
        final db = buildWebDb(<String, String>{});
        await db.logEmergencyAccess(
          patientUid: '04:S1',
          ownerUserId: 'owner-A',
        );
        await db.logEmergencyAccess(
          patientUid: '04:S2',
          ownerUserId: 'owner-A',
        );

        final pending = await db.pendingEmergencyAccessLogs(
          ownerUserId: 'owner-A',
        );
        expect(pending, hasLength(2));

        final syncedId = (pending.first['id'] as num).toInt();
        await db.markEmergencyLogsSynced(<int>[syncedId]);

        final remaining = await db.pendingEmergencyAccessLogs(
          ownerUserId: 'owner-A',
        );
        expect(remaining, hasLength(1));
        expect((remaining.single['id'] as num).toInt(), isNot(syncedId));
      },
    );

    test('nativo: filtra los logs pendientes por ownerUserId', () async {
      final db = LocalDatabase.instance;
      await db.clearAll();

      await db.logEmergencyAccess(
        patientUid: '04:NA',
        patientName: 'Ana Pérez',
        userId: 'doc-1',
        ownerUserId: 'owner-A',
      );
      await db.logEmergencyAccess(
        patientUid: '04:NB',
        patientName: 'Beto Ruiz',
        userId: 'doc-2',
        ownerUserId: 'owner-B',
      );
      await db.logEmergencyAccess(patientUid: '04:NC');

      final all = await db.pendingEmergencyAccessLogs();
      expect(
        all.map((Map<String, Object?> r) => r['patient_uid']),
        unorderedEquals(<String>['04:NA', '04:NB', '04:NC']),
      );

      final mine = await db.pendingEmergencyAccessLogs(ownerUserId: 'owner-A');
      expect(
        mine.map((Map<String, Object?> r) => r['patient_uid']),
        unorderedEquals(<String>['04:NA', '04:NC']),
      );
      expect(mine.every((r) => r['owner_user_id'] == 'owner-A'), isTrue);
      final own = mine.singleWhere((r) => r['patient_uid'] == '04:NA');
      expect(own['user_id'], equals('doc-1'));
      expect(own['patient_name'], equals('Ana Pérez'));

      final none = await db.pendingEmergencyAccessLogs(
        ownerUserId: 'owner-inexistente',
      );
      expect(none, isEmpty);
    });

    test(
      'nativo: el filtro por owner excluye los logs sincronizados',
      () async {
        final db = LocalDatabase.instance;
        await db.clearAll();

        await db.logEmergencyAccess(
          patientUid: '04:NS1',
          ownerUserId: 'owner-A',
        );
        await db.logEmergencyAccess(
          patientUid: '04:NS2',
          ownerUserId: 'owner-A',
        );

        final pending = await db.pendingEmergencyAccessLogs(
          ownerUserId: 'owner-A',
        );
        expect(pending, hasLength(2));

        final syncedId = (pending.first['id'] as num).toInt();
        await db.markEmergencyLogsSynced(<int>[syncedId]);

        final remaining = await db.pendingEmergencyAccessLogs(
          ownerUserId: 'owner-A',
        );
        expect(remaining, hasLength(1));
        expect((remaining.single['id'] as num).toInt(), isNot(syncedId));
      },
    );

    test(
      'web: savePatient con isSynced true fija is_synced y synced_at',
      () async {
        final db = buildWebDb(<String, String>{});

        await db.savePatient(
          _buildRecord(patientId: 'w-synced'),
          ownerUserId: 'u1',
          isSynced: true,
        );

        final entry = (await db.getAllRecords(ownerUserId: 'u1')).single;
        expect(entry.isSynced, isTrue);
        expect(entry.syncedAt, isNotNull);
        expect(DateTime.tryParse(entry.syncedAt!), isNotNull);
      },
    );

    test('web: savePatient sin isSynced deja synced_at en null', () async {
      final db = buildWebDb(<String, String>{});

      await db.savePatient(
        _buildRecord(patientId: 'w-unsynced'),
        ownerUserId: 'u1',
      );

      final entry = (await db.getAllRecords(ownerUserId: 'u1')).single;
      expect(entry.isSynced, isFalse);
      expect(entry.syncedAt, isNull);
    });

    test(
      'nativo: savePatient con isSynced true fija is_synced y synced_at',
      () async {
        final db = LocalDatabase.instance;

        await db.savePatient(
          _buildRecord(patientId: 'n-synced'),
          ownerUserId: 'u1',
          isSynced: true,
        );

        final entry = (await db.getAllRecords(ownerUserId: 'u1')).single;
        expect(entry.isSynced, isTrue);
        expect(entry.syncedAt, isNotNull);
        expect(DateTime.tryParse(entry.syncedAt!), isNotNull);
      },
    );

    test('nativo: savePatient sin isSynced deja synced_at en null', () async {
      final db = LocalDatabase.instance;

      await db.savePatient(
        _buildRecord(patientId: 'n-unsynced'),
        ownerUserId: 'u1',
      );

      final entry = (await db.getAllRecords(ownerUserId: 'u1')).single;
      expect(entry.isSynced, isFalse);
      expect(entry.syncedAt, isNull);
    });
  });

  group('onDowngrade real (archivo con versión mayor a la de la app)', () {
    test(
      'reabrir una base con user_version mayor conserva los datos y alinea la versión',
      () async {
        final path = p.join(await getDatabasesPath(), 'hwb_patients.db');
        if (await databaseExists(path)) await deleteDatabase(path);

        final future = await openDatabase(
          path,
          version: 99,
          onCreate: (Database db, int version) async {
            await db.execute('''
              CREATE TABLE local_patients (
                patient_id    TEXT PRIMARY KEY,
                device_uid    TEXT NOT NULL,
                patient_name  TEXT NOT NULL,
                record_json   TEXT NOT NULL,
                is_synced     INTEGER NOT NULL DEFAULT 0,
                sync_error    TEXT,
                sync_error_code INTEGER,
                created_at    TEXT NOT NULL,
                synced_at     TEXT,
                revision      INTEGER NOT NULL DEFAULT 0,
                owner_user_id TEXT,
                organization_id TEXT,
                pending_retired_reason TEXT
              )
            ''');
          },
        );
        await future.insert('local_patients', <String, Object?>{
          'patient_id': 'p-futuro',
          'device_uid': 'dev-futuro',
          'patient_name': 'Futuro N.',
          'record_json': '{"patientId":"p-futuro"}',
          'is_synced': 0,
          'created_at': DateTime.now().toIso8601String(),
        });
        await future.close();

        final reopened = LocalDatabase.forTesting(secureStorage: mockStorage);
        LocalDatabase.setInstanceForTesting(reopened);

        final all = await reopened.getAllRecords();

        expect(all.map((LocalPatientEntry e) => e.patientId), <String>[
          'p-futuro',
        ]);

        final check = await openDatabase(path);
        final versionRow = await check.rawQuery('PRAGMA user_version');
        expect(versionRow.first['user_version'] as int, lessThan(99));
        await check.close();
      },
    );
  });

  group('iOS/macOS: llave solo-dispositivo y base fuera de las copias', () {
    late MockSecureStorage legacyStorage;
    final Map<String, String> legacyMemory = <String, String>{};
    late Directory tmpRoot;
    late Directory legacyDir;
    late Directory protectedRoot;
    final List<String> excluded = <String>[];
    final List<LocalDatabase> openedDbs = <LocalDatabase>[];

    void stubStorage(MockSecureStorage mock, Map<String, String> memory) {
      when(() => mock.read(key: any(named: 'key'))).thenAnswer(
        (invocation) async => memory[invocation.namedArguments[#key] as String],
      );
      when(
        () => mock.write(
          key: any(named: 'key'),
          value: any(named: 'value'),
        ),
      ).thenAnswer((invocation) async {
        memory[invocation.namedArguments[#key] as String] =
            invocation.namedArguments[#value] as String;
      });
      when(() => mock.delete(key: any(named: 'key'))).thenAnswer((
        invocation,
      ) async {
        memory.remove(invocation.namedArguments[#key] as String);
      });
    }

    String legacyDbPath() => p.join(legacyDir.path, 'hwb_patients.db');
    String protectedDir() => p.join(protectedRoot.path, 'hwb_db');
    String protectedDbPath() => p.join(protectedDir(), 'hwb_patients.db');

    LocalDatabase iosDb({Future<void> Function(String path)? exclude}) {
      final db = LocalDatabase.forTesting(
        secureStorage: mockStorage,
        legacySecureStorage: legacyStorage,
        platformOverride: TargetPlatform.iOS,
        legacyDatabasesDirectory: () async => legacyDir.path,
        protectedDirectory: () async => protectedRoot.path,
        excludeFromBackup:
            exclude ?? ((String path) async => excluded.add(path)),
      );
      openedDbs.add(db);
      return db;
    }

    Future<void> seedLegacyInstall(String patientId) async {
      final LocalDatabase old = LocalDatabase.forTesting(
        secureStorage: legacyStorage,
        legacyDatabasesDirectory: () async => legacyDir.path,
      );
      openedDbs.add(old);
      await old.savePatient(
        _buildRecord(patientId: patientId),
        ownerUserId: 'u1',
      );
      expect(File(legacyDbPath()).existsSync(), isTrue);
      expect(legacyMemory.containsKey(_kDbKeyStorageName), isTrue);
    }

    setUp(() async {
      legacyMemory.clear();
      excluded.clear();
      openedDbs.clear();
      legacyStorage = MockSecureStorage();
      stubStorage(legacyStorage, legacyMemory);
      tmpRoot = await Directory.systemTemp.createTemp('hwb_ios_test_');
      legacyDir = await Directory(
        p.join(tmpRoot.path, 'Documents'),
      ).create(recursive: true);
      protectedRoot = await Directory(
        p.join(tmpRoot.path, 'Library', 'Application Support'),
      ).create(recursive: true);
    });

    tearDown(() async {
      for (final db in openedDbs) {
        await db.closeForTesting();
      }
      await LocalDatabase.instance.closeForTesting();
      if (await tmpRoot.exists()) {
        try {
          await tmpRoot.delete(recursive: true);
        } catch (_) {}
      }
    });

    test(
      'el almacén por defecto usa first_unlock_this_device y servicio propio',
      () {
        final FlutterSecureStorage storage =
            LocalDatabase.defaultSecureStorageForTesting;

        expect(
          storage.iOptions.accessibility,
          KeychainAccessibility.first_unlock_this_device,
        );
        expect(
          storage.mOptions.accessibility,
          KeychainAccessibility.first_unlock_this_device,
        );
        expect(
          storage.iOptions.accountName,
          isNot('flutter_secure_storage_service'),
        );
        expect(
          storage.mOptions.accountName,
          isNot('flutter_secure_storage_service'),
        );
      },
    );

    test(
      'migra la llave heredada sin regenerarla y borra la copia heredada',
      () async {
        final String legacyKey = _validKeyBase64();
        legacyMemory[_kDbKeyStorageName] = legacyKey;

        final LocalDatabase db = iosDb();
        await db.savePatient(_buildRecord(patientId: 'm-1'), ownerUserId: 'u1');

        expect(inMemoryStorage[_kDbKeyStorageName], equals(legacyKey));
        expect(legacyMemory.containsKey(_kDbKeyStorageName), isFalse);
      },
    );

    test(
      'una base creada antes del fix sigue legible tras migrar llave y archivo',
      () async {
        await seedLegacyInstall('m-2');
        final String legacyKey = legacyMemory[_kDbKeyStorageName]!;

        for (final db in openedDbs) {
          await db.closeForTesting();
        }

        final LocalDatabase migrated = iosDb();
        final List<LocalPatientEntry> all = await migrated.getAllRecords(
          ownerUserId: 'u1',
        );

        expect(all.map((LocalPatientEntry e) => e.patientId), <String>['m-2']);
        expect(inMemoryStorage[_kDbKeyStorageName], equals(legacyKey));
        expect(legacyMemory.containsKey(_kDbKeyStorageName), isFalse);
        expect(File(protectedDbPath()).existsSync(), isTrue);
        expect(File('${protectedDbPath()}.migrating').existsSync(), isFalse);
      },
    );

    test(
      'excluye de las copias la carpeta de la base antes de usarla',
      () async {
        await iosDb().savePatient(
          _buildRecord(patientId: 'm-3'),
          ownerUserId: 'u1',
        );

        expect(excluded, <String>[protectedDir()]);
        expect(File(protectedDbPath()).existsSync(), isTrue);
      },
    );

    test(
      'si falla la exclusión de copias la base se abre igualmente',
      () async {
        final LocalDatabase db = iosDb(
          exclude: (String path) async =>
              throw Exception('canal no disponible'),
        );

        await db.savePatient(_buildRecord(patientId: 'm-4'), ownerUserId: 'u1');

        expect(
          (await db.getAllRecords(ownerUserId: 'u1')).single.patientId,
          'm-4',
        );
        expect(File(protectedDbPath()).existsSync(), isTrue);
      },
    );

    test(
      'sin llave previa genera una nueva solo en el almacén nuevo',
      () async {
        await iosDb().savePatient(
          _buildRecord(patientId: 'm-5'),
          ownerUserId: 'u1',
        );

        expect(inMemoryStorage.containsKey(_kDbKeyStorageName), isTrue);
        expect(legacyMemory, isEmpty);
        verifyNever(
          () => legacyStorage.write(
            key: any(named: 'key'),
            value: any(named: 'value'),
          ),
        );
      },
    );

    test(
      'si no se puede escribir la llave nueva, usa la heredada y no la borra',
      () async {
        final String legacyKey = _validKeyBase64();
        legacyMemory[_kDbKeyStorageName] = legacyKey;
        when(
          () => mockStorage.write(
            key: any(named: 'key'),
            value: any(named: 'value'),
          ),
        ).thenThrow(Exception('secure storage write failed'));

        final LocalDatabase db = iosDb();
        await db.savePatient(_buildRecord(patientId: 'm-6'), ownerUserId: 'u1');

        expect(legacyMemory[_kDbKeyStorageName], equals(legacyKey));
        expect(inMemoryStorage.containsKey(_kDbKeyStorageName), isFalse);
        expect(
          (await db.getAllRecords(ownerUserId: 'u1')).single.patientId,
          'm-6',
        );
      },
    );

    test(
      'si falla la lectura de la llave heredada, no genera una nueva',
      () async {
        when(
          () => legacyStorage.read(key: any(named: 'key')),
        ).thenThrow(Exception('secure storage read failed'));

        await expectLater(
          iosDb().savePatient(
            _buildRecord(patientId: 'm-7'),
            ownerUserId: 'u1',
          ),
          throwsA(isA<LocalKeyUnavailableException>()),
        );
        expect(inMemoryStorage.containsKey(_kDbKeyStorageName), isFalse);
      },
    );

    test(
      'limpia una copia heredada sobrante si coincide con la actual',
      () async {
        final String key = _validKeyBase64();
        inMemoryStorage[_kDbKeyStorageName] = key;
        legacyMemory[_kDbKeyStorageName] = key;

        await iosDb().savePatient(
          _buildRecord(patientId: 'm-8'),
          ownerUserId: 'u1',
        );

        expect(legacyMemory.containsKey(_kDbKeyStorageName), isFalse);
        expect(inMemoryStorage[_kDbKeyStorageName], equals(key));
      },
    );

    test('no toca una copia heredada distinta de la actual', () async {
      final String current = _validKeyBase64();
      final String other = _validKeyBase64();
      inMemoryStorage[_kDbKeyStorageName] = current;
      legacyMemory[_kDbKeyStorageName] = other;

      await iosDb().savePatient(
        _buildRecord(patientId: 'm-9'),
        ownerUserId: 'u1',
      );

      expect(legacyMemory[_kDbKeyStorageName], equals(other));
      expect(inMemoryStorage[_kDbKeyStorageName], equals(current));
    });

    test('destroyEncryptionKey borra también la llave heredada', () async {
      final LocalDatabase db = iosDb();
      await db.savePatient(_buildRecord(patientId: 'm-10'), ownerUserId: 'u1');
      legacyMemory[_kDbKeyStorageName] = _validKeyBase64();

      await db.destroyEncryptionKey();

      expect(inMemoryStorage.containsKey(_kDbKeyStorageName), isFalse);
      expect(legacyMemory.containsKey(_kDbKeyStorageName), isFalse);
    });

    test(
      'en otras plataformas no toca el almacén heredado ni cambia la ruta',
      () async {
        final LocalDatabase db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          legacySecureStorage: legacyStorage,
          platformOverride: TargetPlatform.linux,
          legacyDatabasesDirectory: () async => legacyDir.path,
          protectedDirectory: () async => protectedRoot.path,
          excludeFromBackup: (String path) async => excluded.add(path),
        );

        await db.savePatient(
          _buildRecord(patientId: 'm-12'),
          ownerUserId: 'u1',
        );

        verifyNever(() => legacyStorage.read(key: any(named: 'key')));
        expect(excluded, isEmpty);
        expect(File(legacyDbPath()).existsSync(), isTrue);
        expect(Directory(protectedDir()).existsSync(), isFalse);
      },
    );
  });

  group('Android: llaves de la base en su propio espacio (N14)', () {
    late MockSecureStorage legacyStorage;
    final Map<String, String> legacyMemory = <String, String>{};
    late Directory tmpRoot;
    final List<LocalDatabase> openedDbs = <LocalDatabase>[];

    void stubStorage(MockSecureStorage mock, Map<String, String> memory) {
      when(() => mock.read(key: any(named: 'key'))).thenAnswer(
        (invocation) async => memory[invocation.namedArguments[#key] as String],
      );
      when(
        () => mock.write(
          key: any(named: 'key'),
          value: any(named: 'value'),
        ),
      ).thenAnswer((invocation) async {
        memory[invocation.namedArguments[#key] as String] =
            invocation.namedArguments[#value] as String;
      });
      when(() => mock.delete(key: any(named: 'key'))).thenAnswer((
        invocation,
      ) async {
        memory.remove(invocation.namedArguments[#key] as String);
      });
    }

    String dbPath() => p.join(tmpRoot.path, 'hwb_patients.db');

    LocalDatabase androidDb() {
      final db = LocalDatabase.forTesting(
        secureStorage: mockStorage,
        legacySecureStorage: legacyStorage,
        platformOverride: TargetPlatform.android,
        legacyDatabasesDirectory: () async => tmpRoot.path,
      );
      openedDbs.add(db);
      return db;
    }

    setUp(() async {
      legacyMemory.clear();
      openedDbs.clear();
      legacyStorage = MockSecureStorage();
      stubStorage(legacyStorage, legacyMemory);
      tmpRoot = await Directory.systemTemp.createTemp('hwb_android_test_');
    });

    tearDown(() async {
      for (final db in openedDbs) {
        await db.closeForTesting();
      }
      await LocalDatabase.instance.closeForTesting();
      if (await tmpRoot.exists()) {
        try {
          await tmpRoot.delete(recursive: true);
        } catch (_) {}
      }
    });

    test(
      'el almacén por defecto usa un espacio propio y no se borra solo ante un error',
      () {
        final Map<String, String> options = LocalDatabase
            .defaultSecureStorageForTesting
            .aOptions
            .toMap();

        expect(options['storageNamespace'], 'hwb_local_db');
        expect(options['resetOnError'], 'false');
      },
    );

    test(
      'migra la llave del almacén de sesión sin regenerarla y borra esa copia',
      () async {
        final String legacyKey = _validKeyBase64();
        legacyMemory[_kDbKeyStorageName] = legacyKey;

        await androidDb().savePatient(
          _buildRecord(patientId: 'a-1'),
          ownerUserId: 'u1',
        );

        expect(inMemoryStorage[_kDbKeyStorageName], equals(legacyKey));
        expect(legacyMemory.containsKey(_kDbKeyStorageName), isFalse);
      },
    );

    test(
      'una base creada antes del cambio sigue legible y en la misma ruta',
      () async {
        final LocalDatabase old = LocalDatabase.forTesting(
          secureStorage: legacyStorage,
          platformOverride: TargetPlatform.linux,
          legacyDatabasesDirectory: () async => tmpRoot.path,
        );
        openedDbs.add(old);
        await old.savePatient(
          _buildRecord(patientId: 'a-2'),
          ownerUserId: 'u1',
        );
        await old.closeForTesting();
        final String legacyKey = legacyMemory[_kDbKeyStorageName]!;

        final List<LocalPatientEntry> all = await androidDb().getAllRecords(
          ownerUserId: 'u1',
        );

        expect(all.map((LocalPatientEntry e) => e.patientId), <String>['a-2']);
        expect(inMemoryStorage[_kDbKeyStorageName], equals(legacyKey));
        expect(legacyMemory.containsKey(_kDbKeyStorageName), isFalse);
        expect(File(dbPath()).existsSync(), isTrue);
      },
    );

    test(
      'vaciar el almacén de sesión después de migrar no deja la base ilegible',
      () async {
        legacyMemory[_kDbKeyStorageName] = _validKeyBase64();
        final LocalDatabase db = androidDb();
        await db.savePatient(_buildRecord(patientId: 'a-3'), ownerUserId: 'u1');
        await db.closeForTesting();

        // What a deleteAll() on the session store, or the plugin resetting it
        // after an error, would leave behind.
        legacyMemory.clear();

        final List<LocalPatientEntry> all = await androidDb().getAllRecords(
          ownerUserId: 'u1',
        );
        expect(all.single.patientId, 'a-3');
      },
    );

    test(
      'sin llave previa genera una nueva solo en el espacio propio',
      () async {
        await androidDb().savePatient(
          _buildRecord(patientId: 'a-4'),
          ownerUserId: 'u1',
        );

        expect(inMemoryStorage.containsKey(_kDbKeyStorageName), isTrue);
        expect(legacyMemory, isEmpty);
      },
    );

    test(
      'si no se puede escribir en el espacio propio, usa la llave de sesión y no la borra',
      () async {
        final String legacyKey = _validKeyBase64();
        legacyMemory[_kDbKeyStorageName] = legacyKey;
        when(
          () => mockStorage.write(
            key: any(named: 'key'),
            value: any(named: 'value'),
          ),
        ).thenThrow(Exception('secure storage write failed'));

        final LocalDatabase db = androidDb();
        await db.savePatient(_buildRecord(patientId: 'a-5'), ownerUserId: 'u1');

        expect(legacyMemory[_kDbKeyStorageName], equals(legacyKey));
        expect(inMemoryStorage.containsKey(_kDbKeyStorageName), isFalse);
        expect(
          (await db.getAllRecords(ownerUserId: 'u1')).single.patientId,
          'a-5',
        );
      },
    );

    test(
      'si falla la lectura del almacén de sesión, no genera una llave nueva',
      () async {
        when(
          () => legacyStorage.read(key: any(named: 'key')),
        ).thenThrow(Exception('secure storage read failed'));

        await expectLater(
          androidDb().savePatient(
            _buildRecord(patientId: 'a-6'),
            ownerUserId: 'u1',
          ),
          throwsA(isA<LocalKeyUnavailableException>()),
        );
        expect(inMemoryStorage.containsKey(_kDbKeyStorageName), isFalse);
      },
    );

    test('destroyEncryptionKey borra también la copia de sesión', () async {
      final LocalDatabase db = androidDb();
      await db.savePatient(_buildRecord(patientId: 'a-7'), ownerUserId: 'u1');
      legacyMemory[_kDbKeyStorageName] = _validKeyBase64();

      await db.destroyEncryptionKey();

      expect(inMemoryStorage.containsKey(_kDbKeyStorageName), isFalse);
      expect(legacyMemory.containsKey(_kDbKeyStorageName), isFalse);
    });
  });

  // ── Versión del registro y avisos de sincronización ──────────────────────
  //
  // Los mismos casos en SQLite y en Web: cada plataforma tiene su camino.
  for (final bool web in <bool>[false, true]) {
    group('Versión y avisos de sync (${web ? 'web' : 'nativo'})', () {
      late LocalDatabase localDb;
      late Map<String, String> webBackend;

      setUp(() async {
        webBackend = <String, String>{};
        if (web) {
          localDb = LocalDatabase.forTesting(
            secureStorage: mockStorage,
            forceWeb: true,
            webGet: (key) async => webBackend[key],
            webSet: (key, value) async => webBackend[key] = value,
            webRemove: (key) async => webBackend.remove(key),
            webClearAll: () async => webBackend.clear(),
            webList: (prefix) async => webBackend.entries
                .where((e) => e.key.startsWith(prefix))
                .toList(growable: false),
            webDeleteByPrefix: (prefix) async =>
                webBackend.removeWhere((k, _) => k.startsWith(prefix)),
          );
        } else {
          localDb = LocalDatabase.instance;
          await localDb.clearAll();
        }
      });

      Future<LocalPatientEntry> pending(String patientId) async =>
          (await localDb.getUnsyncedRecords()).singleWhere(
            (LocalPatientEntry e) => e.patientId == patientId,
          );

      test(
        'la versión vuelve de la cola y se envía como baseVersion',
        () async {
          await localDb.savePatient(
            _buildRecord(patientId: 'v-1').copyWith(recordVersion: 4),
            ownerUserId: 'u1',
          );

          final record = (await pending('v-1')).toPatientRecord()!;
          expect(record.recordVersion, 4);
          expect(record.toJson()['baseVersion'], 4);
        },
      );

      test('rebasePending cambia la versión de la fila que se envió', () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'v-2').copyWith(recordVersion: 4),
          ownerUserId: 'u1',
        );
        final sent = await pending('v-2');

        await localDb.rebasePending(
          'v-2',
          revision: sent.revision,
          recordVersion: 5,
        );

        final after = await pending('v-2');
        expect(after.toPatientRecord()!.recordVersion, 5);
        expect(after.revision, sent.revision);
      });

      test('rebasePending no toca una edición posterior', () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'v-3').copyWith(recordVersion: 4),
          ownerUserId: 'u1',
        );
        final sent = await pending('v-3');
        await localDb.savePatient(
          _buildRecord(
            patientId: 'v-3',
            firstName: 'Lucía',
          ).copyWith(recordVersion: 4),
          ownerUserId: 'u1',
        );

        await localDb.rebasePending(
          'v-3',
          revision: sent.revision,
          recordVersion: 5,
        );

        final after = (await pending('v-3')).toPatientRecord()!;
        expect(after.recordVersion, 4);
        expect(after.patientInfo.firstName, 'Lucía');
      });

      test('rebasePending sin fila no hace nada', () async {
        await localDb.rebasePending('nadie', revision: 0, recordVersion: 5);
        expect(await localDb.getUnsyncedRecords(), isEmpty);
      });

      test('addSyncNotice une los códigos del paciente y enmascara el '
          'nombre', () async {
        await localDb.addSyncNotice(
          patientId: 'n-1',
          patientName: 'Ana María García',
          codes: const <String>['stale_payload_base_version'],
          ownerUserId: 'u1',
        );
        await localDb.addSyncNotice(
          patientId: 'n-1',
          patientName: 'Ana María García',
          codes: const <String>[
            'stale_payload_base_version',
            'visit_edit_not_applied:enc-1',
          ],
        );

        final notices = await localDb.getSyncNotices(ownerUserId: 'u1');
        expect(notices, hasLength(1));
        expect(notices.single.patientId, 'n-1');
        expect(notices.single.patientName, 'Ana M.');
        expect(notices.single.codes, <String>[
          'stale_payload_base_version',
          'visit_edit_not_applied:enc-1',
        ]);
      });

      test('sin códigos o sin paciente no guarda aviso', () async {
        await localDb.addSyncNotice(
          patientId: 'n-2',
          patientName: 'Ana',
          codes: const <String>[],
        );
        await localDb.addSyncNotice(
          patientId: '',
          patientName: 'Ana',
          codes: const <String>['stale_payload_base_version'],
        );
        expect(await localDb.getSyncNotices(), isEmpty);
      });

      test('getSyncNotices filtra por dueño y ordena del más nuevo al más '
          'viejo', () async {
        await localDb.addSyncNotice(
          patientId: 'n-old',
          patientName: 'Ana',
          codes: const <String>['stale_payload_base_version'],
          ownerUserId: 'u1',
        );
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await localDb.addSyncNotice(
          patientId: 'n-new',
          patientName: 'Luis',
          codes: const <String>['stale_payload_base_version'],
          ownerUserId: 'u1',
        );
        await localDb.addSyncNotice(
          patientId: 'n-other',
          patientName: 'Eva',
          codes: const <String>['stale_payload_base_version'],
          ownerUserId: 'u2',
        );

        final mine = await localDb.getSyncNotices(ownerUserId: 'u1');
        expect(mine.map((SyncNotice n) => n.patientId), <String>[
          'n-new',
          'n-old',
        ]);
        expect(await localDb.getSyncNotices(), hasLength(3));
      });

      test('dismissSyncNotice y clearAll borran los avisos', () async {
        for (final String id in <String>['n-a', 'n-b']) {
          await localDb.addSyncNotice(
            patientId: id,
            patientName: 'Ana',
            codes: const <String>['stale_payload_base_version'],
          );
        }

        await localDb.dismissSyncNotice('n-a');
        expect(
          (await localDb.getSyncNotices()).map((SyncNotice n) => n.patientId),
          <String>['n-b'],
        );

        await localDb.clearAll();
        expect(await localDb.getSyncNotices(), isEmpty);
      });
    });
  }

  for (final bool web in <bool>[false, true]) {
    group('Dispositivos retirados (${web ? 'web' : 'nativo'})', () {
      late LocalDatabase localDb;

      setUp(() async {
        final Map<String, String> webBackend = <String, String>{};
        localDb = web
            ? LocalDatabase.forTesting(
                secureStorage: mockStorage,
                forceWeb: true,
                webGet: (key) async => webBackend[key],
                webSet: (key, value) async => webBackend[key] = value,
                webRemove: (key) async => webBackend.remove(key),
                webClearAll: () async => webBackend.clear(),
                webList: (prefix) async => webBackend.entries
                    .where((e) => e.key.startsWith(prefix))
                    .toList(growable: false),
                webDeleteByPrefix: (prefix) async =>
                    webBackend.removeWhere((k, _) => k.startsWith(prefix)),
              )
            : LocalDatabase.instance;
      });

      test('sin lista descargada no hay retirados ni fecha', () async {
        expect(await localDb.isDeviceRetired('04:A1:B2'), isFalse);
        expect(await localDb.retiredDevicesSyncedAt(), isNull);
      });

      test('guarda los hashes del servidor y su server_time; ignora los '
          'inválidos', () async {
        await localDb.addRetiredDeviceHashes(<String>[
          retiredDeviceHash('04A1B2C3D4E5F6')!,
          'no-es-un-hash',
        ], serverTime: '2026-10-19T10:00:00Z');

        // El mismo dispositivo escrito de otra forma.
        expect(await localDb.isDeviceRetired('04:a1:b2:c3:d4:e5:f6'), isTrue);
        expect(await localDb.isDeviceRetired('04:99'), isFalse);
        expect(await localDb.isDeviceRetired('XYZ'), isFalse);
        expect(await localDb.retiredDevicesSyncedAt(), '2026-10-19T10:00:00Z');

        // Repetidos (el solape del servidor) no fallan; la fecha avanza.
        await localDb.addRetiredDeviceHashes(<String>[
          retiredDeviceHash('04A1B2C3D4E5F6')!,
        ], serverTime: '2026-10-19T11:00:00Z');
        expect(await localDb.retiredDevicesSyncedAt(), '2026-10-19T11:00:00Z');
      });

      test('markDevicesRetired los agrega sin mover la fecha, y clearAll no '
          'los borra', () async {
        await localDb.markDevicesRetired(<String>['53:8C:2E:91', 'XYZ']);

        expect(await localDb.isDeviceRetired('538c2e91'), isTrue);
        expect(await localDb.retiredDevicesSyncedAt(), isNull);

        await localDb.clearAll();
        expect(await localDb.isDeviceRetired('53:8C:2E:91'), isTrue);
      });
    });
  }

  group('Dispositivos retirados — errores de almacenamiento (web)', () {
    LocalDatabase failing() => LocalDatabase.forTesting(
      secureStorage: mockStorage,
      forceWeb: true,
      webGet: (key) async => throw StateError('get'),
      webSet: (key, value) async => throw StateError('set'),
      webList: (prefix) async => const <MapEntry<String, String>>[],
    );

    test('consultar responde false y la fecha es null', () async {
      final db = failing();
      expect(await db.isDeviceRetired('04:A1'), isFalse);
      expect(await db.retiredDevicesSyncedAt(), isNull);
    });

    test('markDevicesRetired no lanza; addRetiredDeviceHashes sí', () async {
      final db = failing();
      await expectLater(db.markDevicesRetired(<String>['04:A1']), completes);
      await expectLater(
        db.addRetiredDeviceHashes(<String>[retiredDeviceHash('04A1')!]),
        throwsStateError,
      );
    });
  });

  // ── Cobertura al 100 % de local_database.dart ─────────────────────────────
  //
  // Los grupos siguientes cubren únicamente líneas que los grupos anteriores
  // no alcanzaban (marcadas por Codecov): valores por defecto de directorio y
  // exclusión de copias, rutas de error de la migración de llaves y del
  // traslado de la base en iOS/macOS, recifrado de filas heredadas, fallos de
  // descifrado, contadores sin owner y rutas Web (owner obligatorio, huérfanos,
  // versiones de llave en clearAll, errores de migración).

  group('Cobertura adicional — iOS/macOS: llavero, carpeta y traslado', () {
    late MockSecureStorage legacyStorage;
    final Map<String, String> legacyMemory = <String, String>{};
    late Directory tmpRoot;
    late Directory legacyDir;
    late Directory protectedRoot;
    final List<String> excluded = <String>[];
    final List<LocalDatabase> openedDbs = <LocalDatabase>[];

    void stubStorage(MockSecureStorage mock, Map<String, String> memory) {
      when(() => mock.read(key: any(named: 'key'))).thenAnswer(
        (invocation) async => memory[invocation.namedArguments[#key] as String],
      );
      when(
        () => mock.write(
          key: any(named: 'key'),
          value: any(named: 'value'),
        ),
      ).thenAnswer((invocation) async {
        memory[invocation.namedArguments[#key] as String] =
            invocation.namedArguments[#value] as String;
      });
      when(() => mock.delete(key: any(named: 'key'))).thenAnswer((
        invocation,
      ) async {
        memory.remove(invocation.namedArguments[#key] as String);
      });
    }

    String legacyDbPath() => p.join(legacyDir.path, 'hwb_patients.db');
    String protectedDbPath() =>
        p.join(protectedRoot.path, 'hwb_db', 'hwb_patients.db');

    LocalDatabase iosDb({Future<String> Function()? protectedDirectory}) {
      final db = LocalDatabase.forTesting(
        secureStorage: mockStorage,
        legacySecureStorage: legacyStorage,
        platformOverride: TargetPlatform.iOS,
        legacyDatabasesDirectory: () async => legacyDir.path,
        protectedDirectory:
            protectedDirectory ?? () async => protectedRoot.path,
        excludeFromBackup: (String path) async => excluded.add(path),
      );
      openedDbs.add(db);
      return db;
    }

    Future<void> seedLegacyInstall(String patientId) async {
      final LocalDatabase old = LocalDatabase.forTesting(
        secureStorage: legacyStorage,
        legacyDatabasesDirectory: () async => legacyDir.path,
      );
      openedDbs.add(old);
      await old.savePatient(
        _buildRecord(patientId: patientId),
        ownerUserId: 'u1',
      );
      expect(File(legacyDbPath()).existsSync(), isTrue);
      for (final LocalDatabase db in openedDbs) {
        await db.closeForTesting();
      }
    }

    setUp(() async {
      legacyMemory.clear();
      excluded.clear();
      openedDbs.clear();
      legacyStorage = MockSecureStorage();
      stubStorage(legacyStorage, legacyMemory);
      tmpRoot = await Directory.systemTemp.createTemp('hwb_cov_test_');
      legacyDir = await Directory(
        p.join(tmpRoot.path, 'Documents'),
      ).create(recursive: true);
      protectedRoot = await Directory(
        p.join(tmpRoot.path, 'Library', 'Application Support'),
      ).create(recursive: true);
    });

    tearDown(() async {
      for (final LocalDatabase db in openedDbs) {
        await db.closeForTesting();
      }
      await LocalDatabase.instance.closeForTesting();
      if (await tmpRoot.exists()) {
        try {
          await tmpRoot.delete(recursive: true);
        } catch (_) {}
      }
    });

    test(
      'sin inyecciones usa los canales de path_provider y de exclusión de copias',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        const MethodChannel pathChannel = MethodChannel(
          'plugins.flutter.io/path_provider',
        );
        const MethodChannel backupChannel = MethodChannel(
          'hwb/backup_exclusion',
        );
        final List<MethodCall> backupCalls = <MethodCall>[];

        messenger.setMockMethodCallHandler(pathChannel, (
          MethodCall call,
        ) async {
          if (call.method == 'getApplicationSupportDirectory') {
            return protectedRoot.path;
          }
          return null;
        });
        messenger.setMockMethodCallHandler(backupChannel, (
          MethodCall call,
        ) async {
          backupCalls.add(call);
          return null;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(pathChannel, null);
          messenger.setMockMethodCallHandler(backupChannel, null);
        });

        final LocalDatabase db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          legacySecureStorage: legacyStorage,
          platformOverride: TargetPlatform.iOS,
          legacyDatabasesDirectory: () async => legacyDir.path,
        );
        openedDbs.add(db);

        await db.savePatient(
          _buildRecord(patientId: 'cov-1'),
          ownerUserId: 'u1',
        );

        expect(backupCalls, hasLength(1));
        expect(backupCalls.single.method, equals('excludeFromBackup'));
        final Map<Object?, Object?> args =
            backupCalls.single.arguments as Map<Object?, Object?>;
        expect(args['path'] as String, endsWith('hwb_db'));
        expect(
          (await db.getAllRecords(ownerUserId: 'u1')).single.patientId,
          equals('cov-1'),
        );
      },
    );

    test(
      'si la verificación de la llave migrada no coincide, sigue usando la heredada',
      () async {
        final String legacyKey = _validKeyBase64();
        legacyMemory[_kDbKeyStorageName] = legacyKey;
        // La escritura "tiene éxito" pero no persiste: la lectura de control
        // devuelve null y no coincide con la llave heredada.
        when(
          () => mockStorage.write(
            key: any(named: 'key'),
            value: any(named: 'value'),
          ),
        ).thenAnswer((_) async {});

        final LocalDatabase db = iosDb();
        await db.savePatient(
          _buildRecord(patientId: 'cov-2'),
          ownerUserId: 'u1',
        );

        expect(legacyMemory[_kDbKeyStorageName], equals(legacyKey));
        expect(inMemoryStorage.containsKey(_kDbKeyStorageName), isFalse);
        expect(
          (await db.getAllRecords(ownerUserId: 'u1')).single.patientId,
          equals('cov-2'),
        );
      },
    );

    test(
      'si no se puede borrar la llave heredada tras migrarla, la migración sigue siendo válida',
      () async {
        final String legacyKey = _validKeyBase64();
        legacyMemory[_kDbKeyStorageName] = legacyKey;
        when(
          () => legacyStorage.delete(key: any(named: 'key')),
        ).thenThrow(Exception('no se puede borrar la llave heredada'));

        final LocalDatabase db = iosDb();
        await db.savePatient(
          _buildRecord(patientId: 'cov-3'),
          ownerUserId: 'u1',
        );

        expect(inMemoryStorage[_kDbKeyStorageName], equals(legacyKey));
        expect(legacyMemory[_kDbKeyStorageName], equals(legacyKey));
        expect(
          (await db.getAllRecords(ownerUserId: 'u1')).single.patientId,
          equals('cov-3'),
        );
      },
    );

    test(
      'si falla leer la copia heredada con la llave actual presente, conserva la actual',
      () async {
        final String current = _validKeyBase64();
        inMemoryStorage[_kDbKeyStorageName] = current;
        when(
          () => legacyStorage.read(key: _kDbKeyStorageName),
        ).thenThrow(Exception('lectura de la copia heredada falló'));

        final LocalDatabase db = iosDb();
        await db.savePatient(
          _buildRecord(patientId: 'cov-4'),
          ownerUserId: 'u1',
        );

        expect(inMemoryStorage[_kDbKeyStorageName], equals(current));
        expect(
          (await db.getAllRecords(ownerUserId: 'u1')).single.patientId,
          equals('cov-4'),
        );
      },
    );

    test(
      'destroyEncryptionKey no lanza si falla borrar la llave heredada (iOS)',
      () async {
        final LocalDatabase db = iosDb();
        await db.savePatient(
          _buildRecord(patientId: 'cov-5'),
          ownerUserId: 'u1',
        );
        when(
          () => legacyStorage.delete(key: any(named: 'key')),
        ).thenThrow(Exception('llavero heredado no disponible'));

        await expectLater(db.destroyEncryptionKey(), completes);

        expect(inMemoryStorage.containsKey(_kDbKeyStorageName), isFalse);
      },
    );

    test(
      'si no se puede crear la carpeta protegida, usa la ruta heredada',
      () async {
        final File blocker = File(p.join(tmpRoot.path, 'bloqueo'));
        await blocker.writeAsString('no soy una carpeta');

        final LocalDatabase db = iosDb(
          protectedDirectory: () async => blocker.path,
        );
        await db.savePatient(
          _buildRecord(patientId: 'cov-6'),
          ownerUserId: 'u1',
        );

        expect(File(legacyDbPath()).existsSync(), isTrue);
        expect(excluded, isEmpty);
        expect(
          (await db.getAllRecords(ownerUserId: 'u1')).single.patientId,
          equals('cov-6'),
        );
      },
    );

    test(
      'si la copia de la base no coincide en tamaño, conserva la ruta heredada',
      () async {
        await seedLegacyInstall('cov-7');

        final _MockFile staging = _MockFile();
        when(() => staging.path).thenReturn('${protectedDbPath()}.migrating');
        when(() => staging.exists()).thenAnswer((_) async => false);
        when(() => staging.length()).thenAnswer((_) async => -1);

        final _FileOverrides overrides = _FileOverrides(
          (String path) => path.endsWith('.migrating') ? staging : null,
        );

        final LocalDatabase db = iosDb();
        final List<LocalPatientEntry> all =
            await IOOverrides.runWithIOOverrides(
              () => db.getAllRecords(ownerUserId: 'u1'),
              overrides,
            );

        expect(all.map((LocalPatientEntry e) => e.patientId), <String>[
          'cov-7',
        ]);
        expect(File(legacyDbPath()).existsSync(), isTrue);
        expect(File(protectedDbPath()).existsSync(), isFalse);
      },
    );

    test(
      'si no se puede borrar un archivo heredado tras el traslado, la base nueva igual queda lista',
      () async {
        await seedLegacyInstall('cov-8');

        final _MockFile journal = _MockFile();
        int existsCalls = 0;
        // 1.ª consulta (copia de auxiliares): no existe. 2.ª (limpieza): existe.
        when(() => journal.exists()).thenAnswer((_) async => existsCalls++ > 0);
        when(
          () => journal.delete(),
        ).thenThrow(const FileSystemException('sin permisos para borrar'));

        final _FileOverrides overrides = _FileOverrides(
          (String path) => path == '${legacyDbPath()}-journal' ? journal : null,
        );

        final LocalDatabase db = iosDb();
        final List<LocalPatientEntry> all =
            await IOOverrides.runWithIOOverrides(
              () => db.getAllRecords(ownerUserId: 'u1'),
              overrides,
            );

        expect(all.map((LocalPatientEntry e) => e.patientId), <String>[
          'cov-8',
        ]);
        expect(File(protectedDbPath()).existsSync(), isTrue);
        expect(File(legacyDbPath()).existsSync(), isFalse);
        verify(() => journal.delete()).called(1);
      },
    );
  });

  group('Cobertura adicional — inicialización y migraciones (nativo)', () {
    Future<String> dbPath() async =>
        p.join(await getDatabasesPath(), 'hwb_patients.db');

    test(
      'en Windows/Linux inicializa sqflite FFI antes de abrir la base',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        try {
          final LocalDatabase db = LocalDatabase.forTesting(
            secureStorage: mockStorage,
          );
          LocalDatabase.setInstanceForTesting(db);

          await db.savePatient(
            _buildRecord(patientId: 'cov-win'),
            ownerUserId: 'u1',
          );

          expect(
            (await db.getAllRecords(ownerUserId: 'u1')).single.patientId,
            equals('cov-win'),
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    test(
      'si no se puede recifrar una fila heredada en claro, la fila se conserva',
      () async {
        final String path = await dbPath();
        await deleteDatabase(path);

        final Database v1 = await openDatabase(
          path,
          version: 1,
          onCreate: (Database db, int version) async {
            await db.execute('''
              CREATE TABLE local_patients (
                patient_id    TEXT PRIMARY KEY,
                device_uid    TEXT NOT NULL,
                patient_name  TEXT NOT NULL,
                record_json   TEXT NOT NULL,
                is_synced     INTEGER NOT NULL DEFAULT 0,
                sync_error    TEXT,
                created_at    TEXT NOT NULL,
                synced_at     TEXT
              )
            ''');
          },
        );
        await v1.insert('local_patients', <String, Object?>{
          'patient_id': 'mig-fail',
          'device_uid': 'dev-mig',
          'patient_name': 'Mig F.',
          'record_json': '{"patientId":"mig-fail"}',
          'is_synced': 0,
          'created_at': DateTime.now().toIso8601String(),
        });
        await v1.close();

        // El llavero falla al leer la llave de la base: cifrar es imposible.
        when(
          () => mockStorage.read(key: _kDbKeyStorageName),
        ).thenThrow(Exception('llavero bloqueado'));

        final LocalDatabase db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
        );
        LocalDatabase.setInstanceForTesting(db);

        final List<LocalPatientEntry> all = await db.getAllRecords();
        expect(all.map((LocalPatientEntry e) => e.patientId), <String>[
          'mig-fail',
        ]);

        final Database raw = await openDatabase(path);
        final List<Map<String, Object?>> rows = await raw.query(
          'local_patients',
          columns: <String>['record_json'],
        );
        expect(rows.single['record_json'], equals('{"patientId":"mig-fail"}'));
      },
    );

    test(
      'si falla la consulta de filas heredadas, la base se abre igualmente',
      () async {
        final String path = await dbPath();
        await deleteDatabase(path);

        // Versión actual (12) pero sin la columna record_json: no hay
        // onCreate/onUpgrade y la consulta de migración falla.
        final Database seed = await openDatabase(
          path,
          version: 12,
          onCreate: (Database db, int version) async {
            await db.execute(
              'CREATE TABLE local_patients (patient_id TEXT PRIMARY KEY)',
            );
          },
        );
        await seed.insert('local_patients', <String, Object?>{
          'patient_id': 'solo-id',
        });
        await seed.close();

        final LocalDatabase db = LocalDatabase.forTesting(
          secureStorage: mockStorage,
        );
        LocalDatabase.setInstanceForTesting(db);

        await expectLater(db.deleteRecord('solo-id'), completes);

        final Database raw = await openDatabase(path);
        expect(await raw.query('local_patients'), isEmpty);
      },
    );
  });

  group('Cobertura adicional — lecturas y contadores nativos', () {
    late LocalDatabase localDb;

    setUp(() async {
      localDb = LocalDatabase.instance;
      await localDb.clearAll();
    });

    test(
      'getAllRecords y getUnsyncedRecords omiten filas que no se pueden descifrar',
      () async {
        final Database raw = await rawConnection();
        await raw.insert('local_patients', <String, Object?>{
          'patient_id': 'bad-native',
          'device_uid': 'dev-bad',
          'patient_name': 'Bad N.',
          'record_json': 'esto-no-es-base64!!',
          'is_synced': 0,
          'created_at': DateTime.now().toIso8601String(),
        });
        await localDb.savePatient(
          _buildRecord(patientId: 'good-native'),
          ownerUserId: 'u1',
        );

        final List<LocalPatientEntry> all = await localDb.getAllRecords();
        final List<LocalPatientEntry> unsynced = await localDb
            .getUnsyncedRecords();

        expect(all.map((LocalPatientEntry e) => e.patientId), <String>[
          'good-native',
        ]);
        expect(unsynced.map((LocalPatientEntry e) => e.patientId), <String>[
          'good-native',
        ]);
      },
    );

    test(
      'getRetryablePendingCount y getBlockedCount sin owner cuentan todo',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'cnt-ok'),
          ownerUserId: 'u1',
        );
        await localDb.savePatient(
          _buildRecord(patientId: 'cnt-409'),
          ownerUserId: 'u2',
        );
        await localDb.markSyncError('cnt-409', 'conflicto', statusCode: 409);

        expect(await localDb.getRetryablePendingCount(), equals(1));
        expect(await localDb.getBlockedCount(), equals(1));
      },
    );

    test('dismissSyncNotice captura el error si la tabla no existe', () async {
      final Database raw = await rawConnection();
      await raw.execute('DROP TABLE sync_notices');

      await expectLater(localDb.dismissSyncNotice('cualquiera'), completes);
    });

    test(
      'savePatient sin ownerUserId conserva el owner del registro previo (nativo)',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'native-keep'),
          ownerUserId: 'u1',
        );

        await localDb.savePatient(
          _buildRecord(patientId: 'native-keep', firstName: 'Bea'),
          ownerUserId: null,
        );

        final List<LocalPatientEntry> mine = await localDb.getAllRecords(
          ownerUserId: 'u1',
        );
        expect(mine, hasLength(1));
        expect(mine.single.patientId, equals('native-keep'));
        expect(mine.single.revision, equals(1));
        expect(
          await localDb.getAllRecords(ownerUserId: 'u2'),
          isEmpty,
          reason: 'el owner sigue siendo u1, no quedó huérfano',
        );
      },
    );

    test('addSyncNotice captura el error si la tabla no existe', () async {
      final Database raw = await rawConnection();
      await raw.execute('DROP TABLE sync_notices');

      await expectLater(
        localDb.addSyncNotice(
          patientId: 'p-sin-tabla',
          patientName: 'Ana García',
          codes: <String>['E1'],
          ownerUserId: 'u1',
        ),
        completes,
      );
    });

    test(
      'clearAll(ownerUserId) en nativo limpia pacientes, avisos, logs y llaves sincronizadas del usuario',
      () async {
        await localDb.savePatient(
          _buildRecord(patientId: 'nat-own-1'),
          ownerUserId: 'u1',
        );
        await localDb.savePatient(
          _buildRecord(patientId: 'nat-own-2'),
          ownerUserId: 'u2',
        );
        await localDb.addSyncNotice(
          patientId: 'nat-own-1',
          patientName: 'Ana Pérez',
          codes: const <String>['E1'],
          ownerUserId: 'u1',
        );
        await localDb.logEmergencyAccess(
          patientUid: '04:NAT1',
          ownerUserId: 'u1',
        );
        final logs = await localDb.pendingEmergencyAccessLogs(
          ownerUserId: 'u1',
        );
        await localDb.markEmergencyLogsSynced(<int>[logs.single['id'] as int]);
        await localDb.recordNfcKeyVersion(
          deviceUid: 'uid-nat-sync',
          deviceRole: 'patient',
          keyVersion: 1,
        );
        await localDb.markNfcKeyVersionsSynced(<String>['uid-nat-sync']);

        await localDb.clearAll(ownerUserId: 'u1');

        expect(await localDb.getAllRecords(ownerUserId: 'u1'), isEmpty);
        expect(await localDb.getAllRecords(ownerUserId: 'u2'), hasLength(1));
        expect(await localDb.getSyncNotices(ownerUserId: 'u1'), isEmpty);
        expect(await localDb.pendingNfcKeyVersions(), isEmpty);
      },
    );
  });

  group('Cobertura adicional — Web', () {
    late Map<String, String> backend;

    LocalDatabase webDb({
      Future<void> Function(String key)? webRemove,
      Future<List<MapEntry<String, String>>> Function(String prefix)? webList,
    }) {
      return LocalDatabase.forTesting(
        secureStorage: mockStorage,
        forceWeb: true,
        webGet: (String key) async => backend[key],
        webSet: (String key, String value) async => backend[key] = value,
        webRemove: webRemove ?? ((String key) async => backend.remove(key)),
        webClearAll: () async => backend.clear(),
        webList:
            webList ??
            ((String prefix) async => backend.entries
                .where((MapEntry<String, String> e) => e.key.startsWith(prefix))
                .toList(growable: false)),
        webDeleteByPrefix: (String prefix) async =>
            backend.removeWhere((String k, String _) => k.startsWith(prefix)),
      );
    }

    Map<String, Object?> webPatientRow(
      String id, {
      int isSynced = 0,
      String? owner,
      String recordJson = 'contenido-opaco',
    }) => <String, Object?>{
      'patient_id': id,
      'device_uid': 'dev-$id',
      'patient_name': 'Web P.',
      'record_json': recordJson,
      'is_synced': isSynced,
      'sync_error': null,
      'sync_error_code': null,
      'created_at': '2026-01-01T00:00:00.000Z',
      'synced_at': null,
      'revision': 0,
      'owner_user_id': owner,
      'organization_id': null,
      'pending_retired_reason': null,
    };

    setUp(() {
      backend = <String, String>{};
    });

    test('savePatient sin ownerUserId ni registro previo se rechaza', () async {
      final LocalDatabase db = webDb();

      await expectLater(
        db.savePatient(
          _buildRecord(patientId: 'web-no-owner'),
          ownerUserId: null,
        ),
        throwsArgumentError,
      );
      expect(backend.containsKey('hwb_web_patient::web-no-owner'), isFalse);
    });

    test(
      'savePatient sin ownerUserId conserva el owner del registro previo',
      () async {
        final LocalDatabase db = webDb();
        await db.savePatient(
          _buildRecord(patientId: 'web-keep'),
          ownerUserId: 'u1',
        );

        await db.savePatient(
          _buildRecord(patientId: 'web-keep', firstName: 'Bea'),
          ownerUserId: null,
        );

        final Map<String, dynamic> stored =
            jsonDecode(backend['hwb_web_patient::web-keep']!)
                as Map<String, dynamic>;
        expect(stored['owner_user_id'], equals('u1'));
        expect(stored['revision'], equals(1));
      },
    );

    test(
      'getAllRecords y getUnsyncedRecords omiten filas que no se pueden descifrar',
      () async {
        backend['hwb_web_patient::bad-web'] = jsonEncode(
          webPatientRow(
            'bad-web',
            owner: 'u1',
            recordJson: 'esto-no-es-base64!!',
          ),
        );
        final LocalDatabase db = webDb();
        await db.savePatient(
          _buildRecord(patientId: 'good-web'),
          ownerUserId: 'u1',
        );

        final List<LocalPatientEntry> all = await db.getAllRecords(
          ownerUserId: 'u1',
        );
        final List<LocalPatientEntry> unsynced = await db.getUnsyncedRecords(
          ownerUserId: 'u1',
        );

        expect(all.map((LocalPatientEntry e) => e.patientId), <String>[
          'good-web',
        ]);
        expect(unsynced.map((LocalPatientEntry e) => e.patientId), <String>[
          'good-web',
        ]);
      },
    );

    test(
      'si falla el recifrado de filas web en claro, la lectura continúa',
      () async {
        int listCalls = 0;
        final LocalDatabase db = webDb(
          webList: (String prefix) async {
            if (listCalls++ == 0) {
              throw Exception('IndexedDB no disponible durante la migración');
            }
            return const <MapEntry<String, String>>[];
          },
        );

        final List<LocalPatientEntry> all = await db.getAllRecords();

        expect(all, isEmpty);
        expect(listCalls, greaterThanOrEqualTo(2));
      },
    );

    test(
      'clearAll elimina las versiones de llave NFC ya sincronizadas y conserva el resto',
      () async {
        backend.addAll(<String, String>{
          'hwb_web_keyver::k-int': jsonEncode(<String, Object?>{
            'device_uid': 'k-int',
            'is_synced': 1,
          }),
          'hwb_web_keyver::k-str': jsonEncode(<String, Object?>{
            'device_uid': 'k-str',
            'is_synced': '1',
          }),
          'hwb_web_keyver::k-dbl': jsonEncode(<String, Object?>{
            'device_uid': 'k-dbl',
            'is_synced': 1.0,
          }),
          'hwb_web_keyver::k-pending': jsonEncode(<String, Object?>{
            'device_uid': 'k-pending',
            'is_synced': 0,
          }),
          'hwb_web_keyver::k-nouid': jsonEncode(<String, Object?>{
            'is_synced': 1,
          }),
          'hwb_web_keyver::k-emptyuid': jsonEncode(<String, Object?>{
            'device_uid': '',
            'is_synced': 1,
          }),
        });
        final LocalDatabase db = webDb();

        await db.clearAll();

        final Set<String> remaining = backend.keys
            .where((String k) => k.startsWith('hwb_web_keyver::'))
            .toSet();
        expect(remaining, <String>{
          'hwb_web_keyver::k-pending',
          'hwb_web_keyver::k-nouid',
          'hwb_web_keyver::k-emptyuid',
        });
      },
    );

    test(
      'destroyEncryptionKey en Web captura error si falla el borrado de claves heredadas',
      () async {
        final mockLegacy = MockSecureStorage();
        when(
          () => mockLegacy.delete(key: any(named: 'key')),
        ).thenThrow(Exception('Error borrando clave heredada en web'));

        final dbWeb = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          legacySecureStorage: mockLegacy,
          forceWeb: true,
          webClearAll: () async {},
        );

        await expectLater(dbWeb.destroyEncryptionKey(), completes);
      },
    );

    test('dismissSyncNotice captura el error si falla el borrado', () async {
      final LocalDatabase db = webDb(
        webRemove: (String key) async => throw StateError('remove falló'),
      );

      await expectLater(db.dismissSyncNotice('p-web'), completes);
    });
  });

  group(
    'Conteo de registros huérfanos y validación de ownerUserId en nativo',
    () {
      test(
        'nativo: savePatient sin ownerUserId ni registro previo lanza ArgumentError',
        () async {
          final nativeDb = LocalDatabase.instance;
          await nativeDb.clearAll();

          await expectLater(
            nativeDb.savePatient(
              _buildRecord(patientId: 'native-no-owner'),
              ownerUserId: null,
            ),
            throwsArgumentError,
          );

          await expectLater(
            nativeDb.savePatient(
              _buildRecord(patientId: 'native-blank-owner'),
              ownerUserId: '   ',
            ),
            throwsArgumentError,
          );

          expect(await nativeDb.getAllRecords(), isEmpty);
        },
      );
    },
  );

  group('clearAll(ownerUserId) nativo y LocalPatientEntry', () {
    test(
      'clearAll(ownerUserId) nativo ejecuta las 4 eliminaciones por usuario',
      () async {
        final nativeDb = LocalDatabase.instance;
        await nativeDb.clearAll();

        await nativeDb.savePatient(
          _buildRecord(patientId: 'cov-clear-1'),
          ownerUserId: 'owner-target',
        );
        await nativeDb.addSyncNotice(
          patientId: 'cov-clear-1',
          patientName: 'Ana Gómez',
          codes: const <String>['E1'],
          ownerUserId: 'owner-target',
        );
        await nativeDb.logEmergencyAccess(
          patientUid: '04:COV1',
          ownerUserId: 'owner-target',
        );
        final logs = await nativeDb.pendingEmergencyAccessLogs(
          ownerUserId: 'owner-target',
        );
        await nativeDb.markEmergencyLogsSynced(<int>[logs.single['id'] as int]);

        await nativeDb.clearAll(ownerUserId: 'owner-target');

        expect(
          await nativeDb.getAllRecords(ownerUserId: 'owner-target'),
          isEmpty,
        );
        expect(
          await nativeDb.getSyncNotices(ownerUserId: 'owner-target'),
          isEmpty,
        );
      },
    );

    test(
      'LocalPatientEntry.toPatientRecord y maskedName cubren todas sus ramas',
      () {
        final emptyEntry = LocalPatientEntry(
          patientId: 'e-1',
          deviceUid: 'u-1',
          patientName: 'Mononym',
          recordJson: '',
          isSynced: false,
          createdAt: '2026-01-01T00:00:00.000Z',
        );
        expect(emptyEntry.toPatientRecord(), isNull);
        expect(emptyEntry.maskedName, equals('Mononym'));

        final malformedEntry = LocalPatientEntry(
          patientId: 'e-2',
          deviceUid: 'u-2',
          patientName: 'Ana María García',
          recordJson: '{bad-json',
          isSynced: false,
          createdAt: '2026-01-01T00:00:00.000Z',
        );
        expect(malformedEntry.toPatientRecord(), isNull);
        expect(malformedEntry.maskedName, equals('Ana M.'));

        final validJson = jsonEncode(_buildRecord(patientId: 'e-3').toJson());
        final validEntry = LocalPatientEntry(
          patientId: 'e-3',
          deviceUid: 'u-3',
          patientName: '   ',
          recordJson: validJson,
          isSynced: true,
          createdAt: '2026-01-01T00:00:00.000Z',
        );
        expect(validEntry.toPatientRecord()?.patientId, equals('e-3'));
        expect(validEntry.maskedName, equals('   '));
      },
    );
  });

  group('markEmergencyLogsInvalid y clearAll(ownerUserId) en Web', () {
    test(
      'markEmergencyLogsInvalid marca filas con is_synced = -1 en nativo y en Web',
      () async {
        final nativeDb = LocalDatabase.instance;
        await nativeDb.clearAll();
        await nativeDb.logEmergencyAccess(
          patientUid: '04:INV-NAT',
          ownerUserId: 'u1',
        );
        final natPending = await nativeDb.pendingEmergencyAccessLogs(
          ownerUserId: 'u1',
        );
        final natId = natPending.single['id'] as int;

        await nativeDb.markEmergencyLogsInvalid(<int>[natId]);
        expect(
          await nativeDb.pendingEmergencyAccessLogs(ownerUserId: 'u1'),
          isEmpty,
        );

        final webBackend = <String, String>{};
        final webDb = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          forceWeb: true,
          webGet: (k) async => webBackend[k],
          webSet: (k, v) async => webBackend[k] = v,
          webRemove: (k) async => webBackend.remove(k),
          webList: (prefix) async => webBackend.entries
              .where((e) => e.key.startsWith(prefix))
              .toList(),
        );

        await webDb.logEmergencyAccess(
          patientUid: '04:INV-WEB',
          ownerUserId: 'u1',
        );
        final webPending = await webDb.pendingEmergencyAccessLogs(
          ownerUserId: 'u1',
        );
        final webId = webPending.single['id'] as int;

        await webDb.markEmergencyLogsInvalid(<int>[webId, 999999]);
        expect(
          await webDb.pendingEmergencyAccessLogs(ownerUserId: 'u1'),
          isEmpty,
        );
      },
    );

    test(
      'clearAll(ownerUserId) en Web elimina pacientes, avisos y logs sincronizados solo del usuario',
      () async {
        final webBackend = <String, String>{};
        final webDb = LocalDatabase.forTesting(
          secureStorage: mockStorage,
          forceWeb: true,
          webGet: (k) async => webBackend[k],
          webSet: (k, v) async => webBackend[k] = v,
          webRemove: (k) async => webBackend.remove(k),
          webList: (prefix) async => webBackend.entries
              .where((e) => e.key.startsWith(prefix))
              .toList(),
          webDeleteByPrefix: (prefix) async =>
              webBackend.removeWhere((k, _) => k.startsWith(prefix)),
        );

        await webDb.savePatient(
          _buildRecord(patientId: 'w-own-1'),
          ownerUserId: 'u1',
        );
        await webDb.savePatient(
          _buildRecord(patientId: 'w-own-2'),
          ownerUserId: 'u2',
        );

        await webDb.addSyncNotice(
          patientId: 'w-own-1',
          patientName: 'Ana Pérez',
          codes: const <String>['E1'],
          ownerUserId: 'u1',
        );
        await webDb.addSyncNotice(
          patientId: 'w-own-2',
          patientName: 'Luis Gómez',
          codes: const <String>['E2'],
          ownerUserId: 'u2',
        );

        await webDb.logEmergencyAccess(
          patientUid: '04:W-U1',
          ownerUserId: 'u1',
        );
        await webDb.logEmergencyAccess(
          patientUid: '04:W-U2',
          ownerUserId: 'u2',
        );
        final u1LogId =
            (await webDb.pendingEmergencyAccessLogs(
                  ownerUserId: 'u1',
                )).single['id']
                as int;
        final u2LogId =
            (await webDb.pendingEmergencyAccessLogs(
                  ownerUserId: 'u2',
                )).single['id']
                as int;
        await webDb.markEmergencyLogsSynced(<int>[u1LogId, u2LogId]);

        await webDb.clearAll(ownerUserId: 'u1');

        expect(await webDb.getAllRecords(ownerUserId: 'u1'), isEmpty);
        expect(await webDb.getAllRecords(ownerUserId: 'u2'), hasLength(1));
        expect(await webDb.getSyncNotices(ownerUserId: 'u1'), isEmpty);
        expect(await webDb.getSyncNotices(ownerUserId: 'u2'), hasLength(1));
        expect(webBackend.containsKey('hwb_web_emlog::$u1LogId'), isFalse);
        expect(webBackend.containsKey('hwb_web_emlog::$u2LogId'), isTrue);
      },
    );
  });
}

class _MockFile extends Mock implements File {}

final class _FileOverrides extends IOOverrides {
  _FileOverrides(this._override);

  final File? Function(String path) _override;

  @override
  File createFile(String path) => _override(path) ?? super.createFile(path);
}
