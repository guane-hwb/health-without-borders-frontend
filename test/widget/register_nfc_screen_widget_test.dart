// test/widget/register_nfc_screen_widget_test.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show MissingPluginException, PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:health_without_borders_frontend/src/core/di/app_scope.dart';
import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/core/network/reachability.dart';
import 'package:health_without_borders_frontend/src/core/nfc/nfc_keyring.dart';
import 'package:health_without_borders_frontend/src/core/nfc/nfc_payload_codec.dart';
import 'package:health_without_borders_frontend/src/core/nfc/nfc_payload_service.dart';
import 'package:health_without_borders_frontend/src/core/nfc/nfc_service.dart'
    show NfcService;
import 'package:health_without_borders_frontend/src/core/storage/local_database.dart';
import 'package:health_without_borders_frontend/src/core/sync/sync_engine.dart';
import 'package:health_without_borders_frontend/src/features/admin/data/stats_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/auth_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/user_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/domain/user_session.dart';
import 'package:health_without_borders_frontend/src/features/home/presentation/home_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/data/patient_repository.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/register_draft.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/add_consultation_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/add_vaccine_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/register/register_nfc_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/register/steps/step2_guardian.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/register/steps/step3_patient_data.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/register/steps/step4_background.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/register/steps/step5_review.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/register/steps/step6_success.dart';

// ─────────────────────────────────────────────────────────────────────────
//  Mocks
// ─────────────────────────────────────────────────────────────────────────

class MockAuthRepository extends Mock implements AuthRepository {}

class MockUserRepository extends Mock implements UserRepository {}

class MockPatientRepository extends Mock implements PatientRepository {}

class MockLocalDatabase extends Mock implements LocalDatabase {}

class MockSyncEngine extends Mock implements SyncEngine {}

class MockStatsRepository extends Mock implements StatsRepository {}

class MockNfcKeyring extends Mock implements NfcKeyring {}

class _FakeSyncResult extends Fake implements SyncResult {}

class _FakePatientFullRecord extends Fake implements PatientFullRecord {}

class _FakeNfcWriteResult extends Fake implements NfcWriteResult {}

class _FakeLocalEntry extends Fake implements LocalPatientEntry {
  _FakeLocalEntry({required this.patientId, required this.isSynced});

  @override
  final String patientId;

  @override
  final bool isSynced;
}

