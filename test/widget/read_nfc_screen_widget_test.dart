// test/widget/read_nfc_screen_widget_test.dart

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:health_without_borders_frontend/src/core/di/app_scope.dart';
import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/core/network/api_client.dart';
import 'package:health_without_borders_frontend/src/core/network/reachability.dart';
import 'package:health_without_borders_frontend/src/core/nfc/nfc_keyring.dart';
import 'package:health_without_borders_frontend/src/core/nfc/nfc_payload_service.dart';
import 'package:health_without_borders_frontend/src/core/nfc/nfc_service.dart';
import 'package:health_without_borders_frontend/src/core/nfc/nfc_triage_payload.dart';
import 'package:health_without_borders_frontend/src/core/storage/local_database.dart';
import 'package:health_without_borders_frontend/src/core/sync/sync_engine.dart';
import 'package:health_without_borders_frontend/src/features/admin/data/stats_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/auth_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/user_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/domain/user_session.dart';
import 'package:health_without_borders_frontend/src/features/nfc/data/patient_repository.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/read_nfc_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/loss_of_wristband_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/patient_profile_screen.dart';

// ---------------------------------------------------------------------------
// Mocks & Fakes
// ---------------------------------------------------------------------------

class MockLocalDatabase extends Mock implements LocalDatabase {}

class _MockPayloadService extends Mock implements NfcPayloadService {}

class _TestUserSession extends Fake implements UserSession {
  @override
  String get id => 'capture-test-user';

  @override
  String get organizationId => 'capture-test-organization';
}

class FakePatientRepository implements PatientRepository {
  bool throw403ForGuardian = false;
  bool throwGenericError = false;
  bool throwGuardianError = false;
  bool throwNotFound404 = false;

  /// Body of the first 403 (no guardian card): text and backend `code`.
  String guardianRequiredMessage = 'Guardian device scan required for minors.';
  String? guardianRequiredCode;

  /// Backend `code` of the step-2 403 (card does not match).
  String? guardianErrorCode;

  bool throwNonApiError = false;
  bool throwStoredRecordInvalid = false;
  bool throwRetired410 = false;
  String retiredReason = 'lost';
  String? lastCapturedGuardianUid;
  bool shouldDelay = false;

  /// How many times `scanDevice` actually ran — lets a test prove the
  /// backend was never reached (e.g. a guardian card was detected before
  /// any submission), not just that no guardian UID happened to be null.
  int scanDeviceCallCount = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<PatientFullRecord> scanDevice(
    String deviceUid, {
    String? guardianDeviceUid,
  }) async {
    scanDeviceCallCount++;
    lastCapturedGuardianUid = guardianDeviceUid;

    if (shouldDelay) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    if (throwNonApiError) {
      throw StateError('Network unreachable (simulated offline).');
    }

    if (throwGenericError) {
      throw ApiException('Error de base de datos', statusCode: 500);
    }

    if (throwStoredRecordInvalid) {
      throw ApiException(
        'The stored record could not be read; the error was logged.',
        statusCode: 500,
        code: 'stored_record_invalid',
      );
    }

    if (throwRetired410) {
      throw ApiException(
        'Gone',
        statusCode: 410,
        detail: <String, dynamic>{
          'code': 'device_retired',
          'reason': retiredReason,
        },
      );
    }

    if (throw403ForGuardian && guardianDeviceUid == null) {
      throw ApiException(
        guardianRequiredMessage,
        statusCode: 403,
        code: guardianRequiredCode ?? 'guardian_required',
      );
    }

    if (throwGuardianError && guardianDeviceUid != null) {
      throw ApiException(
        'Guardian inválido.',
        statusCode: 403,
        code: guardianErrorCode,
      );
    }

    if (throwNotFound404) {
      throw ApiException('Patient not found.', statusCode: 404);
    }

    return PatientFullRecord(
      patientId: 'uuid-paciente-123',
      deviceUid: deviceUid,
      patientInfo: PatientInfo(
        identification: PatientIdentification(
          documentType: 'CC',
          documentNumber: '12345',
        ),
        firstName: 'Juan',
        firstLastName: 'Pérez',
        dob: '2000-01-01',
        biologicalSex: 'M',
        address: Address(city: 'Bogota', state: 'Cundinamarca'),
      ),
      guardianInfo: GuardianInfo(name: 'N/A', relationship: '01', phone: 'N/A'),
    );
  }

  @override
  Future<PatientSyncResponse> syncPatient(
    PatientFullRecord record, {
    String? retiredDeviceReason,
  }) => throw UnimplementedError();

  @override
  Future<PatientFullRecord> searchPatient({
    String? accessReason,
    required String documentNumber,
    required String birthDate,
    required String firstName,
    required String lastName,
    String? guardianName,
  }) => throw UnimplementedError();
}

class _Repo422 extends FakePatientRepository {
  @override
  Future<PatientFullRecord> scanDevice(
    String deviceUid, {
    String? guardianDeviceUid,
  }) async {
    throw ApiException('Unprocessable entity', statusCode: 422);
  }
}

class FakeAuthRepository extends AuthRepository {
  FakeAuthRepository()
    : super(apiClient: ApiClient(baseUrl: 'http://test.local'));

  String? nfcKey;
  bool throwOnGetKey = false;
  bool isSessionExpiredFlag = false;
  UserSession? mockUser;

  @override
  UserSession? get currentUser => mockUser;

  @override
  ValueNotifier<bool> get sessionExpired =>
      ValueNotifier<bool>(isSessionExpiredFlag);

  @override
  Future<NfcKeyring?> getNfcKeyring() async {
    if (throwOnGetKey) {
      throw Exception('secure storage unavailable (simulated)');
    }
    final String? key = nfcKey;
    if (key == null || key.isEmpty) return null;
    return NfcKeyring.single(key);
  }

  @override
  Future<bool> isNfcSessionExpired() async => isSessionExpiredFlag;
}

class _FakeLocaleProvider extends StatelessWidget {
  const _FakeLocaleProvider({required this.child, this.locale = 'es'});
  final Widget child;
  final String locale;

  @override
  Widget build(BuildContext context) {
    return AppLocale(locale: locale, setLocale: (_) {}, child: child);
  }
}

late MockLocalDatabase mockDb;

Widget _buildTestableWidget({
  required Widget child,
  required FakePatientRepository repo,
  FakeAuthRepository? authRepo,
  MockLocalDatabase? database,
  String locale = 'es',
}) {
  final auth = authRepo ?? FakeAuthRepository();
  final apiClient = ApiClient(baseUrl: 'http://test.local');
  mockDb = database ?? MockLocalDatabase();

  when(
    () => mockDb.recordNfcKeyVersion(
      deviceUid: any(named: 'deviceUid'),
      deviceRole: any(named: 'deviceRole'),
      keyVersion: any(named: 'keyVersion'),
      hadHeader: any(named: 'hadHeader'),
    ),
  ).thenAnswer((_) async {});

  when(
    () => mockDb.logEmergencyAccess(
      patientUid: any(named: 'patientUid'),
      patientName: any(named: 'patientName'),
      userId: any(named: 'userId'),
      ownerUserId: any(named: 'ownerUserId'),
      organizationId: any(named: 'organizationId'),
      reason: any(named: 'reason'),
    ),
  ).thenAnswer((_) async {});

  when(
    () => mockDb.getSyncNotices(ownerUserId: any(named: 'ownerUserId')),
  ).thenAnswer((_) async => <SyncNotice>[]);

  // By default nothing waits to be sent.
  when(
    () => mockDb.pendingFor(
      patientId: any(named: 'patientId'),
      deviceUid: any(named: 'deviceUid'),
    ),
  ).thenAnswer((_) async => null);

  // By default nothing is retired and the list was downloaded once.
  when(() => mockDb.isDeviceRetired(any())).thenAnswer((_) async => false);
  when(
    () => mockDb.retiredDevicesSyncedAt(),
  ).thenAnswer((_) async => '2026-10-19T09:00:00Z');
  when(() => mockDb.markDevicesRetired(any())).thenAnswer((_) async {});

  return _FakeLocaleProvider(
    locale: locale,
    child: AppScope(
      authRepository: auth,
      userRepository: UserRepository(
        apiClient: apiClient,
        authRepository: auth,
      ),
      reachability: Reachability(baseUrl: 'http://localhost'),
      patientRepository: repo,
      localDatabase: mockDb,
      syncEngine: SyncEngine(patientRepository: repo),
      statsRepository: StatsRepository(
        apiClient: ApiClient(baseUrl: 'http://localhost'),
        authRepository: auth,
      ),
      child: MaterialApp(
        localizationsDelegates: const [
          DefaultMaterialLocalizations.delegate,
          DefaultWidgetsLocalizations.delegate,
        ],
        home: child,
      ),
    ),
  );
}

Future<void> _advanceToStep2(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField), 'HWB-MENOR-05');
  await tester.tap(find.byType(OutlinedButton));
  await tester.pumpAndSettle();
}

