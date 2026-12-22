// test/widget/patient_profile_screen_widget_test.dart
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/core/di/app_scope.dart';
import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/core/nfc/nfc_keyring.dart';
import 'package:health_without_borders_frontend/src/core/storage/local_database.dart';
import 'package:health_without_borders_frontend/src/core/sync/sync_engine.dart';
import 'package:health_without_borders_frontend/src/core/network/api_client.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/auth_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/user_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/domain/user_session.dart';
import 'package:health_without_borders_frontend/src/features/nfc/data/patient_repository.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/add_consultation_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/add_vaccine_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/patient_profile_screen.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/sheets/add_allergy_sheet.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/sheets/add_chronic_condition_sheet.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/sheets/add_family_history_sheet.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/sheets/add_medication_sheet.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/sheets/allergies_manage_sheet.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/sheets/background_manage_sheet.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/sheets/edit_address_sheet.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/sheets/edit_chronic_personal_sheet.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/sheets/edit_guardian_sheet.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/sheets/edit_vital_signs_sheet.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/tabs/profile_tab_consultations.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/tabs/profile_tab_summary.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/tabs/profile_tab_vaccines.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/widgets/profile_banners.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/widgets/profile_header.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/widgets/reassign_device_dialog.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/widgets/sync_conflict_banner.dart';
import 'package:health_without_borders_frontend/src/features/admin/data/stats_repository.dart';
import 'package:health_without_borders_frontend/src/core/network/reachability.dart';

class _NullApiClient implements ApiClient {
  const _NullApiClient();
  @override
  final String baseUrl = '';

  @override
  set tokenProvider(TokenProvider? _) {}

  @override
  set onAccountInactive(void Function(String code)? _) {}

  @override
  Future<Map<String, dynamic>> getJson({
    required String path,
    Map<String, String>? headers,
    Map<String, String>? queryParams,
    Duration timeout = const Duration(seconds: 20),
  }) async => throw UnsupportedError('_NullApiClient.getJson');

  @override
  Future<List<dynamic>> getJsonList({
    required String path,
    Map<String, String>? headers,
    Map<String, String>? queryParams,
    Duration timeout = const Duration(seconds: 20),
  }) async => throw UnsupportedError('_NullApiClient.getJsonList');

  @override
  Future<Uint8List> getBytes({
    required String path,
    Map<String, String>? headers,
    Map<String, String>? queryParams,
    Duration timeout = const Duration(seconds: 20),
  }) async => throw UnsupportedError('_NullApiClient.getBytes');

  @override
  Future<Map<String, dynamic>> postJson({
    required String path,
    required Map<String, dynamic> body,
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 20),
  }) async => throw UnsupportedError('_NullApiClient.postJson');

  @override
  Future<Map<String, dynamic>> postForm({
    required String path,
    required Map<String, String> form,
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 20),
  }) async => throw UnsupportedError('_NullApiClient.postForm');

  @override
  Future<Map<String, dynamic>> patchJson({
    required String path,
    required Map<String, dynamic> body,
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 20),
  }) async => throw UnsupportedError('_NullApiClient.patchJson');

  @override
  Future<void> delete({
    required String path,
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 20),
  }) async => throw UnsupportedError('_NullApiClient.delete');
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository({
    UserRole role = UserRole.doctor,
    this.key,
    this.keyDelay,
    this.hasCurrentUser = true,
    this.restoredUser,
    this.keyringOverride,
  }) : _fakeUser = UserSession(
         id: 'u-test',
         email: 'test@example.com',
         fullName: 'Test User',
         role: role,
         organizationId: 'org-test',
       ),
       super(apiClient: const _NullApiClient());

  final UserSession _fakeUser;
  final String? key;
  final Duration? keyDelay;

  /// Si es false, `currentUser` devuelve null (sesión en memoria perdida).
  bool hasCurrentUser;

  /// Usuario que devuelve `restoreSession()` (null = no hay sesión guardada).
  final UserSession? restoredUser;

  /// Si se define, `getNfcKeyring()` devuelve exactamente este keyring.
  final NfcKeyring? keyringOverride;

  int getNfcEncryptionKeyCallCount = 0;
  int restoreSessionCallCount = 0;

  @override
  UserSession? get currentUser => hasCurrentUser ? _fakeUser : null;

  @override
  Future<UserSession?> restoreSession() async {
    restoreSessionCallCount++;
    return restoredUser;
  }

  @override
  Future<NfcKeyring?> getNfcKeyring() async {
    getNfcEncryptionKeyCallCount++;
    if (keyDelay != null) await Future<void>.delayed(keyDelay!);
    if (keyringOverride != null) return keyringOverride;
    final String hex =
        key ??
        '0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF';
    if (hex.isEmpty) return null;
    return NfcKeyring.single(hex);
  }

  @override
  Future<bool> isNfcSessionExpired() async => false;
}

/// Keyring "escribible" cuyo contenido es inutilizable: `canWrite` es true
/// (pasa la validación de _reassignDevices) pero cualquier otro acceso lanza,
/// por lo que `NfcPayloadCodec.fromKeyring` falla.
class _BrokenKeyring implements NfcKeyring {
  @override
  bool get canWrite => true;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Keyring inválido simulado');
}

class _FaultyLocalDatabase extends LocalDatabase {
  factory _FaultyLocalDatabase() {
    final store = <String, String>{};
    return _FaultyLocalDatabase._(store);
  }

  _FaultyLocalDatabase._(Map<String, String> store)
    : _memoryStore = store,
      super.forTesting(
        forceWeb: true,
        webGet: (key) async => store[key],
        webSet: (key, value) async {
          store[key] = value;
        },
        webRemove: (key) async {
          store.remove(key);
        },
        webList: (prefix) async => store.entries
            .where((e) => e.key.startsWith(prefix))
            .toList(growable: false),
      );

  final Map<String, String> _memoryStore;

  bool throwOnGetChipStatus = false;
  bool throwOnSavePatient = false;
  bool throwOnMarkChipsDirty = false;
  bool throwOnClearChipsDirty = false;

  int savePatientCallCount = 0;
  int clearChipsDirtyCallCount = 0;
  final List<String?> savedOwnerUserIds = [];

  @override
  Future<NfcChipStatus?> getChipStatus(String patientId) async {
    if (throwOnGetChipStatus) {
      throw Exception('Simulated getChipStatus failure');
    }
    return super.getChipStatus(patientId);
  }

  @override
  Future<void> savePatient(
    PatientFullRecord record, {
    bool isSynced = false,
    String? ownerUserId,
    String? organizationId,
    String? retiredDeviceReason,
  }) async {
    savePatientCallCount++;
    savedOwnerUserIds.add(ownerUserId);
    if (throwOnSavePatient) {
      throw Exception('Simulated savePatient failure');
    }
    final key = 'patient_${record.patientId}';
    _memoryStore[key] = jsonEncode(record.toJson());
  }

  @override
  Future<void> markChipsDirty(
    String patientId, {
    bool patient = false,
    bool guardian = false,
  }) async {
    if (throwOnMarkChipsDirty) {
      throw Exception('Simulated markChipsDirty failure');
    }
    return super.markChipsDirty(
      patientId,
      patient: patient,
      guardian: guardian,
    );
  }

  @override
  Future<void> clearChipsDirty(
    String patientId, {
    bool patient = false,
    bool guardian = false,
  }) async {
    clearChipsDirtyCallCount++;
    if (throwOnClearChipsDirty) {
      throw Exception('Simulated clearChipsDirty failure');
    }
    return super.clearChipsDirty(
      patientId,
      patient: patient,
      guardian: guardian,
    );
  }
}

class _FakeSyncEngine extends SyncEngine {
  _FakeSyncEngine({this.shouldThrow = false})
    : super(
        patientRepository: PatientRepository(
          apiClient: const _NullApiClient(),
          authRepository: _FakeAuthRepository(),
        ),
        localDatabase: LocalDatabase.instance,
      );

  final bool shouldThrow;
  int callCount = 0;

  @override
  Future<SyncResult> syncAll() async {
    callCount++;
    if (shouldThrow) throw Exception('Error de sincronización simulado');
    return _FakeSyncResult(true);
  }

  @override
  Future<void> start() async {}

  @override
  void stop() {}
}

class _FakeSyncResult implements SyncResult {
  _FakeSyncResult(this.success);

  final bool success;

  @override
  dynamic noSuchMethod(Invocation invocation) => success;
}

class _DelayedFakeSyncEngine extends _FakeSyncEngine {
  Completer<SyncResult>? _pending;

  @override
  Future<SyncResult> syncAll() {
    callCount++;
    _pending = Completer<SyncResult>();
    return _pending!.future;
  }

  void complete({bool success = true}) {
    _pending?.complete(_FakeSyncResult(success));
    _pending = null;
  }

  void fail() {
    _pending?.completeError(Exception('Error de sincronización simulado'));
    _pending = null;
  }
}

/// Lets a test announce what the server answered for a record, as
/// [SyncEngine.savedRecords] does after a sync.
class _AnnouncingSyncEngine extends _FakeSyncEngine {
  final StreamController<RecordSyncResult> results =
      StreamController<RecordSyncResult>.broadcast();

  /// Announced from inside syncAll, before it returns (as the real engine).
  RecordSyncResult? Function()? onSyncAll;

  Completer<void>? gate;

  @override
  Stream<RecordSyncResult> get savedRecords => results.stream;

  @override
  Future<SyncResult> syncAll() async {
    callCount++;
    await gate?.future;
    final RecordSyncResult? result = onSyncAll?.call();
    if (result != null) {
      results.add(result);
      await Future<void>.microtask(() {});
    }
    return _FakeSyncResult(true);
  }
}

/// A sync outcome whose two flags the profile reads can be set independently
/// ([_FakeSyncResult] answers every flag with the same value).
class _SyncOutcome implements SyncResult {
  _SyncOutcome({required this.clean, required this.blockedOnly});

  final bool clean;
  final bool blockedOnly;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #isFullyClean) return clean;
    if (invocation.memberName == #hasBlockedOnly) return blockedOnly;
    return false;
  }
}

class _OutcomeSyncEngine extends _FakeSyncEngine {
  _OutcomeSyncEngine({required this.clean, required this.blockedOnly});

  final bool clean;
  final bool blockedOnly;

  @override
  Future<SyncResult> syncAll() async {
    callCount++;
    return _SyncOutcome(clean: clean, blockedOnly: blockedOnly);
  }
}

class _LocaleWrapper extends StatefulWidget {
  const _LocaleWrapper({required this.locale, required this.child});
  final String locale;
  final Widget child;

  @override
  State<_LocaleWrapper> createState() => _LocaleWrapperState();
}

class _LocaleWrapperState extends State<_LocaleWrapper> {
  late String _locale;

  @override
  void initState() {
    super.initState();
    _locale = widget.locale;
  }

  @override
  Widget build(BuildContext context) => AppLocale(
    locale: _locale,
    setLocale: (l) => setState(() => _locale = l),
    child: widget.child,
  );
}

class _Fakes {
  _Fakes({required this.auth, required this.syncEngine, required this.db});
  final _FakeAuthRepository auth;
  final _FakeSyncEngine syncEngine;
  final _FaultyLocalDatabase db;
}

Widget _wrap(
  Widget child, {
  UserRole role = UserRole.doctor,
  bool syncShouldThrow = false,
  _FakeSyncEngine? syncEng,
  String locale = 'es',
  String? nfcKey,
  Duration? nfcKeyDelay,
  LocalDatabase? localDatabase,
  void Function(_Fakes fakes)? onFakesReady,
  bool hasCurrentUser = true,
  UserSession? restoredUser,
  NfcKeyring? nfcKeyring,
}) {
  final fakeAuth = _FakeAuthRepository(
    role: role,
    key: nfcKey,
    keyDelay: nfcKeyDelay,
    hasCurrentUser: hasCurrentUser,
    restoredUser: restoredUser,
    keyringOverride: nfcKeyring,
  );
  final fakeSyncEngine =
      syncEng ?? _FakeSyncEngine(shouldThrow: syncShouldThrow);
  final db = localDatabase ?? _FaultyLocalDatabase();

  if (onFakesReady != null && db is _FaultyLocalDatabase) {
    onFakesReady(_Fakes(auth: fakeAuth, syncEngine: fakeSyncEngine, db: db));
  }

  return AppScope(
    authRepository: fakeAuth,
    userRepository: UserRepository(
      apiClient: const _NullApiClient(),
      authRepository: fakeAuth,
    ),
    reachability: Reachability(baseUrl: 'http://localhost'),
    patientRepository: PatientRepository(
      apiClient: const _NullApiClient(),
      authRepository: fakeAuth,
    ),
    localDatabase: db,
    syncEngine: fakeSyncEngine,
    statsRepository: StatsRepository(
      apiClient: ApiClient(baseUrl: 'http://localhost'),
      authRepository: fakeAuth,
    ),
    child: _LocaleWrapper(
      locale: locale,
      child: MaterialApp(home: child),
    ),
  );
}

Widget buildTestApp({required Widget child}) {
  return _wrap(child);
}

final _originalCheckConnectivity = PatientProfileScreen.checkConnectivityImpl;
final _originalConnectivityStream = PatientProfileScreen.connectivityStreamImpl;
final _originalShowReassignDialog =
    PatientProfileScreen.showReassignDeviceDialogImpl;
final _originalExecuteUpdateNfcChips =
    PatientProfileScreen.executeUpdateNfcChipsImpl;
final _originalExecuteReassignOne = PatientProfileScreen.executeReassignOneImpl;

void _resetScreenSeams() {
  PatientProfileScreen.checkConnectivityImpl = () async => [
    ConnectivityResult.wifi,
  ];
  PatientProfileScreen.connectivityStreamImpl = () =>
      Stream.value([ConnectivityResult.wifi]);
  PatientProfileScreen.showReassignDeviceDialogImpl =
      _originalShowReassignDialog;
  PatientProfileScreen.executeUpdateNfcChipsImpl =
      _originalExecuteUpdateNfcChips;
  PatientProfileScreen.executeReassignOneImpl = _originalExecuteReassignOne;
}

StreamController<List<ConnectivityResult>> _setConnectivity(
  List<ConnectivityResult> initial,
) {
  final controller = StreamController<List<ConnectivityResult>>.broadcast();
  PatientProfileScreen.checkConnectivityImpl = () async => initial;
  PatientProfileScreen.connectivityStreamImpl = () => controller.stream;
  return controller;
}

