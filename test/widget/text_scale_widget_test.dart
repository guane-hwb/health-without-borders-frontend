// test/widget/text_scale_widget_test.dart

import 'package:connectivity_plus/connectivity_plus.dart';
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
import 'package:health_without_borders_frontend/src/features/nfc/presentation/add_consultation_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/add_vaccine_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/patient_profile_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/read_nfc_screen.dart';
import 'package:health_without_borders_frontend/src/features/sync/presentation/sync_queue_screen.dart';

class _MockLocalDatabase extends Mock implements LocalDatabase {}

class _MockSyncEngine extends Mock implements SyncEngine {}

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockUserRepository extends Mock implements UserRepository {}

class _MockPatientRepository extends Mock implements PatientRepository {}

class _MockReachability extends Mock implements Reachability {}

PatientFullRecord _samplePatient() => PatientFullRecord(
  patientId: 'p-scale-1',
  deviceUid: '04:1A:2C:DE:3F:40:80',
  patientInfo: PatientInfo(
    identification: PatientIdentification(
      documentType: 'TI',
      documentNumber: '1098765432',
    ),
    firstName: 'Sofía Valentina',
    firstLastName: 'Rodríguez Morales',
    dob: '2023-06-15',
    biologicalSex: 'F',
    weight: 12.5,
    height: 88,
    muac: 13.8,
    bloodType: 'O+',
    address: Address(
      street: 'Calle 15 # 4-20',
      city: 'Riohacha',
      state: 'La Guajira',
      zone: '01',
    ),
  ),
  guardianInfo: GuardianInfo(
    name: 'María Fernanda Morales',
    relationship: '01',
    phone: '3001234567',
    documentType: 'CC',
    documentNumber: '52123456',
  ),
  allergies: [
    AllergyInfo(
      allergen: 'Penicilina',
      category: '01',
      reaction: 'Urticaria generalizada',
    ),
  ],
  backgroundHistory: BackgroundHistory(
    chronicConditions: [
      ChronicConditionItem(chronicDescription: 'Asma bronquial'),
    ],
    personalHistory: 'Hospitalización previa por bronquiolitis',
    medications: [
      MedicationStatementItem(
        medicationName: 'Salbutamol',
        dosage: '2 inhalaciones cada 6 horas',
      ),
    ],
    familyHistory: [
      FamilyHistoryItem(
        conditionDescription: 'Hipertensión arterial materna',
        relationship: 'Madre',
      ),
    ],
  ),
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
    when(() => db.getChipStatus(any())).thenAnswer((_) async => null);
    PatientProfileScreen.checkConnectivityImpl = () async => [
      ConnectivityResult.wifi,
    ];
    PatientProfileScreen.connectivityStreamImpl = () =>
        const Stream<List<ConnectivityResult>>.empty();
  });

  Widget wrapAt200Scale(Widget child) {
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
          theme: ThemeData(useMaterial3: true),
          builder: (context, widget) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2.0)),
            child: widget!,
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

  group('a11y — escala de texto al 200 % sin desbordamientos (375×812)', () {
    testWidgets('LoginScreen no desborda a 2.0x', (tester) async {
      configurePhoneViewport(tester);
      LoginScreen.debugIsWebOverride = false;
      addTearDown(() => LoginScreen.debugIsWebOverride = null);

      await tester.pumpWidget(wrapAt200Scale(const LoginScreen()));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(ElevatedButton), findsOneWidget);
      expect(
        tester.getRect(find.byType(ElevatedButton)).right,
        lessThanOrEqualTo(375),
      );
    });

    testWidgets('ReadNfcScreen no desborda a 2.0x', (tester) async {
      configurePhoneViewport(tester);
      ReadNfcScreen.debugExpandManualPanelOverride = true;
      addTearDown(() => ReadNfcScreen.debugExpandManualPanelOverride = null);

      await tester.pumpWidget(wrapAt200Scale(const ReadNfcScreen()));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(ReadNfcScreen), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(
        tester.getRect(find.byType(OutlinedButton)).right,
        lessThanOrEqualTo(375),
      );
    });

    testWidgets('AddConsultationScreen no desborda a 2.0x', (tester) async {
      configurePhoneViewport(tester);

      await tester.pumpWidget(
        wrapAt200Scale(AddConsultationScreen(patient: _samplePatient())),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(AddConsultationScreen), findsOneWidget);
      expect(find.textContaining('Sofía'), findsAtLeastNWidgets(1));
    });

    testWidgets('AddVaccineScreen no desborda a 2.0x', (tester) async {
      configurePhoneViewport(tester);

      await tester.pumpWidget(
        wrapAt200Scale(AddVaccineScreen(patient: _samplePatient())),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(AddVaccineScreen), findsOneWidget);
      expect(find.textContaining('Sofía'), findsAtLeastNWidgets(1));
    });

    testWidgets('PatientProfileScreen no desborda a 2.0x', (tester) async {
      configurePhoneViewport(tester);

      await tester.pumpWidget(
        wrapAt200Scale(PatientProfileScreen(patient: _samplePatient())),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(PatientProfileScreen), findsOneWidget);
      expect(find.textContaining('Sofía'), findsAtLeastNWidgets(1));
      expect(find.textContaining('Penicilina'), findsAtLeastNWidgets(1));
    });

    testWidgets('SyncQueueScreen no desborda a 2.0x', (tester) async {
      configurePhoneViewport(tester);

      await tester.pumpWidget(wrapAt200Scale(const SyncQueueScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(find.byType(SyncQueueScreen), findsOneWidget);
      expect(find.byIcon(Icons.visibility), findsOneWidget);
      expect(
        tester.getRect(find.byIcon(Icons.visibility)).right,
        lessThanOrEqualTo(375),
      );
    });
  });
}