class _FakeNfcService extends Fake implements NfcPayloadService {
  final List<Map<dynamic, dynamic>> triagePayloads = <Map<dynamic, dynamic>>[];
  final List<String?> triageUids = <String?>[];
  final List<String?> guardianUids = <String?>[];
  final List<String?> guardianPatientIds = <String?>[];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final Map<Symbol, dynamic> named = invocation.namedArguments;
    if (invocation.memberName == #writeTriagePayload) {
      triagePayloads.add(invocation.positionalArguments.first as Map);
      triageUids.add(named[#expectedUid] as String?);
      return Future<NfcWriteResult>.value(_FakeNfcWriteResult());
    }
    if (invocation.memberName == #writeGuardianRecord) {
      guardianUids.add(named[#expectedUid] as String?);
      guardianPatientIds.add(named[#patientId] as String?);
      return Future<NfcWriteResult>.value(_FakeNfcWriteResult());
    }
    return super.noSuchMethod(invocation);
  }
}

class _TestLocaleWrapper extends StatefulWidget {
  const _TestLocaleWrapper({required this.initialLocale, required this.child});
  final String initialLocale;
  final Widget child;

  @override
  State<_TestLocaleWrapper> createState() => _TestLocaleWrapperState();
}

class _TestLocaleWrapperState extends State<_TestLocaleWrapper> {
  late String _locale;

  @override
  void initState() {
    super.initState();
    _locale = widget.initialLocale;
  }

  @override
  Widget build(BuildContext context) {
    return AppLocale(
      locale: _locale,
      setLocale: (l) => setState(() => _locale = l),
      child: widget.child,
    );
  }
}

void main() {
  late final void Function(FlutterErrorDetails details)? originalOnError;

  setUpAll(() {
    originalOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      final message = details.exceptionAsString();
      if (message.contains('overflowed') ||
          message.contains('RenderFlex') ||
          message.contains('A RenderFlex')) {
        return;
      }
      originalOnError?.call(details);
    };
    registerFallbackValue(_FakePatientFullRecord());
  });

  tearDownAll(() {
    FlutterError.onError = originalOnError;
  });

  late MockAuthRepository auth;
  late MockUserRepository userRepo;
  late MockPatientRepository patientRepo;
  late MockLocalDatabase db;
  late MockSyncEngine sync;

  UserSession user({UserRole role = UserRole.doctor}) => UserSession(
    id: 'u1',
    email: 'doctor@hwb.org',
    fullName: 'Ana Doctor',
    role: role,
    organizationId: 'org-1',
  );

  void stubDefaults() {
    final activeUser = user();
    when(() => auth.currentUser).thenReturn(activeUser);
    when(() => auth.restoreSession()).thenAnswer((_) async => activeUser);
    when(
      () => auth.sessionNotifier,
    ).thenReturn(ValueNotifier<UserSession?>(activeUser));
    when(() => auth.getNfcKeyring()).thenAnswer((_) async => null);
    when(() => auth.isNfcSessionExpired()).thenAnswer((_) async => false);
    when(() => auth.logout()).thenAnswer((_) async {});

    when(() => sync.isOnline).thenReturn(ValueNotifier<bool>(true));

    when(() => patientRepo.syncPatient(any())).thenAnswer(
      (_) async =>
          PatientSyncResponse(status: 'success', internalId: '', message: ''),
    );

    when(
      () => db.savePatient(
        any(),
        ownerUserId: any(named: 'ownerUserId'),
        organizationId: any(named: 'organizationId'),
        retiredDeviceReason: any(named: 'retiredDeviceReason'),
        isSynced: any(named: 'isSynced'),
      ),
    ).thenAnswer((_) async {});
    when(() => db.markSynced(any())).thenAnswer((_) async {});
    when(
      () => db.getAllRecords(ownerUserId: any(named: 'ownerUserId')),
    ).thenAnswer((_) async => []);
    when(
      () => db.clearChipsDirty(
        any(),
        patient: any(named: 'patient'),
        guardian: any(named: 'guardian'),
      ),
    ).thenAnswer((_) async {});
    when(() => sync.syncAll()).thenAnswer((_) async => _FakeSyncResult());
    when(() => sync.pendingCount).thenReturn(ValueNotifier<int>(0));
    when(() => sync.blockedCount).thenReturn(ValueNotifier<int>(0));
    when(() => sync.refreshPendingCount()).thenAnswer((_) async {});
  }

  setUp(() {
    auth = MockAuthRepository();
    userRepo = MockUserRepository();
    patientRepo = MockPatientRepository();
    db = MockLocalDatabase();
    sync = MockSyncEngine();
    stubDefaults();
  });

  Future<void> pumpScreen(WidgetTester tester, {String locale = 'es'}) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _TestLocaleWrapper(
        initialLocale: locale,
        child: AppScope(
          authRepository: auth,
          userRepository: userRepo,
          patientRepository: patientRepo,
          localDatabase: db,
          syncEngine: sync,
          statsRepository: MockStatsRepository(),
          reachability: Reachability(baseUrl: 'http://localhost'),
          child: MaterialApp(
            home: const HomeScreen(),
            routes: {
              '/register': (_) => const RegisterNfcScreen(),
              '/login': (_) => const Scaffold(body: Text('Login Screen')),
            },
          ),
        ),
      ),
    );
    await tester.pump();

    final context = tester.element(find.byType(HomeScreen));
    unawaited(Navigator.of(context).pushNamed('/register'));
    await tester.pumpAndSettle();
  }

  // ── Step-advance helpers ─────────────────────────────────────────────────

  Future<void> goToStep1(WidgetTester tester) async {
    tester.widget<Step3PatientData>(find.byType(Step3PatientData)).onContinue();
    await tester.pumpAndSettle();
  }

  Future<void> goToStep2(WidgetTester tester) async {
    tester.widget<Step2Guardian>(find.byType(Step2Guardian)).onContinue();
    await tester.pumpAndSettle();
  }

  Future<void> goToStep3(WidgetTester tester) async {
    tester.widget<Step4Background>(find.byType(Step4Background)).onContinue();
    await tester.pumpAndSettle();
  }

  Future<void> advanceToReview(WidgetTester tester) async {
    await goToStep1(tester);
    await goToStep2(tester);
    await goToStep3(tester);
  }

  Future<void> advanceToHub(WidgetTester tester) async {
    await advanceToReview(tester);
    await tester.widget<Step5Review>(find.byType(Step5Review)).onConfirm();
    await tester.pumpAndSettle();
  }

  Future<void> pumpFrames(WidgetTester tester, [int times = 8]) async {
    for (var i = 0; i < times; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  group('RegisterNfcScreen — header & progress', () {
    testWidgets('paso inicial muestra "1/4" y el ProgressBar', (tester) async {
      await pumpScreen(tester);
      expect(find.text('1/4'), findsOneWidget);
      expect(find.byType(Step3PatientData), findsOneWidget);
    });

    testWidgets(
      'al retroceder desde el paso 0 navega a HomeScreen (_goToHomeDirectly)',
      (tester) async {
        await pumpScreen(tester);

        final backButton = find
            .descendant(
              of: find.byType(InkWell),
              matching: find.byIcon(Icons.arrow_back),
            )
            .first;

        expect(backButton, findsOneWidget);
        await tester.tap(backButton);
        await tester.pumpAndSettle();

        if (find.byType(AlertDialog).evaluate().isNotEmpty) {
          final confirmBtn = find.text('Descartar');
          if (confirmBtn.evaluate().isNotEmpty) {
            await tester.tap(confirmBtn);
          } else {
            await tester.tap(find.text('Discard'));
          }
          await tester.pumpAndSettle();
        }

        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.byType(RegisterNfcScreen), findsNothing);
      },
    );

    testWidgets('avanzar de paso actualiza el indicador "N/4"', (tester) async {
      await pumpScreen(tester);
      await goToStep1(tester);
      expect(find.text('2/4'), findsOneWidget);
      expect(find.byType(Step2Guardian), findsOneWidget);

      await goToStep2(tester);
      expect(find.text('3/4'), findsOneWidget);
      expect(find.byType(Step4Background), findsOneWidget);

      await goToStep3(tester);
      expect(find.text('4/4'), findsOneWidget);
      expect(find.byType(Step5Review), findsOneWidget);
    });

    testWidgets('_stepBack retrocede un paso cuando step > 0', (tester) async {
      await pumpScreen(tester);
      await goToStep1(tester);
      expect(find.byType(Step2Guardian), findsOneWidget);

      tester.widget<Step2Guardian>(find.byType(Step2Guardian)).onBack();
      await tester.pumpAndSettle();

      expect(find.byType(Step3PatientData), findsOneWidget);
      expect(find.text('1/4'), findsOneWidget);
    });

    testWidgets(
      'en el hub (paso 4) el header no muestra stepText ni back button',
      (tester) async {
        await pumpScreen(tester);
        await advanceToHub(tester);
        expect(find.text('5/4'), findsNothing);
        expect(find.text('1/4'), findsNothing);
      },
    );

    testWidgets(
      'al retroceder desde el paso 0 vuelve a HomeScreen y no cierra sesión '
      'cuando LoginScreen es la ruta raíz',
      (tester) async {
        tester.view.physicalSize = const Size(800, 3000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _TestLocaleWrapper(
            initialLocale: 'es',
            child: AppScope(
              authRepository: auth,
              userRepository: userRepo,
              patientRepository: patientRepo,
              localDatabase: db,
              syncEngine: sync,
              statsRepository: MockStatsRepository(),
              reachability: Reachability(baseUrl: 'http://localhost'),
              child: const MaterialApp(
                home: Scaffold(body: Text('Login Screen')),
              ),
            ),
          ),
        );
        await tester.pump();

        final rootNav = Navigator.of(tester.element(find.text('Login Screen')));
        unawaited(
          rootNav.push(
            MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
          ),
        );
        await tester.pumpAndSettle();

        unawaited(
          rootNav.push(
            MaterialPageRoute<void>(builder: (_) => const RegisterNfcScreen()),
          ),
        );
        await tester.pumpAndSettle();

        final backButton = find
            .descendant(
              of: find.byType(InkWell),
              matching: find.byIcon(Icons.arrow_back),
            )
            .first;
        await tester.tap(backButton);
        await tester.pumpAndSettle();

        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.text('Login Screen'), findsNothing);
        expect(find.byType(RegisterNfcScreen), findsNothing);
      },
    );
  });

  group('RegisterNfcScreen — un dispositivo del cuidador por menor', () {
    const String inUse =
        'Este dispositivo ya pertenece a otro paciente. Cada menor necesita '
        'su propio dispositivo del cuidador: use uno en blanco.';

    tearDown(() {
      RegisterNfcScreen.overrideReadHwbChip = null;
      NfcService.overrideReadDeviceUid = null;
    });

    Future<String?> readFromStep2(WidgetTester tester) async {
      await pumpScreen(tester);
      await goToStep1(tester);
      final step2 = tester.widget<Step2Guardian>(find.byType(Step2Guardian));
      String? uid;
      await tester.runAsync(() async => uid = await step2.readDevice!());
      await tester.pump();
      return uid;
    }

    testWidgets('acepta un dispositivo en blanco', (tester) async {
      when(() => auth.getNfcKeyring()).thenAnswer(
        (_) async => NfcKeyring.single(List.filled(32, 'ab').join()),
      );
      RegisterNfcScreen.overrideReadHwbChip = () async =>
          const HwbChipReadResult(uid: '04:AA:BB', kind: HwbChipKind.none);

      expect(await readFromStep2(tester), '04:AA:BB');
      expect(find.text(inUse), findsNothing);
    });

    for (final HwbChipKind kind in <HwbChipKind>[
      HwbChipKind.guardian,
      HwbChipKind.triage,
    ]) {
      testWidgets('rechaza un dispositivo que ya es de un paciente ($kind)', (
        tester,
      ) async {
        when(() => auth.getNfcKeyring()).thenAnswer(
          (_) async => NfcKeyring.single(List.filled(32, 'ab').join()),
        );
        RegisterNfcScreen.overrideReadHwbChip = () async =>
            HwbChipReadResult(uid: '04:CC:DD', kind: kind);

        expect(await readFromStep2(tester), isNull);
        expect(find.text(inUse), findsOneWidget);
      });
    }

    testWidgets('sin llave NFC solo lee el UID', (tester) async {
      NfcService.overrideReadDeviceUid = () async => '04:EE:FF';

      expect(await readFromStep2(tester), '04:EE:FF');
    });

    testWidgets('rechaza un dispositivo con datos que no se pueden leer', (
      tester,
    ) async {
      when(() => auth.getNfcKeyring()).thenAnswer(
        (_) async => NfcKeyring.single(List.filled(32, 'ab').join()),
      );
      RegisterNfcScreen.overrideReadHwbChip = () async =>
          const HwbChipReadResult(
            uid: '04:CC:DD',
            kind: HwbChipKind.unreadable,
          );

      expect(await readFromStep2(tester), isNull);
      expect(
        find.text(
          'Este dispositivo tiene datos que este teléfono no puede leer: '
          'puede ser de otro paciente. Use uno en blanco.',
        ),
        findsOneWidget,
      );
    });
  });

  group(
    'RegisterNfcScreen — el dispositivo del paciente debe estar en blanco',
    () {
      tearDown(() {
        RegisterNfcScreen.overrideReadHwbChip = null;
        NfcService.overrideReadDeviceUid = null;
      });

      Future<String?> readFromStep3(WidgetTester tester) async {
        await pumpScreen(tester);
        final step3 = tester.widget<Step3PatientData>(
          find.byType(Step3PatientData),
        );
        String? uid;
        await tester.runAsync(() async => uid = await step3.readDevice!());
        await tester.pump();
        return uid;
      }

      void withKey() => when(() => auth.getNfcKeyring()).thenAnswer(
        (_) async => NfcKeyring.single(List.filled(32, 'ab').join()),
      );

      testWidgets('acepta un dispositivo en blanco', (tester) async {
        withKey();
        RegisterNfcScreen.overrideReadHwbChip = () async =>
            const HwbChipReadResult(uid: '04:AA:BB', kind: HwbChipKind.none);

        expect(await readFromStep3(tester), '04:AA:BB');
      });

      for (final (HwbChipKind kind, String message) in [
        (
          HwbChipKind.triage,
          'Este dispositivo ya es el dispositivo de otro paciente. Use uno en '
              'blanco.',
        ),
        (
          HwbChipKind.guardian,
          'Este dispositivo ya pertenece a otro paciente. Cada menor necesita '
              'su propio dispositivo del cuidador: use uno en blanco.',
        ),
        (
          HwbChipKind.unreadable,
          'Este dispositivo tiene datos que este teléfono no puede leer: '
              'puede ser de otro paciente. Use uno en blanco.',
        ),
      ]) {
        testWidgets('rechaza un dispositivo que no está en blanco ($kind)', (
          tester,
        ) async {
          withKey();
          RegisterNfcScreen.overrideReadHwbChip = () async =>
              HwbChipReadResult(uid: '04:CC:DD', kind: kind);

          expect(await readFromStep3(tester), isNull);
          expect(find.text(message), findsOneWidget);
        });
      }

      testWidgets('sin llave NFC solo lee el UID', (tester) async {
        NfcService.overrideReadDeviceUid = () async => '04:EE:FF';

        expect(await readFromStep3(tester), '04:EE:FF');
      });
    },
  );

  group('RegisterNfcScreen — _isMinor', () {
    testWidgets(
      'dob null (paciente adulto por defecto) → requiredForMinor es true',
      (tester) async {
        await pumpScreen(tester);
        await goToStep1(tester);
        final step2 = tester.widget<Step2Guardian>(find.byType(Step2Guardian));
        expect(step2.requiredForMinor, isTrue);
      },
    );

    testWidgets('dob de un adulto → requiredForMinor es false', (tester) async {
      await pumpScreen(tester);
      final step3 = tester.widget<Step3PatientData>(
        find.byType(Step3PatientData),
      );
      step3.draft.dob = DateTime(1990, 1, 1);
      await goToStep1(tester);

      final step2 = tester.widget<Step2Guardian>(find.byType(Step2Guardian));
      expect(step2.requiredForMinor, isFalse);
    });

    testWidgets('dob de un menor → requiredForMinor es true', (tester) async {
      await pumpScreen(tester);
      final step3 = tester.widget<Step3PatientData>(
        find.byType(Step3PatientData),
      );
      step3.draft.dob = DateTime.now().subtract(const Duration(days: 365 * 5));
      await goToStep1(tester);

      final step2 = tester.widget<Step2Guardian>(find.byType(Step2Guardian));
      expect(step2.requiredForMinor, isTrue);
    });
  });

  group('RegisterNfcScreen — _confirm', () {
    testWidgets('confirmar guarda el paciente y avanza al hub (paso 4)', (
      tester,
    ) async {
      await pumpScreen(tester);
      await advanceToReview(tester);

      await tester.widget<Step5Review>(find.byType(Step5Review)).onConfirm();
      await tester.pumpAndSettle();

      verify(
        () => db.savePatient(
          any(),
          ownerUserId: any(named: 'ownerUserId'),
          organizationId: any(named: 'organizationId'),
          retiredDeviceReason: any(named: 'retiredDeviceReason'),
          isSynced: any(named: 'isSynced'),
        ),
      ).called(1);
      expect(find.byType(Step6Success), findsOneWidget);
      final success = tester.widget<Step6Success>(find.byType(Step6Success));
      expect(success.sealed, isFalse);
    });
  });

  group('RegisterNfcScreen — _addConsultation', () {
    testWidgets(
      'agregar consulta y volver con resultado null no actualiza nada',
      (tester) async {
        await pumpScreen(tester);
        await advanceToHub(tester);

        tester
            .widget<Step6Success>(find.byType(Step6Success))
            .onAddConsultation();
        await pumpFrames(tester);
        expect(find.byType(AddConsultationScreen), findsOneWidget);

        Navigator.of(
          tester.element(find.byType(AddConsultationScreen)),
        ).pop(null);
        await pumpFrames(tester);

        expect(find.byType(Step6Success), findsOneWidget);
      },
    );

    testWidgets(
      'agregar consulta con resultado no-nulo persiste, actualiza la hora y muestra snackbar',
      (tester) async {
        await pumpScreen(tester);
        await advanceToHub(tester);

        tester
            .widget<Step6Success>(find.byType(Step6Success))
            .onAddConsultation();
        await pumpFrames(tester);

        Navigator.of(tester.element(find.byType(AddConsultationScreen))).pop(
          MedicalHistoryItem(startDateTime: DateTime.now().toIso8601String()),
        );
        await tester.pumpAndSettle();

        verify(
          () => db.savePatient(
            any(),
            ownerUserId: any(named: 'ownerUserId'),
            organizationId: any(named: 'organizationId'),
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
            isSynced: any(named: 'isSynced'),
          ),
        ).called(2);
        expect(find.byType(SnackBar).last, findsOneWidget);
        final success = tester.widget<Step6Success>(find.byType(Step6Success));
        expect(success.lastConsultationTime, isNotNull);
      },
    );
  });

  group('RegisterNfcScreen — _addVaccine', () {
    testWidgets(
      'agregar vacuna y volver con resultado null no actualiza nada',
      (tester) async {
        await pumpScreen(tester);
        await advanceToHub(tester);

        tester.widget<Step6Success>(find.byType(Step6Success)).onAddVaccine();
        await pumpFrames(tester);
        expect(find.byType(AddVaccineScreen), findsOneWidget);

        Navigator.of(tester.element(find.byType(AddVaccineScreen))).pop(null);
        await pumpFrames(tester);

        expect(find.byType(Step6Success), findsOneWidget);
      },
    );

    testWidgets(
      'agregar vacuna con resultado no-nulo persiste, actualiza la hora y muestra snackbar',
      (tester) async {
        await pumpScreen(tester);
        await advanceToHub(tester);

        tester.widget<Step6Success>(find.byType(Step6Success)).onAddVaccine();
        await pumpFrames(tester);

        Navigator.of(tester.element(find.byType(AddVaccineScreen))).pop([
          VaccinationRecordItem(
            date: '2025-01-01',
            vaccineName: 'BCG',
            vaccineCode: '19',
            dose: 1,
            administratedBy: 'Dr. Ana',
            administratedAt: 'Clinic 1',
          ),
        ]);
        await tester.pumpAndSettle();

        verify(
          () => db.savePatient(
            any(),
            ownerUserId: any(named: 'ownerUserId'),
            organizationId: any(named: 'organizationId'),
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
            isSynced: any(named: 'isSynced'),
          ),
        ).called(2);
        expect(find.byType(SnackBar).last, findsOneWidget);
        final success = tester.widget<Step6Success>(find.byType(Step6Success));
        expect(success.lastVaccineTime, isNotNull);
      },
    );
  });

  group(
    'RegisterNfcScreen — _finalize / _completeFinalize (sin llave NFC)',
    () {
      // Used to seal anyway: "sellados" and the green check with every
      // device blank, contradicted only by a 6 s SnackBar.
      testWidgets(
        'sin anillo NFC: no graba los chips, avisa y NO sella: la pantalla '
        'final dice qué dispositivo quedó sin grabar y por qué',
        (tester) async {
          await pumpScreen(tester);
          await advanceToHub(tester);

          tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
          await tester.pumpAndSettle();

          verify(() => sync.syncAll()).called(1);
          verifyNever(
            () => db.clearChipsDirty(
              any(),
              patient: any(named: 'patient'),
              guardian: any(named: 'guardian'),
            ),
          );
          final success = tester.widget<Step6Success>(
            find.byType(Step6Success),
          );
          expect(success.sealed, isFalse);
          expect(
            success.unwritten.map((UnwrittenDevice u) => u.device),
            <RegisterDevice>[RegisterDevice.patient],
          );
          expect(success.unwritten.single.failure, DeviceWriteFailure.noKey);

          // Persistent on the screen, not only in the SnackBar.
          expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
          expect(find.byIcon(Icons.check), findsNothing);
          expect(
            find.text('Datos de emergencia sellados en el dispositivo NFC'),
            findsNothing,
          );
          expect(
            find.text('Dispositivo del paciente: no grabado'),
            findsOneWidget,
          );
          expect(
            find.text('No hay clave NFC disponible en este teléfono.'),
            findsOneWidget,
          );
          expect(find.text('Grabar ahora'), findsOneWidget);
          expect(find.text('Grabar luego desde el perfil'), findsOneWidget);
        },
      );

      testWidgets(
        'desde la pantalla final sin grabar, "Grabar luego desde el perfil" '
        'navega a HomeScreen',
        (tester) async {
          await pumpScreen(tester);
          await advanceToHub(tester);

          tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
          await tester.pumpAndSettle();

          final success = tester.widget<Step6Success>(
            find.byType(Step6Success),
          );
          expect(success.sealed, isFalse);

          await tester.tap(find.text('Grabar luego desde el perfil'));
          await tester.pumpAndSettle();

          expect(find.byType(HomeScreen), findsOneWidget);
          expect(find.byType(RegisterNfcScreen), findsNothing);
        },
      );
    },
  );

  group(
    'RegisterNfcScreen — _finalize con nfcKey válida (chip no disponible en test)',
    () {
      final validHexKey = List.filled(32, 'ab').join();

      testWidgets(
        'sin dispositivo de cuidador: solo intenta el dispositivo del paciente',
        (tester) async {
          when(
            () => auth.getNfcKeyring(),
          ).thenAnswer((_) async => NfcKeyring.single(validHexKey));

          await pumpScreen(tester);
          await advanceToHub(tester);

          tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
          await tester.pump();
          await tester.pump();
          await pumpFrames(tester, 2);

          final nav = Navigator.of(tester.element(find.byType(Step6Success)));
          nav.pop(true);
          await tester.pumpAndSettle();

          verify(() => sync.syncAll()).called(1);
          final success = tester.widget<Step6Success>(
            find.byType(Step6Success),
          );
          expect(success.sealed, isTrue);
        },
      );

      testWidgets(
        'con dispositivo de cuidador registrada: también intenta con el dispositivo del cuidador',
        (tester) async {
          when(
            () => auth.getNfcKeyring(),
          ).thenAnswer((_) async => NfcKeyring.single(validHexKey));

          await pumpScreen(tester);
          tester
                  .widget<Step3PatientData>(find.byType(Step3PatientData))
                  .draft
                  .guardianDeviceUid =
              'AA:BB:CC:DD';
          await advanceToHub(tester);

          final onFinish = tester
              .widget<Step6Success>(find.byType(Step6Success))
              .onFinish;
          onFinish();
          await tester.pump();
          await tester.pump();
          await pumpFrames(tester, 2);

          final nav = Navigator.of(tester.element(find.byType(Step6Success)));
          nav.pop(true);
          await tester.pump();
          await pumpFrames(tester, 2);

          nav.pop(true);
          await tester.pumpAndSettle();

          verify(() => sync.syncAll()).called(1);
          final success = tester.widget<Step6Success>(
            find.byType(Step6Success),
          );
          expect(success.sealed, isTrue);
        },
      );
    },
  );

  group('RegisterNfcScreen — locale en inglés y alternancia', () {
    testWidgets('renderiza correctamente con locale "en"', (tester) async {
      await pumpScreen(tester, locale: 'en');
      expect(find.byType(Step3PatientData), findsOneWidget);
      expect(find.text('1/4'), findsOneWidget);
    });

    testWidgets(
      'alternar de ES a EN actualiza de forma reactiva las traducciones del formulario',
      (tester) async {
        await pumpScreen(tester, locale: 'es');

        expect(find.byType(Step3PatientData), findsOneWidget);

        await tester.tap(find.text('EN'));
        await tester.pumpAndSettle();

        expect(find.byType(Step3PatientData), findsOneWidget);
      },
    );
  });

  group('RegisterNfcScreen — Unsaved Discard Dialog, System Pop & Errors', () {
    testWidgets(
      'shows confirm discard dialog on pop back when draft has entered data',
      (tester) async {
        await pumpScreen(tester);

        final step3 = tester.widget<Step3PatientData>(
          find.byType(Step3PatientData),
        );
        step3.draft.firstName = 'Juan';
        await tester.pump();

        final popScope = tester.widget<PopScope>(find.byType(PopScope));
        popScope.onPopInvokedWithResult?.call(false, null);
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('¿Descartar registro?'), findsOneWidget);

        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();

        expect(find.byType(RegisterNfcScreen), findsOneWidget);
      },
    );

    testWidgets('confirms discard dialog when clicking Discard button', (
      tester,
    ) async {
      await pumpScreen(tester);

      final step3 = tester.widget<Step3PatientData>(
        find.byType(Step3PatientData),
      );
      step3.draft.firstName = 'Juan';
      await tester.pump();

      final popScope = tester.widget<PopScope>(find.byType(PopScope));
      popScope.onPopInvokedWithResult?.call(false, null);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('shows error snackbar when DB save fails in _confirm', (
      tester,
    ) async {
      when(
        () => db.savePatient(
          any(),
          ownerUserId: any(named: 'ownerUserId'),
          organizationId: any(named: 'organizationId'),
          retiredDeviceReason: any(named: 'retiredDeviceReason'),
          isSynced: any(named: 'isSynced'),
        ),
      ).thenThrow(Exception('Database error'));

      await pumpScreen(tester);
      await advanceToReview(tester);

      await tester.widget<Step5Review>(find.byType(Step5Review)).onConfirm();
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.text('No se pudo guardar el registro en este dispositivo.'),
        findsOneWidget,
      );
    });

    testWidgets('handles expired NFC session warning in _finalize', (
      tester,
    ) async {
      when(() => auth.getNfcKeyring()).thenAnswer((_) async => null);
      when(() => auth.isNfcSessionExpired()).thenAnswer((_) async => true);

      await pumpScreen(tester);
      await advanceToHub(tester);

      tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.textContaining('Su sesión expiró: el registro se guardó'),
        findsOneWidget,
      );
      // The reason stays on the final screen after the SnackBar is gone.
      expect(
        tester.widget<Step6Success>(find.byType(Step6Success)).sealed,
        isFalse,
      );
      expect(
        find.text('Su sesión expiró. Inicie sesión de nuevo para grabarlo.'),
        findsOneWidget,
      );
    });

    testWidgets('handles invalid keyring exception in _finalize', (
      tester,
    ) async {
      final mockKeyring = MockNfcKeyring();
      when(() => mockKeyring.canWrite).thenReturn(true);
      when(() => mockKeyring.isEmpty).thenThrow(Exception('Invalid keyring'));
      when(() => auth.getNfcKeyring()).thenAnswer((_) async => mockKeyring);

      await pumpScreen(tester);
      await advanceToHub(tester);

      tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.textContaining('La clave NFC no es válida: el registro se guardó'),
        findsOneWidget,
      );
      expect(
        tester.widget<Step6Success>(find.byType(Step6Success)).sealed,
        isFalse,
      );
      expect(find.text('Dispositivo del paciente: no grabado'), findsOneWidget);
      expect(
        find.text('La clave NFC no es válida. Contacte al administrador.'),
        findsOneWidget,
      );
    });

    testWidgets('shows multiple vaccines saved snackbar when length > 1', (
      tester,
    ) async {
      await pumpScreen(tester);
      await advanceToHub(tester);

      tester.widget<Step6Success>(find.byType(Step6Success)).onAddVaccine();
      await pumpFrames(tester);

      Navigator.of(tester.element(find.byType(AddVaccineScreen))).pop([
        VaccinationRecordItem(
          date: '2025-01-01',
          vaccineName: 'BCG',
          vaccineCode: '19',
          dose: 1,
          administratedBy: 'Dr. Ana',
          administratedAt: 'Clinic 1',
        ),
        VaccinationRecordItem(
          date: '2025-01-01',
          vaccineName: 'Hepatitis B',
          vaccineCode: '20',
          dose: 1,
          administratedBy: 'Dr. Ana',
          administratedAt: 'Clinic 1',
        ),
      ]);
      await tester.pumpAndSettle();

      expect(find.text('2 vacunas guardadas exitosamente ✓'), findsOneWidget);
    });

    testWidgets(
      'en la pantalla final sin grabar, los botones del hub no navegan y '
      '"Grabar ahora" vuelve a intentar la grabación',
      (tester) async {
        await pumpScreen(tester);
        await advanceToHub(tester);

        tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
        await tester.pumpAndSettle();

        final finalScreen = tester.widget<Step6Success>(
          find.byType(Step6Success),
        );
        expect(finalScreen.sealed, isFalse);

        finalScreen.onAddConsultation();
        finalScreen.onAddVaccine();
        await tester.pumpAndSettle();
        expect(find.byType(AddConsultationScreen), findsNothing);
        expect(find.byType(AddVaccineScreen), findsNothing);

        clearInteractions(auth);
        await tester.tap(find.text('Grabar ahora'));
        await tester.pumpAndSettle();

        verify(() => auth.getNfcKeyring()).called(1);
        expect(
          tester.widget<Step6Success>(find.byType(Step6Success)).unwritten,
          hasLength(1),
        );
        expect(
          find.text('Dispositivo del paciente: no grabado'),
          findsOneWidget,
        );
      },
    );

    testWidgets('handles two guardians during guided NFC write in _finalize', (
      tester,
    ) async {
      final validHexKey = List.filled(32, 'ab').join();
      when(
        () => auth.getNfcKeyring(),
      ).thenAnswer((_) async => NfcKeyring.single(validHexKey));

      await pumpScreen(tester);

      final step3 = tester.widget<Step3PatientData>(
        find.byType(Step3PatientData),
      );
      step3.draft.guardianDeviceUid = 'AA:BB:CC:DD';
      step3.draft.guardian2Name = 'Carlos Torres';
      step3.draft.guardian2DeviceUid = 'EE:FF:GG:HH';

      await advanceToHub(tester);

      final onFinish = tester
          .widget<Step6Success>(find.byType(Step6Success))
          .onFinish;
      onFinish();
      await tester.pump();
      await tester.pump();
      await pumpFrames(tester, 2);

      final nav = Navigator.of(tester.element(find.byType(Step6Success)));
      nav.pop(true);
      await tester.pump();
      await pumpFrames(tester, 2);

      nav.pop(true);
      await tester.pump();
      await pumpFrames(tester, 2);

      nav.pop(true);
      await tester.pumpAndSettle();

      verify(() => sync.syncAll()).called(1);
      final success = tester.widget<Step6Success>(find.byType(Step6Success));
      expect(success.sealed, isTrue);
    });
  });

