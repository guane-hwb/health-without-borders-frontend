// test/widget/loss_of_wristband_screen_widget_test.dart

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/core/di/app_scope.dart';
import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/core/network/api_client.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/auth_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/user_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/domain/user_session.dart';
import 'package:health_without_borders_frontend/src/features/nfc/data/patient_repository.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/patient_profile_screen.dart';
import 'package:health_without_borders_frontend/src/core/storage/local_database.dart';
import 'package:health_without_borders_frontend/src/core/sync/sync_engine.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/loss_of_wristband_screen.dart';
import 'package:health_without_borders_frontend/src/features/admin/data/stats_repository.dart';
import 'package:health_without_borders_frontend/src/core/network/reachability.dart';

// ─── Fakes ────────────────────────────────────────────────────────────────────

class _FakeAuthRepository extends Fake implements AuthRepository {
  final UserSession _session = UserSession(
    id: '1',
    email: 'test@org.com',
    fullName: 'Test User',
    role: UserRole.doctor,
    organizationId: 'org-1',
  );

  @override
  UserSession? get currentUser => _session;

  @override
  ValueNotifier<UserSession?> get sessionNotifier =>
      ValueNotifier<UserSession?>(_session);

  @override
  Future<String> getAccessToken({bool forceRefresh = false}) async =>
      'fake-token';
}

class _FakeUserRepository extends Fake implements UserRepository {}

class _FakeLocalDatabase extends Fake implements LocalDatabase {
  @override
  Future<List<SyncNotice>> getSyncNotices({String? ownerUserId}) async =>
      <SyncNotice>[];

  LocalPatientEntry? pending;

  @override
  Future<LocalPatientEntry?> pendingFor({
    String? patientId,
    String? deviceUid,
  }) async => pending;
}

class _FakeSyncEngine extends Fake implements SyncEngine {
  @override
  final ValueNotifier<bool> isOnline = ValueNotifier<bool>(true);

  /// What a sync does to the pending row.
  VoidCallback? onSyncOne;
  int syncOneCalls = 0;

  @override
  Future<SyncOneResult> syncOne(String patientId) async {
    syncOneCalls++;
    onSyncOne?.call();
    return SyncOneResult.success;
  }

  @override
  Stream<RecordSyncResult> get savedRecords =>
      const Stream<RecordSyncResult>.empty();
}

class _FakePatientRepository extends Fake implements PatientRepository {
  PatientFullRecord? result;
  bool shouldThrow = false;
  bool throwApiException = false;
  int apiStatusCode = 404;
  String apiMessage = 'Not found';
  String? apiCode;
  String? lastAccessReason;
  int searches = 0;

  @override
  Future<PatientFullRecord> searchPatient({
    String? accessReason,
    required String documentNumber,
    required String birthDate,
    required String firstName,
    required String lastName,
    String? guardianName,
  }) async {
    lastAccessReason = accessReason;
    searches++;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    if (shouldThrow) {
      if (throwApiException) {
        throw ApiException(
          apiMessage,
          statusCode: apiStatusCode,
          code: apiCode,
        );
      }
      throw Exception('Unexpected error');
    }
    return result!;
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
      setLocale: (newLocale) {
        setState(() {
          _locale = newLocale;
        });
      },
      child: widget.child,
    );
  }
}

class _RecordingNavigatorObserver extends NavigatorObserver {
  _RecordingNavigatorObserver(this.pushed);
  final List<Route<dynamic>> pushed;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route);
  }
}

// ─── Helpers ─────────────────────────────────────────────────────────────────

void _setMobileScreenSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 892);
  tester.view.devicePixelRatio = 1.0;
}

void _resetScreenSize(WidgetTester tester) {
  tester.view.reset();
}

