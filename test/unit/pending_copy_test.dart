// test/unit/pending_copy_test.dart
//
// Scanning a patient again must not lose what is waiting to be sent. Real
// SQLite, real sync engine and real guardian-device copies; only the network
// and the session are doubles.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:health_without_borders_frontend/src/core/di/app_scope.dart';
import 'package:health_without_borders_frontend/src/core/network/reachability.dart';
import 'package:health_without_borders_frontend/src/core/nfc/nfc_guardian_payload.dart';
import 'package:health_without_borders_frontend/src/core/nfc/nfc_triage_payload.dart';
import 'package:health_without_borders_frontend/src/core/storage/local_database.dart';
import 'package:health_without_borders_frontend/src/core/sync/sync_engine.dart';
import 'package:health_without_borders_frontend/src/features/admin/data/stats_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/auth_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/user_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/domain/user_session.dart';
import 'package:health_without_borders_frontend/src/features/nfc/data/patient_repository.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/pending_copy.dart';

class _Auth extends Mock implements AuthRepository {}

class _Repo extends Mock implements PatientRepository {}

class _Users extends Mock implements UserRepository {}

class _Stats extends Mock implements StatsRepository {}

class _Reach extends Mock implements Reachability {}

class _User extends Mock implements UserSession {}

const String _uid = '04:A1:B2:C3';

MedicalHistoryItem _visit(String id, String start) =>
    MedicalHistoryItem.fromJson(<String, dynamic>{
      'encounterIdentifier': id,
      'startDateTime': start,
    });

VaccinationRecordItem _vaccine(String id) =>
    VaccinationRecordItem.fromJson(<String, dynamic>{
      'vaccinationId': id,
      'vaccineCode': '08',
      'vaccineName': 'Hepatitis B',
      'date': '2026-12-01',
    });

PatientFullRecord _girl({
  String id = 'p-1',
  bool signed = true,
  int? version,
  List<MedicalHistoryItem>? visits,
  List<VaccinationRecordItem>? vaccines,
}) => PatientFullRecord(
  patientId: id,
  deviceUid: _uid,
  recordVersion: version,
  patientInfo: PatientInfo(
    identification: PatientIdentification(
      documentType: 'RC',
      documentNumber: '1001',
    ),
    firstLastName: 'Prueba',
    firstName: 'Nina',
    dob: '2020-03-10',
    biologicalSex: 'F',
    address: Address(city: 'Uribia', state: 'La Guajira'),
  ),
  guardianInfo: GuardianInfo(
    name: 'Abuela Prueba',
    relationship: '01',
    phone: '3000000000',
    consent: GuardianConsent(
      accepted: true,
      acceptedAt: '2026-12-01T10:00:00Z',
      signatureBase64: signed ? 'c2lnbmF0dXJl' : null,
    ),
  ),
  medicalHistory:
      visits ?? <MedicalHistoryItem>[_visit('v-1', '2026-12-01T10:00:00Z')],
  vaccinationRecord: vaccines ?? <VaccinationRecordItem>[_vaccine('vac-1')],
);

PatientFullRecord _withPeanut(PatientFullRecord r) => r.copyWith(
  allergies: <AllergyInfo>[
    ...r.allergies,
    AllergyInfo(category: '02', allergen: 'Mani'),
  ],
);

/// The copy a guardian device holds after being written with [r].
PatientFullRecord _fromGuardianDevice(PatientFullRecord r) =>
    NfcGuardianPayload.reconstructFromGuardian(
      NfcGuardianPayload.buildWithinCapacity(
        record: r,
        capacityBytes: 4096,
        estimateSize: (Map<String, dynamic> m) => jsonEncode(m).length ~/ 4,
      ).payload,
    );