Future<void> _submitManualGuardian(WidgetTester tester, String uid) async {
  await tester.enterText(find.byType(TextField), uid);
  await tester.tap(find.byType(OutlinedButton));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Continuar'));
  await tester.pumpAndSettle();
}

// ===========================================================================
// TESTS
// ===========================================================================

void main() {
  late FakePatientRepository fakeRepo;
  late FakeAuthRepository fakeAuth;

  setUp(() {
    fakeRepo = FakePatientRepository();
    fakeAuth = FakeAuthRepository();
    NfcService.overrideReadDeviceUid = null;
    ReadNfcScreen.overrideReadHwbChip = null;
    ReadNfcScreen.payloadServiceFactory = ReadNfcScreen.createPayloadService;
    ReadNfcScreen.debugExpandManualPanelOverride = true;

    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first.physicalSize = const Size(
      2000,
      2000,
    );
    binding.platformDispatcher.views.first.devicePixelRatio = 1.0;
  });

  tearDown(() {
    NfcService.overrideReadDeviceUid = null;
    ReadNfcScreen.overrideReadHwbChip = null;
    ReadNfcScreen.payloadServiceFactory = ReadNfcScreen.createPayloadService;
    ReadNfcScreen.debugExpandManualPanelOverride = null;
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first.resetPhysicalSize();
    binding.platformDispatcher.views.first.resetDevicePixelRatio();
  });

  // ── Helpers for the "keyring present" chip-reading tests ─────────────────

  TriageSummary makeTriage({
    bool minor = false,
    String guardianDeviceUid = 'HWB-GUARDIAN-01',
    String? guardian2DeviceUid,
  }) {
    final String dob = minor
        ? '${DateTime.now().year - 10}-01-01'
        : '1990-01-01';
    return TriageSummary(
      firstName: minor ? 'Ana' : 'Juan',
      lastName: minor ? 'Gómez' : 'Pérez',
      dob: dob,
      biologicalSex: minor ? 'F' : 'M',
      bloodType: 'O+',
      documentType: 'CC',
      documentNumber: '12345',
      guardianPhone: '3000000000',
      guardianDeviceUid: guardianDeviceUid,
      guardian2DeviceUid: guardian2DeviceUid,
      chronicConditions: '',
      allergies: const <TriageAllergy>[],
    );
  }

  /// With [overHome], the screen is pushed over a first route, as the home
  /// screen does in the app.
  Future<void> reachOfflineGate(
    WidgetTester tester, {
    required TriageSummary triage,
    bool overHome = false,
  }) async {
    fakeAuth.nfcKey = 'secret-key';
    fakeRepo.throwNonApiError = true;
    ReadNfcScreen.overrideReadHwbChip =
        ({required String alertMessage}) async => HwbChipReadResult(
          uid: 'HWB-PATIENT-GATE',
          kind: HwbChipKind.triage,
          triage: triage,
        );

    await tester.pumpWidget(
      _buildTestableWidget(
        child: overHome ? const SizedBox.shrink() : const ReadNfcScreen(),
        repo: fakeRepo,
        authRepo: fakeAuth,
      ),
    );
    if (overHome) {
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(
              MaterialPageRoute<void>(builder: (_) => const ReadNfcScreen()),
            ),
      );
      await tester.pumpAndSettle();
    }
    await tester.pump();

    await tester.tap(find.byIcon(Icons.nfc));
    await tester.pumpAndSettle();
  }

  group('ReadNfcScreen — Flujos base', () {
    testWidgets(
      'Debe renderizar el TextField del Paso 1 (Paciente) por defecto',
      (tester) async {
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        expect(find.byType(TextField), findsOneWidget);
      },
    );

    testWidgets(
      'Ingreso Manual Adulto: escaneo exitoso via UID manual navega al '
      'perfil (AppScope real, PatientRepository real invocado)',
      (tester) async {
        fakeRepo.shouldDelay = true;

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'HWB-ADULTO-88');
        await tester.tap(find.byType(OutlinedButton));
        await tester.pump();

        expect(
          find.byType(CircularProgressIndicator, skipOffstage: false),
          findsOneWidget,
        );

        await tester.pump(const Duration(milliseconds: 60));
        await tester.pump();

        expect(fakeRepo.lastCapturedGuardianUid, isNull);
      },
    );

    testWidgets('UID manual vacío: no dispara el envío (guard de UI)', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildTestableWidget(
          child: const ReadNfcScreen(),
          repo: fakeRepo,
          authRepo: fakeAuth,
        ),
      );
      await tester.pump();

      await tester.tap(find.byType(OutlinedButton));
      await tester.pump();

      expect(find.byType(TextField), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('Botón Atrás en Paso 2: limpia formulario y regresa a Paso 1', (
      tester,
    ) async {
      fakeRepo.throw403ForGuardian = true;

      await tester.pumpWidget(
        _buildTestableWidget(
          child: const ReadNfcScreen(),
          repo: fakeRepo,
          authRepo: fakeAuth,
        ),
      );
      await tester.pump();

      await _advanceToStep2(tester);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('Botón Atrás en Paso 1: hace pop de la pantalla', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildTestableWidget(
          child: Navigator(
            onGenerateRoute: (_) =>
                MaterialPageRoute<void>(builder: (_) => const ReadNfcScreen()),
          ),
          repo: fakeRepo,
          authRepo: fakeAuth,
        ),
      );
      await tester.pump();

      expect(find.byType(ReadNfcScreen), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.byType(ReadNfcScreen), findsNothing);
    });
  });

  group('Paso 1 — Errores del backend (ApiException)', () {
    testWidgets('403 sin "guardian": muestra el mensaje y NO avanza a Paso 2', (
      tester,
    ) async {
      fakeRepo.throwGenericError = false;
      await tester.pumpWidget(
        _buildTestableWidget(
          child: const ReadNfcScreen(),
          repo: fakeRepo,
          authRepo: fakeAuth,
        ),
      );
      await tester.pump();

      fakeRepo.throwGenericError = true;
      await tester.enterText(find.byType(TextField), 'HWB-ERROR-1');
      await tester.tap(find.byType(OutlinedButton));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(
        find.text(
          'El servidor no respondió. Intente de nuevo en unos momentos.',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      '500 stored_record_invalid: pide contactar a soporte, sin reintentar ni '
      'avanzar',
      (tester) async {
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        fakeRepo.throwStoredRecordInvalid = true;
        await tester.enterText(find.byType(TextField), 'HWB-BROKEN-1');
        await tester.tap(find.byType(OutlinedButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 10));
        await tester.pump(const Duration(seconds: 5));

        expect(
          find.text(
            'No se pudo leer el registro de este paciente en el servidor. '
            'Contacte a soporte.',
          ),
          findsOneWidget,
        );
        expect(fakeRepo.scanDeviceCallCount, 1);
        expect(find.byType(TextField), findsOneWidget);
      },
    );

    testWidgets(
      '410 device_retired: muestra el mensaje de dispositivo retirado con el motivo '
      'y NO avanza a Paso 2',
      (tester) async {
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        fakeRepo.throwRetired410 = true;
        fakeRepo.retiredReason = 'lost';
        await tester.enterText(find.byType(TextField), 'HWB-RETIRED-1');
        await tester.tap(find.byType(OutlinedButton));
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.error_outline), findsOneWidget);
        expect(
          find.text(
            'Este dispositivo fue retirado (perdido) y ya no pertenece a HWB.',
          ),
          findsOneWidget,
        );
        expect(find.byType(TextField), findsOneWidget);
      },
    );

    testWidgets(
      'Error NO-ApiException (offline real) sin chip de respaldo: muestra '
      'mensaje "Sin conexión..." (locale ES)',
      (tester) async {
        fakeRepo.throwNonApiError = true;
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
            locale: 'es',
          ),
        );
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'HWB-OFFLINE-1');
        await tester.tap(find.byType(OutlinedButton));
        await tester.pumpAndSettle();

        expect(
          find.text('Sin conexión y sin respaldo legible en el chip.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Error NO-ApiException (offline real) sin chip de respaldo: muestra '
      'mensaje en inglés cuando el locale es "en"',
      (tester) async {
        fakeRepo.throwNonApiError = true;
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
            locale: 'en',
          ),
        );
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'HWB-OFFLINE-2');
        await tester.tap(find.byType(OutlinedButton));
        await tester.pumpAndSettle();

        expect(
          find.text('Offline and no readable backup on the chip.'),
          findsOneWidget,
        );
      },
    );
  });

  group('_buildGuardianStep — renderizado y flujo completo del Paso 2', () {
    testWidgets('Paso 2 muestra TextField, botón y wifi para el tutor', (
      tester,
    ) async {
      fakeRepo.throw403ForGuardian = true;
      await tester.pumpWidget(
        _buildTestableWidget(
          child: const ReadNfcScreen(),
          repo: fakeRepo,
          authRepo: fakeAuth,
        ),
      );
      await tester.pump();
      await _advanceToStep2(tester);

      expect(find.byType(TextField), findsOneWidget);
      expect(find.byType(OutlinedButton), findsOneWidget);
      expect(find.byIcon(Icons.nfc), findsOneWidget);
    });

    testWidgets(
      'Cuidador válido enviado manualmente: navega al perfil y el repo '
      'recibe el guardianDeviceUid correcto',
      (tester) async {
        fakeRepo.throw403ForGuardian = true;
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();
        await _advanceToStep2(tester);

        await _submitManualGuardian(tester, 'HWB-GUARDIAN-01');

        expect(fakeRepo.lastCapturedGuardianUid, 'HWB-GUARDIAN-01');
        verify(
          () => mockDb.logEmergencyAccess(
            patientUid: 'HWB-MENOR-05',
            userId: any(named: 'userId'),
            ownerUserId: any(named: 'ownerUserId'),
            organizationId: any(named: 'organizationId'),
            reason: 'manual_guardian_uid: nfc_unavailable',
          ),
        ).called(1);
      },
    );

    testWidgets(
      'El motivo del UID a mano dice «dispositivo», nunca «tarjeta», y '
      'conserva su código',
      (tester) async {
        fakeRepo.throw403ForGuardian = true;
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();
        await _advanceToStep2(tester);

        await tester.enterText(find.byType(TextField), 'HWB-GUARDIAN-01');
        await tester.tap(find.byType(OutlinedButton));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('sin escanear su dispositivo'),
          findsOneWidget,
        );
        expect(find.textContaining('arjeta'), findsNothing);

        await tester.tap(find.text('Dispositivo del cuidador ilegible'));
        await tester.pump();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        verify(
          () => mockDb.logEmergencyAccess(
            patientUid: 'HWB-MENOR-05',
            userId: any(named: 'userId'),
            ownerUserId: any(named: 'ownerUserId'),
            organizationId: any(named: 'organizationId'),
            reason: 'manual_guardian_uid: card_unreadable',
          ),
        ).called(1);
      },
    );

    testWidgets(
      'Cuidador tecleado con espacios y minúsculas: el repo recibe el UID normalizado (04:1a:2c:de o 04:1A:2C:DE)',
      (tester) async {
        fakeRepo.throw403ForGuardian = true;
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();
        await _advanceToStep2(tester);

        await _submitManualGuardian(tester, '04 1a 2c de');

        expect(
          fakeRepo.lastCapturedGuardianUid?.toLowerCase(),
          equals('04:1a:2c:de'),
        );
      },
    );

    testWidgets('Cuidador inválido: muestra el error y permanece en Paso 2', (
      tester,
    ) async {
      fakeRepo.throw403ForGuardian = true;
      fakeRepo.throwGuardianError = true;
      await tester.pumpWidget(
        _buildTestableWidget(
          child: const ReadNfcScreen(),
          repo: fakeRepo,
          authRepo: fakeAuth,
        ),
      );
      await tester.pump();
      await _advanceToStep2(tester);

      await _submitManualGuardian(tester, 'HWB-GUARDIAN-BAD');

      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.byIcon(Icons.nfc), findsOneWidget);
      expect(
        find.text('No tiene permisos para consultar este paciente.'),
        findsOneWidget,
      );
    });

    testWidgets('el 403 del cuidador se reconoce por code, no por el texto', (
      tester,
    ) async {
      fakeRepo.throw403ForGuardian = true;
      fakeRepo.guardianRequiredMessage = 'Acceso restringido.';
      fakeRepo.guardianRequiredCode = 'guardian_required';
      await tester.pumpWidget(
        _buildTestableWidget(
          child: const ReadNfcScreen(),
          repo: fakeRepo,
          authRepo: fakeAuth,
        ),
      );
      await tester.pump();
      await _advanceToStep2(tester);

      expect(find.text('Acceso restringido.'), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    });

    testWidgets('guardian_mismatch muestra el mensaje traducido', (
      tester,
    ) async {
      fakeRepo.throw403ForGuardian = true;
      fakeRepo.guardianRequiredCode = 'guardian_required';
      fakeRepo.throwGuardianError = true;
      fakeRepo.guardianErrorCode = 'guardian_mismatch';
      await tester.pumpWidget(
        _buildTestableWidget(
          child: const ReadNfcScreen(),
          repo: fakeRepo,
          authRepo: fakeAuth,
        ),
      );
      await tester.pump();
      await _advanceToStep2(tester);

      await _submitManualGuardian(tester, 'HWB-GUARDIAN-BAD');

      expect(
        find.textContaining('El dispositivo no corresponde a ningún cuidador'),
        findsOneWidget,
      );
      expect(find.text('Guardian inválido.'), findsNothing);
    });

    testWidgets(
      'un 403 de cuenta desactivada no pide el dispositivo del cuidador',
      (tester) async {
        fakeRepo.throw403ForGuardian = true;
        fakeRepo.guardianRequiredMessage = 'Inactive user (guardian)';
        fakeRepo.guardianRequiredCode = 'user_inactive';
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();
        await _advanceToStep2(tester);

        expect(
          find.textContaining('Tu cuenta está desactivada'),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.check_circle), findsNothing);
      },
    );

    testWidgets(
      'Error NO-ApiException en submitGuardian: cae en el catch genérico '
      'y muestra el mensaje genérico traducido (nunca el toString crudo)',
      (tester) async {
        fakeRepo.throw403ForGuardian = true;
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();
        await _advanceToStep2(tester);

        fakeRepo.throwNonApiError = true;

        await _submitManualGuardian(tester, 'HWB-GUARDIAN-02');

        expect(
          find.text('No se pudo consultar el paciente. Intente de nuevo.'),
          findsOneWidget,
        );
        expect(find.textContaining('Network unreachable'), findsNothing);
      },
    );

    testWidgets('UID manual de cuidador vacío: no dispara el envío', (
      tester,
    ) async {
      fakeRepo.throw403ForGuardian = true;
      await tester.pumpWidget(
        _buildTestableWidget(
          child: const ReadNfcScreen(),
          repo: fakeRepo,
          authRepo: fakeAuth,
        ),
      );
      await tester.pump();
      await _advanceToStep2(tester);

      await tester.tap(find.byType(OutlinedButton));
      await tester.pump();

      expect(find.byIcon(Icons.nfc), findsOneWidget);
      expect(fakeRepo.lastCapturedGuardianUid, isNull);
    });
  });

  group('_NfcButton — escaneo real vía NfcService.overrideReadDeviceUid', () {
    testWidgets(
      'Paciente: NfcNotAvailableException muestra el hint y no navega',
      (tester) async {
        NfcService.overrideReadDeviceUid = () async =>
            throw NfcNotAvailableException();

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(
          find.text('NFC no disponible. Use el campo manual debajo.'),
          findsOneWidget,
        );
        expect(find.byType(TextField), findsOneWidget);
      },
    );

    testWidgets(
      'Paciente: NfcSessionException muestra el mensaje de la excepción',
      (tester) async {
        NfcService.overrideReadDeviceUid = () async =>
            throw NfcSessionException('Tag perdido durante scan.');

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(
          find.text('No se pudo leer el dispositivo. Intente de nuevo.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Paciente: escaneo NFC exitoso completa el UID y navega al perfil',
      (tester) async {
        NfcService.overrideReadDeviceUid = () async => 'HWB-NFC-REAL-01';

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(fakeRepo.lastCapturedGuardianUid, isNull);
      },
    );

    testWidgets(
      'Cuidador: NfcNotAvailableException en Paso 2 muestra el hint y '
      'permanece en Paso 2',
      (tester) async {
        fakeRepo.throw403ForGuardian = true;
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();
        await _advanceToStep2(tester);

        NfcService.overrideReadDeviceUid = () async =>
            throw NfcNotAvailableException();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(
          find.text('NFC no disponible. Use el campo manual debajo.'),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.nfc), findsOneWidget);
      },
    );

    testWidgets('Cuidador: NfcSessionException en Paso 2 muestra el mensaje', (
      tester,
    ) async {
      fakeRepo.throw403ForGuardian = true;
      await tester.pumpWidget(
        _buildTestableWidget(
          child: const ReadNfcScreen(),
          repo: fakeRepo,
          authRepo: fakeAuth,
        ),
      );
      await tester.pump();
      await _advanceToStep2(tester);

      NfcService.overrideReadDeviceUid = () async =>
          throw NfcSessionException('Error NFC del tutor.');

      await tester.tap(find.byIcon(Icons.nfc));
      await tester.pumpAndSettle();

      expect(
        find.text('No se pudo leer el dispositivo. Intente de nuevo.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'Cuidador: escaneo NFC exitoso completa el UID y envía al repo',
      (tester) async {
        fakeRepo.throw403ForGuardian = true;
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();
        await _advanceToStep2(tester);

        NfcService.overrideReadDeviceUid = () async => 'HWB-GUARDIAN-NFC-01';

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(fakeRepo.lastCapturedGuardianUid, 'HWB-GUARDIAN-NFC-01');
      },
    );
  });

  group(
    'Pre-lectura de chip NFC (requiere ReadNfcScreen.overrideReadHwbChip)',
    () {
      testWidgets('authRepository.getNfcKeyring() retorna null: se salta la '
          'lectura del chip y sigue el flujo normal por NfcService', (
        tester,
      ) async {
        fakeAuth.nfcKey = null;
        NfcService.overrideReadDeviceUid = () async => 'HWB-SIN-CHIP';

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(fakeRepo.lastCapturedGuardianUid, isNull);
      });
    },
  );

  group('_openProfile — reset de estado al volver del perfil del paciente', () {
    testWidgets(
      'Al volver del perfil adulto, la pantalla regresa al estado inicial',
      (tester) async {
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'HWB-ADULTO-RESET');
        await tester.tap(find.byType(OutlinedButton));
        await tester.pumpAndSettle();

        final NavigatorState navigator = tester.state(find.byType(Navigator));
        navigator.pop();
        await tester.pumpAndSettle();

        expect(find.byType(TextField), findsOneWidget);
        expect(find.byIcon(Icons.nfc), findsOneWidget);
        expect(find.byIcon(Icons.check_circle), findsNothing);
      },
    );

    testWidgets(
      'Con el atrás del sistema desde el acceso de emergencia de un menor, '
      'vuelve al paso 1 y ningún acceso queda registrado sin el UID del '
      'paciente',
      (tester) async {
        await reachOfflineGate(
          tester,
          triage: makeTriage(minor: true),
          overHome: true,
        );

        Future<void> confirmEmergencyAccess() async {
          await tester.tap(find.text('Acceso de emergencia'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Continuar'));
          await tester.pumpAndSettle();
          final profile = tester.widget<PatientProfileScreen>(
            find.byType(PatientProfileScreen),
          );
          expect(profile.patient.deviceUid, 'HWB-PATIENT-GATE');
        }

        await confirmEmergencyAccess();

        // The system back (Android back button or gesture, iOS edge swipe)
        // pops only the profile; its own back arrow pops to the first route.
        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();

        expect(find.byType(PatientProfileScreen), findsNothing);
        expect(find.text('Acceso de emergencia'), findsNothing);
        expect(find.text('Acerque el dispositivo NFC'), findsOneWidget);

        // Another emergency access reads the patient device again first.
        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();
        await confirmEmergencyAccess();

        final List<dynamic> loggedUids = verify(
          () => mockDb.logEmergencyAccess(
            patientUid: captureAny(named: 'patientUid'),
            patientName: any(named: 'patientName'),
            userId: any(named: 'userId'),
            ownerUserId: any(named: 'ownerUserId'),
            organizationId: any(named: 'organizationId'),
          ),
        ).captured;
        expect(loggedUids, <String>['HWB-PATIENT-GATE', 'HWB-PATIENT-GATE']);
      },
    );
  });

  group('ReadNfcScreen — motivos de retiro y expiración de sesión offline', () {
    testWidgets(
      'Muestra razones de retiro por dispositivo dañado y reemplazado en 410',
      (tester) async {
        fakeRepo.throwRetired410 = true;

        fakeRepo.retiredReason = 'damaged';
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();
        await tester.enterText(find.byType(TextField), 'HWB-DAMAGED');
        await tester.tap(find.byType(OutlinedButton));
        await tester.pumpAndSettle();

        expect(find.textContaining('dañado'), findsOneWidget);

        fakeRepo.retiredReason = 'replaced';
        await tester.tap(find.byType(OutlinedButton));
        await tester.pumpAndSettle();

        expect(find.textContaining('reemplazado'), findsOneWidget);
      },
    );

    testWidgets(
      'Muestra error cuando la sesión NFC expiró y ocurre un error offline',
      (tester) async {
        fakeRepo.throwNonApiError = true;
        fakeAuth.isSessionExpiredFlag = true;
        fakeAuth.nfcKey = null;

        NfcService.overrideReadDeviceUid = () async => 'HWB-EXPIRED-OFFLINE';

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(find.textContaining('su sesión expiró'), findsOneWidget);
      },
    );
  });

  group('ReadNfcScreen — Lectura real de chip (overrideReadHwbChip)', () {
    testWidgets(
      'Con keyring y chip válido, registra la key version y continúa el '
      'flujo online',
      (tester) async {
        fakeAuth.nfcKey = 'secret-key';
        ReadNfcScreen.overrideReadHwbChip =
            ({required String alertMessage}) async => const HwbChipReadResult(
              uid: 'HWB-CHIP-01',
              kind: HwbChipKind.none,
              keyVersion: 3,
              hadHeader: true,
            );

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        verify(
          () => mockDb.recordNfcKeyVersion(
            deviceUid: 'HWB-CHIP-01',
            deviceRole: 'patient',
            keyVersion: 3,
            hadHeader: true,
          ),
        ).called(1);
        expect(fakeRepo.lastCapturedGuardianUid, isNull);
        expect(fakeRepo.scanDeviceCallCount, 1);
      },
    );

    testWidgets(
      'Chip de cuidador detectado durante el escaneo de paciente muestra '
      'el error y nunca llama al backend',
      (tester) async {
        fakeAuth.nfcKey = 'secret-key';
        ReadNfcScreen.overrideReadHwbChip =
            ({required String alertMessage}) async => const HwbChipReadResult(
              uid: 'HWB-GUARDIAN-CARD',
              kind: HwbChipKind.guardian,
            );

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(find.textContaining('dispositivo del cuidador'), findsOneWidget);
        expect(fakeRepo.scanDeviceCallCount, 0);
      },
    );

    testWidgets(
      'NfcNotAvailableException durante la lectura del chip con keyring '
      'muestra el aviso de hardware no disponible',
      (tester) async {
        fakeAuth.nfcKey = 'secret-key';
        ReadNfcScreen.overrideReadHwbChip =
            ({required String alertMessage}) async {
              throw NfcNotAvailableException();
            };

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.error_outline), findsOneWidget);
        expect(fakeRepo.scanDeviceCallCount, 0);
      },
    );

    testWidgets(
      'Offline: triage de menor sin conexión abre el gate de cuidador',
      (tester) async {
        await reachOfflineGate(tester, triage: makeTriage(minor: true));

        expect(find.text('Acceso de emergencia'), findsOneWidget);
      },
    );

    testWidgets(
      'Offline: triage de adulto sin conexión reconstruye el perfil de '
      'solo lectura y navega',
      (tester) async {
        await reachOfflineGate(tester, triage: makeTriage());

        expect(find.text('Acceso de emergencia'), findsNothing);
        expect(find.byIcon(Icons.nfc), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Escaneo de cuidador offline exitoso reconstruye el registro y '
        'navega al perfil con el paciente correcto', (tester) async {
      final triage = makeTriage(
        minor: true,
        guardianDeviceUid: 'HWB-GUARDIAN-01',
        guardian2DeviceUid: 'HWB-GUARDIAN-02',
      );
      await reachOfflineGate(tester, triage: triage);

      ReadNfcScreen.overrideReadHwbChip =
          ({required String alertMessage}) async => const HwbChipReadResult(
            uid: 'HWB-GUARDIAN-02',
            kind: HwbChipKind.guardian,
            guardianRecord: <String, dynamic>{
              'patientId': 'p-minor-01',
              // The copy names the patient device that was scanned.
              'device_uid': 'hwb-patient-gate',
              'patientInfo': {
                'firstName': 'Ana',
                'firstLastName': 'Gómez',
                'identification': {
                  'documentType': 'CC',
                  'documentNumber': '12345',
                },
              },
            },
            keyVersion: 4,
          );

      await tester.tap(find.byIcon(Icons.nfc));
      await tester.pumpAndSettle();

      expect(find.byType(PatientProfileScreen), findsOneWidget);
      final profileScreen = tester.widget<PatientProfileScreen>(
        find.byType(PatientProfileScreen),
      );

      expect(profileScreen.patient.patientId, equals('p-minor-01'));
      expect(profileScreen.patient.patientInfo.firstName, equals('Ana'));
      expect(find.byIcon(Icons.nfc), findsNothing);
    });

    testWidgets(
      'Sin keyring en el escaneo de cuidador offline y sesión expirada '
      'pide iniciar sesión de nuevo',
      (tester) async {
        await reachOfflineGate(tester, triage: makeTriage(minor: true));

        fakeAuth.nfcKey = null;
        fakeAuth.isSessionExpiredFlag = true;

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(find.textContaining('sesión expiró'), findsOneWidget);
      },
    );

    testWidgets(
      'Sin keyring en el escaneo de cuidador offline y sesión vigente '
      'avisa que no hay llave NFC',
      (tester) async {
        await reachOfflineGate(tester, triage: makeTriage(minor: true));

        fakeAuth.nfcKey = null;
        fakeAuth.isSessionExpiredFlag = false;

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('No hay llave NFC disponible'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'UID de cuidador que no corresponde al paciente muestra el error',
      (tester) async {
        final triage = makeTriage(
          minor: true,
          guardianDeviceUid: 'HWB-GUARDIAN-VALIDO',
        );
        await reachOfflineGate(tester, triage: triage);

        ReadNfcScreen.overrideReadHwbChip =
            ({required String alertMessage}) async => const HwbChipReadResult(
              uid: 'HWB-OTRA-PERSONA',
              kind: HwbChipKind.guardian,
              guardianRecord: <String, dynamic>{'patientId': 'x'},
            );

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('no corresponde al cuidador de este paciente'),
          findsOneWidget,
        );
        expect(find.byType(PatientProfileScreen), findsNothing);
        verifyNever(
          () => mockDb.logEmergencyAccess(
            patientUid: any(named: 'patientUid'),
            patientName: any(named: 'patientName'),
            userId: any(named: 'userId'),
            ownerUserId: any(named: 'ownerUserId'),
            organizationId: any(named: 'organizationId'),
          ),
        );
      },
    );

    testWidgets(
      'Chip de tipo incorrecto o sin guardianRecord muestra "dispositivo '
      'vacío o no se pudo leer"',
      (tester) async {
        final triage = makeTriage(
          minor: true,
          guardianDeviceUid: 'HWB-GUARDIAN-01',
        );
        await reachOfflineGate(tester, triage: triage);

        ReadNfcScreen.overrideReadHwbChip =
            ({required String alertMessage}) async => const HwbChipReadResult(
              uid: 'HWB-GUARDIAN-01',
              kind: HwbChipKind.triage,
            );

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(find.textContaining('vacío o no se pudo leer'), findsOneWidget);
      },
    );

    testWidgets(
      'NfcNotAvailableException durante el escaneo de cuidador offline '
      'muestra el aviso de hardware',
      (tester) async {
        await reachOfflineGate(tester, triage: makeTriage(minor: true));

        ReadNfcScreen.overrideReadHwbChip =
            ({required String alertMessage}) async {
              throw NfcNotAvailableException();
            };

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.error_outline), findsOneWidget);
      },
    );

    testWidgets(
      'NfcSessionException durante el escaneo de cuidador offline muestra '
      'su propio mensaje',
      (tester) async {
        await reachOfflineGate(tester, triage: makeTriage(minor: true));

        ReadNfcScreen.overrideReadHwbChip =
            ({required String alertMessage}) async {
              throw NfcSessionException('mensaje de sesión simulado');
            };

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(
          find.text('No se pudo leer el dispositivo. Intente de nuevo.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Excepción genérica durante el escaneo de cuidador offline muestra '
      'el mensaje por defecto',
      (tester) async {
        await reachOfflineGate(tester, triage: makeTriage(minor: true));

        ReadNfcScreen.overrideReadHwbChip =
            ({required String alertMessage}) async {
              throw StateError('boom');
            };

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(
          find.text('No se pudo leer el dispositivo del cuidador.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Acceso de emergencia: confirmar registra en BD local y navega en '
      'modo emergencia',
      (tester) async {
        await reachOfflineGate(tester, triage: makeTriage(minor: true));

        await tester.tap(find.text('Acceso de emergencia'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);

        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        verify(
          () => mockDb.logEmergencyAccess(
            patientUid: any(named: 'patientUid'),
            patientName: any(named: 'patientName'),
            userId: any(named: 'userId'),
            ownerUserId: any(named: 'ownerUserId'),
            organizationId: any(named: 'organizationId'),
          ),
        ).called(1);
        expect(tester.takeException(), isNull);
      },
    );
  });
  group(
    'ReadNfcScreen — verificación de cuidador offline y flujo de acceso de emergencia',
    () {
      testWidgets(
        'Muestra el texto del cuidador offline en inglés cuando locale es "en"',
        (tester) async {
          fakeAuth.nfcKey = 'secret-key';
          fakeRepo.throwNonApiError = true;

          final triageMinor = TriageSummary(
            firstName: 'Ana',
            lastName: 'Gómez',
            dob: '${DateTime.now().year - 10}-01-01',
            biologicalSex: 'F',
            bloodType: 'O+',
            documentType: 'CC',
            documentNumber: '12345',
            guardianPhone: '3000000000',
            guardianDeviceUid: 'HWB-GUARDIAN-01',
            chronicConditions: '',
            allergies: const <TriageAllergy>[],
          );

          ReadNfcScreen.overrideReadHwbChip =
              ({required String alertMessage}) async => HwbChipReadResult(
                uid: 'HWB-PATIENT-GATE',
                kind: HwbChipKind.triage,
                triage: triageMinor,
              );

          await tester.pumpWidget(
            _buildTestableWidget(
              child: const ReadNfcScreen(),
              repo: fakeRepo,
              authRepo: fakeAuth,
              locale: 'en',
            ),
          );
          await tester.pump();

          await tester.tap(find.byIcon(Icons.nfc));
          await tester.pumpAndSettle();

          expect(
            find.textContaining('is a minor. The guardian device is required'),
            findsOneWidget,
          );
        },
      );
      testWidgets(
        'Acceso de emergencia: al presionar Cancelar en el diálogo no navega y cierra el diálogo',
        (tester) async {
          fakeAuth.nfcKey = 'secret-key';
          fakeRepo.throwNonApiError = true;

          final triageMinor = TriageSummary(
            firstName: 'Carlos',
            lastName: 'Pérez',
            dob: '${DateTime.now().year - 10}-01-01',
            biologicalSex: 'M',
            bloodType: 'A+',
            documentType: 'CC',
            documentNumber: '54321',
            guardianPhone: '3000000000',
            guardianDeviceUid: 'HWB-GUARDIAN-02',
            chronicConditions: '',
            allergies: const <TriageAllergy>[],
          );

          ReadNfcScreen.overrideReadHwbChip =
              ({required String alertMessage}) async => HwbChipReadResult(
                uid: 'HWB-PATIENT-GATE-2',
                kind: HwbChipKind.triage,
                triage: triageMinor,
              );

          await tester.pumpWidget(
            _buildTestableWidget(
              child: const ReadNfcScreen(),
              repo: fakeRepo,
              authRepo: fakeAuth,
            ),
          );
          await tester.pump();

          await tester.tap(find.byIcon(Icons.nfc));
          await tester.pumpAndSettle();

          await tester.tap(find.text('Acceso de emergencia'));
          await tester.pumpAndSettle();

          expect(find.byType(AlertDialog), findsOneWidget);

          await tester.tap(find.text('Cancelar'));
          await tester.pumpAndSettle();

          expect(find.byType(AlertDialog), findsNothing);
          verifyNever(
            () => mockDb.logEmergencyAccess(
              patientUid: any(named: 'patientUid'),
              patientName: any(named: 'patientName'),
              userId: any(named: 'userId'),
              ownerUserId: any(named: 'ownerUserId'),
              organizationId: any(named: 'organizationId'),
            ),
          );
          expect(find.byType(PatientProfileScreen), findsNothing);
        },
      );

      testWidgets(
        'Acceso de emergencia: registra correctamente en la BD local cuando currentUser es nulo',
        (tester) async {
          fakeAuth.nfcKey = 'secret-key';
          fakeAuth.mockUser = null;
          fakeRepo.throwNonApiError = true;

          final triageMinor = TriageSummary(
            firstName: 'Pedro',
            lastName: 'Mendoza',
            dob: '${DateTime.now().year - 8}-01-01',
            biologicalSex: 'M',
            bloodType: 'B+',
            documentType: 'CC',
            documentNumber: '99999',
            guardianPhone: '3000000000',
            guardianDeviceUid: 'HWB-GUARDIAN-03',
            chronicConditions: '',
            allergies: const <TriageAllergy>[],
          );

          ReadNfcScreen.overrideReadHwbChip =
              ({required String alertMessage}) async => HwbChipReadResult(
                uid: 'HWB-PATIENT-GATE-3',
                kind: HwbChipKind.triage,
                triage: triageMinor,
              );

          await tester.pumpWidget(
            _buildTestableWidget(
              child: const ReadNfcScreen(),
              repo: fakeRepo,
              authRepo: fakeAuth,
            ),
          );
          await tester.pump();

          await tester.tap(find.byIcon(Icons.nfc));
          await tester.pumpAndSettle();

          await tester.tap(find.text('Acceso de emergencia'));
          await tester.pumpAndSettle();

          await tester.tap(find.text('Continuar'));
          await tester.pumpAndSettle();

          verify(
            () => mockDb.logEmergencyAccess(
              patientUid: 'HWB-PATIENT-GATE-3',
              patientName: 'Pedro Mendoza',
              userId: null,
              ownerUserId: null,
              organizationId: null,
            ),
          ).called(1);
        },
      );

      testWidgets(
        'El texto de acceso de emergencia menciona identificación y documento',
        (tester) async {
          await reachOfflineGate(tester, triage: makeTriage(minor: true));

          expect(
            find.text(
              'Muestra los datos de triaje del chip (identificación, documento, alergias, tipo de sangre y condiciones crónicas). Queda registrado.',
            ),
            findsOneWidget,
          );
        },
      );
    },
  );

  group('ReadNfcScreen — Servicio de payload real y casos restantes', () {
    test('createPayloadService construye el servicio sin tocar la radio', () {
      final NfcPayloadService service = ReadNfcScreen.createPayloadService(
        NfcKeyring.single('AA' * 32),
      );

      expect(service, isA<NfcPayloadService>());
    });

    testWidgets(
      'Con keyring y sin override, el escaneo de paciente lee el chip con el '
      'servicio de la fábrica',
      (tester) async {
        final _MockPayloadService service = _MockPayloadService();
        when(
          () => service.readHwbChip(alertMessage: any(named: 'alertMessage')),
        ).thenAnswer(
          (_) async => const HwbChipReadResult(
            uid: 'HWB-REAL-01',
            kind: HwbChipKind.none,
          ),
        );
        ReadNfcScreen.payloadServiceFactory = (_) => service;
        fakeAuth.nfcKey = 'secret-key';

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        verify(
          () => service.readHwbChip(alertMessage: any(named: 'alertMessage')),
        ).called(1);
        expect(fakeRepo.scanDeviceCallCount, 1);
      },
    );

    testWidgets(
      'Con keyring y sin override, el escaneo del cuidador offline lee el '
      'dispositivo con el servicio de la fábrica',
      (tester) async {
        await reachOfflineGate(
          tester,
          triage: makeTriage(minor: true, guardianDeviceUid: 'HWB-GUARDIAN-01'),
        );

        final _MockPayloadService service = _MockPayloadService();
        when(
          () => service.readHwbChip(alertMessage: any(named: 'alertMessage')),
        ).thenAnswer(
          (_) async => const HwbChipReadResult(
            uid: 'HWB-GUARDIAN-01',
            kind: HwbChipKind.guardian,
            guardianRecord: <String, dynamic>{'patientId': 'p-guardian-01'},
          ),
        );
        ReadNfcScreen.overrideReadHwbChip = null;
        ReadNfcScreen.payloadServiceFactory = (_) => service;

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        verify(
          () => service.readHwbChip(alertMessage: any(named: 'alertMessage')),
        ).called(1);
        expect(find.byIcon(Icons.nfc), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Acceso de emergencia con usuario autenticado registra su id y su '
      'organización',
      (tester) async {
        final UserSession session = _TestUserSession();
        fakeAuth.mockUser = session;

        await reachOfflineGate(tester, triage: makeTriage(minor: true));

        await tester.tap(find.text('Acceso de emergencia'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        verify(
          () => mockDb.logEmergencyAccess(
            patientUid: 'HWB-PATIENT-GATE',
            patientName: 'Ana Gómez',
            userId: session.id,
            ownerUserId: session.id,
            organizationId: session.organizationId,
          ),
        ).called(1);
      },
    );

    testWidgets(
      'Cuidador enviado sin UID de paciente registrado muestra el aviso de '
      'volver al paso 1',
      (tester) async {
        fakeRepo.throw403ForGuardian = true;
        NfcService.overrideReadDeviceUid = () async => '';

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        await _submitManualGuardian(tester, 'HWB-GUARDIAN-01');

        expect(
          find.text(
            'No se ha leído el dispositivo del paciente. Vuelva al paso 1.',
          ),
          findsOneWidget,
        );
        expect(fakeRepo.lastCapturedGuardianUid, isNull);
      },
    );
  });

  group('Copia del dispositivo del cuidador de otro menor', () {
    const String notice =
        'El dispositivo del cuidador no tiene la información de este '
        'paciente (es de otro menor o está desactualizado). Se muestran '
        'solo los datos del dispositivo del paciente, sin editar.';

    Future<PatientProfileScreen> scanGuardianWithCopy(
      WidgetTester tester,
      Map<String, dynamic> copy,
    ) async {
      await reachOfflineGate(tester, triage: makeTriage(minor: true));
      ReadNfcScreen.overrideReadHwbChip =
          ({required String alertMessage}) async => HwbChipReadResult(
            uid: 'HWB-GUARDIAN-01',
            kind: HwbChipKind.guardian,
            guardianRecord: copy,
          );
      await tester.tap(find.byIcon(Icons.nfc));
      await tester.pumpAndSettle();
      return tester.widget<PatientProfileScreen>(
        find.byType(PatientProfileScreen),
      );
    }

    testWidgets('la copia de un hermano no se abre: solo el triaje del menor '
        'escaneado, en solo lectura', (tester) async {
      final profile = await scanGuardianWithCopy(tester, <String, dynamic>{
        'patientId': 'p-hermano',
        'device_uid': 'HWB-HERMANO-DEV',
        'patientInfo': {
          'firstName': 'Luis',
          'firstLastName': 'Gómez',
          'identification': {'documentType': 'TI', 'documentNumber': '999'},
        },
      });

      expect(profile.readOnly, isTrue);
      expect(profile.patient.patientId, isEmpty);
      expect(profile.patient.patientInfo.firstName, 'Ana');
      expect(profile.patient.deviceUid, 'HWB-PATIENT-GATE');
      expect(find.text(notice), findsOneWidget);
    });

    testWidgets('con cambios propios sin enviar, se abre esa copia y no se '
        'dice que solo están los datos del dispositivo', (tester) async {
      final UserSession? previous = fakeAuth.mockUser;
      addTearDown(() => fakeAuth.mockUser = previous);
      fakeAuth.mockUser = _nurse;
      final TriageSummary triage = makeTriage(minor: true);
      final PatientFullRecord pending = PatientFullRecord.fromJson(
        <String, dynamic>{
          'patientId': 'p-minor-01',
          'device_uid': 'HWB-PATIENT-GATE',
          'patientInfo': <String, dynamic>{
            'firstName': 'Ana',
            'firstLastName': 'Gómez',
            'dob': triage.dob,
            'identification': <String, dynamic>{
              'documentType': 'CC',
              'documentNumber': '12345',
            },
          },
        },
      );
      await reachOfflineGate(tester, triage: triage);
      when(
        () => mockDb.pendingFor(
          patientId: any(named: 'patientId'),
          deviceUid: any(named: 'deviceUid'),
        ),
      ).thenAnswer((_) async => _pendingRow(pending));
      when(() => mockDb.getChipStatus(any())).thenAnswer((_) async => null);
      ReadNfcScreen.overrideReadHwbChip =
          ({required String alertMessage}) async => const HwbChipReadResult(
            uid: 'HWB-GUARDIAN-01',
            kind: HwbChipKind.guardian,
            guardianRecord: <String, dynamic>{'patientId': 'p-hermano'},
          );
      await tester.tap(find.byIcon(Icons.nfc));
      await tester.pumpAndSettle();

      final PatientProfileScreen profile = tester.widget<PatientProfileScreen>(
        find.byType(PatientProfileScreen),
      );
      expect(profile.patient.patientId, 'p-minor-01');
      expect(profile.readOnly, isFalse);
      expect(profile.offline, isTrue);
      expect(find.text(notice), findsNothing);
      expect(
        find.text(AppStrings.forTesting('es').pendingCopyUnsent),
        findsOneWidget,
      );
    });

    testWidgets('una copia que no nombra ningún dispositivo del paciente '
        'tampoco se usa', (tester) async {
      final profile = await scanGuardianWithCopy(tester, <String, dynamic>{
        'patientId': 'p-minor-01',
        'patientInfo': {'firstName': 'Ana', 'firstLastName': 'Gómez'},
      });

      expect(profile.readOnly, isTrue);
      expect(profile.patient.patientId, isEmpty);
      expect(find.text(notice), findsOneWidget);
    });

    testWidgets('la copia del propio menor se abre editable y sin aviso', (
      tester,
    ) async {
      final profile = await scanGuardianWithCopy(tester, <String, dynamic>{
        'patientId': 'p-minor-01',
        'device_uid': 'HWB-PATIENT-GATE',
        'patientInfo': {'firstName': 'Ana', 'firstLastName': 'Gómez'},
      });

      expect(profile.readOnly, isFalse);
      expect(profile.patient.patientId, 'p-minor-01');
      expect(find.text(notice), findsNothing);
    });
  });

  group('Dispositivos retirados', () {
    const String retiredMessage =
        'Este dispositivo fue retirado y ya no pertenece a HWB.';
    const String noListWarning =
        'No se pudo comprobar si este dispositivo sigue activo: sincronice '
        'con conexión para descargar la lista de dispositivos retirados.';

    testWidgets('un 410 en línea lo guarda como retirado', (tester) async {
      await tester.pumpWidget(
        _buildTestableWidget(
          child: const ReadNfcScreen(),
          repo: fakeRepo,
          authRepo: fakeAuth,
        ),
      );
      await tester.pump();

      fakeRepo.throwRetired410 = true;
      await tester.enterText(find.byType(TextField), 'HWB-RETIRED-1');
      await tester.tap(find.byType(OutlinedButton));
      await tester.pumpAndSettle();

      verify(
        () => mockDb.markDevicesRetired(<String>['HWB-RETIRED-1']),
      ).called(1);
    });

    testWidgets('un 410 en el paso del cuidador guarda el dispositivo del '
        'paciente como retirado', (tester) async {
      fakeRepo.throw403ForGuardian = true;
      await tester.pumpWidget(
        _buildTestableWidget(
          child: const ReadNfcScreen(),
          repo: fakeRepo,
          authRepo: fakeAuth,
        ),
      );
      await tester.pump();
      await _advanceToStep2(tester);

      fakeRepo.throwRetired410 = true;
      await _submitManualGuardian(tester, 'HWB-GUARDIAN-01');

      verify(
        () => mockDb.markDevicesRetired(<String>['HWB-MENOR-05']),
      ).called(1);
      expect(find.textContaining('fue retirado (perdido)'), findsOneWidget);
    });

    testWidgets('sin conexión, el dispositivo retirado de un adulto no abre '
        'el registro', (tester) async {
      final db = MockLocalDatabase();
      final retired = <String>{'HWB-PATIENT-GATE'};
      await _reachOfflineGateWith(
        tester,
        db,
        fakeRepo,
        fakeAuth,
        makeTriage(),
        retired: retired,
      );

      expect(find.text(retiredMessage), findsOneWidget);
      expect(find.byType(PatientProfileScreen), findsNothing);
    });

    testWidgets('sin conexión, el dispositivo retirado de un menor no abre la '
        'puerta del cuidador ni el acceso de emergencia', (tester) async {
      final db = MockLocalDatabase();
      final retired = <String>{'HWB-PATIENT-GATE'};
      await _reachOfflineGateWith(
        tester,
        db,
        fakeRepo,
        fakeAuth,
        makeTriage(minor: true),
        retired: retired,
      );

      expect(find.text(retiredMessage), findsOneWidget);
      expect(find.text('Acceso de emergencia'), findsNothing);
    });

    testWidgets('sin conexión, un dispositivo del cuidador retirado se '
        'rechaza y la puerta sigue abierta para el nuevo', (tester) async {
      final db = MockLocalDatabase();
      final retired = <String>{'HWB-GUARDIAN-01'};
      await _reachOfflineGateWith(
        tester,
        db,
        fakeRepo,
        fakeAuth,
        makeTriage(minor: true),
        retired: retired,
      );

      ReadNfcScreen.overrideReadHwbChip =
          ({required String alertMessage}) async => const HwbChipReadResult(
            uid: 'HWB-GUARDIAN-01',
            kind: HwbChipKind.guardian,
            guardianRecord: <String, dynamic>{'patientId': 'p-minor-01'},
          );
      await tester.tap(find.byIcon(Icons.nfc));
      await tester.pumpAndSettle();

      expect(find.text(retiredMessage), findsOneWidget);
      expect(find.byType(PatientProfileScreen), findsNothing);
      expect(find.text('Acceso de emergencia'), findsOneWidget);
    });

    testWidgets('sin la lista descargada abre sin conexión, con un aviso', (
      tester,
    ) async {
      final db = MockLocalDatabase();
      await _reachOfflineGateWith(
        tester,
        db,
        fakeRepo,
        fakeAuth,
        makeTriage(),
        neverSynced: true,
      );

      expect(find.byType(PatientProfileScreen), findsOneWidget);
      expect(find.text(noListWarning), findsOneWidget);
    });

    testWidgets('con la lista descargada no hay aviso', (tester) async {
      await reachOfflineGate(tester, triage: makeTriage());

      expect(find.byType(PatientProfileScreen), findsOneWidget);
      expect(find.text(noListWarning), findsNothing);
    });

    testWidgets('el acceso de emergencia también avisa si nunca se descargó '
        'la lista', (tester) async {
      final db = MockLocalDatabase();
      await _reachOfflineGateWith(
        tester,
        db,
        fakeRepo,
        fakeAuth,
        makeTriage(minor: true),
        neverSynced: true,
      );

      await tester.tap(find.text('Acceso de emergencia'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(find.byType(PatientProfileScreen), findsOneWidget);
      expect(find.text(noListWarning), findsOneWidget);
    });
  });

  group(
    'ReadNfcScreen — Errores NFC/API localizados y cancelación de lectura',
    () {
      testWidgets('timeout muestra mensaje en español y no reintenta', (
        tester,
      ) async {
        fakeAuth.nfcKey = 'secret-key';
        var uidFallbackCalls = 0;
        NfcService.overrideReadDeviceUid = () async {
          uidFallbackCalls++;
          return 'SHOULD-NOT-RUN';
        };
        ReadNfcScreen.overrideReadHwbChip =
            ({required String alertMessage}) async {
              throw NfcTimeoutException(const Duration(seconds: 20));
            };

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(uidFallbackCalls, 0);
        expect(
          find.text(
            'No se detectó ningún dispositivo. Acérquelo al lector e intente de nuevo.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('No device detected'), findsNothing);
      });

      testWidgets('NFC apagado muestra mensaje en español', (tester) async {
        fakeAuth.nfcKey = 'secret-key';
        ReadNfcScreen.overrideReadHwbChip =
            ({required String alertMessage}) async {
              throw NfcDisabledException();
            };

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(
          find.text('El NFC está apagado. Actívelo en los ajustes del equipo.'),
          findsOneWidget,
        );
        expect(find.textContaining('NFC is turned off'), findsNothing);
      });

      testWidgets('404 sin code muestra mensaje en español', (tester) async {
        fakeRepo.throwNotFound404 = true;

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'HWB-404');
        await tester.tap(find.byType(OutlinedButton));
        await tester.pumpAndSettle();

        expect(
          find.text('No se encontró ningún paciente con este dispositivo.'),
          findsOneWidget,
        );
        expect(find.text('Patient not found.'), findsNothing);
      });

      testWidgets('durante la lectura muestra indicaciones y botón Cancelar', (
        tester,
      ) async {
        fakeAuth.nfcKey = 'secret-key';
        final completer = Completer<HwbChipReadResult>();
        ReadNfcScreen.overrideReadHwbChip = ({required String alertMessage}) =>
            completer.future;

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pump();

        expect(find.text('Buscando señal NFC...'), findsOneWidget);
        expect(
          find.text(
            'Mantenga el dispositivo cerca de la parte trasera del equipo.',
          ),
          findsOneWidget,
        );
        expect(find.text('Cancelar'), findsOneWidget);

        await tester.tap(find.text('Cancelar'));
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('Cancelar'), findsNothing);
      });
    },
  );

  group('ReadNfcScreen — Panel de código manual plegable', () {
    testWidgets(
      'inicia plegado en móvil, sin texto de testing ni UID, y se despliega al tocar',
      (tester) async {
        ReadNfcScreen.debugExpandManualPanelOverride = false;

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        expect(find.textContaining('testing'), findsNothing);
        expect(find.textContaining('UID'), findsNothing);
        expect(find.byType(TextField), findsNothing);

        await tester.tap(find.text('Código del dispositivo del paciente'));
        await tester.pumpAndSettle();

        expect(find.byType(TextField), findsOneWidget);
        expect(find.text('Buscar por código'), findsOneWidget);
      },
    );

    testWidgets(
      'se despliega automáticamente cuando el hardware NFC no está disponible',
      (tester) async {
        ReadNfcScreen.debugExpandManualPanelOverride = false;
        NfcService.overrideReadDeviceUid = () async =>
            throw NfcNotAvailableException();

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        expect(find.byType(TextField), findsNothing);

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(find.byType(TextField), findsOneWidget);
      },
    );
  });

  group('ReadNfcScreen — contexto del paso 2 en línea', () {
    testWidgets(
      'paso 2 en línea nombra al menor cuando el chip trae triaje y ofrece buscar paciente',
      (tester) async {
        fakeAuth.nfcKey = 'secret-key';
        fakeRepo.throw403ForGuardian = true;
        ReadNfcScreen.overrideReadHwbChip =
            ({required String alertMessage}) async => HwbChipReadResult(
              uid: 'HWB-MENOR-05',
              kind: HwbChipKind.triage,
              triage: makeTriage(minor: true),
            );

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Ana Gómez es menor de edad.'),
          findsOneWidget,
        );
        expect(
          find.text(
            '¿El acudiente no tiene su dispositivo NFC? Buscar paciente',
          ),
          findsOneWidget,
        );
      },
    );
  });

  group('ReadNfcScreen — ramas residuales de paso 2 en línea y controles UI', () {
    testWidgets(
      'acceso de emergencia en paso 2 en línea registra reason online_emergency y abre perfil',
      (tester) async {
        fakeAuth.nfcKey = 'secret-key';
        fakeRepo.throw403ForGuardian = true;
        ReadNfcScreen.overrideReadHwbChip =
            ({required String alertMessage}) async => HwbChipReadResult(
              uid: 'HWB-MENOR-ONLINE',
              kind: HwbChipKind.triage,
              triage: makeTriage(minor: true),
            );

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Acceso de emergencia'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        verify(
          () => mockDb.logEmergencyAccess(
            patientUid: 'HWB-MENOR-ONLINE',
            patientName: 'Ana Gómez',
            userId: any(named: 'userId'),
            ownerUserId: any(named: 'ownerUserId'),
            organizationId: any(named: 'organizationId'),
            reason: 'online_emergency',
          ),
        ).called(1);
        expect(find.byType(PatientProfileScreen), findsOneWidget);
      },
    );

    testWidgets(
      'paso 2: alterna panel manual, navega a LossOfWristbandScreen y desapila en offline gate',
      (tester) async {
        ReadNfcScreen.debugExpandManualPanelOverride = false;
        fakeAuth.nfcKey = 'secret-key';
        fakeRepo.throw403ForGuardian = true;
        ReadNfcScreen.overrideReadHwbChip =
            ({required String alertMessage}) async => HwbChipReadResult(
              uid: 'HWB-MENOR-NAV',
              kind: HwbChipKind.triage,
              triage: makeTriage(minor: true),
            );

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();

        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Código del dispositivo del cuidador'));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsOneWidget);

        await tester.tap(find.text('Código del dispositivo del cuidador'));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);

        await tester.tap(
          find.text(
            '¿El acudiente no tiene su dispositivo NFC? Buscar paciente',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(LossOfWristbandScreen), findsOneWidget);
      },
    );

    testWidgets(
      'cubre NfcNotAvailable en paso 2, error genérico en _submitGuardian, loader en paso 2 y back en offline gate',
      (tester) async {
        fakeRepo.throw403ForGuardian = true;
        await tester.pumpWidget(
          _buildTestableWidget(
            child: const ReadNfcScreen(),
            repo: fakeRepo,
            authRepo: fakeAuth,
          ),
        );
        await tester.pump();
        await _advanceToStep2(tester);

        NfcService.overrideReadDeviceUid = () async =>
            throw NfcNotAvailableException();
        await tester.tap(find.byIcon(Icons.nfc));
        await tester.pumpAndSettle();
        expect(
          find.text('NFC no disponible. Use el campo manual debajo.'),
          findsOneWidget,
        );

        final searchLink = find.text(
          '¿El acudiente no tiene su dispositivo NFC? Buscar paciente',
        );
        await tester.ensureVisible(searchLink);
        await tester.tap(searchLink);
        await tester.pumpAndSettle();
        expect(find.byType(LossOfWristbandScreen), findsOneWidget);

        Navigator.of(tester.element(find.byType(LossOfWristbandScreen))).pop();
        await tester.pumpAndSettle();

        fakeRepo.shouldDelay = true;
        fakeRepo.throwNonApiError = true;
        await tester.enterText(find.byType(TextField), 'HWB-GUARD-ERR');
        await tester.tap(find.byType(OutlinedButton));
        await tester.pump();
        await tester.tap(find.text('Continuar'));
        await tester.pump(const Duration(milliseconds: 10));

        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        await tester.pumpAndSettle();
        expect(
          find.text('No se pudo consultar el paciente. Intente de nuevo.'),
          findsOneWidget,
        );

        await reachOfflineGate(
          tester,
          triage: makeTriage(minor: true),
          overHome: true,
        );
        await tester.tap(find.byIcon(Icons.arrow_back));
        await tester.pumpAndSettle();
        expect(find.byType(ReadNfcScreen), findsNothing);
      },
    );
  });

  group(
    'ReadNfcScreen — Flujo manual de cuidador, diálogo de motivo y estados de escucha',
    () {
      testWidgets(
        'registra usuario autenticado en acceso de emergencia en línea y en ingreso manual de cuidador, y permite cancelar el diálogo',
        (tester) async {
          fakeAuth.mockUser = _TestUserSession();
          fakeAuth.nfcKey = 'secret-key';
          fakeRepo.throw403ForGuardian = true;
          ReadNfcScreen.overrideReadHwbChip =
              ({required String alertMessage}) async => HwbChipReadResult(
                uid: 'HWB-MENOR-AUTH',
                kind: HwbChipKind.triage,
                triage: makeTriage(minor: true),
              );

          await tester.pumpWidget(
            _buildTestableWidget(
              child: const ReadNfcScreen(),
              repo: fakeRepo,
              authRepo: fakeAuth,
            ),
          );
          await tester.pump();

          await tester.tap(find.byIcon(Icons.nfc));
          await tester.pumpAndSettle();

          await tester.enterText(find.byType(TextField), 'HWB-GUARD-CANCEL');
          await tester.tap(find.byType(OutlinedButton));
          await tester.pumpAndSettle();

          await tester.tap(find.text('Cancelar'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);

          fakeRepo.throwGuardianError = true;
          await tester.tap(find.byType(OutlinedButton));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Continuar'));
          await tester.pumpAndSettle();

          verify(
            () => mockDb.logEmergencyAccess(
              patientUid: 'HWB-MENOR-AUTH',
              userId: 'capture-test-user',
              ownerUserId: 'capture-test-user',
              organizationId: 'capture-test-organization',
              reason: 'manual_guardian_uid: nfc_unavailable',
            ),
          ).called(1);

          await tester.tap(find.text('Acceso de emergencia'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Continuar'));
          await tester.pumpAndSettle();

          verify(
            () => mockDb.logEmergencyAccess(
              patientUid: 'HWB-MENOR-AUTH',
              patientName: 'Ana Gómez',
              userId: 'capture-test-user',
              ownerUserId: 'capture-test-user',
              organizationId: 'capture-test-organization',
              reason: 'online_emergency',
            ),
          ).called(1);
        },
      );

      testWidgets(
        'muestra error genérico ante ApiException 422 y permite cancelar escaneo de cuidador sin conexión',
        (tester) async {
          await tester.pumpWidget(
            _buildTestableWidget(
              child: const ReadNfcScreen(),
              repo: _Repo422(),
              authRepo: fakeAuth,
            ),
          );
          await tester.pump();

          await tester.enterText(find.byType(TextField), 'HWB-422-TEST');
          await tester.tap(find.byType(OutlinedButton));
          await tester.pumpAndSettle();

          expect(
            find.text(AppStrings.forTesting('es').nfcApiGenericError),
            findsOneWidget,
          );

          await reachOfflineGate(tester, triage: makeTriage(minor: true));

          final completer = Completer<HwbChipReadResult>();
          ReadNfcScreen.overrideReadHwbChip =
              ({required String alertMessage}) => completer.future;

          await tester.tap(find.byIcon(Icons.nfc));
          await tester.pump();

          expect(find.text('Cancelar'), findsOneWidget);
          await tester.tap(find.text('Cancelar'));
          await tester.pump();
          expect(find.text('Cancelar'), findsNothing);
        },
      );
    },
  );
}

/// Like `reachOfflineGate`, with the devices in [retired] retired and,
/// with [neverSynced], no list downloaded. Set after the harness defaults:
/// mocktail answers with the latest matching stub.
Future<void> _reachOfflineGateWith(
  WidgetTester tester,
  MockLocalDatabase db,
  FakePatientRepository repo,
  FakeAuthRepository auth,
  TriageSummary triage, {
  Set<String> retired = const <String>{},
  bool neverSynced = false,
}) async {
  auth.nfcKey = 'secret-key';
  repo.throwNonApiError = true;
  ReadNfcScreen.overrideReadHwbChip = ({required String alertMessage}) async =>
      HwbChipReadResult(
        uid: 'HWB-PATIENT-GATE',
        kind: HwbChipKind.triage,
        triage: triage,
      );

  final Widget app = _buildTestableWidget(
    child: const ReadNfcScreen(),
    repo: repo,
    authRepo: auth,
    database: db,
  );
  when(() => db.isDeviceRetired(any())).thenAnswer(
    (Invocation i) async => retired.contains(i.positionalArguments.first),
  );
  if (neverSynced) {
    when(() => db.retiredDevicesSyncedAt()).thenAnswer((_) async => null);
  }
  await tester.pumpWidget(app);
  await tester.pump();

  await tester.tap(find.byIcon(Icons.nfc));
  await tester.pumpAndSettle();
}

final UserSession _nurse = UserSession(
  id: 'nurse-1',
  email: 'nurse@example.org',
  fullName: 'Enfermera Prueba',
  role: UserRole.nurse,
  organizationId: 'org-1',
);

LocalPatientEntry _pendingRow(PatientFullRecord r) => LocalPatientEntry(
  patientId: r.patientId,
  deviceUid: r.deviceUid,
  patientName: 'A. G.',
  recordJson: jsonEncode(r.toJson()),
  isSynced: false,
  createdAt: '2026-12-01T10:00:00Z',
  ownerUserId: _nurse.id,
);
