// test/widget/tablet_layout_widget_test.dart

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
import 'package:health_without_borders_frontend/src/features/home/presentation/home_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/data/patient_repository.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/patient_profile_screen.dart';
import 'package:health_without_borders_frontend/src/shared/widgets/adaptive_layout.dart';

class _MockLocalDatabase extends Mock implements LocalDatabase {}

class _MockSyncEngine extends Mock implements SyncEngine {}

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockUserRepository extends Mock implements UserRepository {}

class _MockPatientRepository extends Mock implements PatientRepository {}

class _MockReachability extends Mock implements Reachability {}

PatientFullRecord _samplePatient() => PatientFullRecord(
  patientId: 'p-tablet-1',
  deviceUid: '04:1A:2C:DE:3F:40:80',
  patientInfo: PatientInfo(
    identification: PatientIdentification(
      documentType: 'TI',
      documentNumber: '1098765432',
    ),
    firstName: 'Sofía',
    firstLastName: 'Rodríguez',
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
    name: 'María Morales',
    relationship: '01',
    phone: '3001234567',
  ),
  allergies: [
    AllergyInfo(allergen: 'Penicilina', category: '01', reaction: 'Urticaria'),
  ],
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

    final doctor = UserSession(
      id: 'doc-1',
      email: 'doc@hwb.org',
      fullName: 'Dra. Ana Pérez',
      role: UserRole.doctor,
      organizationId: 'org-1',
    );

    when(() => authRepo.currentUser).thenReturn(doctor);
    when(
      () => authRepo.sessionNotifier,
    ).thenReturn(ValueNotifier<UserSession?>(doctor));
    when(
      () => authRepo.accountInactiveCode,
    ).thenReturn(ValueNotifier<String?>(null));

    when(() => syncEngine.isOnline).thenReturn(ValueNotifier<bool>(true));
    when(() => syncEngine.pendingCount).thenReturn(ValueNotifier<int>(0));
    when(() => syncEngine.blockedCount).thenReturn(ValueNotifier<int>(0));
    when(() => syncEngine.refreshPendingCount()).thenAnswer((_) async {});
    when(
      () => syncEngine.savedRecords,
    ).thenAnswer((_) => const Stream<RecordSyncResult>.empty());

    when(() => reachability.probe()).thenAnswer((_) async => true);
    when(
      () => db.getRetryablePendingCount(ownerUserId: any(named: 'ownerUserId')),
    ).thenAnswer((_) async => 0);
    when(
      () => db.getBlockedCount(ownerUserId: any(named: 'ownerUserId')),
    ).thenAnswer((_) async => 0);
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

  Widget wrap(Widget child) {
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
        child: MaterialApp(home: child),
      ),
    );
  }

  void setViewport(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  group('Diseño adaptativo en tableta (800×1280 y 1280×800)', () {
    testWidgets('HomeScreen limita el ancho de lectura en 1280×800', (
      tester,
    ) async {
      setViewport(tester, const Size(1280, 800));

      await tester.pumpWidget(wrap(const HomeScreen()));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final listWidth = tester.getSize(find.byType(ListView).first).width;
      expect(listWidth, lessThanOrEqualTo(AppBreakpoints.maxReadingWidth));
    });

    testWidgets(
      'PatientProfileScreen usa 1 columna en 800×1280 sin desbordar',
      (tester) async {
        setViewport(tester, const Size(800, 1280));

        await tester.pumpWidget(
          wrap(PatientProfileScreen(patient: _samplePatient())),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('profile_summary_two_columns')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'PatientProfileScreen usa 2 columnas en 1280×800 sin desbordar',
      (tester) async {
        setViewport(tester, const Size(1280, 800));

        await tester.pumpWidget(
          wrap(PatientProfileScreen(patient: _samplePatient())),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('profile_summary_two_columns')),
          findsOneWidget,
        );
      },
    );
  });
}