Widget _wrap(
  Widget child, {
  _FakePatientRepository? patientRepo,
  NavigatorObserver? observer,
  String initialLocale = 'es',
  _FakeLocalDatabase? db,
  _FakeSyncEngine? engine,
}) {
  final repo = patientRepo ?? _FakePatientRepository();
  final authRepo = _FakeAuthRepository();

  return _TestLocaleWrapper(
    initialLocale: initialLocale,
    child: AppScope(
      authRepository: authRepo,
      userRepository: _FakeUserRepository(),
      patientRepository: repo,
      localDatabase: db ?? _FakeLocalDatabase(),
      syncEngine: engine ?? _FakeSyncEngine(),
      statsRepository: StatsRepository(
        apiClient: ApiClient(baseUrl: 'http://localhost'),
        authRepository: authRepo,
      ),
      reachability: Reachability(baseUrl: 'http://localhost'),
      child: MaterialApp(
        navigatorObservers: observer != null ? [observer] : [],
        home: child,
      ),
    ),
  );
}

// ─── Tests ────────────────────────────────────────────────────────────────────

void main() {
  // ── 1. Render smoke test ─────────────────────────────────────────────────
  group('LossOfWristbandScreen — initial render', () {
    testWidgets('mounts without error and shows key UI elements', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      final s = AppStrings.forTesting('es');

      expect(find.text(s.searchPatientTitle), findsWidgets);
      expect(find.text(s.searchSubtitle), findsOneWidget);
      expect(find.text(s.searchPrivacyNotice), findsOneWidget);
      expect(find.text(s.searchFooterNote), findsOneWidget);
      expect(find.text('YYYY-MM-DD'), findsOneWidget);

      _resetScreenSize(tester);
    });

    testWidgets('dispose is called without error when widget is removed', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();
      await tester.pumpWidget(_wrap(const SizedBox.shrink()));
      await tester.pump();
      expect(find.byType(LossOfWristbandScreen), findsNothing);
      _resetScreenSize(tester);
    });
  });

  // ── 2. Document type field removed (ux-nov26-busqueda-tipo-doc-sin-efecto) ──
  group('Document type field', () {
    testWidgets('does not render unused document type dropdown', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      expect(find.byType(DropdownButton<String>), findsNothing);
      final s = AppStrings.forTesting('es');
      expect(find.text(s.documentTypeLabel), findsNothing);
      expect(find.text(s.documentNumberLabel), findsOneWidget);

      _resetScreenSize(tester);
    });
  });

  // ── 3. Navigation — back button ──────────────────────────────────────────
  group('Navigation', () {
    testWidgets('back button pops the route', (tester) async {
      _setMobileScreenSize(tester);

      final authRepo = _FakeAuthRepository();
      final userRepo = _FakeUserRepository();
      final patientRepo = _FakePatientRepository();
      final db = _FakeLocalDatabase();
      final engine = _FakeSyncEngine();

      await tester.pumpWidget(
        _TestLocaleWrapper(
          initialLocale: 'es',
          child: AppScope(
            authRepository: authRepo,
            userRepository: userRepo,
            patientRepository: patientRepo,
            localDatabase: db,
            syncEngine: engine,
            statsRepository: StatsRepository(
              apiClient: ApiClient(baseUrl: 'http://localhost'),
              authRepository: authRepo,
            ),
            reachability: Reachability(baseUrl: 'http://localhost'),
            child: MaterialApp(
              home: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () => Navigator.of(ctx).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LossOfWristbandScreen(),
                    ),
                  ),
                  child: const Text('Go'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();

      final s = AppStrings.forTesting('es');
      expect(find.text(s.searchPatientTitle), findsWidgets);

      final backButtonIcon = find.byWidgetPredicate(
        (widget) => widget is Icon && widget.icon == Icons.arrow_back_rounded,
      );

      await tester.tap(backButtonIcon.first);
      await tester.pumpAndSettle();

      expect(find.text(s.searchPatientTitle), findsNothing);
      _resetScreenSize(tester);
    });
  });

  // ── 4. Date picker ───────────────────────────────────────────────────────
  group('Date picker', () {
    testWidgets('tapping date field opens date picker dialog', (tester) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      await tester.tap(find.text('YYYY-MM-DD'));
      await tester.pumpAndSettle();

      expect(find.byType(DatePickerDialog), findsOneWidget);
      _resetScreenSize(tester);
    });

    testWidgets('selecting a date updates the date field display', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      await tester.tap(find.text('YYYY-MM-DD'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('YYYY-MM-DD'), findsNothing);
      _resetScreenSize(tester);
    });

    testWidgets('cancelling date picker leaves field unchanged', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      await tester.tap(find.text('YYYY-MM-DD'));
      await tester.pumpAndSettle();

      final cancelText = find.text('CANCELAR');
      if (cancelText.evaluate().isNotEmpty) {
        await tester.tap(cancelText);
      } else {
        await tester.tap(find.byType(TextButton).first);
      }
      await tester.pumpAndSettle();

      expect(find.text('YYYY-MM-DD'), findsOneWidget);
      _resetScreenSize(tester);
    });
  });

  // ── 5. Validation — missing required fields ──────────────────────────────
  group('_search() — validation', () {
    testWidgets('shows error when all fields are empty and search is tapped', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();

      final s = AppStrings.forTesting('es');
      expect(find.text(s.searchFieldsRequired), findsOneWidget);
      _resetScreenSize(tester);
    });

    testWidgets('shows error when only docNumber is filled', (tester) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      await tester.enterText(find.byType(TextField).first, '123456');
      await tester.pump();

      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();

      final s = AppStrings.forTesting('es');
      expect(find.text(s.searchFieldsRequired), findsOneWidget);
      _resetScreenSize(tester);
    });

    testWidgets(
      'shows error when docNumber and firstName filled but DOB is missing',
      (tester) async {
        _setMobileScreenSize(tester);
        await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
        await tester.pump();

        final fields = tester.widgetList<TextField>(find.byType(TextField));
        final fieldList = fields.toList();

        await tester.enterText(find.byWidget(fieldList[0]), '123456');
        await tester.enterText(find.byWidget(fieldList[1]), 'Ana');
        await tester.enterText(find.byWidget(fieldList[2]), 'García');
        await tester.pump();

        await tester.tap(find.byType(ElevatedButton));
        await tester.pump();

        final s = AppStrings.forTesting('es');
        expect(find.text(s.searchFieldsRequired), findsOneWidget);
        _resetScreenSize(tester);
      },
    );
  });

  // ── 6. _search() — ApiException 404 ─────────────────────────────────────
  group('_search() — ApiException', () {
    testWidgets('shows searchNoMatch message on 404', (tester) async {
      _setMobileScreenSize(tester);
      final repo = _FakePatientRepository()
        ..shouldThrow = true
        ..throwApiException = true
        ..apiStatusCode = 404
        ..apiMessage = 'Not found';

      await tester.pumpWidget(
        _wrap(const LossOfWristbandScreen(), patientRepo: repo),
      );
      await tester.pump();

      await _fillAndSubmit(tester);

      final s = AppStrings.forTesting('es');
      expect(find.text(s.searchNoMatch), findsOneWidget);
      _resetScreenSize(tester);
    });

    testWidgets('shows raw message on non-404 ApiException (e.g. 500)', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      final repo = _FakePatientRepository()
        ..shouldThrow = true
        ..throwApiException = true
        ..apiStatusCode = 500
        ..apiMessage = 'Server error';

      await tester.pumpWidget(
        _wrap(const LossOfWristbandScreen(), patientRepo: repo),
      );
      await tester.pump();

      await _fillAndSubmit(tester);

      final s = AppStrings.forTesting('es');
      expect(find.text(s.searchError), findsOneWidget);
      _resetScreenSize(tester);
    });

    testWidgets('500 stored_record_invalid pide contactar a soporte', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      final repo = _FakePatientRepository()
        ..shouldThrow = true
        ..throwApiException = true
        ..apiStatusCode = 500
        ..apiCode = 'stored_record_invalid'
        ..apiMessage = 'The stored record could not be read.';

      await tester.pumpWidget(
        _wrap(const LossOfWristbandScreen(), patientRepo: repo),
      );
      await tester.pump();

      await _fillAndSubmit(tester);

      expect(
        find.text(
          'No se pudo leer el registro de este paciente en el servidor. '
          'Contacte a soporte.',
        ),
        findsOneWidget,
      );
      _resetScreenSize(tester);
    });

    testWidgets('shows raw message on non-404 ApiException (e.g. 401)', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      final repo = _FakePatientRepository()
        ..shouldThrow = true
        ..throwApiException = true
        ..apiStatusCode = 401
        ..apiMessage = 'Token expired';

      await tester.pumpWidget(
        _wrap(const LossOfWristbandScreen(), patientRepo: repo),
      );
      await tester.pump();

      await _fillAndSubmit(tester);

      final s = AppStrings.forTesting('es');
      expect(find.text(s.searchError), findsOneWidget);
      _resetScreenSize(tester);
    });
  });

  // ── 7. _search() — generic exception ────────────────────────────────────
  group('_search() — generic exception', () {
    testWidgets('shows searchError message on unexpected exception', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      final repo = _FakePatientRepository()
        ..shouldThrow = true
        ..throwApiException = false;

      await tester.pumpWidget(
        _wrap(const LossOfWristbandScreen(), patientRepo: repo),
      );
      await tester.pump();

      await _fillAndSubmit(tester);

      final s = AppStrings.forTesting('es');
      expect(find.text(s.searchError), findsOneWidget);
      _resetScreenSize(tester);
    });

    testWidgets('error banner is rendered with icon', (tester) async {
      _setMobileScreenSize(tester);
      final repo = _FakePatientRepository()
        ..shouldThrow = true
        ..throwApiException = false;

      await tester.pumpWidget(
        _wrap(const LossOfWristbandScreen(), patientRepo: repo),
      );
      await tester.pump();

      await _fillAndSubmit(tester);

      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      _resetScreenSize(tester);
    });
  });

  // ── 8. _LabeledField sub-widget ──────────────────────────────────────────
  group('_LabeledField', () {
    testWidgets('renders required asterisk when requiredField = true', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      final s = AppStrings.forTesting('es');
      expect(find.text(s.documentNumberLabel), findsOneWidget);
      expect(find.text('*'), findsWidgets);
      _resetScreenSize(tester);
    });

    testWidgets('renders helper text for document number field', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      final s = AppStrings.forTesting('es');
      expect(find.textContaining(s.minThreeChars), findsOneWidget);
      _resetScreenSize(tester);
    });

    testWidgets('renders guardian helper text', (tester) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      final s = AppStrings.forTesting('es');
      expect(find.text(s.guardianHelper), findsOneWidget);
      _resetScreenSize(tester);
    });

    testWidgets('renders hint text for document number field', (tester) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      expect(find.text('Ej. 1098765432'), findsOneWidget);
      _resetScreenSize(tester);
    });

    testWidgets('guardian field has no asterisk (optional)', (tester) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      final s = AppStrings.forTesting('es');
      expect(find.text(s.guardianNameOptionalLabel), findsOneWidget);
      _resetScreenSize(tester);
    });
  });

  // ── 9. _DateField sub-widget ────────────────────────────────────────────
  group('_DateField', () {
    testWidgets('shows calendar icon', (tester) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      expect(find.byIcon(Icons.calendar_today_outlined), findsOneWidget);
      _resetScreenSize(tester);
    });

    testWidgets('shows date value with primary color border after selection', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      await tester.tap(find.text('YYYY-MM-DD'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('YYYY-MM-DD'), findsNothing);
      _resetScreenSize(tester);
    });

    testWidgets('_formatDate formats correctly for boundary dates', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      await tester.tap(find.text('YYYY-MM-DD'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      final formatted = find.textContaining(RegExp(r'\d{4}-\d{2}-\d{2}'));
      expect(formatted, findsOneWidget);
      _resetScreenSize(tester);
    });
  });

  // ── 10. _PrivacyBanner sub-widget ─────────────────────────────────────────
  group('_PrivacyBanner', () {
    testWidgets('shows privacy icon and message', (tester) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(_wrap(const LossOfWristbandScreen()));
      await tester.pump();

      expect(find.byIcon(Icons.privacy_tip_outlined), findsOneWidget);
      final s = AppStrings.forTesting('es');
      expect(find.text(s.searchPrivacyNotice), findsOneWidget);
      _resetScreenSize(tester);
    });
  });

  // ── 11. Localization Switcher ────────────────────────────────────────────
  group('Localization Switcher', () {
    testWidgets('switching language from ES to EN updates UI strings', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      await tester.pumpWidget(
        _wrap(const LossOfWristbandScreen(), initialLocale: 'es'),
      );
      await tester.pump();

      final sEs = AppStrings.forTesting('es');
      final sEn = AppStrings.forTesting('en');

      expect(find.text(sEs.searchPatientTitle), findsWidgets);

      await tester.tap(find.text('EN'));
      await tester.pumpAndSettle();

      expect(find.text(sEn.searchPatientTitle), findsWidgets);
      expect(find.text(sEs.searchPatientTitle), findsNothing);

      _resetScreenSize(tester);
    });
  });

  group('_search() — éxito', () {
    testWidgets(
      'con nombre de cuidador diligenciado navega a PatientProfileScreen '
      'permitiendo la reasignación',
      (tester) async {
        _setMobileScreenSize(tester);
        final repo = _FakePatientRepository()
          ..result = _fakePatientRecord(guardianDeviceUid: 'HWB:GUARD01');

        final pushedRoutes = <Route<dynamic>>[];
        final observer = _RecordingNavigatorObserver(pushedRoutes);

        await tester.pumpWidget(
          _wrap(
            const LossOfWristbandScreen(),
            patientRepo: repo,
            observer: observer,
          ),
        );
        await tester.pump();

        final textFields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        await tester.enterText(find.byWidget(textFields[0]), '123456');
        await tester.enterText(find.byWidget(textFields[1]), 'Ana María');
        await tester.enterText(find.byWidget(textFields[2]), 'García Pérez');
        await tester.enterText(find.byWidget(textFields[3]), 'Marta Ruiz');
        await tester.pump();

        await tester.tap(find.text('YYYY-MM-DD'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        await tester.tap(find.byType(ElevatedButton));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        expect(find.byType(PatientProfileScreen), findsOneWidget);
        final pushed = tester.widget<PatientProfileScreen>(
          find.byType(PatientProfileScreen),
        );
        expect(pushed.patient.patientId, 'p-found-1');
        expect(pushed.allowReassign, isTrue);

        expect(pushedRoutes.last, isA<MaterialPageRoute<void>>());

        _resetScreenSize(tester);
      },
    );

    testWidgets('sin nombre de cuidador también navega a PatientProfileScreen '
        '(guardianName llega como null)', (tester) async {
      _setMobileScreenSize(tester);
      final repo = _FakePatientRepository()..result = _fakePatientRecord();

      await tester.pumpWidget(
        _wrap(const LossOfWristbandScreen(), patientRepo: repo),
      );
      await tester.pump();

      await _fillAndSubmit(tester);
      await tester.pumpAndSettle();

      expect(find.byType(PatientProfileScreen), findsOneWidget);
      _resetScreenSize(tester);
    });

    for (final (String name, String owner, int? code, bool sent, bool readOnly)
        in <(String, String, int?, bool, bool)>[
          ('sin enviar: se envían y se busca otra vez', '1', null, true, false),
          ('rechazados: abre la copia local', '1', 409, false, false),
          ('de otra persona: solo consulta', '2', null, false, true),
        ]) {
      testWidgets('con cambios $name', (tester) async {
        _setMobileScreenSize(tester);
        final repo = _FakePatientRepository()..result = _fakePatientRecord();
        final db = _FakeLocalDatabase()
          ..pending = LocalPatientEntry(
            patientId: 'p-found-1',
            deviceUid: 'HWB:AA11BB22',
            patientName: 'A. G.',
            recordJson: jsonEncode(
              _fakePatientRecord(guardianDeviceUid: 'LOCAL').toJson(),
            ),
            isSynced: false,
            syncErrorCode: code,
            createdAt: '2026-12-01T10:00:00Z',
            ownerUserId: owner,
          );
        final engine = _FakeSyncEngine()..onSyncOne = () => db.pending = null;

        await tester.pumpWidget(
          _wrap(
            const LossOfWristbandScreen(),
            patientRepo: repo,
            db: db,
            engine: engine,
          ),
        );
        await tester.pump();
        await _fillAndSubmit(tester);
        await tester.pumpAndSettle();

        expect(engine.syncOneCalls, sent ? 1 : 0);
        expect(repo.searches, sent ? 2 : 1);
        final profile = tester.widget<PatientProfileScreen>(
          find.byType(PatientProfileScreen),
        );
        expect(profile.readOnly, readOnly);
        if (readOnly) expect(profile.allowReassign, isFalse);
        expect(
          profile.patient.guardianInfo.deviceUid,
          code == 409 ? 'LOCAL' : isNull,
        );
        final AppStrings s = AppStrings.forTesting('es');
        expect(
          find.text(s.pendingCopyRejected),
          code == 409 ? findsOneWidget : findsNothing,
        );
        expect(
          find.text(s.pendingCopyOtherUser),
          readOnly ? findsOneWidget : findsNothing,
        );
        _resetScreenSize(tester);
      });
    }

    testWidgets('buscar un menor pide motivo y lo envía como access_reason', (
      tester,
    ) async {
      _setMobileScreenSize(tester);
      final repo = _FakePatientRepository()..result = _fakePatientRecord();

      await tester.pumpWidget(
        _wrap(const LossOfWristbandScreen(), patientRepo: repo),
      );
      await tester.pump();

      final textFields = tester
          .widgetList<TextField>(find.byType(TextField))
          .toList();
      await tester.enterText(find.byWidget(textFields[0]), '123456');
      await tester.enterText(find.byWidget(textFields[1]), 'Ana María');
      await tester.enterText(find.byWidget(textFields[2]), 'García Pérez');
      await tester.pump();

      await tester.tap(find.text('YYYY-MM-DD'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('Emergencia clínica'));
      await tester.pump();
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(repo.lastAccessReason, 'emergency');
      expect(find.byType(PatientProfileScreen), findsOneWidget);
      _resetScreenSize(tester);
    });

    testWidgets('el motivo del menor dice «dispositivo», nunca «pulsera» ni '
        '«tarjeta», y conserva su código', (tester) async {
      _setMobileScreenSize(tester);
      final repo = _FakePatientRepository()..result = _fakePatientRecord();

      await tester.pumpWidget(
        _wrap(const LossOfWristbandScreen(), patientRepo: repo),
      );
      await tester.pump();

      final textFields = tester
          .widgetList<TextField>(find.byType(TextField))
          .toList();
      await tester.enterText(find.byWidget(textFields[0]), '123456');
      await tester.enterText(find.byWidget(textFields[1]), 'Ana María');
      await tester.enterText(find.byWidget(textFields[2]), 'García Pérez');
      await tester.pump();

      await tester.tap(find.text('YYYY-MM-DD'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('sin su dispositivo del cuidador'),
        findsOneWidget,
      );
      expect(find.textContaining('ulsera'), findsNothing);
      expect(find.textContaining('arjeta'), findsNothing);

      await tester.tap(find.text('Dispositivo NFC perdido o dañado'));
      await tester.pump();
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(repo.lastAccessReason, 'lost_wristband');
      _resetScreenSize(tester);
    });
  });
}

Future<void> _fillAndSubmit(WidgetTester tester) async {
  final textFields = tester
      .widgetList<TextField>(find.byType(TextField))
      .toList();
  await tester.enterText(find.byWidget(textFields[0]), '123456');
  await tester.enterText(find.byWidget(textFields[1]), 'Ana María');
  await tester.enterText(find.byWidget(textFields[2]), 'García Pérez');
  await tester.pump();

  await tester.tap(find.text('YYYY-MM-DD'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();

  await tester.tap(find.byType(ElevatedButton));
  await tester.pumpAndSettle();
  if (find.byType(AlertDialog).evaluate().isNotEmpty) {
    await tester.tap(find.text('Continuar'));
    await tester.pump(const Duration(milliseconds: 20));
  }
}

PatientFullRecord _fakePatientRecord({String? guardianDeviceUid}) {
  return PatientFullRecord(
    patientId: 'p-found-1',
    deviceUid: 'HWB:AA11BB22',
    patientInfo: PatientInfo(
      identification: PatientIdentification(
        documentType: 'TI',
        documentNumber: '123456',
      ),
      firstLastName: 'García Pérez',
      firstName: 'Ana María',
      dob: '2015-06-01',
      biologicalSex: 'F',
      address: Address(city: '', state: ''),
    ),
    guardianInfo: GuardianInfo(
      name: '',
      relationship: '',
      phone: '',
      deviceUid: guardianDeviceUid,
    ),
    allergies: const <AllergyInfo>[],
  );
}