PatientInfo _info({
  String dob = '1990-06-15',
  String sex = 'M',
  String firstName = 'Juan',
  String idType = 'CC',
  String idNumber = '1234567',
}) => PatientInfo(
  identification: PatientIdentification(
    documentType: idType,
    documentNumber: idNumber,
  ),
  firstLastName: 'Pérez',
  secondLastName: '',
  firstName: firstName,
  secondName: '',
  dob: dob,
  biologicalSex: sex,
  address: Address(street: 'Calle 1', city: 'Bogotá', state: 'Cundinamarca'),
  nationalityCode: 'CO',
  nationalityName: 'Colombia',
  genderIdentity: '',
  ethnicity: '',
  ethnicCommunity: '',
  disabilityCategory: '',
  bloodType: 'O+',
);

PatientFullRecord _record({
  PatientInfo? info,
  BackgroundHistory? background,
  List<AllergyInfo> allergies = const [],
  List<MedicalHistoryItem> history = const [],
  List<VaccinationRecordItem> vaccines = const [],
  GuardianInfo? guardian,
}) => PatientFullRecord(
  patientId: 'pid-001',
  deviceUid: 'dev-001',
  patientInfo: info ?? _info(),
  guardianInfo:
      guardian ??
      GuardianInfo(
        name: 'Guardia 1',
        relationship: '01',
        phone: '123',
        deviceUid: 'gdev-001',
      ),
  guardian2Info: GuardianInfo(
    name: 'Guardia 2',
    relationship: '02',
    phone: '456',
  ),
  backgroundHistory: background ?? BackgroundHistory(),
  allergies: allergies,
  medicalHistory: history,
  vaccinationRecord: vaccines,
);

MedicalHistoryItem _consultationItem() =>
    MedicalHistoryItem(startDateTime: '2026-01-01T00:00:00');