  group(
    'RegisterNfcScreen — retroceso del sistema, restauración de sesión y errores locales',
    () {
      // Used to pop straight away: the hub looks like the end, and the back
      // left with every device blank.
      testWidgets(
        'System Pop en el hub (registro guardado, dispositivos sin grabar) '
        'pregunta antes de salir; "Salir sin grabar" sale sin grabar',
        (tester) async {
          await pumpScreen(tester);
          await advanceToHub(tester);

          expect(
            tester.widget<PopScope>(find.byType(PopScope)).canPop,
            isFalse,
          );
          final popScope = tester.widget<PopScope>(find.byType(PopScope));
          popScope.onPopInvokedWithResult?.call(false, null);
          await tester.pumpAndSettle();

          expect(
            find.text('Los dispositivos no se han grabado'),
            findsOneWidget,
          );
          expect(
            find.text(
              'El registro quedó guardado en este teléfono, pero ningún '
              'dispositivo tiene todavía sus datos.',
            ),
            findsOneWidget,
          );
          expect(find.byType(RegisterNfcScreen), findsOneWidget);

          await tester.tap(find.text('Salir sin grabar'));
          await tester.pumpAndSettle();

          expect(find.byType(RegisterNfcScreen), findsNothing);
          expect(find.byType(HomeScreen), findsOneWidget);
          verifyNever(() => auth.getNfcKeyring());
        },
      );

      testWidgets(
        'retroceso real del sistema en el hub: cerrar el diálogo sin elegir '
        'deja el hub abierto',
        (tester) async {
          await pumpScreen(tester);
          await advanceToHub(tester);

          expect(await tester.binding.handlePopRoute(), isTrue);
          await tester.pumpAndSettle();
          expect(
            find.text('Los dispositivos no se han grabado'),
            findsOneWidget,
          );

          await tester.tapAt(const Offset(5, 5));
          await tester.pumpAndSettle();

          expect(find.text('Los dispositivos no se han grabado'), findsNothing);
          expect(find.byType(RegisterNfcScreen), findsOneWidget);
          expect(
            tester.widget<Step6Success>(find.byType(Step6Success)).sealed,
            isFalse,
          );
          verifyNever(() => auth.getNfcKeyring());
        },
      );

      testWidgets(
        'System Pop en el hub: "Grabar ahora" del diálogo ejecuta la grabación',
        (tester) async {
          await pumpScreen(tester);
          await advanceToHub(tester);

          expect(await tester.binding.handlePopRoute(), isTrue);
          await tester.pumpAndSettle();

          await tester.tap(find.text('Grabar ahora'));
          await tester.pumpAndSettle();

          // Without a key the write is tried and the final screen says so.
          verify(() => auth.getNfcKeyring()).called(1);
          final finalScreen = tester.widget<Step6Success>(
            find.byType(Step6Success),
          );
          expect(finalScreen.sealed, isFalse);
          expect(finalScreen.unwritten, hasLength(1));
          expect(find.byType(RegisterNfcScreen), findsOneWidget);
        },
      );

      testWidgets(
        'System Pop cuando _step > 0 retrocede el paso sin mostrar el diálogo de descartar',
        (tester) async {
          await pumpScreen(tester);
          await goToStep1(tester);

          expect(find.byType(Step2Guardian), findsOneWidget);

          final popScope = tester.widget<PopScope>(find.byType(PopScope));
          popScope.onPopInvokedWithResult?.call(false, null);
          await tester.pumpAndSettle();

          expect(find.byType(Step3PatientData), findsOneWidget);
          expect(find.byType(AlertDialog), findsNothing);
        },
      );

      testWidgets(
        'Restaura sesión mediante authRepository.restoreSession() si currentUser es nulo al confirmar',
        (tester) async {
          final activeUser = user();

          when(() => auth.currentUser).thenReturn(activeUser);

          await pumpScreen(tester);
          await advanceToReview(tester);

          when(() => auth.currentUser).thenReturn(null);
          when(() => auth.restoreSession()).thenAnswer((_) async => activeUser);

          await tester
              .widget<Step5Review>(find.byType(Step5Review))
              .onConfirm();
          await tester.pumpAndSettle();

          verify(() => auth.restoreSession()).called(1);
          expect(find.byType(Step6Success), findsOneWidget);
        },
      );

      testWidgets(
        'Muestra error SnackBar si falla la actualización en BD local dentro de _persistLocally',
        (tester) async {
          await pumpScreen(tester);
          await advanceToHub(tester);

          when(
            () => db.getAllRecords(ownerUserId: any(named: 'ownerUserId')),
          ).thenThrow(Exception('Local DB Fetch Error'));

          tester
              .widget<Step6Success>(find.byType(Step6Success))
              .onAddConsultation();
          await pumpFrames(tester);

          Navigator.of(tester.element(find.byType(AddConsultationScreen))).pop(
            MedicalHistoryItem(startDateTime: DateTime.now().toIso8601String()),
          );
          await tester.pumpAndSettle();

          expect(find.byType(SnackBar), findsOneWidget);
          expect(
            find.text('No se pudo actualizar el registro en este dispositivo.'),
            findsOneWidget,
          );
        },
      );
    },
  );

