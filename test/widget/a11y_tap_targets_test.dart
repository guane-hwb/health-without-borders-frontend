// test/widget/a11y_tap_targets_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:health_without_borders_frontend/src/core/di/app_scope.dart';
import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/core/network/api_client.dart';
import 'package:health_without_borders_frontend/src/core/network/reachability.dart';
import 'package:health_without_borders_frontend/src/core/storage/local_database.dart';
import 'package:health_without_borders_frontend/src/core/sync/sync_engine.dart';
import 'package:health_without_borders_frontend/src/features/admin/data/stats_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/auth_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/user_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/domain/user_session.dart';
import 'package:health_without_borders_frontend/src/features/auth/presentation/login_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/data/patient_repository.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/register_draft.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/add_vaccine_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/read_nfc_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/register/steps/step3_patient_data.dart';
import 'package:health_without_borders_frontend/src/features/sync/presentation/sync_queue_screen.dart';

class _MockLocalDatabase extends Mock implements LocalDatabase {}

class _MockSyncEngine extends Mock implements SyncEngine {}

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockUserRepository extends Mock implements UserRepository {}

class _MockPatientRepository extends Mock implements PatientRepository {}

class _MockReachability extends Mock implements Reachability {}

PatientFullRecord _samplePatient() => PatientFullRecord(
  patientId: 'p-a11y-1',
  deviceUid: '04:1A:2C:DE:3F:40:80',
  patientInfo: PatientInfo(
    identification: PatientIdentification(
      documentType: 'CC',
      documentNumber: '1098765432',
    ),
    firstName: 'Carmen',
    firstLastName: 'Vargas',
    dob: '1995-05-20',
    biologicalSex: 'F',
    address: Address(city: 'Riohacha', state: 'La Guajira'),
  ),
  guardianInfo: GuardianInfo(name: 'N/A', relationship: '01', phone: 'N/A'),
);

LocalPatientEntry _sampleQueueEntry() => LocalPatientEntry(
  patientId: 'p-001',
  deviceUid: 'device-001',
  patientName: 'Juan Diaz',
  recordJson:
      '{"patientId":"p-001","deviceUid":"device-001","patientInfo":{"firstName":"Juan","firstLastName":"Diaz","identification":{"documentType":"CC","documentNumber":"123"},"dob":"2000-01-01","biologicalSex":"M","address":{"city":"Bogotá","state":"Bogotá"}},"guardianInfo":{"name":"Maria","relationship":"01","phone":"123"}}',
  isSynced: false,
  createdAt: '2026-05-01T10:00:00',
);

void main() {
  late _MockLocalDatabase db;
  late _MockSyncEngine syncEngine;
  late _MockAuthRepository authRepo;
  late _MockReachability reachability;

  setUp(() {
    db = _MockLocalDatabase();
    syncEngine = _MockSyncEngine();
    authRepo = _MockAuthRepository();
    reachability = _MockReachability();

    when(() => authRepo.currentUser).thenReturn(null);
    when(
      () => authRepo.sessionNotifier,
    ).thenReturn(ValueNotifier<UserSession?>(null));
    when(
      () => authRepo.accountInactiveCode,
    ).thenReturn(ValueNotifier<String?>(null));

    when(() => syncEngine.isOnline).thenReturn(ValueNotifier<bool>(true));
    when(() => syncEngine.refreshPendingCount()).thenAnswer((_) async {});
    when(
      () => syncEngine.savedRecords,
    ).thenAnswer((_) => const Stream<RecordSyncResult>.empty());

    when(() => reachability.probe()).thenAnswer((_) async => true);

    when(
      () => db.getUnsyncedRecords(ownerUserId: any(named: 'ownerUserId')),
    ).thenAnswer((_) async => [_sampleQueueEntry()]);
    when(() => db.getWebQuarantinedEntries()).thenAnswer((_) async => []);
    when(() => db.getUnsyncedCount()).thenAnswer((_) async => 1);
    when(
      () => db.getSyncNotices(ownerUserId: any(named: 'ownerUserId')),
    ).thenAnswer((_) async => <SyncNotice>[]);
  });

  Widget wrapScreen(Widget child) {
    return AppLocale(
      locale: 'es',
      setLocale: (_) {},
      child: AppScope(
        authRepository: authRepo,
        userRepository: _MockUserRepository(),
        patientRepository: _MockPatientRepository(),
        localDatabase: db,
        syncEngine: syncEngine,
        statsRepository: StatsRepository(
          apiClient: ApiClient(baseUrl: 'http://localhost'),
          authRepository: authRepo,
        ),
        reachability: reachability,
        child: MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            visualDensity: VisualDensity.standard,
          ),
          home: child,
        ),
      ),
    );
  }

  void configurePhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  group('a11y — objetivos táctiles mínimos (androidTapTargetGuideline)', () {
    testWidgets('LoginScreen cumple androidTapTargetGuideline', (tester) async {
      configurePhoneViewport(tester);
      LoginScreen.debugIsWebOverride = false;
      addTearDown(() => LoginScreen.debugIsWebOverride = null);

      final SemanticsHandle handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(wrapScreen(const LoginScreen()));
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      } finally {
        handle.dispose();
      }
    });

    testWidgets('ReadNfcScreen cumple androidTapTargetGuideline', (
      tester,
    ) async {
      configurePhoneViewport(tester);
      ReadNfcScreen.debugExpandManualPanelOverride = true;
      addTearDown(() => ReadNfcScreen.debugExpandManualPanelOverride = null);

      final SemanticsHandle handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(wrapScreen(const ReadNfcScreen()));
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      } finally {
        handle.dispose();
      }
    });

    testWidgets('AddVaccineScreen cumple androidTapTargetGuideline', (
      tester,
    ) async {
      configurePhoneViewport(tester);

      final SemanticsHandle handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          wrapScreen(AddVaccineScreen(patient: _samplePatient())),
        );
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      } finally {
        handle.dispose();
      }
    });

    testWidgets(
      'Step3PatientData (Registro) cumple androidTapTargetGuideline',
      (tester) async {
        configurePhoneViewport(tester);

        final SemanticsHandle handle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            wrapScreen(
              Scaffold(
                body: Step3PatientData(
                  draft: RegisterDraft(),
                  onBack: () {},
                  onContinue: () {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets('SyncQueueScreen cumple androidTapTargetGuideline', (
      tester,
    ) async {
      configurePhoneViewport(tester);

      final SemanticsHandle handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(wrapScreen(const SyncQueueScreen()));
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      } finally {
        handle.dispose();
      }
    });
  });
}