Future<void> _pumpScreen(
  WidgetTester tester,
  PatientFullRecord patient, {
  bool readOnly = false,
  bool offline = false,
  bool allowReassign = false,
  UserRole role = UserRole.doctor,
  bool syncShouldThrow = false,
  _FakeSyncEngine? syncEng,
  String locale = 'es',
  String? nfcKey,
  Duration? nfcKeyDelay,
  LocalDatabase? localDatabase,
  void Function(_Fakes fakes)? onFakesReady,
  bool hasCurrentUser = true,
  UserSession? restoredUser,
  NfcKeyring? nfcKeyring,
}) async {
  await tester.pumpWidget(
    _wrap(
      PatientProfileScreen(
        patient: patient,
        readOnly: readOnly,
        offline: offline,
        allowReassign: allowReassign,
      ),
      role: role,
      syncShouldThrow: syncShouldThrow,
      syncEng: syncEng,
      locale: locale,
      nfcKey: nfcKey,
      nfcKeyDelay: nfcKeyDelay,
      localDatabase: localDatabase,
      onFakesReady: onFakesReady,
      hasCurrentUser: hasCurrentUser,
      restoredUser: restoredUser,
      nfcKeyring: nfcKeyring,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Lets a reassignment started in [WidgetTester.runAsync] finish: the fake
/// web store's lock moves on only when the test pumps.
Future<void> _settleReassign(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  }
  await tester.pumpAndSettle();
}

/// Opens the profile the way the NFC reading screen does: over the home
/// screen and a reading screen, so a system back has a route to return to
/// and a test can tell one pop from a return to the home screen.
Future<void> _pumpProfileOverReading(
  WidgetTester tester, {
  required LocalDatabase localDatabase,
  bool allowReassign = false,
  void Function(_Fakes fakes)? onFakesReady,
}) async {
  await tester.pumpWidget(
    _wrap(
      const Scaffold(body: Text('Inicio')),
      localDatabase: localDatabase,
      onFakesReady: onFakesReady,
    ),
  );
  final NavigatorState navigator = Navigator.of(
    tester.element(find.text('Inicio')),
  );
  unawaited(
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Lectura NFC')),
      ),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => PatientProfileScreen(
          patient: _record(),
          allowReassign: allowReassign,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Confirms an address edit and closes the sheet, as its "Guardar" button
/// does, so the profile is the top route again.
Future<void> _saveAddress(WidgetTester tester, {String city = 'Cali'}) async {
  final summary = tester.widget<ProfileTabSummary>(
    find.byType(ProfileTabSummary),
  );
  summary.onEditAddress();
  await tester.pumpAndSettle();
  final Finder sheet = find.byType(EditAddressSheet);
  tester
      .widget<EditAddressSheet>(sheet)
      .onConfirm(Address(city: city, state: 'Valle'));
  Navigator.of(tester.element(sheet)).pop();
  await tester.pumpAndSettle();
}

Future<void> _pressSystemBack(WidgetTester tester) async {
  expect(await tester.binding.handlePopRoute(), isTrue);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    _resetScreenSeams();
  });

  tearDown(() {
    PatientProfileScreen.checkConnectivityImpl = _originalCheckConnectivity;
    PatientProfileScreen.connectivityStreamImpl = _originalConnectivityStream;
    PatientProfileScreen.showReassignDeviceDialogImpl =
        _originalShowReassignDialog;
    PatientProfileScreen.executeUpdateNfcChipsImpl =
        _originalExecuteUpdateNfcChips;
    PatientProfileScreen.executeReassignOneImpl = _originalExecuteReassignOne;
  });

  group('PatientProfileScreen - Tests 1 a 20 (Render y Banners)', () {
    testWidgets('1. Renderiza pantalla base', (tester) async {
      await _pumpScreen(tester, _record());
      expect(find.byType(PatientProfileScreen), findsOneWidget);
    });

    testWidgets('2. Muestra nombre completo', (tester) async {
      await _pumpScreen(tester, _record());
      expect(find.textContaining('Juan'), findsAtLeastNWidgets(1));
    });

    testWidgets('3. Muestra banner offline cuando offline es true', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), offline: true);
      expect(find.byType(OfflineBanner), findsOneWidget);
    });

    testWidgets('4. Banner offline en inglés', (tester) async {
      await _pumpScreen(tester, _record(), offline: true, locale: 'en');
      expect(find.byType(OfflineBanner), findsOneWidget);
    });

    testWidgets('5. Tab bar con badge de consultas', (tester) async {
      await _pumpScreen(tester, _record(history: [_consultationItem()]));
      expect(find.text('1'), findsAtLeastNWidgets(1));
    });

    testWidgets('6. Tab bar con badge de vacunas', (tester) async {
      await _pumpScreen(
        tester,
        _record(
          vaccines: [
            VaccinationRecordItem(
              date: '2020',
              vaccineName: 'V',
              vaccineCode: 'C',
              dose: 1,
              administratedBy: 'A',
              administratedAt: '2020',
            ),
          ],
        ),
      );
      expect(find.text('1'), findsAtLeastNWidgets(1));
    });

    testWidgets('7. Navegación a tab consultas', (tester) async {
      await _pumpScreen(tester, _record());
      await tester.tap(find.textContaining('Consultas'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileTabConsultations), findsOneWidget);
    });

    testWidgets('8. Navegación a tab vacunas', (tester) async {
      await _pumpScreen(tester, _record());
      await tester.tap(find.textContaining('Vacunas'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileTabVaccines), findsOneWidget);
    });

    testWidgets('9. Formato sexo M', (tester) async {
      await _pumpScreen(tester, _record(info: _info(sex: 'M')));
      expect(find.textContaining('Masculino'), findsAtLeastNWidgets(1));
    });

    testWidgets('10. Formato sexo F', (tester) async {
      await _pumpScreen(tester, _record(info: _info(sex: 'F')));
      expect(find.textContaining('Femenino'), findsAtLeastNWidgets(1));
    });

    testWidgets('11. Formato sexo Indeterminado', (tester) async {
      await _pumpScreen(tester, _record(info: _info(sex: 'X')));
      expect(find.textContaining('Indeterminado'), findsAtLeastNWidgets(1));
    });

    testWidgets('12. Documento RC', (tester) async {
      await _pumpScreen(
        tester,
        _record(
          info: _info(idType: 'RC', idNumber: '1234567'),
        ),
      );
      expect(find.textContaining('1234567'), findsAtLeastNWidgets(1));
    });

    testWidgets('13. Documento TI', (tester) async {
      await _pumpScreen(
        tester,
        _record(
          info: _info(idType: 'TI', idNumber: '1234567'),
        ),
      );
      expect(find.textContaining('1234567'), findsAtLeastNWidgets(1));
    });

    testWidgets('14. Documento CE', (tester) async {
      await _pumpScreen(
        tester,
        _record(
          info: _info(idType: 'CE', idNumber: '1234567'),
        ),
      );
      expect(find.textContaining('1234567'), findsAtLeastNWidgets(1));
    });

    testWidgets('15. Documento PA', (tester) async {
      await _pumpScreen(
        tester,
        _record(
          info: _info(idType: 'PA', idNumber: '1234567'),
        ),
      );
      expect(find.textContaining('1234567'), findsAtLeastNWidgets(1));
    });

    testWidgets('16. Documento PE', (tester) async {
      await _pumpScreen(
        tester,
        _record(
          info: _info(idType: 'PE', idNumber: '1234567'),
        ),
      );
      expect(find.textContaining('1234567'), findsAtLeastNWidgets(1));
    });

    testWidgets('17. Documento PT', (tester) async {
      await _pumpScreen(
        tester,
        _record(
          info: _info(idType: 'PT', idNumber: '1234567'),
        ),
      );
      expect(find.textContaining('1234567'), findsAtLeastNWidgets(1));
    });

    testWidgets('18. Documento MS', (tester) async {
      await _pumpScreen(
        tester,
        _record(
          info: _info(idType: 'MS', idNumber: '1234567'),
        ),
      );
      expect(find.textContaining('1234567'), findsAtLeastNWidgets(1));
    });

    testWidgets('19. Documento AS', (tester) async {
      await _pumpScreen(
        tester,
        _record(
          info: _info(idType: 'AS', idNumber: '1234567'),
        ),
      );
      expect(find.textContaining('1234567'), findsAtLeastNWidgets(1));
    });

    testWidgets('20. Conmutación de idioma ES a EN por toggle', (tester) async {
      await _pumpScreen(tester, _record());
      await tester.tap(find.text('EN').first);
      await tester.pumpAndSettle();
      expect(find.text('Summary'), findsWidgets);
    });
  });

  group('PatientProfileScreen - Tests 21 a 40 (Modales y Callbacks de UI)', () {
    testWidgets('21. Modal de alergias abre al tocar sección de alergias', (
      tester,
    ) async {
      await _pumpScreen(tester, _record());
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenAllergies();
      await tester.pumpAndSettle();
      expect(find.textContaining('Alergias'), findsWidgets);
    });

    testWidgets('22. Modal antecedentes abre al tocar antecedentes', (
      tester,
    ) async {
      await _pumpScreen(tester, _record());
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenBackground();
      await tester.pumpAndSettle();
      expect(find.textContaining('Antecedentes'), findsWidgets);
    });

    testWidgets(
      '23. Modal de signos vitales mediante callback del TabSummary',
      (tester) async {
        await _pumpScreen(tester, _record());
        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onEditVitalSigns();
        await tester.pumpAndSettle();
        expect(find.byType(EditVitalSignsSheet), findsOneWidget);
      },
    );

    testWidgets('24. Modal de dirección mediante callback del TabSummary', (
      tester,
    ) async {
      await _pumpScreen(tester, _record());
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onEditAddress();
      await tester.pumpAndSettle();
      expect(find.byType(EditAddressSheet), findsOneWidget);
    });

    testWidgets('25. Modal de cuidador 1 mediante callback', (tester) async {
      await _pumpScreen(tester, _record());
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onEditGuardian(1);
      await tester.pumpAndSettle();
      expect(find.byType(EditGuardianSheet), findsOneWidget);
    });

    testWidgets('26. Modal de cuidador 2 mediante callback', (tester) async {
      await _pumpScreen(tester, _record());
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onEditGuardian(2);
      await tester.pumpAndSettle();
      expect(find.byType(EditGuardianSheet), findsOneWidget);
    });

    testWidgets(
      '27. Modales bloqueados cuando canEdit es false en ProfileTabSummary',
      (tester) async {
        await _pumpScreen(tester, _record(), readOnly: true);
        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        expect(summary.canEdit, isFalse);
      },
    );

    testWidgets('28. Renderizado con alergias previas', (tester) async {
      await _pumpScreen(
        tester,
        _record(
          allergies: [AllergyInfo(allergen: 'Aspirina', category: '01')],
        ),
      );
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenAllergies();
      await tester.pumpAndSettle();
      expect(find.textContaining('Aspirina'), findsWidgets);
    });

    testWidgets('29. Renderizado con condiciones crónicas previas', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        _record(
          background: BackgroundHistory(
            chronicConditions: [
              ChronicConditionItem(chronicDescription: 'HTA'),
            ],
          ),
        ),
      );
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenBackground();
      await tester.pumpAndSettle();
      expect(find.textContaining('HTA'), findsWidgets);
    });

    testWidgets('30. Renderizado con medicamentos previos', (tester) async {
      await _pumpScreen(
        tester,
        _record(
          background: BackgroundHistory(
            medications: [
              MedicationStatementItem(
                medicationName: 'Metformina',
                status: 'active',
              ),
            ],
          ),
        ),
      );
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenBackground();
      await tester.pumpAndSettle();
      expect(find.textContaining('Metformina'), findsWidgets);
    });

    testWidgets('31. Renderizado con antecedentes familiares previos', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        _record(
          background: BackgroundHistory(
            familyHistory: [
              FamilyHistoryItem(
                conditionDescription: 'Diabetes',
                relationship: '01',
              ),
            ],
          ),
        ),
      );
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenBackground();
      await tester.pumpAndSettle();
      expect(find.textContaining('Diabetes'), findsWidgets);
    });

    testWidgets('32. Interacción con ícono de regreso en el Header', (
      tester,
    ) async {
      await _pumpScreen(tester, _record());
      expect(find.byIcon(Icons.arrow_back), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('33. Abrir modal de alergias y simular botón cerrar', (
      tester,
    ) async {
      await _pumpScreen(tester, _record());
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenAllergies();
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.byType(AllergiesManageSheet), findsNothing);
    });

    testWidgets('34. Abrir modal de antecedentes y simular botón cerrar', (
      tester,
    ) async {
      await _pumpScreen(tester, _record());
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenBackground();
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.byType(BackgroundManageSheet), findsNothing);
    });

    testWidgets(
      '35. Intentar abrir cuidador 2 cuando no existe no abre modal',
      (tester) async {
        await _pumpScreen(
          tester,
          PatientFullRecord(
            patientId: 'pid-001',
            deviceUid: 'dev-001',
            patientInfo: _info(),
            guardianInfo: GuardianInfo(
              name: 'G1',
              relationship: '01',
              phone: '123',
            ),
            guardian2Info: null,
          ),
        );
        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onEditGuardian(2);
        await tester.pumpAndSettle();
        expect(find.byType(EditGuardianSheet), findsNothing);
      },
    );

    testWidgets('36. Modales deshabilitados en modo readOnly en el root', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), readOnly: true);
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenAllergies();
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('37. Callback de dirección deshabilitado en readOnly', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), readOnly: true);
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      expect(summary.canEdit, isFalse);
    });

    testWidgets('38. Callback de signos vitales deshabilitado en readOnly', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), readOnly: true);
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      expect(summary.canEdit, isFalse);
    });

    testWidgets('39. Callback de cuidador deshabilitado en readOnly', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), readOnly: true);
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      expect(summary.canEdit, isFalse);
    });

    testWidgets('40. Callback de antecedentes deshabilitado en readOnly', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), readOnly: true);
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenBackground();
      await tester.pumpAndSettle();
      expect(find.byType(BackgroundManageSheet), findsNothing);
    });

    testWidgets('41. Navegación a agregar consulta con rol de Doctor', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), role: UserRole.doctor);
      await tester.tap(find.textContaining('Consultas'));
      await tester.pumpAndSettle();
      final tab = tester.widget<ProfileTabConsultations>(
        find.byType(ProfileTabConsultations),
      );
      expect(tab.canAdd, isTrue);
    });

    testWidgets('42. Intentar agregar consulta con rol de Enfermero/a', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), role: UserRole.nurse);
      await tester.tap(find.textContaining('Consultas'));
      await tester.pumpAndSettle();
      final tab = tester.widget<ProfileTabConsultations>(
        find.byType(ProfileTabConsultations),
      );
      expect(tab.canAdd, isFalse);
    });

    testWidgets('43. Navegación a agregar vacuna', (tester) async {
      await _pumpScreen(tester, _record(), role: UserRole.nurse);
      await tester.tap(find.textContaining('Vacunas'));
      await tester.pumpAndSettle();

      final tab = tester.widget<ProfileTabVaccines>(
        find.byType(ProfileTabVaccines),
      );
      tab.onAdd();
      await tester.pumpAndSettle();

      expect(find.byType(AddVaccineScreen), findsOneWidget);
    });

    testWidgets('44. Sync manual no muestra error en flujo normal', (
      tester,
    ) async {
      late _Fakes fakes;
      await _pumpScreen(tester, _record(), onFakesReady: (f) => fakes = f);
      await tester.pumpAndSettle();
      tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onSync!();
      await tester.pumpAndSettle();
      expect(fakes.syncEngine.callCount, 1);
      expect(find.text('Fallo al sincronizar.'), findsNothing);
    });

    testWidgets('45. Sync con error controlado en repositorio', (tester) async {
      await _pumpScreen(tester, _record(), syncShouldThrow: true);
      await tester.pumpAndSettle();
      tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onSync!();
      await tester.pumpAndSettle();
      expect(find.text('Fallo al sincronizar.'), findsOneWidget);
    });

    testWidgets('46. Salir confirmando cambios con retroceso', (tester) async {
      await _pumpScreen(tester, _record());
      expect(find.byType(PatientProfileScreen), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('47. Renderizado de campos con valores completos', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(info: _info(firstName: 'Carlos')));
      expect(find.textContaining('Carlos'), findsWidgets);
    });

    testWidgets('48. Formato sin clave NFC guardada', (tester) async {
      await _pumpScreen(tester, _record(), nfcKey: '');
      await tester.pumpAndSettle();
      expect(find.byType(PatientProfileScreen), findsOneWidget);
      expect(find.textContaining('Juan'), findsWidgets);
    });

    testWidgets('49. Formato sin clave NFC en inglés', (tester) async {
      await _pumpScreen(tester, _record(), nfcKey: '', locale: 'en');
      await tester.pumpAndSettle();
      expect(find.byType(PatientProfileScreen), findsOneWidget);
      expect(find.text('Summary'), findsWidgets);
    });

    testWidgets(
      '50. Confirmación de salida sin diálogo al no tener cambios pendientes',
      (tester) async {
        await _pumpScreen(tester, _record());
        await tester.tap(find.byIcon(Icons.arrow_back));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
      },
    );

    testWidgets('51. Visualización del dispositivo del paciente', (
      tester,
    ) async {
      await _pumpScreen(tester, _record());
      expect(find.textContaining('Pérez'), findsAtLeastNWidgets(1));
    });

    testWidgets('52. Cambio de idioma dinamico', (tester) async {
      await _pumpScreen(tester, _record());
      await tester.tap(find.text('EN').first);
      await tester.pumpAndSettle();
      expect(find.text('Summary'), findsWidgets);

      await tester.tap(find.text('ES').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Resumen'), findsWidgets);
    });

    testWidgets('53. Verificación de pestañas visibles', (tester) async {
      await _pumpScreen(tester, _record());
      expect(find.textContaining('Resumen'), findsWidgets);
    });

    testWidgets('54. Verificación de pestaña Consultas visible', (
      tester,
    ) async {
      await _pumpScreen(tester, _record());
      expect(find.textContaining('Consultas'), findsWidgets);
    });

    testWidgets('55. Verificación de pestaña Vacunas visible', (tester) async {
      await _pumpScreen(tester, _record());
      expect(find.textContaining('Vacunas'), findsWidgets);
    });

    testWidgets('56. Renderizado de registro sin ID de paciente', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        PatientFullRecord(
          patientId: '',
          deviceUid: 'dev-001',
          patientInfo: _info(),
          guardianInfo: GuardianInfo(name: '', relationship: '', phone: ''),
          backgroundHistory: BackgroundHistory(),
        ),
      );
      expect(find.byType(PatientProfileScreen), findsOneWidget);
    });

    testWidgets('57. Renderizado con cuidador secundario opcional', (
      tester,
    ) async {
      await _pumpScreen(tester, _record());
      expect(find.byType(PatientProfileScreen), findsOneWidget);
    });

    testWidgets('58. Renderizado con historia médica vacía', (tester) async {
      await _pumpScreen(tester, _record(history: []));
      expect(find.byType(PatientProfileScreen), findsOneWidget);
    });

    testWidgets('59. Renderizado con lista de vacunas vacía', (tester) async {
      await _pumpScreen(tester, _record(vaccines: []));
      expect(find.byType(PatientProfileScreen), findsOneWidget);
    });

    testWidgets('60. Renderizado con alergias vacías', (tester) async {
      await _pumpScreen(tester, _record(allergies: []));
      expect(find.byType(PatientProfileScreen), findsOneWidget);
    });
  });

  group(
    'PatientProfileScreen - Tests 61 a 72 (Banners, Idiomas y Casos Borde)',
    () {
      testWidgets('61. Visualización de pantalla en estado readOnly', (
        tester,
      ) async {
        await _pumpScreen(tester, _record(), readOnly: true);
        expect(find.byType(PatientProfileScreen), findsOneWidget);
      });

      testWidgets('62. Visualización de pantalla en estado offline', (
        tester,
      ) async {
        await _pumpScreen(tester, _record(), offline: true);
        expect(find.byType(PatientProfileScreen), findsOneWidget);
      });

      testWidgets(
        '63. Visualización de pantalla en estado offline y readOnly',
        (tester) async {
          await _pumpScreen(tester, _record(), readOnly: true, offline: true);
          expect(find.byType(PatientProfileScreen), findsOneWidget);
        },
      );

      testWidgets(
        '64. Renderizado con fecha de nacimiento futura o recién nacido',
        (tester) async {
          final now = DateTime.now();
          final dobStr =
              '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
          await _pumpScreen(tester, _record(info: _info(dob: dobStr)));
          expect(find.textContaining('0 años'), findsAtLeastNWidgets(1));
        },
      );

      testWidgets(
        '65. Apertura de modal de alergias y verificar presencia de botón agregar',
        (tester) async {
          await _pumpScreen(tester, _record());
          final summary = tester.widget<ProfileTabSummary>(
            find.byType(ProfileTabSummary),
          );
          summary.onOpenAllergies();
          await tester.pumpAndSettle();
          expect(find.byIcon(Icons.add), findsWidgets);
        },
      );

      testWidgets(
        '66. Apertura de modal de antecedentes y verificar secciones',
        (tester) async {
          await _pumpScreen(tester, _record());
          final summary = tester.widget<ProfileTabSummary>(
            find.byType(ProfileTabSummary),
          );
          summary.onOpenBackground();
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsOneWidget);
        },
      );

      testWidgets('67. Probar cuidador con índice 1', (tester) async {
        await _pumpScreen(tester, _record());
        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onEditGuardian(1);
        await tester.pumpAndSettle();
        expect(find.byType(EditGuardianSheet), findsOneWidget);
      });

      testWidgets('68. Probar cuidador con índice 2 cuando existe cuidador 2', (
        tester,
      ) async {
        await _pumpScreen(tester, _record());
        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onEditGuardian(2);
        await tester.pumpAndSettle();
        expect(find.byType(EditGuardianSheet), findsOneWidget);
      });

      testWidgets('69. Renderizado en idioma EN', (tester) async {
        await _pumpScreen(tester, _record(), locale: 'en');
        expect(find.byType(PatientProfileScreen), findsOneWidget);
      });

      testWidgets('70. Muestra iniciales correctas en avatar', (tester) async {
        await _pumpScreen(tester, _record(info: _info(firstName: 'Juan')));
        expect(find.text('JP'), findsOneWidget);
      });

      testWidgets('71. Cierre de modal mediante botón cerrar en alergias', (
        tester,
      ) async {
        await _pumpScreen(tester, _record());
        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onOpenAllergies();
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
      });

      testWidgets('72. Cierre de modal mediante botón cerrar en antecedentes', (
        tester,
      ) async {
        await _pumpScreen(tester, _record());
        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onOpenBackground();
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
      });
    },
  );

  group('PatientProfileScreen – Manejo defensivo de datos', () {
    testWidgets('Renderiza edad y fecha sin error ante formatos ISO con hora', (
      tester,
    ) async {
      final record = PatientFullRecord(
        patientId: 'p-test-01',
        deviceUid: 'uid-test-01',
        patientInfo: PatientInfo(
          identification: PatientIdentification(
            documentType: 'CC',
            documentNumber: '123456',
          ),
          firstLastName: 'Pérez',
          firstName: 'Juan',
          dob: '2015-08-20T14:30:00.000Z',
          biologicalSex: 'M',
          address: Address(city: 'Bogotá', state: 'Cundinamarca'),
        ),
        guardianInfo: GuardianInfo(
          name: 'Maria Pérez',
          relationship: '01',
          phone: '3001234567',
        ),
      );

      await tester.pumpWidget(
        buildTestApp(child: PatientProfileScreen(patient: record)),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PatientProfileScreen), findsOneWidget);
      expect(find.textContaining('años'), findsAtLeastNWidgets(1));
    });

    testWidgets(
      'Muestra etiqueta o código fallback ante tipos de documento especiales o desconocidos',
      (tester) async {
        final record = PatientFullRecord(
          patientId: 'p-test-02',
          deviceUid: 'uid-test-02',
          patientInfo: PatientInfo(
            identification: PatientIdentification(
              documentType: 'DE',
              documentNumber: '987654',
            ),
            firstLastName: 'Gómez',
            firstName: 'Ana',
            dob: '2020-01-01',
            biologicalSex: 'F',
            address: Address(city: 'Medellín', state: 'Antioquia'),
          ),
          guardianInfo: GuardianInfo(
            name: 'Carlos Gómez',
            relationship: '01',
            phone: '3009876543',
          ),
        );

        await tester.pumpWidget(
          buildTestApp(child: PatientProfileScreen(patient: record)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Doc. Extranjero 987654'), findsOneWidget);
      },
    );
  });

  group('Botón "Reasignar dispositivo" — visibilidad por origen', () {
    testWidgets('se muestra cuando allowReassign es true y no es readOnly', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), allowReassign: true);
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView).first, const Offset(0, -500));
      await tester.pumpAndSettle();

      expect(find.text('Reasignar dispositivo'), findsOneWidget);
      expect(find.byIcon(Icons.published_with_changes), findsOneWidget);
    });

    testWidgets('se oculta por defecto (entrada por Leer NFC)', (tester) async {
      await _pumpScreen(tester, _record());
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView).first, const Offset(0, -500));
      await tester.pumpAndSettle();

      expect(find.text('Reasignar dispositivo'), findsNothing);
      expect(find.byIcon(Icons.published_with_changes), findsNothing);
    });

    testWidgets('se oculta en readOnly aunque allowReassign sea true', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), allowReassign: true, readOnly: true);
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView).first, const Offset(0, -500));
      await tester.pumpAndSettle();

      expect(find.text('Reasignar dispositivo'), findsNothing);
      expect(find.byIcon(Icons.published_with_changes), findsNothing);
    });
  });

  group('Conectividad dinámica y sincronización automática al reconectar', () {
    testWidgets('73. Inicia sin conexión → banner offline dinámico visible', (
      tester,
    ) async {
      _setConnectivity([ConnectivityResult.none]);
      await _pumpScreen(tester, _record());
      await tester.pumpAndSettle();
      expect(find.byType(OfflineBanner), findsOneWidget);
    });

    testWidgets(
      '74. Reconectar con cambios pendientes dispara sincronización automática',
      (tester) async {
        final controller = _setConnectivity([ConnectivityResult.none]);
        late _Fakes fakes;
        await _pumpScreen(tester, _record(), onFakesReady: (f) => fakes = f);
        await tester.pumpAndSettle();

        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onEditAddress();
        await tester.pumpAndSettle();
        final addressSheet = tester.widget<EditAddressSheet>(
          find.byType(EditAddressSheet),
        );
        addressSheet.onConfirm(Address(city: 'Cali', state: 'Valle'));
        await tester.pumpAndSettle();

        expect(fakes.syncEngine.callCount, 0);

        await tester.runAsync(() async {
          controller.add([ConnectivityResult.wifi]);
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await tester.pumpAndSettle();

        expect(fakes.syncEngine.callCount, greaterThanOrEqualTo(1));
        expect(find.byType(OfflineBanner), findsNothing);
        await controller.close();
      },
    );

    testWidgets(
      '75. Reconectar sin cambios pendientes NO dispara sincronización',
      (tester) async {
        final controller = _setConnectivity([ConnectivityResult.none]);
        late _Fakes fakes;
        await _pumpScreen(tester, _record(), onFakesReady: (f) => fakes = f);
        await tester.pumpAndSettle();

        controller.add([ConnectivityResult.wifi]);
        await tester.pumpAndSettle();

        expect(fakes.syncEngine.callCount, 0);
        await controller.close();
      },
    );

    testWidgets('76. Transición conectado → desconectado actualiza el banner', (
      tester,
    ) async {
      final controller = _setConnectivity([ConnectivityResult.wifi]);
      await _pumpScreen(tester, _record());
      await tester.pumpAndSettle();
      expect(find.byType(OfflineBanner), findsNothing);

      controller.add([ConnectivityResult.none]);
      await tester.pumpAndSettle();
      expect(find.byType(OfflineBanner), findsOneWidget);
      await controller.close();
    });
  });

  group('Estado del chip NFC y banner de chip desactualizado', () {
    testWidgets(
      '77. Chip marcado como sucio muestra el banner de actualización',
      (tester) async {
        final db = _FaultyLocalDatabase();
        await db.markChipsDirty('pid-001', patient: true, guardian: true);
        await _pumpScreen(tester, _record(), localDatabase: db);
        await tester.pumpAndSettle();
        expect(find.byType(NfcStaleBanner), findsOneWidget);
      },
    );

    testWidgets('78. Chip sucio pero en modo readOnly NO muestra el banner', (
      tester,
    ) async {
      final db = _FaultyLocalDatabase();
      await db.markChipsDirty('pid-001', patient: true, guardian: true);
      await _pumpScreen(tester, _record(), localDatabase: db, readOnly: true);
      await tester.pumpAndSettle();
      expect(find.byType(NfcStaleBanner), findsNothing);
    });

    testWidgets('79. Chip limpio no muestra el banner de actualización', (
      tester,
    ) async {
      await _pumpScreen(tester, _record());
      await tester.pumpAndSettle();
      expect(find.byType(NfcStaleBanner), findsNothing);
    });

    testWidgets('80. Fallo al cargar el estado del chip no rompe la pantalla', (
      tester,
    ) async {
      final db = _FaultyLocalDatabase()..throwOnGetChipStatus = true;
      await _pumpScreen(tester, _record(), localDatabase: db);
      await tester.pumpAndSettle();
      expect(find.byType(PatientProfileScreen), findsOneWidget);
      expect(find.byType(NfcStaleBanner), findsNothing);
    });

    testWidgets(
      '81. Editar con patientId vacío no marca ningún chip como sucio',
      (tester) async {
        final db = _FaultyLocalDatabase();
        await _pumpScreen(
          tester,
          PatientFullRecord(
            patientId: '',
            deviceUid: 'dev-001',
            patientInfo: _info(),
            guardianInfo: GuardianInfo(name: '', relationship: '', phone: ''),
            backgroundHistory: BackgroundHistory(),
          ),
          localDatabase: db,
        );
        await tester.pumpAndSettle();

        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onEditAddress();
        await tester.pumpAndSettle();
        tester
            .widget<EditAddressSheet>(find.byType(EditAddressSheet))
            .onConfirm(Address(city: 'Cali', state: 'Valle'));
        await tester.pumpAndSettle();

        expect(find.byType(NfcStaleBanner), findsNothing);
      },
    );
  });

  group('_updateNfcChips — actualización de chips vía banner', () {
    Future<_Fakes> pumpDirty(
      WidgetTester tester, {
      String? nfcKey,
      Duration? nfcKeyDelay,
      String locale = 'es',
    }) async {
      late _Fakes fakes;
      final db = _FaultyLocalDatabase();
      await db.markChipsDirty('pid-001', patient: true, guardian: true);
      await _pumpScreen(
        tester,
        _record(),
        localDatabase: db,
        nfcKey: nfcKey,
        nfcKeyDelay: nfcKeyDelay,
        locale: locale,
        onFakesReady: (f) => fakes = f,
      );
      await tester.pumpAndSettle();
      return fakes;
    }

    testWidgets('82. Sin clave NFC (vacía) muestra snackbar en español', (
      tester,
    ) async {
      await pumpDirty(tester, nfcKey: '');
      tester.widget<NfcStaleBanner>(find.byType(NfcStaleBanner)).onUpdate();
      await tester.pumpAndSettle();
      expect(
        find.text('No hay clave NFC disponible para grabar.'),
        findsOneWidget,
      );
    });

    testWidgets('83. Sin clave NFC (vacía) muestra snackbar en inglés', (
      tester,
    ) async {
      await pumpDirty(tester, nfcKey: '', locale: 'en');
      tester.widget<NfcStaleBanner>(find.byType(NfcStaleBanner)).onUpdate();
      await tester.pumpAndSettle();
      expect(find.text('No NFC key available to write.'), findsOneWidget);
    });

    testWidgets(
      '84. executeUpdateNfcChips exitoso limpia el chip y oculta el banner',
      (tester) async {
        final fakes = await pumpDirty(tester);
        PatientProfileScreen.executeUpdateNfcChipsImpl =
            ({
              required context,
              required record,
              required keyring,
              required patientChipDirty,
              required guardianChipDirty,
            }) async => true;

        tester.widget<NfcStaleBanner>(find.byType(NfcStaleBanner)).onUpdate();
        await tester.pumpAndSettle();

        expect(fakes.db.clearChipsDirtyCallCount, greaterThanOrEqualTo(1));
        expect(find.byType(NfcStaleBanner), findsNothing);
      },
    );

    testWidgets('85. executeUpdateNfcChips fallido conserva el banner', (
      tester,
    ) async {
      await pumpDirty(tester);
      PatientProfileScreen.executeUpdateNfcChipsImpl =
          ({
            required context,
            required record,
            required keyring,
            required patientChipDirty,
            required guardianChipDirty,
          }) async => false;

      tester.widget<NfcStaleBanner>(find.byType(NfcStaleBanner)).onUpdate();
      await tester.pumpAndSettle();

      expect(find.byType(NfcStaleBanner), findsOneWidget);
    });

    testWidgets(
      '86. Doble toque rápido en "Actualizar" sólo dispara una actualización',
      (tester) async {
        var callCount = 0;
        final gate = Completer<void>();
        await pumpDirty(tester);
        PatientProfileScreen.executeUpdateNfcChipsImpl =
            ({
              required context,
              required record,
              required keyring,
              required patientChipDirty,
              required guardianChipDirty,
            }) async {
              callCount++;
              await gate.future;
              return true;
            };

        final banner = tester.widget<NfcStaleBanner>(
          find.byType(NfcStaleBanner),
        );
        banner.onUpdate();
        await tester.pump();
        await tester.pump();

        banner.onUpdate();

        gate.complete();
        await tester.pumpAndSettle();

        expect(callCount, 1);
      },
    );
  });

  group('_reassignDevices — flujo de reasignación de dispositivo', () {
    testWidgets('87. Cancelar el diálogo no realiza ninguna acción', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), allowReassign: true);
      PatientProfileScreen.showReassignDeviceDialogImpl =
          (context, {required isEs, required hasG1, required hasG2}) async =>
              null;

      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onReassignDevice!();
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets(
      '88. Selección sin objetivos (caso límite) no realiza ninguna acción',
      (tester) async {
        var executeCalls = 0;
        await _pumpScreen(tester, _record(), allowReassign: true);
        PatientProfileScreen.showReassignDeviceDialogImpl =
            (context, {required isEs, required hasG1, required hasG2}) async =>
                const ReassignSelection(targets: [], reason: 'lost');
        PatientProfileScreen.executeReassignOneImpl =
            ({
              required context,
              required target,
              required record,
              required codec,
              required isEs,
              required showSnack,
            }) async {
              executeCalls++;
              return null;
            };

        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onReassignDevice!();
        await tester.pumpAndSettle();

        expect(executeCalls, 0);
      },
    );

    testWidgets(
      '89. Sin clave NFC tras confirmar el diálogo muestra snackbar',
      (tester) async {
        await _pumpScreen(tester, _record(), allowReassign: true, nfcKey: '');
        PatientProfileScreen.showReassignDeviceDialogImpl =
            (context, {required isEs, required hasG1, required hasG2}) async =>
                const ReassignSelection(
                  targets: [ReassignTarget.patient],
                  reason: 'lost',
                );

        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onReassignDevice!();
        await tester.pumpAndSettle();

        expect(
          find.text('No hay clave NFC disponible para grabar.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '90. Reasignación exitosa de un solo objetivo guarda y sincroniza',
      (tester) async {
        late _Fakes fakes;
        await _pumpScreen(
          tester,
          _record(),
          allowReassign: true,
          onFakesReady: (f) => fakes = f,
        );
        PatientProfileScreen.showReassignDeviceDialogImpl =
            (context, {required isEs, required hasG1, required hasG2}) async =>
                const ReassignSelection(
                  targets: [ReassignTarget.patient],
                  reason: 'lost',
                );
        PatientProfileScreen.executeReassignOneImpl =
            ({
              required context,
              required target,
              required record,
              required codec,
              required isEs,
              required showSnack,
            }) async => record.copyWith(deviceUid: 'dev-NEW');

        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );

        await tester.runAsync(() async {
          summary.onReassignDevice!();
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await _settleReassign(tester);
        // The guardian device still names the old patient device.
        expect(find.text('Actualizar los otros dispositivos'), findsOneWidget);
        await tester.tap(find.text('Más tarde'));
        await tester.pumpAndSettle();

        expect(fakes.db.savePatientCallCount, greaterThanOrEqualTo(1));
        expect(fakes.syncEngine.callCount, greaterThanOrEqualTo(1));
      },
    );

    testWidgets(
      '91. Reasignación exitosa de paciente + cuidador 1 (dos objetivos)',
      (tester) async {
        final calledTargets = <ReassignTarget>[];
        await _pumpScreen(tester, _record(), allowReassign: true);
        PatientProfileScreen.showReassignDeviceDialogImpl =
            (context, {required isEs, required hasG1, required hasG2}) async =>
                const ReassignSelection(
                  targets: [ReassignTarget.patient, ReassignTarget.guardian1],
                  reason: 'damaged',
                );
        PatientProfileScreen.executeReassignOneImpl =
            ({
              required context,
              required target,
              required record,
              required codec,
              required isEs,
              required showSnack,
            }) async {
              calledTargets.add(target);
              return record;
            };

        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onReassignDevice!();
        await tester.pumpAndSettle();

        expect(calledTargets, [
          ReassignTarget.patient,
          ReassignTarget.guardian1,
        ]);
      },
    );

    testWidgets(
      '92. Si el segundo objetivo falla, el ciclo corta pero conserva lo ya reasignado',
      (tester) async {
        var calls = 0;
        late _Fakes fakes;
        await _pumpScreen(
          tester,
          _record(),
          allowReassign: true,
          onFakesReady: (f) => fakes = f,
        );
        PatientProfileScreen.showReassignDeviceDialogImpl =
            (context, {required isEs, required hasG1, required hasG2}) async =>
                const ReassignSelection(
                  targets: [ReassignTarget.patient, ReassignTarget.guardian1],
                  reason: 'lost',
                );
        PatientProfileScreen.executeReassignOneImpl =
            ({
              required context,
              required target,
              required record,
              required codec,
              required isEs,
              required showSnack,
            }) async {
              calls++;
              if (target == ReassignTarget.patient) return record;
              return null;
            };

        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onReassignDevice!();
        await tester.pumpAndSettle();

        expect(calls, 2);
        expect(fakes.db.savePatientCallCount, greaterThanOrEqualTo(1));
      },
    );

    testWidgets('93. Si todos los objetivos fallan, no se guarda nada', (
      tester,
    ) async {
      late _Fakes fakes;
      await _pumpScreen(
        tester,
        _record(),
        allowReassign: true,
        onFakesReady: (f) => fakes = f,
      );
      PatientProfileScreen.showReassignDeviceDialogImpl =
          (context, {required isEs, required hasG1, required hasG2}) async =>
              const ReassignSelection(
                targets: [ReassignTarget.patient],
                reason: 'lost',
              );
      PatientProfileScreen.executeReassignOneImpl =
          ({
            required context,
            required target,
            required record,
            required codec,
            required isEs,
            required showSnack,
          }) async => null;

      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onReassignDevice!();
      await tester.pumpAndSettle();

      expect(fakes.db.savePatientCallCount, 0);
    });

    testWidgets(
      '94. Reasignación exitosa sin conexión no sincroniza pero sí notifica',
      (tester) async {
        final controller = _setConnectivity([ConnectivityResult.none]);
        late _Fakes fakes;
        await _pumpScreen(
          tester,
          _record(),
          allowReassign: true,
          onFakesReady: (f) => fakes = f,
        );
        await tester.pumpAndSettle();
        PatientProfileScreen.showReassignDeviceDialogImpl =
            (context, {required isEs, required hasG1, required hasG2}) async =>
                const ReassignSelection(
                  targets: [ReassignTarget.patient],
                  reason: 'lost',
                );
        PatientProfileScreen.executeReassignOneImpl =
            ({
              required context,
              required target,
              required record,
              required codec,
              required isEs,
              required showSnack,
            }) async => record;

        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onReassignDevice!();
        await tester.pumpAndSettle();

        expect(fakes.syncEngine.callCount, 0);
        await controller.close();
      },
    );

    testWidgets(
      '95. Fallo al guardar la reasignación muestra snackbar de error (ES)',
      (tester) async {
        final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
        await _pumpScreen(
          tester,
          _record(),
          allowReassign: true,
          localDatabase: db,
        );
        PatientProfileScreen.showReassignDeviceDialogImpl =
            (context, {required isEs, required hasG1, required hasG2}) async =>
                const ReassignSelection(
                  targets: [ReassignTarget.patient],
                  reason: 'lost',
                );
        PatientProfileScreen.executeReassignOneImpl =
            ({
              required context,
              required target,
              required record,
              required codec,
              required isEs,
              required showSnack,
            }) async => record;

        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onReassignDevice!();
        await tester.pumpAndSettle();

        expect(
          find.text('No se pudo guardar la reasignación.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '96. Fallo al guardar la reasignación muestra snackbar de error (EN)',
      (tester) async {
        final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
        await _pumpScreen(
          tester,
          _record(),
          allowReassign: true,
          localDatabase: db,
          locale: 'en',
        );
        PatientProfileScreen.showReassignDeviceDialogImpl =
            (context, {required isEs, required hasG1, required hasG2}) async =>
                const ReassignSelection(
                  targets: [ReassignTarget.patient],
                  reason: 'lost',
                );
        PatientProfileScreen.executeReassignOneImpl =
            ({
              required context,
              required target,
              required record,
              required codec,
              required isEs,
              required showSnack,
            }) async => record;

        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onReassignDevice!();
        await tester.pumpAndSettle();

        expect(find.text('Could not save the reassignment.'), findsOneWidget);
      },
    );
  });

  group('_saveAndPendingSync — guardado local y reintento', () {
    testWidgets('97. Guardado exitoso no muestra snackbar de error', (
      tester,
    ) async {
      await _pumpScreen(tester, _record());
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onEditAddress();
      await tester.pumpAndSettle();
      tester
          .widget<EditAddressSheet>(find.byType(EditAddressSheet))
          .onConfirm(Address(city: 'Cali', state: 'Valle'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('No se pudo guardar en el dispositivo'),
        findsNothing,
      );
    });

    testWidgets(
      '98. Guardado exitoso con conexión dispara sincronización silenciosa',
      (tester) async {
        late _Fakes fakes;

        await _pumpScreen(tester, _record(), onFakesReady: (f) => fakes = f);
        await tester.pumpAndSettle();

        final initialCalls = fakes.syncEngine.callCount;

        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onEditAddress();
        await tester.pumpAndSettle();

        final sheet = tester.widget<EditAddressSheet>(
          find.byType(EditAddressSheet),
        );
        sheet.onConfirm(
          Address(
            street: 'Calle Nueva 123',
            city: 'Medellín',
            state: 'Antioquia',
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        expect(fakes.syncEngine.callCount, greaterThan(initialCalls));
      },
    );

    testWidgets(
      '99. Fallo al guardar localmente muestra snackbar con acción Reintentar',
      (tester) async {
        final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
        await _pumpScreen(tester, _record(), localDatabase: db);
        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onEditAddress();
        await tester.pumpAndSettle();
        tester
            .widget<EditAddressSheet>(find.byType(EditAddressSheet))
            .onConfirm(Address(city: 'Cali', state: 'Valle'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('El cambio NO está a salvo'),
          findsOneWidget,
        );
        expect(find.byType(SnackBarAction), findsOneWidget);
      },
    );

    testWidgets(
      '100. Fallo al guardar localmente en inglés muestra el mensaje en inglés',
      (tester) async {
        final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
        await _pumpScreen(tester, _record(), localDatabase: db, locale: 'en');
        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onEditAddress();
        await tester.pumpAndSettle();
        tester
            .widget<EditAddressSheet>(find.byType(EditAddressSheet))
            .onConfirm(Address(city: 'Cali', state: 'Valle'));
        await tester.pumpAndSettle();

        expect(find.textContaining('is NOT safe'), findsOneWidget);
      },
    );

    testWidgets(
      '101. Tocar "Reintentar" vuelve a intentar el guardado y retira la marca de fallo',
      (tester) async {
        final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
        await _pumpScreen(tester, _record(), localDatabase: db);
        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onEditAddress();
        await tester.pumpAndSettle();
        tester
            .widget<EditAddressSheet>(find.byType(EditAddressSheet))
            .onConfirm(Address(city: 'Cali', state: 'Valle'));
        await tester.pumpAndSettle();

        db.throwOnSavePatient = false;
        final action = tester.widget<SnackBarAction>(
          find.byType(SnackBarAction),
        );
        action.onPressed();

        ScaffoldMessenger.of(
          tester.element(find.byType(PatientProfileScreen)),
        ).hideCurrentSnackBar();
        await tester.pumpAndSettle();

        expect(find.textContaining('El cambio NO está a salvo'), findsNothing);
      },
    );
  });

  group('_confirmExit — confirmación de salida tras un guardado fallido', () {
    testWidgets(
      '102. Muestra diálogo de confirmación si el último guardado falló',
      (tester) async {
        final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
        await _pumpScreen(tester, _record(), localDatabase: db);
        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onEditAddress();
        await tester.pumpAndSettle();
        tester
            .widget<EditAddressSheet>(find.byType(EditAddressSheet))
            .onConfirm(Address(city: 'Cali', state: 'Valle'));
        await tester.pumpAndSettle();

        final header = tester.widget<ProfileHeader>(find.byType(ProfileHeader));
        header.onBack();
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
      },
    );

    testWidgets(
      '103. "Cancelar" en el diálogo mantiene al usuario en la pantalla',
      (tester) async {
        final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
        await _pumpScreen(tester, _record(), localDatabase: db);
        final summary = tester.widget<ProfileTabSummary>(
          find.byType(ProfileTabSummary),
        );
        summary.onEditAddress();
        await tester.pumpAndSettle();
        tester
            .widget<EditAddressSheet>(find.byType(EditAddressSheet))
            .onConfirm(Address(city: 'Cali', state: 'Valle'));
        await tester.pumpAndSettle();

        final header = tester.widget<ProfileHeader>(find.byType(ProfileHeader));
        header.onBack();
        await tester.pumpAndSettle();

        final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
        (dialog.actions![0] as TextButton).onPressed!();
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(PatientProfileScreen), findsOneWidget);
      },
    );

    testWidgets('104. "Salir" en el diálogo abandona la pantalla', (
      tester,
    ) async {
      final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
      await _pumpScreen(tester, _record(), localDatabase: db);
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onEditAddress();
      await tester.pumpAndSettle();
      tester
          .widget<EditAddressSheet>(find.byType(EditAddressSheet))
          .onConfirm(Address(city: 'Cali', state: 'Valle'));
      await tester.pumpAndSettle();

      final header = tester.widget<ProfileHeader>(find.byType(ProfileHeader));
      header.onBack();
      await tester.pumpAndSettle();

      final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
      (dialog.actions![1] as TextButton).onPressed!();
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('Retroceso del sistema — confirmación tras un guardado fallido', () {
    const String warning =
        'El último cambio no pudo guardarse en el dispositivo. '
        'Si sale ahora se perderá.';

    testWidgets('con el último guardado fallido pregunta antes de salir y '
        '"Cancelar" deja el perfil abierto', (tester) async {
      final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
      await _pumpProfileOverReading(tester, localDatabase: db);
      await _saveAddress(tester);
      expect(find.textContaining('El cambio NO está a salvo'), findsOneWidget);

      await _pressSystemBack(tester);

      expect(find.text('Cambios sin guardar'), findsOneWidget);
      expect(find.text(warning), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Cancelar'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(PatientProfileScreen), findsOneWidget);
      expect(find.text('Lectura NFC'), findsNothing);
    });

    testWidgets('"Salir" deja el perfil y vuelve a la pantalla anterior, no '
        'al inicio', (tester) async {
      final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
      await _pumpProfileOverReading(tester, localDatabase: db);
      await _saveAddress(tester);

      await _pressSystemBack(tester);
      expect(find.text('Cambios sin guardar'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Salir'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(PatientProfileScreen), findsNothing);
      expect(find.text('Lectura NFC'), findsOneWidget);
    });

    testWidgets('el retroceso del sistema sobre el aviso lo cierra sin salir', (
      tester,
    ) async {
      final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
      await _pumpProfileOverReading(tester, localDatabase: db);
      await _saveAddress(tester);

      await _pressSystemBack(tester);
      expect(find.text('Cambios sin guardar'), findsOneWidget);
      await _pressSystemBack(tester);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(PatientProfileScreen), findsOneWidget);
    });

    testWidgets('una edición que no se guarda porque se perdió la sesión '
        'también pregunta antes de salir', (tester) async {
      late _Fakes fakes;
      final db = _FaultyLocalDatabase();
      await _pumpProfileOverReading(
        tester,
        localDatabase: db,
        onFakesReady: (f) => fakes = f,
      );
      fakes.auth.hasCurrentUser = false;

      await _saveAddress(tester);
      expect(
        find.text('Sesión no activa. Vuelva a iniciar sesión.'),
        findsOneWidget,
      );
      expect(db.savePatientCallCount, 0);

      await _pressSystemBack(tester);

      expect(find.text('Cambios sin guardar'), findsOneWidget);
    });

    testWidgets('sin guardado fallido sale a la pantalla anterior sin '
        'preguntar', (tester) async {
      final db = _FaultyLocalDatabase();
      await _pumpProfileOverReading(tester, localDatabase: db);
      await _saveAddress(tester);
      expect(find.textContaining('El cambio NO está a salvo'), findsNothing);

      await _pressSystemBack(tester);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(PatientProfileScreen), findsNothing);
      expect(find.text('Lectura NFC'), findsOneWidget);
    });
  });

  group('_lastSaveFailed — solo un guardado que funciona retira el aviso', () {
    testWidgets('sin conexión, una edición posterior que sí se guarda lo '
        'retira: el retroceso del sistema sale sin preguntar', (tester) async {
      // Offline, so no sync saves the draft again behind the edit's save.
      _setConnectivity([ConnectivityResult.none]);
      final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
      await _pumpProfileOverReading(tester, localDatabase: db);
      await _saveAddress(tester);
      db.throwOnSavePatient = false;
      await _saveAddress(tester, city: 'Palmira');

      await _pressSystemBack(tester);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(PatientProfileScreen), findsNothing);
      expect(find.text('Lectura NFC'), findsOneWidget);
    });

    testWidgets('un sync manual que guarda el borrador lo retira: la flecha '
        'vuelve a la pantalla anterior sin preguntar', (tester) async {
      final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
      await _pumpProfileOverReading(tester, localDatabase: db);
      await _saveAddress(tester);
      db.throwOnSavePatient = false;

      tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onSync!();
      await tester.pumpAndSettle();
      tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onBack();
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(PatientProfileScreen), findsNothing);
      expect(find.text('Lectura NFC'), findsOneWidget);
    });

    testWidgets('una reasignación que guarda el borrador lo retira', (
      tester,
    ) async {
      final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
      await _pumpProfileOverReading(
        tester,
        localDatabase: db,
        allowReassign: true,
      );
      await _saveAddress(tester);
      db.throwOnSavePatient = false;
      PatientProfileScreen.showReassignDeviceDialogImpl =
          (context, {required isEs, required hasG1, required hasG2}) async =>
              const ReassignSelection(
                targets: [ReassignTarget.patient],
                reason: 'lost',
              );
      PatientProfileScreen.executeReassignOneImpl =
          ({
            required context,
            required target,
            required record,
            required codec,
            required isEs,
            required showSnack,
          }) async => record.copyWith(deviceUid: 'dev-NEW');

      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      await tester.runAsync(() async {
        summary.onReassignDevice!();
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await _settleReassign(tester);
      // The guardian device still names the old patient device.
      await tester.tap(find.text('Más tarde'));
      await tester.pumpAndSettle();

      await _pressSystemBack(tester);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(PatientProfileScreen), findsNothing);
      expect(find.text('Lectura NFC'), findsOneWidget);
    });

    testWidgets('"Reintentar" sin sesión no guarda nada y no lo retira', (
      tester,
    ) async {
      late _Fakes fakes;
      final db = _FaultyLocalDatabase()..throwOnSavePatient = true;
      await _pumpProfileOverReading(
        tester,
        localDatabase: db,
        onFakesReady: (f) => fakes = f,
      );
      await _saveAddress(tester);
      fakes.auth.hasCurrentUser = false;

      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(
        find.text('Sesión no activa. Vuelva a iniciar sesión.'),
        findsOneWidget,
      );
      expect(db.savePatientCallCount, 1);

      await _pressSystemBack(tester);

      expect(find.text('Cambios sin guardar'), findsOneWidget);
    });
  });

  group('Confirmación de sheets — actualizan el draft y disparan guardado', () {
    testWidgets('105. Confirmar signos vitales actualiza el draft', (
      tester,
    ) async {
      await _pumpScreen(tester, _record());
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onEditVitalSigns();
      await tester.pumpAndSettle();
      tester
          .widget<EditVitalSignsSheet>(find.byType(EditVitalSignsSheet))
          .onConfirm(weight: 72.5, height: 171, bloodType: 'A+');
      await tester.pumpAndSettle();

      expect(find.textContaining('72.5'), findsWidgets);
    });

    testWidgets('106. Confirmar cuidador 1 actualiza el draft', (tester) async {
      await _pumpScreen(tester, _record());
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onEditGuardian(1);
      await tester.pumpAndSettle();
      tester
          .widget<EditGuardianSheet>(find.byType(EditGuardianSheet))
          .onConfirm(
            GuardianInfo(
              name: 'Nuevo Cuidador',
              relationship: '02',
              phone: '3111111111',
            ),
          );
      await tester.pumpAndSettle();

      expect(find.byType(ProfileTabSummary), findsOneWidget);
    });

    testWidgets('107. Confirmar cuidador 2 actualiza el draft', (tester) async {
      await _pumpScreen(tester, _record());
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onEditGuardian(2);
      await tester.pumpAndSettle();
      tester
          .widget<EditGuardianSheet>(find.byType(EditGuardianSheet))
          .onConfirm(
            GuardianInfo(
              name: 'Cuidador Dos Nuevo',
              relationship: '03',
              phone: '3222222222',
            ),
          );
      await tester.pumpAndSettle();

      expect(find.byType(ProfileTabSummary), findsOneWidget);
    });

    testWidgets('108. Confirmar antecedentes personales actualiza el draft', (
      tester,
    ) async {
      late _Fakes fakes;
      await _pumpScreen(tester, _record(), onFakesReady: (f) => fakes = f);
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenBackground();
      await tester.pumpAndSettle();
      final bg = tester.widget<BackgroundManageSheet>(
        find.byType(BackgroundManageSheet),
      );
      bg.onEditPersonal();
      await tester.pumpAndSettle();
      tester
          .widget<EditChronicPersonalSheet>(
            find.byType(EditChronicPersonalSheet),
          )
          .onConfirm('Sin antecedentes personales relevantes');
      await tester.pumpAndSettle();
      expect(fakes.db.savePatientCallCount, greaterThanOrEqualTo(1));
    });

    testWidgets('109. Agregar condición crónica desde antecedentes', (
      tester,
    ) async {
      late _Fakes fakes;
      await _pumpScreen(tester, _record(), onFakesReady: (f) => fakes = f);
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenBackground();
      await tester.pumpAndSettle();
      final bg = tester.widget<BackgroundManageSheet>(
        find.byType(BackgroundManageSheet),
      );
      bg.onAddChronic();
      await tester.pumpAndSettle();
      tester
          .widget<AddChronicConditionSheet>(
            find.byType(AddChronicConditionSheet),
          )
          .onAdd(ChronicConditionItem(chronicDescription: 'Asma'));
      await tester.pumpAndSettle();
      expect(fakes.db.savePatientCallCount, greaterThanOrEqualTo(1));
    });

    testWidgets('110. Eliminar condición crónica desde antecedentes', (
      tester,
    ) async {
      late _Fakes fakes;
      await _pumpScreen(
        tester,
        _record(
          background: BackgroundHistory(
            chronicConditions: [
              ChronicConditionItem(chronicDescription: 'HTA'),
            ],
          ),
        ),
        onFakesReady: (f) => fakes = f,
      );
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenBackground();
      await tester.pumpAndSettle();
      tester
          .widget<BackgroundManageSheet>(find.byType(BackgroundManageSheet))
          .onRemoveChronic(0);
      await tester.pumpAndSettle();
      expect(fakes.db.savePatientCallCount, greaterThanOrEqualTo(1));
    });

    testWidgets('111. Agregar medicamento desde antecedentes', (tester) async {
      late _Fakes fakes;
      await _pumpScreen(tester, _record(), onFakesReady: (f) => fakes = f);
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenBackground();
      await tester.pumpAndSettle();
      tester
          .widget<BackgroundManageSheet>(find.byType(BackgroundManageSheet))
          .onAddMedication();
      await tester.pumpAndSettle();
      tester
          .widget<AddMedicationSheet>(find.byType(AddMedicationSheet))
          .onAdd(
            MedicationStatementItem(
              medicationName: 'Ibuprofeno',
              status: 'active',
            ),
          );
      await tester.pumpAndSettle();
      expect(fakes.db.savePatientCallCount, greaterThanOrEqualTo(1));
    });

    testWidgets('112. Eliminar medicamento desde antecedentes', (tester) async {
      late _Fakes fakes;
      await _pumpScreen(
        tester,
        _record(
          background: BackgroundHistory(
            medications: [
              MedicationStatementItem(
                medicationName: 'Metformina',
                status: 'active',
              ),
            ],
          ),
        ),
        onFakesReady: (f) => fakes = f,
      );
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenBackground();
      await tester.pumpAndSettle();
      tester
          .widget<BackgroundManageSheet>(find.byType(BackgroundManageSheet))
          .onRemoveMedication(0);
      await tester.pumpAndSettle();
      expect(fakes.db.savePatientCallCount, greaterThanOrEqualTo(1));
    });

    testWidgets('113. Agregar antecedente familiar', (tester) async {
      late _Fakes fakes;
      await _pumpScreen(tester, _record(), onFakesReady: (f) => fakes = f);
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenBackground();
      await tester.pumpAndSettle();
      tester
          .widget<BackgroundManageSheet>(find.byType(BackgroundManageSheet))
          .onAddFamily();
      await tester.pumpAndSettle();
      tester
          .widget<AddFamilyHistorySheet>(find.byType(AddFamilyHistorySheet))
          .onAdd(
            FamilyHistoryItem(
              conditionDescription: 'Hipertensión',
              relationship: '01',
            ),
          );
      await tester.pumpAndSettle();
      expect(fakes.db.savePatientCallCount, greaterThanOrEqualTo(1));
    });

    testWidgets('114. Eliminar antecedente familiar', (tester) async {
      late _Fakes fakes;
      await _pumpScreen(
        tester,
        _record(
          background: BackgroundHistory(
            familyHistory: [
              FamilyHistoryItem(
                conditionDescription: 'Diabetes',
                relationship: '01',
              ),
            ],
          ),
        ),
        onFakesReady: (f) => fakes = f,
      );
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenBackground();
      await tester.pumpAndSettle();
      tester
          .widget<BackgroundManageSheet>(find.byType(BackgroundManageSheet))
          .onRemoveFamily(0);
      await tester.pumpAndSettle();
      expect(fakes.db.savePatientCallCount, greaterThanOrEqualTo(1));
    });

    testWidgets('115. Agregar alergia desde el modal de alergias', (
      tester,
    ) async {
      late _Fakes fakes;
      await _pumpScreen(tester, _record(), onFakesReady: (f) => fakes = f);
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenAllergies();
      await tester.pumpAndSettle();
      tester
          .widget<AllergiesManageSheet>(find.byType(AllergiesManageSheet))
          .onAdd();
      await tester.pumpAndSettle();
      tester
          .widget<AddAllergySheet>(find.byType(AddAllergySheet))
          .onAdd(AllergyInfo(category: '02', allergen: 'Maní'));
      await tester.pumpAndSettle();
      expect(fakes.db.savePatientCallCount, greaterThanOrEqualTo(1));
    });

    testWidgets('116. Eliminar alergia desde el modal de alergias', (
      tester,
    ) async {
      late _Fakes fakes;
      await _pumpScreen(
        tester,
        _record(
          allergies: [AllergyInfo(allergen: 'Aspirina', category: '01')],
        ),
        onFakesReady: (f) => fakes = f,
      );
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onOpenAllergies();
      await tester.pumpAndSettle();
      tester
          .widget<AllergiesManageSheet>(find.byType(AllergiesManageSheet))
          .onRemove(0);
      await tester.pumpAndSettle();
      expect(fakes.db.savePatientCallCount, greaterThanOrEqualTo(1));
    });
  });

  group('Quitar un dato clínico se puede deshacer', () {
    final AllergyInfo penicillin = AllergyInfo(
      allergen: 'Penicilina',
      category: '01',
      reaction: 'Anafilaxia',
    );
    final AllergyInfo latex = AllergyInfo(allergen: 'Látex', category: '04');

    Future<void> removeFirstAllergy(WidgetTester tester) async {
      tester
          .widget<ProfileTabSummary>(find.byType(ProfileTabSummary))
          .onOpenAllergies();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quitar Penicilina'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quitar'));
      await tester.pumpAndSettle();
    }

    List<AllergyInfo> shown(WidgetTester tester) => tester
        .widget<ProfileTabSummary>(find.byType(ProfileTabSummary))
        .draft
        .allergies;

    testWidgets('«Deshacer» repone la alergia en su sitio y la guarda', (
      tester,
    ) async {
      late _Fakes fakes;
      await _pumpScreen(
        tester,
        _record(allergies: [penicillin, latex]),
        onFakesReady: (f) => fakes = f,
      );
      await removeFirstAllergy(tester);
      expect(shown(tester).map((a) => a.allergen), ['Látex']);
      expect(find.text('Se quitó «Penicilina».'), findsOneWidget);
      final int saves = fakes.db.savePatientCallCount;

      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();

      expect(shown(tester).map((a) => a.allergen), ['Penicilina', 'Látex']);
      expect(shown(tester).first.reaction, 'Anafilaxia');
      expect(fakes.db.savePatientCallCount, greaterThan(saves));
    });

    testWidgets('el aviso de deshacer no sobrevive al perfil', (tester) async {
      await _pumpScreen(tester, _record(allergies: [penicillin]));
      await removeFirstAllergy(tester);
      expect(find.text('Deshacer'), findsOneWidget);

      Navigator.of(tester.element(find.byType(PatientProfileScreen)))
          .pushReplacement(
            MaterialPageRoute<void>(builder: (_) => const Scaffold()),
          )
          .ignore();
      await tester.pumpAndSettle();

      expect(find.byType(PatientProfileScreen), findsNothing);
      expect(find.text('Deshacer'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'al añadir un medicamento desde el perfil avisa de la alergia',
      (tester) async {
        await _pumpScreen(tester, _record(allergies: [penicillin, latex]));
        tester
            .widget<ProfileTabSummary>(find.byType(ProfileTabSummary))
            .onOpenBackground();
        await tester.pumpAndSettle();
        tester
            .widget<BackgroundManageSheet>(find.byType(BackgroundManageSheet))
            .onAddMedication();
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(AddMedicationSheet),
            matching: find.textContaining('Penicilina'),
          ),
          findsOneWidget,
        );
      },
    );
  });

  group('Navegación a agregar consulta / vacuna', () {
    testWidgets(
      '117. Agregar consulta exitosamente actualiza el historial médico',
      (tester) async {
        await _pumpScreen(tester, _record(), role: UserRole.doctor);
        await tester.tap(find.textContaining('Consultas'));
        await tester.pumpAndSettle();

        final tab = tester.widget<ProfileTabConsultations>(
          find.byType(ProfileTabConsultations),
        );
        tab.onAdd();
        await tester.pumpAndSettle();
        expect(find.byType(AddConsultationScreen), findsOneWidget);

        Navigator.of(
          tester.element(find.byType(AddConsultationScreen)),
        ).pop(MedicalHistoryItem(startDateTime: '2026-01-01T00:00:00'));
        await tester.pumpAndSettle();

        expect(find.byType(AddConsultationScreen), findsNothing);
      },
    );

    testWidgets('118. Rol sin permiso para agregar consulta muestra snackbar', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), role: UserRole.nurse);
      await tester.tap(find.textContaining('Consultas'));
      await tester.pumpAndSettle();

      final tab = tester.widget<ProfileTabConsultations>(
        find.byType(ProfileTabConsultations),
      );
      tab.onAdd();
      await tester.pumpAndSettle();

      expect(find.byType(AddConsultationScreen), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('119. Agregar vacuna(s) exitosamente actualiza el registro', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), role: UserRole.nurse);
      await tester.tap(find.textContaining('Vacunas'));
      await tester.pumpAndSettle();

      final tab = tester.widget<ProfileTabVaccines>(
        find.byType(ProfileTabVaccines),
      );
      tab.onAdd();
      await tester.pumpAndSettle();
      expect(find.byType(AddVaccineScreen), findsOneWidget);

      Navigator.of(tester.element(find.byType(AddVaccineScreen))).pop([
        VaccinationRecordItem(
          date: '2026',
          vaccineName: 'BCG',
          vaccineCode: 'BCG',
          dose: 1,
          administratedBy: 'Enfermera',
          administratedAt: '2026',
        ),
      ]);
      await tester.pumpAndSettle();

      expect(find.byType(AddVaccineScreen), findsNothing);
    });

    testWidgets('120. Cancelar la pantalla de agregar vacuna no agrega nada', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), role: UserRole.nurse);
      await tester.tap(find.textContaining('Vacunas'));
      await tester.pumpAndSettle();

      final tab = tester.widget<ProfileTabVaccines>(
        find.byType(ProfileTabVaccines),
      );
      tab.onAdd();
      await tester.pumpAndSettle();

      Navigator.of(tester.element(find.byType(AddVaccineScreen))).pop(null);
      await tester.pumpAndSettle();

      expect(find.byType(AddVaccineScreen), findsNothing);
    });

    testWidgets('121. readOnly impide navegar a agregar consulta o vacuna', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), readOnly: true);
      await tester.tap(find.textContaining('Consultas'));
      await tester.pumpAndSettle();

      final consultTab = tester.widget<ProfileTabConsultations>(
        find.byType(ProfileTabConsultations),
      );
      consultTab.onAdd();
      await tester.pumpAndSettle();
      expect(find.byType(AddConsultationScreen), findsNothing);

      await tester.tap(find.textContaining('Vacunas'));
      await tester.pumpAndSettle();

      final vaccineTab = tester.widget<ProfileTabVaccines>(
        find.byType(ProfileTabVaccines),
      );
      vaccineTab.onAdd();
      await tester.pumpAndSettle();
      expect(find.byType(AddVaccineScreen), findsNothing);
    });
  });

  group('ProfileHeader — spinner de sincronización (isSyncing)', () {
    testWidgets(
      '122. Antes de sincronizar: ícono de sync visible, botón habilitado, '
      'semántica enabled: true',
      (tester) async {
        final engine = _DelayedFakeSyncEngine();
        await _pumpScreen(tester, _record(), syncEng: engine);

        final header = tester.widget<ProfileHeader>(find.byType(ProfileHeader));
        expect(header.isSyncing, isFalse);

        expect(find.byIcon(Icons.sync_rounded), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);

        final semantics = tester.widget<Semantics>(
          find.byWidgetPredicate(
            (w) =>
                w is Semantics &&
                w.properties.label?.contains('Sincronizar') == true,
          ),
        );
        expect(semantics.properties.enabled, isTrue);

        final syncButton = tester.widget<IconButton>(
          find.descendant(
            of: find.byWidgetPredicate(
              (w) =>
                  w is Semantics &&
                  w.properties.label?.contains('Sincronizar') == true,
            ),
            matching: find.byType(IconButton),
          ),
        );
        expect(syncButton.onPressed, isNotNull);
      },
    );

    testWidgets('123. Mientras isSyncing es true: spinner visible, botón '
        'deshabilitado, semántica enabled: false', (tester) async {
      final engine = _DelayedFakeSyncEngine();
      await _pumpScreen(tester, _record(), syncEng: engine);

      final headerBefore = tester.widget<ProfileHeader>(
        find.byType(ProfileHeader),
      );
      headerBefore.onSync!();
      await tester.pump();

      final headerDuring = tester.widget<ProfileHeader>(
        find.byType(ProfileHeader),
      );
      expect(headerDuring.isSyncing, isTrue);

      expect(find.byIcon(Icons.sync_rounded), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsWidgets);

      final semantics = tester.widget<Semantics>(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.label?.contains('Sincronizar') == true,
        ),
      );
      expect(semantics.properties.enabled, isFalse);

      final syncButton = tester.widget<IconButton>(
        find.descendant(
          of: find.byWidgetPredicate(
            (w) =>
                w is Semantics &&
                w.properties.label?.contains('Sincronizar') == true,
          ),
          matching: find.byType(IconButton),
        ),
      );
      expect(syncButton.onPressed, isNull);

      engine.complete();
      await tester.pumpAndSettle();
    });

    testWidgets(
      '124. Una segunda pulsación mientras sincroniza no dispara otro '
      'syncAll (botón deshabilitado ⇒ callback nunca se invoca de nuevo)',
      (tester) async {
        final engine = _DelayedFakeSyncEngine();
        await _pumpScreen(tester, _record(), syncEng: engine);

        final header = tester.widget<ProfileHeader>(find.byType(ProfileHeader));
        header.onSync!();
        await tester.pump();
        expect(engine.callCount, 1);

        final syncButtonFinder = find.descendant(
          of: find.byWidgetPredicate(
            (w) =>
                w is Semantics &&
                w.properties.label?.contains('Sincronizar') == true,
          ),
          matching: find.byType(IconButton),
        );
        await tester.tap(syncButtonFinder, warnIfMissed: false);
        await tester.pump();

        expect(engine.callCount, 1);

        engine.complete();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      '125. Al completar la sincronización, isSyncing vuelve a false y el '
      'ícono de sync reaparece',
      (tester) async {
        final engine = _DelayedFakeSyncEngine();
        await _pumpScreen(tester, _record(), syncEng: engine);

        final header = tester.widget<ProfileHeader>(find.byType(ProfileHeader));
        header.onSync!();
        await tester.pump();
        expect(
          tester.widget<ProfileHeader>(find.byType(ProfileHeader)).isSyncing,
          isTrue,
        );

        engine.complete();
        await tester.pumpAndSettle();

        final headerAfter = tester.widget<ProfileHeader>(
          find.byType(ProfileHeader),
        );
        expect(headerAfter.isSyncing, isFalse);
        expect(find.byIcon(Icons.sync_rounded), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      },
    );
  });

  group('_reassignDevices — keyring NFC inválido', () {
    Future<void> triggerReassign(WidgetTester tester) async {
      PatientProfileScreen.showReassignDeviceDialogImpl =
          (context, {required isEs, required hasG1, required hasG2}) async =>
              const ReassignSelection(
                targets: [ReassignTarget.patient],
                reason: 'lost',
              );
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onReassignDevice!();
      await tester.pumpAndSettle();
    }

    testWidgets(
      '131. Keyring inválido (codec falla) muestra snackbar de error en español',
      (tester) async {
        var executeCalls = 0;
        await _pumpScreen(
          tester,
          _record(),
          allowReassign: true,
          nfcKeyring: _BrokenKeyring(),
        );
        PatientProfileScreen.executeReassignOneImpl =
            ({
              required context,
              required target,
              required record,
              required codec,
              required isEs,
              required showSnack,
            }) async {
              executeCalls++;
              return null;
            };

        await triggerReassign(tester);

        expect(
          find.text('La clave NFC no es válida. Contacte al administrador.'),
          findsOneWidget,
        );
        expect(executeCalls, 0);
      },
    );

    testWidgets('132. Keyring inválido muestra el snackbar en inglés', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        _record(),
        allowReassign: true,
        locale: 'en',
        nfcKeyring: _BrokenKeyring(),
      );

      await triggerReassign(tester);

      expect(
        find.text('The NFC key is invalid. Contact your administrator.'),
        findsOneWidget,
      );
    });

    testWidgets(
      '133. Keyring inválido no guarda nada ni deja el botón bloqueado',
      (tester) async {
        late _Fakes fakes;
        await _pumpScreen(
          tester,
          _record(),
          allowReassign: true,
          nfcKeyring: _BrokenKeyring(),
          onFakesReady: (f) => fakes = f,
        );

        await triggerReassign(tester);

        expect(fakes.db.savePatientCallCount, 0);
        expect(fakes.db.clearChipsDirtyCallCount, 0);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      },
    );
  });

  group('_saveAndPendingSync — restauración de sesión en memoria', () {
    Future<void> editAddress(WidgetTester tester) async {
      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      summary.onEditAddress();
      await tester.pumpAndSettle();
      tester
          .widget<EditAddressSheet>(find.byType(EditAddressSheet))
          .onConfirm(Address(city: 'Cali', state: 'Valle'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      '134. Sin currentUser pero restoreSession devuelve usuario: guarda con '
      'el usuario restaurado',
      (tester) async {
        late _Fakes fakes;
        await _pumpScreen(
          tester,
          _record(),
          hasCurrentUser: false,
          restoredUser: UserSession(
            id: 'u-restored',
            email: 'restored@example.com',
            fullName: 'Restored User',
            role: UserRole.doctor,
            organizationId: 'org-restored',
          ),
          onFakesReady: (f) => fakes = f,
        );

        await editAddress(tester);

        expect(fakes.auth.restoreSessionCallCount, 1);
        expect(fakes.db.savePatientCallCount, greaterThanOrEqualTo(1));
        expect(fakes.db.savedOwnerUserIds.first, 'u-restored');
        expect(
          find.text('Sesión no activa. Vuelva a iniciar sesión.'),
          findsNothing,
        );
      },
    );

    testWidgets(
      '135. Sin currentUser y restoreSession devuelve null: snackbar de '
      'sesión no activa y no guarda',
      (tester) async {
        late _Fakes fakes;
        await _pumpScreen(
          tester,
          _record(),
          hasCurrentUser: false,
          restoredUser: null,
          onFakesReady: (f) => fakes = f,
        );

        await editAddress(tester);

        expect(fakes.auth.restoreSessionCallCount, 1);
        expect(
          find.text('Sesión no activa. Vuelva a iniciar sesión.'),
          findsOneWidget,
        );
        expect(fakes.db.savePatientCallCount, 0);
        expect(fakes.syncEngine.callCount, 0);
      },
    );
  });

  group('_sync — manejo sin conexión y fallos de sincronización', () {
    testWidgets(
      '136. Sync manual sin conexión muestra snackbar naranja en español y '
      'no llama a syncAll',
      (tester) async {
        final controller = _setConnectivity([ConnectivityResult.none]);
        late _Fakes fakes;
        await _pumpScreen(tester, _record(), onFakesReady: (f) => fakes = f);
        await tester.pumpAndSettle();

        tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onSync!();
        await tester.pumpAndSettle();

        expect(
          find.text('Sin conexión. Se sincronizará al reconectar.'),
          findsOneWidget,
        );
        final snack = tester.widget<SnackBar>(find.byType(SnackBar));
        expect(snack.backgroundColor, Colors.orange.shade800);
        expect(fakes.syncEngine.callCount, 0);
        expect(fakes.db.savePatientCallCount, 0);
        await controller.close();
      },
    );

    testWidgets('137. Sync manual sin conexión muestra el mensaje en inglés', (
      tester,
    ) async {
      final controller = _setConnectivity([ConnectivityResult.none]);
      await _pumpScreen(tester, _record(), locale: 'en');
      await tester.pumpAndSettle();

      tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onSync!();
      await tester.pumpAndSettle();

      expect(
        find.text('Offline. It will sync once reconnected.'),
        findsOneWidget,
      );
      await controller.close();
    });

    testWidgets(
      '138. Sync manual que lanza excepción muestra "Fallo al sincronizar." y '
      'libera el spinner',
      (tester) async {
        late _Fakes fakes;
        await _pumpScreen(
          tester,
          _record(),
          syncShouldThrow: true,
          onFakesReady: (f) => fakes = f,
        );
        await tester.pumpAndSettle();

        tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onSync!();
        await tester.pumpAndSettle();

        expect(fakes.syncEngine.callCount, 1);
        expect(find.text('Fallo al sincronizar.'), findsOneWidget);
        final snack = tester.widget<SnackBar>(find.byType(SnackBar));
        expect(snack.backgroundColor, isNot(Colors.orange.shade800));
        expect(
          tester.widget<ProfileHeader>(find.byType(ProfileHeader)).isSyncing,
          isFalse,
        );
        expect(find.byIcon(Icons.sync_rounded), findsOneWidget);
      },
    );

    testWidgets('139. Sync manual que lanza excepción en inglés', (
      tester,
    ) async {
      await _pumpScreen(tester, _record(), syncShouldThrow: true, locale: 'en');
      await tester.pumpAndSettle();

      tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onSync!();
      await tester.pumpAndSettle();

      expect(find.text('Sync failed.'), findsOneWidget);
    });

    testWidgets(
      '140. Sync silencioso que lanza excepción (tras guardar) no muestra '
      'snackbar de fallo',
      (tester) async {
        late _Fakes fakes;
        await _pumpScreen(
          tester,
          _record(),
          syncShouldThrow: true,
          onFakesReady: (f) => fakes = f,
        );
        await tester.pumpAndSettle();

        tester
            .widget<ProfileTabSummary>(find.byType(ProfileTabSummary))
            .onEditAddress();
        await tester.pumpAndSettle();
        tester
            .widget<EditAddressSheet>(find.byType(EditAddressSheet))
            .onConfirm(Address(city: 'Cali', state: 'Valle'));
        await tester.pumpAndSettle();

        expect(fakes.syncEngine.callCount, greaterThanOrEqualTo(1));
        expect(find.text('Fallo al sincronizar.'), findsNothing);
        expect(find.textContaining('El cambio NO está a salvo'), findsNothing);
      },
    );

    testWidgets(
      '141. Si la pantalla se desmonta mientras syncAll falla, no lanza '
      'errores',
      (tester) async {
        final engine = _DelayedFakeSyncEngine();
        await _pumpScreen(tester, _record(), syncEng: engine);

        tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onSync!();
        await tester.pump();
        expect(engine.callCount, 1);

        await tester.pumpWidget(const SizedBox());
        engine.fail();
        await tester.pump();

        expect(tester.takeException(), isNull);
      },
    );
  });
  group('Versión del registro y conflicts tras un sync', () {
    Map<String, dynamic> stored(_FaultyLocalDatabase db) =>
        jsonDecode(db._memoryStore['patient_pid-001']!) as Map<String, dynamic>;

    /// The copy the engine would send: what the profile last saved.
    PatientFullRecord sentFrom(_FaultyLocalDatabase db) =>
        PatientFullRecord.fromJson(stored(db));

    Future<void> addAllergy(WidgetTester tester, String allergen) async {
      tester
          .widget<ProfileTabSummary>(find.byType(ProfileTabSummary))
          .onOpenAllergies();
      await tester.pumpAndSettle();
      tester
          .widget<AllergiesManageSheet>(find.byType(AllergiesManageSheet))
          .onAdd();
      await tester.pumpAndSettle();
      tester
          .widget<AddAllergySheet>(find.byType(AddAllergySheet))
          .onAdd(AllergyInfo(category: '02', allergen: allergen));
      Navigator.of(tester.element(find.byType(AddAllergySheet))).pop();
      await tester.pumpAndSettle();
    }

    Future<_Fakes> pump(
      WidgetTester tester,
      _AnnouncingSyncEngine engine, {
      PatientFullRecord? patient,
      bool offline = false,
      _FaultyLocalDatabase? db,
    }) async {
      late _Fakes fakes;
      await _pumpScreen(
        tester,
        patient ?? _record().copyWith(recordVersion: 4),
        syncEng: engine,
        offline: offline,
        localDatabase: db,
        onFakesReady: (f) => fakes = f,
      );
      await tester.pumpAndSettle();
      return fakes;
    }

    testWidgets('la edición siguiente se envía sobre la versión que devolvió '
        'el sync', (tester) async {
      final engine = _AnnouncingSyncEngine();
      final fakes = await pump(tester, engine);
      engine.onSyncAll = () => RecordSyncResult(
        patientId: 'pid-001',
        sent: sentFrom(fakes.db),
        recordVersion: 5,
      );

      await addAllergy(tester, 'Maní');
      expect(stored(fakes.db)['baseVersion'], 4);

      await addAllergy(tester, 'Polen');
      expect(stored(fakes.db)['baseVersion'], 5);
    });

    testWidgets('una edición hecha mientras el sync estaba en vuelo se '
        'vuelve a guardar sobre la versión nueva', (tester) async {
      final engine = _AnnouncingSyncEngine();
      final fakes = await pump(tester, engine);

      // El sync queda realmente en vuelo: no termina (ni resetea el borrador
      // como "sincronizado") hasta que se libere la compuerta.
      engine.gate = Completer<void>();

      await addAllergy(tester, 'Maní');
      final PatientFullRecord inFlight = sentFrom(fakes.db);
      await addAllergy(tester, 'Polen');
      expect(stored(fakes.db)['baseVersion'], 4);

      // Emitir el resultado del sync en vuelo y permitir el procesamiento de la microtarea
      engine.results.add(
        RecordSyncResult(
          patientId: 'pid-001',
          sent: inFlight,
          recordVersion: 5,
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(stored(fakes.db)['baseVersion'], 5);
      expect(stored(fakes.db)['allergies'], hasLength(2));

      engine.gate!.complete();
      await tester.pumpAndSettle();
      await engine.results.close();
    });

    testWidgets('un resultado de otro paciente no cambia nada', (tester) async {
      final engine = _AnnouncingSyncEngine();
      final fakes = await pump(tester, engine);
      await addAllergy(tester, 'Maní');
      final int savesBefore = fakes.db.savePatientCallCount;

      engine.results.add(
        RecordSyncResult(
          patientId: 'otro',
          sent: _record().copyWith(patientId: 'otro'),
          recordVersion: 9,
          conflicts: const <String>['stale_payload_base_version'],
        ),
      );
      await tester.pumpAndSettle();

      expect(fakes.db.savePatientCallCount, savesBefore);
      expect(find.byType(SyncConflictBanner), findsOneWidget);
      expect(
        find.text('El servidor no aplicó todos los cambios'),
        findsNothing,
      );
    });

    testWidgets('con conflicts y registro del servidor, muestra ese registro '
        'y pide actualizar los chips', (tester) async {
      final engine = _AnnouncingSyncEngine();
      final db = _FaultyLocalDatabase();
      await db.markChipsDirty('pid-001', patient: true, guardian: true);
      final fakes = await pump(tester, engine, db: db);
      final PatientFullRecord sent = PatientFullRecord.fromJson(
        _record().copyWith(recordVersion: 4).toJson(),
      );
      await fakes.db.addSyncNotice(
        patientId: 'pid-001',
        patientName: 'Juan Pérez',
        codes: const <String>['stale_payload_base_version'],
      );

      engine.results.add(
        RecordSyncResult(
          patientId: 'pid-001',
          sent: sent,
          recordVersion: 7,
          conflicts: const <String>['stale_payload_base_version'],
          serverRecord: _record(
            allergies: [AllergyInfo(category: '01', allergen: 'Penicilina')],
          ).copyWith(recordVersion: 7),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Penicilina'), findsWidgets);
      expect(
        find.text('El servidor no aplicó todos los cambios'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Lo que ve es la versión del servidor'),
        findsOneWidget,
      );
      expect(find.byType(NfcStaleBanner), findsOneWidget);

      await addAllergy(tester, 'Maní');
      expect(stored(fakes.db)['baseVersion'], 7);
    });

    testWidgets('con conflicts sin registro del servidor, pide escanear de '
        'nuevo y no ofrece grabar los chips con la copia vieja', (
      tester,
    ) async {
      final engine = _AnnouncingSyncEngine();
      final db = _FaultyLocalDatabase();
      await db.markChipsDirty('pid-001', patient: true, guardian: true);
      final fakes = await pump(tester, engine, db: db);
      expect(find.byType(NfcStaleBanner), findsOneWidget);
      await fakes.db.addSyncNotice(
        patientId: 'pid-001',
        patientName: 'Juan Pérez',
        codes: const <String>['visit_edit_not_applied:enc-1'],
      );

      engine.results.add(
        RecordSyncResult(
          patientId: 'pid-001',
          sent: PatientFullRecord.fromJson(
            _record().copyWith(recordVersion: 4).toJson(),
          ),
          recordVersion: 7,
          conflicts: const <String>['visit_edit_not_applied:enc-1'],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('La corrección de una consulta ya registrada NO'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Escanee de nuevo el dispositivo del paciente'),
        findsOneWidget,
      );
      expect(find.byType(NfcStaleBanner), findsNothing);

      // The copy keeps its old base: what is edited next is merged.
      await addAllergy(tester, 'Maní');
      expect(stored(fakes.db)['baseVersion'], 4);
    });

    testWidgets('Entendido descarta el aviso también en la cola', (
      tester,
    ) async {
      final db = _FaultyLocalDatabase();
      await db.addSyncNotice(
        patientId: 'pid-001',
        patientName: 'Juan Pérez',
        codes: const <String>['stale_payload_retired_device_uid'],
      );
      await _pumpScreen(
        tester,
        _record(),
        localDatabase: db,
        syncEng: _AnnouncingSyncEngine(),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('dispositivo ya retirado'), findsOneWidget);

      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();

      expect(find.textContaining('dispositivo ya retirado'), findsNothing);
      expect(await db.getSyncNotices(), isEmpty);
    });

    testWidgets('un sync manual con conflicts no muestra "cambios guardados"', (
      tester,
    ) async {
      final engine = _AnnouncingSyncEngine();
      final fakes = await pump(tester, engine);

      final messenger = ScaffoldMessenger.of(
        tester.element(find.byType(PatientProfileScreen)),
      );
      messenger.clearSnackBars();
      await tester.pumpAndSettle();

      engine.onSyncAll = () => RecordSyncResult(
        patientId: 'pid-001',
        sent: sentFrom(fakes.db),
        recordVersion: 7,
        conflicts: const <String>['stale_payload_base_version'],
      );

      tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onSync!();
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('un sync manual sin conflicts sí muestra "cambios guardados"', (
      tester,
    ) async {
      final engine = _AnnouncingSyncEngine();
      final fakes = await pump(tester, engine);
      engine.onSyncAll = () => RecordSyncResult(
        patientId: 'pid-001',
        sent: sentFrom(fakes.db),
        recordVersion: 5,
      );

      tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onSync!();
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(stored(fakes.db)['baseVersion'], 4);
      await addAllergy(tester, 'Maní');
      expect(stored(fakes.db)['baseVersion'], 5);
    });

    testWidgets('tras reasignar, el borrador es el registro reasignado: su '
        'sync no lo re-guarda con el dispositivo viejo', (tester) async {
      final engine = _AnnouncingSyncEngine();
      late _Fakes fakes;
      await _pumpScreen(
        tester,
        _record().copyWith(recordVersion: 4),
        allowReassign: true,
        syncEng: engine,
        onFakesReady: (f) => fakes = f,
      );
      PatientProfileScreen.showReassignDeviceDialogImpl =
          (context, {required isEs, required hasG1, required hasG2}) async =>
              const ReassignSelection(
                targets: [ReassignTarget.patient],
                reason: 'lost',
              );
      PatientProfileScreen.executeReassignOneImpl =
          ({
            required context,
            required target,
            required record,
            required codec,
            required isEs,
            required showSnack,
          }) async => record.copyWith(deviceUid: 'dev-NEW');
      engine.onSyncAll = () => RecordSyncResult(
        patientId: 'pid-001',
        sent: sentFrom(fakes.db),
        recordVersion: 5,
      );

      await tester.runAsync(() async {
        tester
            .widget<ProfileTabSummary>(find.byType(ProfileTabSummary))
            .onReassignDevice!();
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await _settleReassign(tester);
      await tester.tap(find.text('Más tarde'));
      await tester.pumpAndSettle();
      final int savesAfterReassign = fakes.db.savePatientCallCount;
      expect(stored(fakes.db)['device_uid'], 'dev-NEW');

      await addAllergy(tester, 'Maní');

      expect(fakes.db.savePatientCallCount, greaterThan(savesAfterReassign));
      expect(stored(fakes.db)['device_uid'], 'dev-NEW');
      expect(stored(fakes.db)['baseVersion'], 5);
    });
  });
  group('Reasignar deja marcados los otros dispositivos del paciente', () {
    Future<_Fakes> reassign(
      WidgetTester tester, {
      required List<ReassignTarget> targets,
      PatientFullRecord? patient,
      List<Map<String, bool>>? writes,
    }) async {
      late _Fakes fakes;
      await _pumpScreen(
        tester,
        patient ?? _record(),
        allowReassign: true,
        onFakesReady: (f) => fakes = f,
      );
      PatientProfileScreen.showReassignDeviceDialogImpl =
          (context, {required isEs, required hasG1, required hasG2}) async =>
              ReassignSelection(targets: targets, reason: 'lost');
      PatientProfileScreen.executeReassignOneImpl =
          ({
            required context,
            required target,
            required record,
            required codec,
            required isEs,
            required showSnack,
          }) async => switch (target) {
            ReassignTarget.patient => record.copyWith(deviceUid: 'dev-NEW'),
            ReassignTarget.guardian1 => record.copyWith(
              guardianInfo: record.guardianInfo.copyWith(deviceUid: 'gdev-NEW'),
            ),
            ReassignTarget.guardian2 => record,
          };
      PatientProfileScreen.executeUpdateNfcChipsImpl =
          ({
            required context,
            required record,
            required keyring,
            required patientChipDirty,
            required guardianChipDirty,
          }) async {
            writes?.add(<String, bool>{
              'patient': patientChipDirty,
              'guardian': guardianChipDirty,
            });
            return true;
          };

      await tester.runAsync(() async {
        tester
            .widget<ProfileTabSummary>(find.byType(ProfileTabSummary))
            .onReassignDevice!();
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await _settleReassign(tester);
      return fakes;
    }

    testWidgets('cambiar el dispositivo del cuidador ofrece grabar ya el del '
        'paciente, que lo nombra', (tester) async {
      final writes = <Map<String, bool>>[];
      final fakes = await reassign(
        tester,
        targets: [ReassignTarget.guardian1],
        writes: writes,
      );

      expect(find.text('Actualizar los otros dispositivos'), findsOneWidget);
      await tester.tap(find.text('Grabar ahora'));
      await _settleReassign(tester);

      expect(writes, [
        {'patient': true, 'guardian': false},
      ]);
      expect(await fakes.db.getChipStatus('pid-001'), isNull);
      expect(find.byType(NfcStaleBanner), findsNothing);
      // The old guardian device is refused offline from now on.
      expect(await fakes.db.isDeviceRetired('gdev-001'), isTrue);
      expect(await fakes.db.isDeviceRetired('gdev-NEW'), isFalse);
    });

    testWidgets('cambiar el dispositivo del paciente deja marcados los del '
        'cuidador; "Más tarde" los deja en el aviso', (tester) async {
      final writes = <Map<String, bool>>[];
      final fakes = await reassign(
        tester,
        targets: [ReassignTarget.patient],
        writes: writes,
      );

      await tester.tap(find.text('Más tarde'));
      await _settleReassign(tester);

      expect(writes, isEmpty);
      final status = await fakes.db.getChipStatus('pid-001');
      expect(status?.patientChipDirty, isFalse);
      expect(status?.guardianChipDirty, isTrue);
      expect(find.byType(NfcStaleBanner), findsOneWidget);
      expect(await fakes.db.isDeviceRetired('dev-001'), isTrue);
    });

    testWidgets('sin otros dispositivos que lo nombren, no pregunta nada', (
      tester,
    ) async {
      await reassign(
        tester,
        targets: [ReassignTarget.patient],
        patient: _record(
          guardian: GuardianInfo(
            name: 'Guardia 1',
            relationship: '01',
            phone: '123',
          ),
        ),
      );

      expect(find.text('Actualizar los otros dispositivos'), findsNothing);
      expect(find.byType(NfcStaleBanner), findsNothing);
    });
  });

  group('Permisos de rol para reasignar y mensajes de resultado de sync', () {
    final List<UserRole> blockedRoles = UserRole.values
        .where((UserRole r) => !r.canSyncPatient)
        .toList();

    test('hay al menos un rol sin permiso para sincronizar dispositivos', () {
      expect(
        blockedRoles,
        isNotEmpty,
        reason:
            'si todos los roles pueden sincronizar, la rama es inalcanzable',
      );
    });

    testWidgets('reasignar con un rol sin permiso avisa y no abre el diálogo', (
      tester,
    ) async {
      for (final UserRole role in blockedRoles) {
        var dialogCalls = 0;
        await _pumpScreen(tester, _record(), allowReassign: true, role: role);
        PatientProfileScreen.showReassignDeviceDialogImpl =
            (context, {required isEs, required hasG1, required hasG2}) async {
              dialogCalls++;
              return null;
            };

        tester
            .widget<ProfileTabSummary>(find.byType(ProfileTabSummary))
            .onReassignDevice!();
        await tester.pumpAndSettle();

        expect(
          find.text('Tu rol no permite reasignar o sincronizar dispositivos.'),
          findsOneWidget,
          reason: 'rol $role',
        );
        expect(dialogCalls, 0, reason: 'rol $role');

        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('el aviso de rol sin permiso también sale en inglés', (
      tester,
    ) async {
      await _pumpScreen(
        tester,
        _record(),
        allowReassign: true,
        role: blockedRoles.first,
        locale: 'en',
      );

      tester
          .widget<ProfileTabSummary>(find.byType(ProfileTabSummary))
          .onReassignDevice!();
      await tester.pumpAndSettle();

      expect(
        find.text('Your role is not authorized to reassign or sync devices.'),
        findsOneWidget,
      );
    });

    testWidgets('sync con registro retenido por conflicto permanente (ES)', (
      tester,
    ) async {
      final engine = _OutcomeSyncEngine(clean: false, blockedOnly: true);
      await _pumpScreen(tester, _record(), syncEng: engine);

      tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onSync!();
      await tester.pumpAndSettle();

      expect(engine.callCount, 1);
      expect(
        find.text(
          'El registro quedó retenido con conflicto permanente (ej. 409). '
          'Revise la cola de sincronización.',
        ),
        findsOneWidget,
      );
      expect(find.text('Fallo al sincronizar.'), findsNothing);
    });

    testWidgets('sync con registro retenido por conflicto permanente (EN)', (
      tester,
    ) async {
      final engine = _OutcomeSyncEngine(clean: false, blockedOnly: true);
      await _pumpScreen(tester, _record(), syncEng: engine, locale: 'en');

      tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onSync!();
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Record blocked due to permanent error (e.g. 409). '
          'Check the sync queue.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('sync incompleto avisa que se reintentará (ES)', (
      tester,
    ) async {
      final engine = _OutcomeSyncEngine(clean: false, blockedOnly: false);
      await _pumpScreen(tester, _record(), syncEng: engine);

      tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onSync!();
      await tester.pumpAndSettle();

      expect(engine.callCount, 1);
      expect(
        find.text(
          'No se pudo completar la sincronización. '
          'Se reintentará automáticamente.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('sync incompleto avisa que se reintentará (EN)', (
      tester,
    ) async {
      final engine = _OutcomeSyncEngine(clean: false, blockedOnly: false);
      await _pumpScreen(tester, _record(), syncEng: engine, locale: 'en');

      tester.widget<ProfileHeader>(find.byType(ProfileHeader)).onSync!();
      await tester.pumpAndSettle();

      expect(
        find.text('Sync incomplete. It will retry automatically.'),
        findsOneWidget,
      );
    });
  });

  testWidgets(
    'con currentUser == null no asume rol doctor y oculta acciones de edición y consulta',
    (tester) async {
      await _pumpScreen(tester, _record(), hasCurrentUser: false);

      final summary = tester.widget<ProfileTabSummary>(
        find.byType(ProfileTabSummary),
      );
      expect(summary.canEdit, isFalse);

      await tester.tap(find.textContaining('Consultas'));
      await tester.pumpAndSettle();
      final consultations = tester.widget<ProfileTabConsultations>(
        find.byType(ProfileTabConsultations),
      );
      expect(consultations.canAdd, isFalse);

      await tester.tap(find.textContaining('Vacunas'));
      await tester.pumpAndSettle();
      final vaccines = tester.widget<ProfileTabVaccines>(
        find.byType(ProfileTabVaccines),
      );
      expect(vaccines.canEdit, isFalse);
    },
  );
}