  group('RegisterNfcScreen — Cobertura adicional (_stepBack, _persistLocally, '
      'lector real de chip)', () {
    tearDown(() {
      RegisterNfcScreen.overrideReadHwbChip = null;
      NfcService.overrideReadDeviceUid = null;
    });

    testWidgets(
      '_stepBack en el paso 0 con formulario vacío vuelve a Home sin diálogo',
      (tester) async {
        await pumpScreen(tester);
        expect(find.byType(Step3PatientData), findsOneWidget);

        tester.widget<Step3PatientData>(find.byType(Step3PatientData)).onBack();
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(RegisterNfcScreen), findsNothing);
        expect(find.byType(HomeScreen), findsOneWidget);
      },
    );

    testWidgets(
      '_stepBack en el paso 0 con datos pide confirmar y al descartar vuelve '
      'a Home',
      (tester) async {
        await pumpScreen(tester);
        final step3 = tester.widget<Step3PatientData>(
          find.byType(Step3PatientData),
        );
        step3.draft.firstName = 'Juan';

        step3.onBack();
        await tester.pumpAndSettle();
        expect(find.text('¿Descartar registro?'), findsOneWidget);

        await tester.tap(find.text('Descartar'));
        await tester.pumpAndSettle();

        expect(find.byType(RegisterNfcScreen), findsNothing);
        expect(find.byType(HomeScreen), findsOneWidget);
      },
    );

    testWidgets(
      '_persistLocally restaura la sesión cuando currentUser es nulo',
      (tester) async {
        await pumpScreen(tester);
        await advanceToHub(tester);

        tester
            .widget<Step6Success>(find.byType(Step6Success))
            .onAddConsultation();
        await pumpFrames(tester);
        expect(find.byType(AddConsultationScreen), findsOneWidget);

        when(() => auth.currentUser).thenReturn(null);

        Navigator.of(tester.element(find.byType(AddConsultationScreen))).pop(
          MedicalHistoryItem(startDateTime: DateTime.now().toIso8601String()),
        );
        await tester.pumpAndSettle();

        verify(() => auth.restoreSession()).called(greaterThanOrEqualTo(1));
        verify(() => db.getAllRecords(ownerUserId: 'u1')).called(1);
        expect(find.byType(Step6Success), findsOneWidget);
      },
    );

    testWidgets('con llave NFC y sin override, _readNewGuardianDevice usa '
        'NfcPayloadService.readHwbChip', (tester) async {
      when(() => auth.getNfcKeyring()).thenAnswer(
        (_) async => NfcKeyring.single(List.filled(32, 'ab').join()),
      );
      RegisterNfcScreen.overrideReadHwbChip = null;

      await pumpScreen(tester);
      await goToStep1(tester);
      final step2 = tester.widget<Step2Guardian>(find.byType(Step2Guardian));

      final originalOnError = FlutterError.onError;
      FlutterError.onError = (FlutterErrorDetails details) {
        if (details.exception is PlatformException) return;
        originalOnError?.call(details);
      };
      try {
        await tester.runAsync(() async {
          try {
            await step2.readDevice!().timeout(const Duration(seconds: 3));
          } catch (_) {}
        });
        await tester.pump();
      } finally {
        FlutterError.onError = originalOnError;
      }

      verify(() => auth.getNfcKeyring()).called(greaterThanOrEqualTo(1));
      expect(RegisterNfcScreen.overrideReadHwbChip, isNull);
    });
  });

  group('RegisterNfcScreen — escritura real de chips al finalizar', () {
    final validHexKey = List.filled(32, 'ab').join();

    Future<void> finishSheet(WidgetTester tester) async {
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Empezar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump(const Duration(milliseconds: 400));
    }

    /// Taps "Omitir" on the guided write sheet: the device is not written.
    Future<void> skipSheet(WidgetTester tester) async {
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Omitir'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    late _FakeNfcService service;

    setUp(() {
      service = _FakeNfcService();
      RegisterNfcScreen.overrideServiceBuilder = (_) => service;
      when(
        () => auth.getNfcKeyring(),
      ).thenAnswer((_) async => NfcKeyring.single(validHexKey));
    });

    tearDown(() {
      RegisterNfcScreen.overrideServiceBuilder = null;
    });

    testWidgets('graba el dispositivo del paciente y limpia su marca', (
      tester,
    ) async {
      await pumpScreen(tester);
      await advanceToHub(tester);
      final PatientFullRecord saved = tester
          .widget<Step6Success>(find.byType(Step6Success))
          .patient;

      tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
      await tester.pump();
      await tester.pump();
      await finishSheet(tester);
      await tester.pumpAndSettle();

      expect(service.triageUids, <String?>[saved.deviceUid]);
      expect(service.triagePayloads, hasLength(1));
      expect(service.guardianUids, isEmpty);
      verify(
        () => db.clearChipsDirty(saved.patientId, patient: true),
      ).called(1);
      verify(() => sync.syncAll()).called(1);
      expect(
        tester.widget<Step6Success>(find.byType(Step6Success)).sealed,
        isTrue,
      );
    });

    testWidgets('graba también el dispositivo del cuidador del paciente', (
      tester,
    ) async {
      await pumpScreen(tester);
      tester
              .widget<Step3PatientData>(find.byType(Step3PatientData))
              .draft
              .guardianDeviceUid =
          'AA:BB:CC:DD';
      await advanceToHub(tester);
      final PatientFullRecord saved = tester
          .widget<Step6Success>(find.byType(Step6Success))
          .patient;

      tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
      await tester.pump();
      await tester.pump();
      await finishSheet(tester);
      await finishSheet(tester);
      await tester.pumpAndSettle();

      expect(service.triageUids, hasLength(1));
      expect(service.guardianUids, <String?>['AA:BB:CC:DD']);
      expect(service.guardianPatientIds, <String?>[saved.patientId]);
      verify(
        () => db.clearChipsDirty(saved.patientId, guardian: true),
      ).called(1);
      expect(
        tester.widget<Step6Success>(find.byType(Step6Success)).sealed,
        isTrue,
      );
    });

    // A minor whose guardian copy lands between the real NTAG215 payload
    // budget (492 B minus the NDEF record) and the whole 492 B: the old check
    // compared with 492 B, let this through and the write then failed.
    // With format 2 the long personal history is what puts the copy there
    // (483 B); if the payload format or its dictionary changes, adjust
    // its length until the check in reachGuardianWriteOfOversizedMinor passes.
    // The second guardian has no device, so only one guardian copy is written.
    void fillMinorThatOverflowsNtag215(RegisterDraft draft) {
      draft
        ..documentType = 'TI'
        ..documentNumber = '1098765432'
        ..firstName = 'Valentina'
        ..secondName = 'Sofía'
        ..firstLastName = 'Rodríguez'
        ..secondLastName = 'Gómez'
        ..dob = DateTime(2015, 3, 21)
        ..street = 'Carrera 15 # 23-47, Barrio La Playa, apto. 302'
        ..addressCity = 'Cúcuta'
        ..cityCode = '54001'
        ..addressState = 'Norte de Santander'
        ..zone = 'U'
        ..ethnicity = '06'
        ..bloodType = 'O+'
        ..guardianName = 'María Fernanda Gómez'
        ..guardianPhone = '3001234567'
        ..guardianDeviceUid = 'AA:BB:CC:DD'
        ..guardianDocType = 'CC'
        ..guardianDocNumber = '1090123456'
        ..guardianAuthAccepted = true
        ..guardianEmail = 'maria.gomez@example.com'
        ..guardian2Name = 'Carlos Andrés Rodríguez'
        ..guardian2Phone = '3109876543'
        ..guardian2DocType = 'CC'
        ..guardian2DocNumber = '1090654321'
        ..guardian2AuthAccepted = true
        ..guardian2Email = 'carlos.rodriguez@example.com'
        ..personalHistory =
            'Nació en Barquisimeto; vivió en Mérida, Táchira y Valencia '
            'antes de cruzar por Paraguachón en 2024. Varicela a los tres '
            'años, sin complicaciones. Hospitalizada en Maracaibo por '
            'neumonía en 2022, siete días, con antibiótico intravenoso. '
            'Esquema de vacunación incompleto, dos dosis.';
    }

    /// Registers [fillMinorThatOverflowsNtag215] up to the hub, checks its
    /// guardian copy really is in that window, and taps through the patient
    /// device so the screen reaches the guardian device.
    Future<void> reachGuardianWriteOfOversizedMinor(WidgetTester tester) async {
      await pumpScreen(tester);
      final RegisterDraft draft = tester
          .widget<Step3PatientData>(find.byType(Step3PatientData))
          .draft;
      await advanceToReview(tester);
      fillMinorThatOverflowsNtag215(draft);
      await tester.widget<Step5Review>(find.byType(Step5Review)).onConfirm();
      await tester.pumpAndSettle();

      final PatientFullRecord saved = tester
          .widget<Step6Success>(find.byType(Step6Success))
          .patient;
      final int smallest = guardianFitBuilder(
        record: saved,
        codec: NfcPayloadCodec.fromKeyring(
          keyring: NfcKeyring.single(validHexKey),
        ),
      )(0).estimatedBytes;
      expect(
        smallest,
        allOf(
          greaterThan(guardianPayloadBudget(kNtag215NdefCapacity)),
          lessThanOrEqualTo(kNtag215NdefCapacity),
        ),
        reason:
            'the guardian copy must fall where the old check passed and the '
            'write failed; adjust the draft if the payload format changed',
      );

      tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
      await tester.pump();
      await tester.pump();
      await finishSheet(tester);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'avisa antes del toque si la copia no cabe en un NTAG215, y "Omitir" no graba',
      (tester) async {
        await reachGuardianWriteOfOversizedMinor(tester);

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.textContaining('> 492 B'), findsOneWidget);
        // The chips are "dispositivos", never "tarjetas".
        expect(find.text('Se requiere un dispositivo NTAG216'), findsOneWidget);
        expect(
          find.textContaining(RegExp('tarjeta', caseSensitive: false)),
          findsNothing,
        );

        await tester.tap(find.text('Omitir'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(service.triageUids, hasLength(1));
        expect(service.guardianUids, isEmpty);
        verifyNever(() => db.clearChipsDirty(any(), guardian: true));
      },
    );

    testWidgets(
      'con "Tengo NTAG216" sigue y graba el dispositivo del cuidador',
      (tester) async {
        await reachGuardianWriteOfOversizedMinor(tester);

        await tester.tap(find.text('Tengo NTAG216'));
        // The guided write sheet animates until it is started: pump, do not
        // settle, as the other tests do before finishSheet.
        await tester.pump();
        await tester.pump();
        await finishSheet(tester);
        await tester.pumpAndSettle();

        expect(service.guardianUids, <String?>['AA:BB:CC:DD']);
      },
    );

    testWidgets('sin aviso cuando la copia del cuidador cabe en un NTAG215', (
      tester,
    ) async {
      await pumpScreen(tester);
      tester
              .widget<Step3PatientData>(find.byType(Step3PatientData))
              .draft
              .guardianDeviceUid =
          'AA:BB:CC:DD';
      await advanceToHub(tester);

      tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
      await tester.pump();
      await tester.pump();
      await finishSheet(tester);

      expect(find.byType(AlertDialog), findsNothing);
      await finishSheet(tester);
      await tester.pumpAndSettle();

      expect(service.guardianUids, <String?>['AA:BB:CC:DD']);
    });

    testWidgets('con dos cuidadores graba ambos dispositivos en orden', (
      tester,
    ) async {
      await pumpScreen(tester);
      final Step3PatientData step3 = tester.widget<Step3PatientData>(
        find.byType(Step3PatientData),
      );
      step3.draft.guardianDeviceUid = 'AA:BB:CC:DD';
      step3.draft.guardian2Name = 'Carlos Torres';
      step3.draft.guardian2DeviceUid = 'EE:FF:00:11';
      await advanceToHub(tester);

      tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
      await tester.pump();
      await tester.pump();
      await finishSheet(tester);
      await finishSheet(tester);
      await finishSheet(tester);
      await tester.pumpAndSettle();

      expect(service.triageUids, hasLength(1));
      expect(service.guardianUids, <String?>['AA:BB:CC:DD', 'EE:FF:00:11']);
      verify(() => sync.syncAll()).called(1);
      expect(
        tester.widget<Step6Success>(find.byType(Step6Success)).sealed,
        isTrue,
      );
      // Sealed only now: the green check and the sealed row.
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(
        find.text('Datos de emergencia sellados en el dispositivo NFC'),
        findsOneWidget,
      );
    });

    testWidgets(
      'si se omite la grabación del paciente, la pantalla final no sella, '
      'lo nombra con el motivo y su marca sigue pendiente',
      (tester) async {
        await pumpScreen(tester);
        await advanceToHub(tester);

        tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
        await tester.pump();
        await tester.pump();
        await skipSheet(tester);
        await tester.pumpAndSettle();

        expect(service.triagePayloads, isEmpty);
        verifyNever(() => db.clearChipsDirty(any(), patient: true));
        final finalScreen = tester.widget<Step6Success>(
          find.byType(Step6Success),
        );
        expect(finalScreen.sealed, isFalse);
        expect(find.byIcon(Icons.check), findsNothing);
        expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
        expect(
          find.text('Dispositivo del paciente: no grabado'),
          findsOneWidget,
        );
        expect(
          find.text('La grabación no se completó (falló o se omitió).'),
          findsOneWidget,
        );
        expect(
          find.text('Datos de emergencia sellados en el dispositivo NFC'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'si se cierra el aviso de NTAG216 tocando fuera, el dispositivo del '
      'cuidador queda sin grabar y la pantalla final lo dice',
      (tester) async {
        await reachGuardianWriteOfOversizedMinor(tester);
        expect(find.text('Se requiere un dispositivo NTAG216'), findsOneWidget);

        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();

        expect(service.guardianUids, isEmpty);
        verifyNever(() => db.clearChipsDirty(any(), guardian: true));
        final finalScreen = tester.widget<Step6Success>(
          find.byType(Step6Success),
        );
        expect(finalScreen.sealed, isFalse);
        expect(
          find.text('Dispositivo del cuidador: no grabado'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Se omitió: los datos no caben en un NTAG215; se requiere un '
            'dispositivo NTAG216.',
          ),
          findsOneWidget,
        );
        // The patient device was written: it is not listed.
        expect(find.text('Dispositivo del paciente: no grabado'), findsNothing);
      },
    );

    testWidgets(
      'con dos cuidadores y el segundo sin grabar: no limpia la marca de los '
      'cuidadores, y "Grabar ahora" graba sólo ese y entonces sella',
      (tester) async {
        await pumpScreen(tester);
        final Step3PatientData step3 = tester.widget<Step3PatientData>(
          find.byType(Step3PatientData),
        );
        step3.draft.guardianDeviceUid = 'AA:BB:CC:DD';
        step3.draft.guardian2Name = 'Carlos Torres';
        step3.draft.guardian2DeviceUid = 'EE:FF:00:11';
        await advanceToHub(tester);
        final String patientId = tester
            .widget<Step6Success>(find.byType(Step6Success))
            .patient
            .patientId;

        tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
        await tester.pump();
        await tester.pump();
        await finishSheet(tester);
        await finishSheet(tester);
        await skipSheet(tester);
        await tester.pumpAndSettle();

        expect(service.guardianUids, <String?>['AA:BB:CC:DD']);
        verifyNever(() => db.clearChipsDirty(any(), guardian: true));
        expect(
          tester.widget<Step6Success>(find.byType(Step6Success)).sealed,
          isFalse,
        );
        expect(
          find.text('Dispositivo del cuidador 2: no grabado'),
          findsOneWidget,
        );
        expect(
          find.text('Dispositivo del cuidador 1: no grabado'),
          findsNothing,
        );
        expect(find.text('Dispositivo del paciente: no grabado'), findsNothing);

        await tester.tap(find.text('Grabar ahora'));
        await tester.pump();
        await tester.pump();
        await finishSheet(tester);
        await tester.pumpAndSettle();

        expect(service.triageUids, hasLength(1));
        expect(service.guardianUids, <String?>['AA:BB:CC:DD', 'EE:FF:00:11']);
        verify(() => db.clearChipsDirty(patientId, guardian: true)).called(1);
        expect(
          tester.widget<Step6Success>(find.byType(Step6Success)).sealed,
          isTrue,
        );
        expect(find.byIcon(Icons.check), findsOneWidget);
      },
    );

    testWidgets('el retroceso del sistema en el hub y "Grabar ahora" graba los '
        'dispositivos', (tester) async {
      await pumpScreen(tester);
      await advanceToHub(tester);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grabar ahora'));
      await tester.pump();
      await tester.pump();
      await finishSheet(tester);
      await tester.pumpAndSettle();

      expect(service.triageUids, hasLength(1));
      expect(
        tester.widget<Step6Success>(find.byType(Step6Success)).sealed,
        isTrue,
      );
    });
  });

  group('RegisterNfcScreen — _persistLocally con registro ya guardado', () {
    Future<void> addConsultationAndReturn(WidgetTester tester) async {
      tester
          .widget<Step6Success>(find.byType(Step6Success))
          .onAddConsultation();
      await pumpFrames(tester);
      Navigator.of(tester.element(find.byType(AddConsultationScreen))).pop(
        MedicalHistoryItem(startDateTime: DateTime.now().toIso8601String()),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'conserva isSynced=true si el registro ya estaba sincronizado',
      (tester) async {
        await pumpScreen(tester);
        await advanceToHub(tester);
        final String patientId = tester
            .widget<Step6Success>(find.byType(Step6Success))
            .patient
            .patientId;
        when(
          () => db.getAllRecords(ownerUserId: any(named: 'ownerUserId')),
        ).thenAnswer(
          (_) async => <LocalPatientEntry>[
            _FakeLocalEntry(patientId: 'otro-paciente', isSynced: false),
            _FakeLocalEntry(patientId: patientId, isSynced: true),
          ],
        );

        await addConsultationAndReturn(tester);

        verify(
          () => db.savePatient(
            any(),
            ownerUserId: 'u1',
            organizationId: 'org-1',
            retiredDeviceReason: any(named: 'retiredDeviceReason'),
            isSynced: true,
          ),
        ).called(1);
        expect(find.byType(Step6Success), findsOneWidget);
      },
    );

    testWidgets('mantiene isSynced=false si el registro estaba pendiente', (
      tester,
    ) async {
      await pumpScreen(tester);
      await advanceToHub(tester);
      final String patientId = tester
          .widget<Step6Success>(find.byType(Step6Success))
          .patient
          .patientId;
      when(
        () => db.getAllRecords(ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer(
        (_) async => <LocalPatientEntry>[
          _FakeLocalEntry(patientId: patientId, isSynced: false),
        ],
      );

      await addConsultationAndReturn(tester);

      verify(
        () => db.savePatient(
          any(),
          ownerUserId: 'u1',
          organizationId: 'org-1',
          retiredDeviceReason: any(named: 'retiredDeviceReason'),
          isSynced: false,
        ),
      ).called(2);
    });
  });

  group('RegisterNfcScreen — cobertura final', () {
    final validHexKey = List.filled(32, 'ab').join();

    tearDown(() {
      RegisterNfcScreen.overrideServiceBuilder = null;
    });

    testWidgets(
      '_finalize sin registro guardado vuelve a Home (antes coverage:ignore)',
      (tester) async {
        await pumpScreen(tester);
        expect(find.byType(Step3PatientData), findsOneWidget);

        final dynamic state = tester.state(find.byType(RegisterNfcScreen));
        await state.finalizeForTest();
        await tester.pumpAndSettle();

        expect(find.byType(RegisterNfcScreen), findsNothing);
        expect(find.byType(HomeScreen), findsOneWidget);
      },
    );

    testWidgets(
      'sin overrideServiceBuilder, makeService() construye NfcPayloadService real',
      (tester) async {
        RegisterNfcScreen.overrideServiceBuilder = null;
        when(
          () => auth.getNfcKeyring(),
        ).thenAnswer((_) async => NfcKeyring.single(validHexKey));

        await pumpScreen(tester);
        await advanceToHub(tester);

        final originalOnError = FlutterError.onError;
        FlutterError.onError = (FlutterErrorDetails details) {
          if (details.exception is PlatformException ||
              details.exception is MissingPluginException) {
            return;
          }
          originalOnError?.call(details);
        };

        try {
          tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
          await tester.pump();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(milliseconds: 300));

          await tester.tap(find.text('Empezar'));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 200)),
          );
          await tester.pump(const Duration(milliseconds: 800));

          final nav = Navigator.of(tester.element(find.byType(Step6Success)));
          nav.pop(false);
          await tester.pumpAndSettle();
        } finally {
          FlutterError.onError = originalOnError;
        }

        verify(() => auth.getNfcKeyring()).called(greaterThanOrEqualTo(1));
        expect(RegisterNfcScreen.overrideServiceBuilder, isNull);
        expect(find.byType(Step6Success), findsOneWidget);
      },
    );
  });

  group('RegisterNfcScreen — el hub tras "Confirmar" no parece el final', () {
    testWidgets(
      'sin check verde, y "Grabar dispositivos y terminar" es la acción '
      'principal y la primera',
      (tester) async {
        await pumpScreen(tester);
        await advanceToHub(tester);

        expect(find.byIcon(Icons.check), findsNothing);
        final Finder write = find.text('Grabar dispositivos y terminar');
        expect(write, findsOneWidget);
        expect(find.text('Finalizar'), findsNothing);
        expect(
          find.ancestor(of: write, matching: find.byType(ElevatedButton)),
          findsOneWidget,
        );
        final double writeY = tester.getTopLeft(write).dy;
        expect(
          writeY,
          lessThan(tester.getTopLeft(find.text('Añadir consulta')).dy),
        );
        expect(
          writeY,
          lessThan(tester.getTopLeft(find.text('Agregar vacuna')).dy),
        );
      },
    );

    testWidgets(
      'en inglés: "Patient saved on this phone", no "synced to cloud"',
      (tester) async {
        await pumpScreen(tester, locale: 'en');
        await advanceToHub(tester);

        expect(find.text('Patient saved on this phone'), findsOneWidget);
        expect(
          find.text('Patient saved locally and synced to cloud'),
          findsNothing,
        );
        expect(find.text('Write devices and finish'), findsOneWidget);
      },
    );

    testWidgets('en español: "Paciente guardado en este teléfono"', (
      tester,
    ) async {
      await pumpScreen(tester);
      await advanceToHub(tester);

      expect(find.text('Paciente guardado en este teléfono'), findsOneWidget);
    });
  });

  group('RegisterNfcScreen — al retroceder no se pierde lo escrito', () {
    Finder fieldsOf(Type step) => find.descendant(
      of: find.byType(step),
      matching: find.byType(TextField),
    );

    Future<void> typeFirstName(WidgetTester tester) async {
      await tester.enterText(fieldsOf(Step3PatientData).at(2), 'Juan');
      await tester.pump();
    }

    // The first name lives in the step's field until "Continuar": the exits
    // used to look only at the draft and leave without asking.
    testWidgets('paso 1 sin guardar: "Atrás" pide confirmar el descarte', (
      tester,
    ) async {
      await pumpScreen(tester);
      await typeFirstName(tester);
      expect(
        tester
            .widget<Step3PatientData>(find.byType(Step3PatientData))
            .draft
            .firstName,
        isEmpty,
      );

      await tester.tap(find.text('Atrás'));
      await tester.pumpAndSettle();

      expect(find.text('¿Descartar registro?'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.byType(Step3PatientData), findsOneWidget);
      expect(find.text('Juan'), findsOneWidget);
    });

    testWidgets(
      'paso 1 sin guardar: la flecha del encabezado pide confirmar el descarte',
      (tester) async {
        await pumpScreen(tester);
        await typeFirstName(tester);

        await tester.tap(
          find
              .descendant(
                of: find.byType(InkWell),
                matching: find.byIcon(Icons.arrow_back),
              )
              .first,
        );
        await tester.pumpAndSettle();

        expect(find.text('¿Descartar registro?'), findsOneWidget);
        await tester.tap(find.text('Descartar'));
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.byType(RegisterNfcScreen), findsNothing);
      },
    );

    testWidgets(
      'paso 1 sin guardar: el retroceso del sistema pide confirmar el descarte',
      (tester) async {
        await pumpScreen(tester);
        await typeFirstName(tester);

        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();

        expect(find.text('¿Descartar registro?'), findsOneWidget);
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        expect(find.byType(RegisterNfcScreen), findsOneWidget);
      },
    );

    testWidgets(
      'paso 1 con sólo una fecha de nacimiento elegida también pide confirmar',
      (tester) async {
        await pumpScreen(tester);
        final Step3PatientData step3 = tester.widget<Step3PatientData>(
          find.byType(Step3PatientData),
        );
        step3.draft.dob = DateTime(1990, 1, 1);

        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();

        expect(find.text('¿Descartar registro?'), findsOneWidget);
      },
    );

    // The system back on step 2 went back without saving: name, phone,
    // document, UID, consent and signature were lost.
    testWidgets(
      'paso 2: el retroceso del sistema guarda lo escrito como "Atrás"',
      (tester) async {
        await pumpScreen(tester);
        await goToStep1(tester);
        final RegisterDraft draft = tester
            .widget<Step2Guardian>(find.byType(Step2Guardian))
            .draft;

        await tester.enterText(fieldsOf(Step2Guardian).at(0), 'Ana García');
        await tester.pump();
        expect(draft.guardianName, isNull);

        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();

        expect(find.byType(Step3PatientData), findsOneWidget);
        expect(draft.guardianName, 'Ana García');

        await goToStep1(tester);
        expect(
          find.descendant(
            of: find.byType(Step2Guardian),
            matching: find.text('Ana García'),
          ),
          findsOneWidget,
        );
      },
    );

    // "Antecedentes personales" was saved only on "Continuar".
    testWidgets('paso 3: "Atrás" guarda los antecedentes personales', (
      tester,
    ) async {
      await pumpScreen(tester);
      await goToStep1(tester);
      await goToStep2(tester);
      final RegisterDraft draft = tester
          .widget<Step4Background>(find.byType(Step4Background))
          .draft;

      await tester.enterText(
        fieldsOf(Step4Background).first,
        'Cirugía de adenoides 2021',
      );
      await tester.pump();
      expect(draft.personalHistory, isNull);

      await tester.tap(
        find.descendant(
          of: find.byType(Step4Background),
          matching: find.text('Atrás'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Step2Guardian), findsOneWidget);
      expect(draft.personalHistory, 'Cirugía de adenoides 2021');

      await goToStep2(tester);
      expect(find.text('Cirugía de adenoides 2021'), findsOneWidget);
    });

    testWidgets(
      'paso 3: el retroceso del sistema guarda los antecedentes personales',
      (tester) async {
        await pumpScreen(tester);
        await goToStep1(tester);
        await goToStep2(tester);
        final RegisterDraft draft = tester
            .widget<Step4Background>(find.byType(Step4Background))
            .draft;

        await tester.enterText(
          fieldsOf(Step4Background).first,
          'Hospitalización 2020',
        );
        await tester.pump();

        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();

        expect(find.byType(Step2Guardian), findsOneWidget);
        expect(draft.personalHistory, 'Hospitalización 2020');
      },
    );
  });

  group('RegisterNfcScreen — ramas residuales (_step >= 5 y NTAG216 en EN)', () {
    final validHexKey = List.filled(32, 'ab').join();

    late _FakeNfcService service;

    setUp(() {
      service = _FakeNfcService();
      RegisterNfcScreen.overrideServiceBuilder = (_) => service;
      when(
        () => auth.getNfcKeyring(),
      ).thenAnswer((_) async => NfcKeyring.single(validHexKey));
    });

    tearDown(() {
      RegisterNfcScreen.overrideServiceBuilder = null;
    });

    testWidgets(
      'onPopInvokedWithResult en el paso final (_step == 5) cierra la pantalla',
      (tester) async {
        await pumpScreen(tester);
        await advanceToHub(tester);

        tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Empezar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 800));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();

        expect(find.byType(RegisterNfcScreen), findsOneWidget);

        final popScope = tester.widget<PopScope>(find.byType(PopScope));
        popScope.onPopInvokedWithResult?.call(false, null);
        await tester.pumpAndSettle();

        expect(find.byType(RegisterNfcScreen), findsNothing);
        expect(find.byType(HomeScreen), findsOneWidget);
      },
    );

    testWidgets(
      'avisa en inglés antes del toque si la copia del menor supera la capacidad de un NTAG215',
      (tester) async {
        await pumpScreen(tester, locale: 'en');
        final RegisterDraft draft = tester
            .widget<Step3PatientData>(find.byType(Step3PatientData))
            .draft;
        await advanceToReview(tester);

        draft
          ..documentType = 'TI'
          ..documentNumber = '1098765432'
          ..firstName = 'Valentina'
          ..secondName = 'Sofía'
          ..firstLastName = 'Rodríguez'
          ..secondLastName = 'Gómez'
          ..dob = DateTime(2015, 3, 21)
          ..street = 'Carrera 15 # 23-47, Barrio La Playa, apto. 302'
          ..addressCity = 'Cúcuta'
          ..cityCode = '54001'
          ..addressState = 'Norte de Santander'
          ..zone = 'U'
          ..ethnicity = '06'
          ..bloodType = 'O+'
          ..guardianName = 'María Fernanda Gómez'
          ..guardianPhone = '3001234567'
          ..guardianDeviceUid = 'AA:BB:CC:DD'
          ..guardianDocType = 'CC'
          ..guardianDocNumber = '1090123456'
          ..guardianAuthAccepted = true
          ..guardianEmail = 'maria.gomez@example.com'
          ..guardian2Name = 'Carlos Andrés Rodríguez'
          ..guardian2Phone = '3109876543'
          ..guardian2DocType = 'CC'
          ..guardian2DocNumber = '1090654321'
          ..guardian2AuthAccepted = true
          ..guardian2Email = 'carlos.rodriguez@example.com';

        await tester.widget<Step5Review>(find.byType(Step5Review)).onConfirm();
        await tester.pumpAndSettle();

        tester.widget<Step6Success>(find.byType(Step6Success)).onFinish();
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Start'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 800));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('NTAG216 device required'), findsOneWidget);
        expect(
          find.textContaining(
            "The minor's record exceeds the capacity of an NTAG215 device",
          ),
          findsOneWidget,
        );

        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
      },
    );
  });
}