TriageSummary _triage({String dob = '2020-03-10', String doc = '1001'}) =>
    TriageSummary(
      firstName: 'Nina',
      lastName: 'Prueba',
      dob: dob,
      biologicalSex: 'F',
      bloodType: '',
      documentType: 'RC',
      documentNumber: doc,
      guardianPhone: '',
      guardianDeviceUid: '',
      chronicConditions: '',
      allergies: const <TriageAllergy>[],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalDatabase db;
  late _Repo repo;
  late _Auth auth;
  late SyncEngine engine;
  late AppScope scope;
  late Directory dir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    registerFallbackValue(_girl());
  });

  void signIn(String id) {
    final _User user = _User();
    when(() => user.id).thenReturn(id);
    when(() => user.mustChangePassword).thenReturn(false);
    when(() => auth.currentUser).thenReturn(user);
  }

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    // Its own folder: other test files use the default one at the same time.
    dir = await Directory.systemTemp.createTemp('hwb_pending_copy_');
    await databaseFactory.setDatabasesPath(dir.path);
    db = LocalDatabase.forTesting();
    repo = _Repo();
    auth = _Auth();
    when(
      () => auth.sessionNotifier,
    ).thenReturn(ValueNotifier<UserSession?>(null));
    signIn('nurse');
    engine = SyncEngine(
      patientRepository: repo,
      authRepository: auth,
      localDatabase: db,
      connectivityStream: const Stream.empty(),
    );
    scope = AppScope(
      authRepository: auth,
      userRepository: _Users(),
      patientRepository: repo,
      localDatabase: db,
      syncEngine: engine,
      statsRepository: _Stats(),
      reachability: _Reach(),
      child: const SizedBox(),
    );
  });

  tearDown(() async {
    engine.stop();
    await db.closeForTesting();
    await dir.delete(recursive: true);
  });

  Future<PatientFullRecord> stored() async =>
      (await db.pendingFor(patientId: 'p-1'))!.toPatientRecord()!;

  void serverAnswers(Object answer) {
    when(() => repo.syncPatient(any())).thenAnswer((_) async {
      if (answer is Exception) throw answer;
      return answer as PatientSyncResponse;
    });
  }

  group('sin red', () {
    for (final (String name, PatientFullRecord chip)
        in <(String, PatientFullRecord)>[
          ('con el dispositivo del cuidador al día', _girl()),
          (
            'con un dispositivo sin regrabar tras la consulta',
            _girl(visits: const [], vaccines: const []),
          ),
        ]) {
      test('$name, añadir una alergia conserva la consulta, la vacuna y la '
          'firma pendientes', () async {
        await db.savePatient(_girl(), ownerUserId: 'nurse');

        final ProfileCopy copy = await chooseProfileCopy(
          scope,
          _fromGuardianDevice(chip),
        );
        expect(copy.notice, PendingNotice.unsent);
        expect(copy.readOnly, isFalse);
        await db.savePatient(_withPeanut(copy.record), ownerUserId: 'nurse');

        final PatientFullRecord row = await stored();
        expect(row.allergies.single.allergen, 'Mani');
        expect(row.medicalHistory.single.encounterIdentifier, 'v-1');
        expect(row.vaccinationRecord.single.vaccinationId, 'vac-1');
        expect(row.guardianInfo.consent!.signatureBase64, 'c2lnbmF0dXJl');
      });
    }

    test('con solo el dispositivo del paciente, abre lo pendiente si es la '
        'misma persona', () async {
      await db.savePatient(_girl(), ownerUserId: 'nurse');
      final ProfileCopy copy = await chooseProfileCopy(
        scope,
        NfcGuardianPayload.reconstructFromTriage(
          _triage(),
          deviceUid: _uid.toLowerCase(),
        ),
        readOnly: true,
      );
      expect(copy.record.patientId, 'p-1');
      expect(copy.readOnly, isFalse);
    });

    test('si el dispositivo pasó a otra persona, no abre los datos de la '
        'anterior', () async {
      await db.savePatient(_girl(), ownerUserId: 'nurse');
      for (final TriageSummary other in <TriageSummary>[
        _triage(dob: '1990-01-01', doc: ''),
        _triage(doc: '2002'),
      ]) {
        final ProfileCopy copy = await chooseProfileCopy(
          scope,
          NfcGuardianPayload.reconstructFromTriage(other, deviceUid: _uid),
          readOnly: true,
        );
        expect(copy.record.patientId, isEmpty);
        expect(copy.readOnly, isTrue);
        expect(copy.notice, isNull);
      }
      final ProfileCopy byId = await chooseProfileCopy(
        scope,
        _girl(id: 'p-2', visits: const []),
      );
      expect(byId.record.patientId, 'p-2');
    });
  });

  group('en línea', () {
    test('envía lo pendiente antes de leer y abre lo del servidor', () async {
      await db.savePatient(_girl(), ownerUserId: 'nurse');
      serverAnswers(
        PatientSyncResponse(
          status: 'success',
          internalId: 'i-1',
          message: 'ok',
        ),
      );

      expect(await sendPendingFirst(scope, deviceUid: _uid), isTrue);
      expect(await db.pendingFor(patientId: 'p-1'), isNull);

      final PatientFullRecord server = _girl(version: 2);
      final ProfileCopy copy = await chooseProfileCopy(scope, server);
      expect(copy.record, same(server));
      expect(copy.notice, isNull);
    });

    test('si el envío falla, abre lo pendiente y lo avisa', () async {
      await db.savePatient(_girl(), ownerUserId: 'nurse');
      serverAnswers(const SocketException('sin ruta'));

      expect(await sendPendingFirst(scope, patientId: 'p-1'), isTrue);
      final ProfileCopy copy = await chooseProfileCopy(
        scope,
        _girl(version: 2, visits: const []),
      );
      expect(copy.notice, PendingNotice.unsent);
      expect(copy.record.medicalHistory, hasLength(1));
    });

    test('si solo falta la entrega a FHIR, abre lo del servidor', () async {
      await db.savePatient(_girl(), ownerUserId: 'nurse');
      await db.markSyncError('p-1', 'fhir_pending', statusCode: 202);
      final PatientFullRecord server = _girl(version: 2);
      final ProfileCopy copy = await chooseProfileCopy(scope, server);
      expect(copy.record, same(server));
    });

    test('un registro rechazado no se reenvía ni se sustituye', () async {
      await db.savePatient(_girl(), ownerUserId: 'nurse');
      await db.markSyncError('p-1', 'conflicto', statusCode: 409);

      expect(await sendPendingFirst(scope, patientId: 'p-1'), isFalse);
      verifyNever(() => repo.syncPatient(any()));
      final ProfileCopy copy = await chooseProfileCopy(
        scope,
        _girl(version: 2, visits: const []),
      );
      expect(copy.notice, PendingNotice.rejected);
      expect(copy.record.medicalHistory, hasLength(1));
      expect((await db.pendingFor(patientId: 'p-1'))!.syncErrorCode, 409);
    });

    test('sin conexión no intenta enviar', () async {
      await db.savePatient(_girl(), ownerUserId: 'nurse');
      engine.isOnline.value = false;
      expect(await sendPendingFirst(scope, patientId: 'p-1'), isFalse);
      verifyNever(() => repo.syncPatient(any()));
    });
  });

  group('pendiente de otra persona', () {
    test('abre solo para consulta, lo avisa y no envía ni cambia su '
        'registro', () async {
      await db.savePatient(_girl(), ownerUserId: 'doctor');
      expect(await sendPendingFirst(scope, patientId: 'p-1'), isFalse);

      final PatientFullRecord read = _girl(visits: const []);
      final ProfileCopy copy = await chooseProfileCopy(scope, read);
      expect(copy.record, same(read));
      expect(copy.readOnly, isTrue);
      expect(copy.notice, PendingNotice.otherUser);

      await expectLater(
        db.savePatient(_withPeanut(read), ownerUserId: 'nurse'),
        throwsA(isA<PendingOfAnotherUserException>()),
      );
      final LocalPatientEntry row = (await db.pendingFor(patientId: 'p-1'))!;
      expect(row.ownerUserId, 'doctor');
      expect(row.toPatientRecord()!.allergies, isEmpty);
      expect(row.toPatientRecord()!.medicalHistory, hasLength(1));
    });
  });

  group('savePatient sobre un pendiente propio', () {
    test('une visitas, vacunas y firma, y no revive una alergia '
        'quitada', () async {
      await db.savePatient(_withPeanut(_girl()), ownerUserId: 'nurse');
      await db.savePatient(
        _girl(
          signed: false,
          visits: <MedicalHistoryItem>[_visit('v-2', '2026-12-02T10:00:00Z')],
          vaccines: <VaccinationRecordItem>[_vaccine('vac-2')],
        ),
        ownerUserId: 'nurse',
      );
      final PatientFullRecord row = await stored();
      expect(row.medicalHistory.map((v) => v.encounterIdentifier), <String>[
        'v-1',
        'v-2',
      ]);
      expect(row.vaccinationRecord.map((v) => v.vaccinationId), <String>[
        'vac-1',
        'vac-2',
      ]);
      expect(row.guardianInfo.consent!.signatureBase64, isNotNull);
      expect(row.allergies, isEmpty);
    });

    test('la firma no pasa a otro cuidador', () async {
      await db.savePatient(_girl(), ownerUserId: 'nurse');
      final PatientFullRecord edited = _girl(signed: false);
      await db.savePatient(
        edited.copyWith(
          guardianInfo: GuardianInfo(
            name: 'Otra Persona',
            relationship: '02',
            phone: '',
          ),
        ),
        ownerUserId: 'nurse',
      );
      expect((await stored()).guardianInfo.consent, isNull);
    });

    test('en la web hace lo mismo', () async {
      final Map<String, String> store = <String, String>{};
      final LocalDatabase web = LocalDatabase.forTesting(
        forceWeb: true,
        webGet: (String k) async => store[k],
        webSet: (String k, String v) async => store[k] = v,
        webRemove: (String k) async => store.remove(k),
        webList: (String prefix) async => store.entries
            .where((MapEntry<String, String> e) => e.key.startsWith(prefix))
            .toList(),
      );
      await web.savePatient(_girl(), ownerUserId: 'nurse');
      await web.savePatient(
        _girl(signed: false, visits: const []),
        ownerUserId: 'nurse',
      );
      final PatientFullRecord row = (await web.pendingFor(
        deviceUid: _uid,
      ))!.toPatientRecord()!;
      expect(row.medicalHistory.single.encounterIdentifier, 'v-1');
      expect(row.guardianInfo.consent!.signatureBase64, isNotNull);
      await expectLater(
        web.savePatient(_girl(), ownerUserId: 'doctor'),
        throwsA(isA<PendingOfAnotherUserException>()),
      );
    });
  });

  test('sin datos del paciente no hay pendiente que buscar', () async {
    await db.savePatient(_girl(), ownerUserId: 'nurse');
    expect(await db.pendingFor(), isNull);
    expect(await db.pendingFor(patientId: ' ', deviceUid: ''), isNull);
  });
}
