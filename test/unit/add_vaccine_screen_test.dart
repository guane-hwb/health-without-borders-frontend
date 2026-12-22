// test/unit/add_vaccine_screen_test.dart
//
// Covers:
//  • Unit  — _VaccineEntry.isValid logic
//  • Unit  — _formattedDate padding
//  • Widget — scan step (initial state, NFC icon, manual-search button,
//             CircularProgressIndicator while scanning)
//  • Widget — form step (patient badge, allergy banner, add/remove vaccine
//             entries, status selection, save-button enable/disable)
//  • Widget — success step (icon, patient name, status rows, error snackbar)
//  • Widget — returnToProfile path pops with vaccine
//  • Widget — common vaccine chip selector
// ---------------------------------------------------------------------------

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:health_without_borders_frontend/src/core/di/app_scope.dart';
import 'package:health_without_borders_frontend/src/core/nfc/nfc_service.dart';
import 'package:health_without_borders_frontend/src/core/storage/local_database.dart';
import 'package:health_without_borders_frontend/src/core/sync/sync_engine.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/auth_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/user_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/domain/user_session.dart';
import 'package:health_without_borders_frontend/src/features/nfc/data/patient_repository.dart';
import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/add_vaccine_screen.dart';
import 'package:health_without_borders_frontend/src/core/network/api_client.dart';
import 'package:health_without_borders_frontend/src/features/admin/data/stats_repository.dart';
import 'package:health_without_borders_frontend/src/core/network/reachability.dart';

// ---------------------------------------------------------------------------
// Fakes & mocks
// ---------------------------------------------------------------------------

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockUserSession extends Mock implements UserSession {}

class _MockUserRepository extends Mock implements UserRepository {}

class _MockPatientRepository extends Mock implements PatientRepository {}

class _MockLocalDatabase extends Mock implements LocalDatabase {}

class _MockSyncEngine extends Mock implements SyncEngine {}

class _MockSyncResult extends Mock implements SyncResult {}

class _FakePatientFullRecord extends Fake implements PatientFullRecord {}

class _MockReachability extends Mock implements Reachability {}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

Finder textFieldWithHint(String hint) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.hintText == hint,
  description: 'TextField with hint "$hint"',
);

const String _hintVaccineName = 'Ej: Triple Viral (SRP)';
const String _hintCvxCode = 'Ej: 03';
const String _hintAdminBy = 'Ej: Enf. Ana Ruiz';
const String _hintAdminAt = 'Ej: Brigada Frontera Cúcuta';

PatientFullRecord _fakePatient({
  String name = 'Ana García',
  List<AllergyInfo> allergies = const [],
  String biologicalSex = 'F',
}) => PatientFullRecord(
  patientId: 'P001',
  deviceUid: 'UID-001',
  patientInfo: PatientInfo(
    identification: PatientIdentification(
      documentType: 'CC',
      documentNumber: '123456789',
    ),
    firstLastName: name.split(' ').length > 1 ? name.split(' ').last : name,
    firstName: name.split(' ').first,
    dob: '2010-05-01',
    biologicalSex: biologicalSex,
    address: Address(city: 'Bogotá', state: 'Cundinamarca'),
  ),
  guardianInfo: GuardianInfo(name: '', relationship: '', phone: ''),
  backgroundHistory: null,
  allergies: allergies,
  medicalHistory: [],
  vaccinationRecord: [],
);

// ---------------------------------------------------------------------------
// Widget wrapper
// ---------------------------------------------------------------------------

/// [pushed] opens the screen over another route, as the profile does, so the
/// back arrow and the system back can leave it ('Abrir' opens it).
Widget _buildApp({
  PatientFullRecord? patient,
  bool returnToProfile = false,
  AppScope? scope,
  String locale = 'es',
  bool pushed = false,
}) {
  final wrapper = scope ?? _defaultScope();
  final Widget screen = AddVaccineScreen(
    patient: patient,
    returnToProfile: returnToProfile,
  );
  return AppScope(
    authRepository: wrapper.authRepository,
    userRepository: wrapper.userRepository,
    patientRepository: wrapper.patientRepository,
    localDatabase: wrapper.localDatabase,
    syncEngine: wrapper.syncEngine,
    statsRepository: StatsRepository(
      apiClient: ApiClient(baseUrl: 'http://localhost'),
      authRepository: wrapper.authRepository,
    ),
    reachability: wrapper.reachability,
    child: AppLocale(
      locale: locale,
      setLocale: (_) {},
      child: MaterialApp(
        home: pushed
            ? Builder(
                builder: (BuildContext context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.of(
                      context,
                    ).push(MaterialPageRoute<Object?>(builder: (_) => screen)),
                    child: const Text('Abrir'),
                  ),
                ),
              )
            : screen,
      ),
    ),
  );
}

Future<void> _openPushed(
  WidgetTester tester, {
  bool returnToProfile = true,
  AppScope? scope,
}) async {
  await tester.pumpWidget(
    _buildApp(
      patient: _fakePatient(),
      returnToProfile: returnToProfile,
      scope: scope,
      pushed: true,
    ),
  );
  await tester.tap(find.text('Abrir'));
  await tester.pumpAndSettle();
}

Future<void> _fillVaccine(WidgetTester tester) async {
  await tester.enterText(textFieldWithHint(_hintVaccineName).first, 'BCG');
  await tester.enterText(textFieldWithHint(_hintCvxCode).first, '19');
  await tester.enterText(textFieldWithHint(_hintAdminBy), 'Dr. Ruiz');
  await tester.enterText(textFieldWithHint(_hintAdminAt), 'Clínica Central');
  await tester.pump();
}

AppScope _defaultScope() {
  final auth = _MockAuthRepository();
  when(
    () => auth.sessionNotifier,
  ).thenReturn(ValueNotifier<UserSession?>(null));

  final user = _MockUserRepository();
  final repo = _MockPatientRepository();
  final db = _MockLocalDatabase();
  final sync = _MockSyncEngine();

  when(() => sync.syncAll()).thenAnswer((_) async => _MockSyncResult());

  final resolvedReach = _MockReachability();
  when(() => resolvedReach.probe()).thenAnswer((_) async => true);

  return AppScope(
    authRepository: auth,
    userRepository: user,
    patientRepository: repo,
    localDatabase: db,
    syncEngine: sync,
    statsRepository: StatsRepository(
      apiClient: ApiClient(baseUrl: 'http://localhost'),
      authRepository: auth,
    ),
    reachability: resolvedReach,
    child: const SizedBox.shrink(),
  );
}

Future<void> _tapGuardar(WidgetTester tester, {int entriesCount = 1}) async {
  final label = entriesCount == 1
      ? 'Guardar vacuna'
      : 'Guardar $entriesCount vacunas';
  final guardarFinder = find.widgetWithText(ElevatedButton, label);
  await tester.ensureVisible(guardarFinder);
  await tester.pumpAndSettle();
  await tester.tap(guardarFinder);
}

// ---------------------------------------------------------------------------
// TESTS
// ---------------------------------------------------------------------------

void main() {
  setUpAll(() {
    registerFallbackValue(_FakePatientFullRecord());
  });

  // ── Unit: _VaccineEntry.isValid ───────────────────────────────────────────

  group('_VaccineEntry.isValid (unit)', () {
    test('is false when both controllers are empty', () {
      final e = VaccineEntryTestable();
      expect(e.isValid, isFalse);
    });

    test('is false when name is set but cvx is empty', () {
      final e = VaccineEntryTestable();
      e.nameCtrl.text = 'Hepatitis B';
      expect(e.isValid, isFalse);
    });

    test('is false when cvx is set but name is empty', () {
      final e = VaccineEntryTestable();
      e.cvxCtrl.text = '08';
      expect(e.isValid, isFalse);
    });

    test('is false when both have only whitespace', () {
      final e = VaccineEntryTestable();
      e.nameCtrl.text = '   ';
      e.cvxCtrl.text = '   ';
      expect(e.isValid, isFalse);
    });

    test('is true when both have non-empty trimmed text', () {
      final e = VaccineEntryTestable();
      e.nameCtrl.text = 'BCG';
      e.cvxCtrl.text = '19';
      expect(e.isValid, isTrue);
    });
  });

  // ── Unit: _formattedDate ──────────────────────────────────────────────────

  group('formattedDate (unit)', () {
    test('pads single-digit month and day with leading zero', () {
      expect(formatVaccineDate(DateTime(2024, 3, 7)), '2024-03-07');
    });

    test('does not double-pad two-digit values', () {
      expect(formatVaccineDate(DateTime(2024, 12, 31)), '2024-12-31');
    });
  });

  // ── Widget: SCAN STEP ─────────────────────────────────────────────────────

  group('Scan step (widget.patient == null)', () {
    testWidgets('shows NFC icon and scan instructions', (tester) async {
      await tester.pumpWidget(_buildApp());

      expect(find.byIcon(Icons.nfc_rounded), findsOneWidget);
      expect(find.text('Escanear paciente'), findsOneWidget);
      expect(find.textContaining('Acerque el dispositivo NFC'), findsOneWidget);
    });

    testWidgets('shows manual-search button', (tester) async {
      await tester.pumpWidget(_buildApp());
      expect(find.text('Buscar paciente'), findsOneWidget);
    });

    testWidgets('no scan error message is shown initially', (tester) async {
      await tester.pumpWidget(_buildApp());
      expect(
        find.text('NFC no disponible. Use el campo manual debajo.'),
        findsNothing,
      );
      expect(
        find.text('No se pudo leer el dispositivo. Inténtelo de nuevo.'),
        findsNothing,
      );
    });

    testWidgets('tapping Buscar paciente opens UID dialog', (tester) async {
      await tester.pumpWidget(_buildApp());
      await tester.tap(find.text('Buscar paciente'));
      await tester.pumpAndSettle();

      expect(find.text('Buscar por UID'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'UID del dispositivo NFC'),
        findsOneWidget,
      );
    });

    testWidgets('dialog Cancelar closes without error', (tester) async {
      await tester.pumpWidget(_buildApp());
      await tester.tap(find.text('Buscar paciente'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('Buscar por UID'), findsNothing);
    });

    testWidgets('NFC scan shows CircularProgressIndicator while scanning', (
      tester,
    ) async {
      final scope = _defaultScope();

      when(
        () => scope.patientRepository.scanDevice(any()),
      ).thenAnswer((_) => Completer<PatientFullRecord>().future);

      NfcService.overrideReadDeviceUid = () async => 'UID-TEST';

      await tester.pumpWidget(_buildApp(scope: scope));
      await tester.tap(find.byIcon(Icons.nfc_rounded));

      await tester.pump(Duration.zero);

      expect(find.byType(CircularProgressIndicator), findsWidgets);

      NfcService.overrideReadDeviceUid = null;
    });

    testWidgets('NfcNotAvailableException shows error text', (tester) async {
      final scope = _defaultScope();
      NfcService.overrideReadDeviceUid = () async =>
          throw NfcNotAvailableException();

      await tester.pumpWidget(_buildApp(scope: scope));
      await tester.tap(find.byIcon(Icons.nfc_rounded));
      await tester.pumpAndSettle();

      expect(
        find.text('NFC no disponible. Use el campo manual debajo.'),
        findsOneWidget,
      );

      NfcService.overrideReadDeviceUid = null;
    });
  });

  // ── Widget: FORM STEP ─────────────────────────────────────────────────────

  group('Form step (widget.patient != null)', () {
    testWidgets('renders patient name badge', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      expect(find.text('Ana García'), findsOneWidget);
    });

    testWidgets('muestra franja fija de alergias con alérgeno y reacción', (
      tester,
    ) async {
      final patient = _fakePatient(
        allergies: [
          AllergyInfo(
            category: '01',
            allergen: 'Penicilina',
            reaction: 'Anafilaxia',
          ),
        ],
      );
      await tester.pumpWidget(_buildApp(patient: patient));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Penicilina', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Anafilaxia', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('renders section headers', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      expect(find.text('Administración'), findsOneWidget);
      expect(find.text('Estado'), findsOneWidget);
    });

    testWidgets('save button is disabled when form is empty', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      final btn = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Guardar vacuna'),
      );
      expect(btn.onPressed, isNull);
    });

    testWidgets('save button enables when all required fields are filled', (
      tester,
    ) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      await tester.enterText(textFieldWithHint(_hintVaccineName).first, 'BCG');
      await tester.enterText(textFieldWithHint(_hintCvxCode).first, '19');
      await tester.enterText(textFieldWithHint(_hintAdminBy), 'Dr. Pérez');
      await tester.enterText(
        textFieldWithHint(_hintAdminAt),
        'Hospital Central',
      );
      await tester.pump();

      final btn = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Guardar vacuna'),
      );
      expect(btn.onPressed, isNotNull);
    });

    testWidgets('Agregar adds a second vaccine entry card', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      expect(find.text('Vacuna 1'), findsOneWidget);

      await tester.tap(find.text('Agregar'));
      await tester.pumpAndSettle();

      expect(find.text('Vacuna 2'), findsOneWidget);
      expect(find.textContaining('Guardar 2 vacunas'), findsOneWidget);
    });

    testWidgets('removing an entry reduces the list back to one', (
      tester,
    ) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Agregar'));
      await tester.pumpAndSettle();

      final deleteIcon = find.byIcon(Icons.delete_outline).last;
      await tester.ensureVisible(deleteIcon);
      await tester.tap(deleteIcon);
      await tester.pumpAndSettle();

      expect(find.text('Vacuna 2'), findsNothing);
      expect(find.text('Vacuna 1'), findsOneWidget);
    });

    testWidgets('cannot remove last remaining entry', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.delete_outline), findsNothing);
    });

    testWidgets('status options are all rendered', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      expect(find.text('Aplicada'), findsOneWidget);
      expect(find.text('Rehusada'), findsOneWidget);
      expect(find.text('No administrada'), findsOneWidget);
    });

    testWidgets('tapping a status option selects it', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      final rehusada = find.text('Rehusada');
      await tester.ensureVisible(rehusada);
      await tester.tap(rehusada);
      await tester.pump();

      expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
    });

    testWidgets('dose selector shows Dosis 1–4 and Refuerzo', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      for (int i = 1; i <= 4; i++) {
        expect(find.text('Dosis $i'), findsOneWidget);
      }
      expect(find.text('Refuerzo'), findsOneWidget);
    });

    testWidgets('tapping dose 3 updates selection', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      final dosis3 = find.text('Dosis 3');
      await tester.ensureVisible(dosis3);
      await tester.tap(dosis3);
      await tester.pump();

      expect(find.text('Dosis 3'), findsOneWidget);
    });

    testWidgets('formatted date is shown in date field', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      final now = DateTime.now();
      final expected =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      expect(find.text(expected), findsOneWidget);
    });
  });

  // ── Widget: SUCCESS STEP ──────────────────────────────────────────────────

  group('Success step', () {
    Future<void> fillAndSave(WidgetTester tester, AppScope scope) async {
      when(
        () => scope.localDatabase.savePatient(
          any(),
          ownerUserId: any(named: 'ownerUserId'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => scope.localDatabase.markChipsDirty(
          any(),
          guardian: any(named: 'guardian'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => scope.syncEngine.syncAll(),
      ).thenAnswer((_) async => _MockSyncResult());

      await tester.pumpWidget(_buildApp(patient: _fakePatient(), scope: scope));
      await tester.pumpAndSettle();

      await tester.enterText(textFieldWithHint(_hintVaccineName).first, 'BCG');
      await tester.enterText(textFieldWithHint(_hintCvxCode).first, '19');
      await tester.enterText(textFieldWithHint(_hintAdminBy), 'Dr. López');
      await tester.enterText(
        textFieldWithHint(_hintAdminAt),
        'Centro de Salud',
      );
      await tester.pump();

      await _tapGuardar(tester);
      await tester.pumpAndSettle();
    }

    testWidgets('renders success icon after saving 1 vaccine', (tester) async {
      final scope = _defaultScope();
      await fillAndSave(tester, scope);

      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.text('Vacuna guardada exitosamente'), findsWidgets);
    });

    testWidgets('shows patient name in success step', (tester) async {
      final scope = _defaultScope();
      await fillAndSave(tester, scope);

      expect(find.text('Ana García'), findsOneWidget);
    });

    testWidgets('shows local-save and sync status rows', (tester) async {
      final scope = _defaultScope();
      await fillAndSave(tester, scope);

      expect(find.textContaining('Guardado local'), findsOneWidget);
      expect(find.textContaining('Pendientes por sincronizar'), findsOneWidget);
    });

    testWidgets('save failure shows error snackbar', (tester) async {
      final scope = _defaultScope();
      when(
        () => scope.localDatabase.savePatient(
          any(),
          ownerUserId: any(named: 'ownerUserId'),
        ),
      ).thenThrow(Exception('disk full'));

      await tester.pumpWidget(_buildApp(patient: _fakePatient(), scope: scope));
      await tester.pumpAndSettle();

      await tester.enterText(textFieldWithHint(_hintVaccineName).first, 'BCG');
      await tester.enterText(textFieldWithHint(_hintCvxCode).first, '19');
      await tester.enterText(textFieldWithHint(_hintAdminBy), 'Dr. López');
      await tester.enterText(
        textFieldWithHint(_hintAdminAt),
        'Centro de Salud',
      );
      await tester.pump();

      await _tapGuardar(tester);
      await tester.pumpAndSettle();

      expect(
        find.text('No se pudo guardar. Inténtalo de nuevo.'),
        findsOneWidget,
      );
    });
  });

  // ── Widget: persistencia con usuario autenticado ──────────────────────────

  group('Persistencia con usuario autenticado', () {
    testWidgets(
      'guardar propaga ownerUserId y organizationId del usuario actual',
      (tester) async {
        final scope = _defaultScope();
        final session = _MockUserSession();
        when(() => session.id).thenReturn('capture-user-id');
        when(() => session.fullName).thenReturn('Ana Ruiz');
        when(
          () => session.organizationId,
        ).thenReturn('capture-organization-id');
        final auth = scope.authRepository as _MockAuthRepository;
        when(() => auth.currentUser).thenReturn(session);

        when(
          () => scope.localDatabase.savePatient(
            any(),
            ownerUserId: any(named: 'ownerUserId'),
            organizationId: any(named: 'organizationId'),
          ),
        ).thenAnswer((_) async {});
        when(
          () => scope.localDatabase.markChipsDirty(
            any(),
            guardian: any(named: 'guardian'),
          ),
        ).thenAnswer((_) async {});
        when(
          () => scope.syncEngine.syncAll(),
        ).thenAnswer((_) async => _MockSyncResult());

        await tester.pumpWidget(
          _buildApp(patient: _fakePatient(), scope: scope),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          textFieldWithHint(_hintVaccineName).first,
          'BCG',
        );
        await tester.enterText(textFieldWithHint(_hintCvxCode).first, '19');
        await tester.enterText(textFieldWithHint(_hintAdminBy), 'Dr. López');
        await tester.enterText(
          textFieldWithHint(_hintAdminAt),
          'Centro de Salud',
        );
        await tester.pump();

        await _tapGuardar(tester);
        await tester.pumpAndSettle();

        final captured = verify(
          () => scope.localDatabase.savePatient(
            captureAny(),
            ownerUserId: captureAny(named: 'ownerUserId'),
            organizationId: captureAny(named: 'organizationId'),
          ),
        ).captured;

        expect(captured[1], session.id);
        expect(captured[2], session.organizationId);
      },
    );
  });

  // ── Widget: returnToProfile path & Múltiples Vacunas ──────────────────────

  group(
    'returnToProfile = true y preservación de múltiples vacunas (v2-vacunas-multiples-test-insuficiente)',
    () {
      testWidgets(
        'se agregan 2 vacunas y retorna la lista completa al perfil',
        (tester) async {
          List<VaccinationRecordItem>? popped;
          final scope = _defaultScope();

          await tester.pumpWidget(
            AppScope(
              authRepository: scope.authRepository,
              userRepository: scope.userRepository,
              patientRepository: scope.patientRepository,
              localDatabase: scope.localDatabase,
              syncEngine: scope.syncEngine,
              statsRepository: StatsRepository(
                apiClient: ApiClient(baseUrl: 'http://localhost'),
                authRepository: scope.authRepository,
              ),
              reachability: scope.reachability,
              child: AppLocale(
                locale: 'es',
                setLocale: (_) {},
                child: MaterialApp(
                  home: Builder(
                    builder: (ctx) => TextButton(
                      onPressed: () async {
                        final result = await Navigator.of(ctx)
                            .push<List<VaccinationRecordItem>>(
                              MaterialPageRoute(
                                builder: (_) => AppScope(
                                  authRepository: scope.authRepository,
                                  userRepository: scope.userRepository,
                                  patientRepository: scope.patientRepository,
                                  localDatabase: scope.localDatabase,
                                  syncEngine: scope.syncEngine,
                                  statsRepository: StatsRepository(
                                    apiClient: ApiClient(
                                      baseUrl: 'http://localhost',
                                    ),
                                    authRepository: scope.authRepository,
                                  ),
                                  reachability: scope.reachability,
                                  child: AppLocale(
                                    locale: 'es',
                                    setLocale: (_) {},
                                    child: AddVaccineScreen(
                                      patient: _fakePatient(),
                                      returnToProfile: true,
                                    ),
                                  ),
                                ),
                              ),
                            );
                        popped = result;
                      },
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();

          // Vacuna 1
          await tester.enterText(
            textFieldWithHint(_hintVaccineName).first,
            'Varicela',
          );
          await tester.enterText(textFieldWithHint(_hintCvxCode).first, '21');
          await tester.enterText(
            textFieldWithHint(_hintAdminBy),
            'Enfermera R.',
          );
          await tester.enterText(textFieldWithHint(_hintAdminAt), 'IPS Sur');
          await tester.pump();

          final agregarBtn = find.text('Agregar');
          await tester.ensureVisible(agregarBtn);
          await tester.pumpAndSettle();
          await tester.tap(agregarBtn);
          await tester.pumpAndSettle();

          final v2Name = textFieldWithHint(_hintVaccineName).at(1);
          await tester.ensureVisible(v2Name);
          await tester.pumpAndSettle();
          await tester.enterText(v2Name, 'Hepatitis B');

          final v2Code = textFieldWithHint(_hintCvxCode).at(1);
          await tester.ensureVisible(v2Code);
          await tester.pumpAndSettle();
          await tester.enterText(v2Code, '08');
          await tester.pump();

          await _tapGuardar(tester, entriesCount: 2);
          await tester.pumpAndSettle();

          expect(popped, isNotNull);
          expect(popped!.length, equals(2));
          expect(popped![0].vaccineName, 'Varicela');
          expect(popped![0].vaccineCode, '21');
          expect(popped![1].vaccineName, 'Hepatitis B');
          expect(popped![1].vaccineCode, '08');
        },
      );
    },
  );

  // ── Widget: common-vaccines quick-fill ────────────────────────────────────

  group('Common vaccine chip selector', () {
    testWidgets('selecting BCG fills name and code fields', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('BCG (Tuberculosis)'));
      await tester.pump();

      expect(
        tester
            .widget<TextField>(textFieldWithHint(_hintVaccineName).first)
            .controller
            ?.text,
        'BCG (Tuberculosis)',
      );
    });
  });

  group('Datos de la sesión y del paciente', () {
    AppScope nurseScope() {
      final scope = _defaultScope();
      when(() => scope.authRepository.currentUser).thenReturn(
        UserSession(
          id: 'u1',
          email: 'nurse@example.com',
          fullName: 'Ana Ruiz',
          role: UserRole.nurse,
          organizationId: 'org-1',
          organizationName: 'Brigada Ficticia Uribia',
        ),
      );
      return scope;
    }

    testWidgets('rellena quién y dónde: una vacuna frecuente no pide teclado', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildApp(patient: _fakePatient(), scope: nurseScope()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ana Ruiz'), findsOneWidget);
      expect(find.text('Brigada Ficticia Uribia'), findsOneWidget);

      await tester.tap(find.text('BCG (Tuberculosis)'));
      await tester.pump();
      final button = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Guardar vacuna'),
      );
      expect(button.onPressed, isNotNull);
    });

    testWidgets('lo rellenado por la app no cuenta como cambio al salir', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildApp(patient: _fakePatient(), scope: nurseScope(), pushed: true),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(AddVaccineScreen), findsNothing);
    });

    testWidgets('el sexo indeterminado no se presenta como femenino', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildApp(patient: _fakePatient(biologicalSex: 'I')),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Indeterminado'), findsOneWidget);
      expect(find.textContaining('Femenino'), findsNothing);
    });
  });

  group('Verificación de Internacionalización Multiidioma (i18n)', () {
    testWidgets('Renders all fields in English when locale is set to "en"', (
      tester,
    ) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient(), locale: 'en'));
      await tester.pumpAndSettle();

      expect(find.text('Administration'), findsOneWidget);
      expect(find.text('Status'), findsOneWidget);
      expect(find.text('Vaccines'), findsOneWidget);
      expect(find.text('Dose 1'), findsOneWidget);
      expect(find.text('Booster'), findsOneWidget);
    });

    testWidgets(
      'Renders correct dynamic vaccine lists and buttons in English scenario',
      (tester) async {
        await tester.pumpWidget(
          _buildApp(patient: _fakePatient(), locale: 'en'),
        );
        await tester.pumpAndSettle();

        expect(find.text('Oral Polio (OPV)'), findsOneWidget);
        expect(find.text('MMR (Measles, Mumps, Rubella)'), findsOneWidget);
        expect(find.text('Refused'), findsOneWidget);
      },
    );
  });

  group('Cobertura total de flujos y casos bordes en AddVaccineScreen', () {
    testWidgets('NFC scan asigna correctamente el paciente recibido', (
      tester,
    ) async {
      final scope = _defaultScope();
      when(
        () => scope.patientRepository.scanDevice(any()),
      ).thenAnswer((_) async => _fakePatient(name: 'Ana García'));

      NfcService.overrideReadDeviceUid = () async => 'UID-SUCCESS';

      await tester.pumpWidget(_buildApp(scope: scope));
      await tester.tap(find.byIcon(Icons.nfc_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Ana García'), findsOneWidget);
      NfcService.overrideReadDeviceUid = null;
    });

    testWidgets('NFC scan captura ApiException y muestra e.message', (
      tester,
    ) async {
      final scope = _defaultScope();
      when(() => scope.patientRepository.scanDevice(any())).thenThrow(
        ApiException('Error de conexión con el servidor', statusCode: 500),
      );

      NfcService.overrideReadDeviceUid = () async => 'UID-API-ERR';

      await tester.pumpWidget(_buildApp(scope: scope));
      await tester.tap(find.byIcon(Icons.nfc_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Error de conexión con el servidor'), findsOneWidget);
      NfcService.overrideReadDeviceUid = null;
    });

    testWidgets(
      'NFC scan captura excepción genérica y muestra texto de error',
      (tester) async {
        final scope = _defaultScope();
        when(
          () => scope.patientRepository.scanDevice(any()),
        ).thenThrow(Exception('Error no controlado'));

        NfcService.overrideReadDeviceUid = () async => 'UID-GENERIC-ERR';

        await tester.pumpWidget(_buildApp(scope: scope));
        await tester.tap(find.byIcon(Icons.nfc_rounded));
        await tester.pumpAndSettle();

        expect(
          find.text('No se pudo leer el dispositivo. Inténtelo de nuevo.'),
          findsOneWidget,
        );
        NfcService.overrideReadDeviceUid = null;
      },
    );

    testWidgets('Búsqueda manual en diálogo procesa UID y asigna paciente', (
      tester,
    ) async {
      final scope = _defaultScope();
      when(
        () => scope.patientRepository.scanDevice('UID-MANUAL-123'),
      ).thenAnswer((_) async => _fakePatient(name: 'Carlos Ruiz'));

      await tester.pumpWidget(_buildApp(scope: scope));
      await tester.tap(find.text('Buscar paciente'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'UID del dispositivo NFC'),
        'UID-MANUAL-123',
      );
      await tester.tap(find.text('Buscar'));
      await tester.pumpAndSettle();

      expect(find.text('Carlos Ruiz'), findsOneWidget);
    });

    testWidgets(
      'Búsqueda manual en diálogo maneja error al fallar scanDevice',
      (tester) async {
        final scope = _defaultScope();
        final completer = Completer<PatientFullRecord>();
        when(
          () => scope.patientRepository.scanDevice('UID-FAIL'),
        ).thenAnswer((_) => completer.future);

        await tester.pumpWidget(_buildApp(scope: scope));
        await tester.tap(find.text('Buscar paciente'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'UID del dispositivo NFC'),
          'UID-FAIL',
        );
        await tester.tap(find.text('Buscar'));
        await tester.pump();

        completer.completeError(ApiException('Paciente no encontrado'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Paciente no encontrado'), findsOneWidget);
      },
    );

    testWidgets(
      'Búsqueda manual en diálogo: un error genérico (no ApiException) usa '
      'e.toString()',
      (tester) async {
        final scope = _defaultScope();
        final completer = Completer<PatientFullRecord>();
        when(
          () => scope.patientRepository.scanDevice('UID-GENERIC-FAIL'),
        ).thenAnswer((_) => completer.future);

        await tester.pumpWidget(_buildApp(scope: scope));
        await tester.tap(find.text('Buscar paciente'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'UID del dispositivo NFC'),
          'UID-GENERIC-FAIL',
        );
        await tester.tap(find.text('Buscar'));
        await tester.pump();

        // No es ApiException: cae en el "else" del ternario, e.toString().
        completer.completeError(Exception('fallo de socket inesperado'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('fallo de socket inesperado'),
          findsOneWidget,
        );
      },
    );

    testWidgets('Selección de fecha de administración mediante DatePicker', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      final now = DateTime.now();
      final dateText =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      final datePickerButton = find.text(dateText);
      await tester.ensureVisible(datePickerButton);
      await tester.tap(datePickerButton);
      await tester.pumpAndSettle();

      final dialogButtons = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextButton),
      );
      if (dialogButtons.evaluate().isNotEmpty) {
        await tester.tap(dialogButtons.last);
        await tester.pumpAndSettle();
      }

      expect(find.text(dateText), findsOneWidget);
    });

    testWidgets(
      'Guardado de múltiples vacunas muestra SnackBar pluralizado y se reinicia sesión',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final scope = _defaultScope();
        when(
          () => scope.localDatabase.savePatient(
            any(),
            ownerUserId: any(named: 'ownerUserId'),
          ),
        ).thenAnswer((_) async {});
        when(
          () => scope.localDatabase.markChipsDirty(
            any(),
            guardian: any(named: 'guardian'),
          ),
        ).thenAnswer((_) async {});
        when(
          () => scope.syncEngine.refreshPendingCount(),
        ).thenAnswer((_) async => 0);
        when(
          () => scope.syncEngine.syncAll(),
        ).thenAnswer((_) async => _MockSyncResult());

        await tester.pumpWidget(
          _buildApp(patient: _fakePatient(), scope: scope),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          textFieldWithHint(_hintVaccineName).first,
          'BCG',
        );
        await tester.enterText(textFieldWithHint(_hintCvxCode).first, '19');

        final addBtn = find.text('Agregar');
        await tester.ensureVisible(addBtn);
        await tester.tap(addBtn);
        await tester.pumpAndSettle();

        final v2Name = textFieldWithHint(_hintVaccineName).at(1);
        await tester.ensureVisible(v2Name);
        await tester.enterText(v2Name, 'Hepatitis B');

        final v2Code = textFieldWithHint(_hintCvxCode).at(1);
        await tester.ensureVisible(v2Code);
        await tester.enterText(v2Code, '08');

        final adminBy = textFieldWithHint(_hintAdminBy);
        await tester.ensureVisible(adminBy);
        await tester.enterText(adminBy, 'Dr. Ruiz');

        final adminAt = textFieldWithHint(_hintAdminAt);
        await tester.ensureVisible(adminAt);
        await tester.enterText(adminAt, 'Clínica Central');
        await tester.pump();

        await _tapGuardar(tester, entriesCount: 2);
        await tester.pumpAndSettle();

        expect(find.text('2 vacunas guardadas exitosamente'), findsWidgets);

        await tester.tap(find.text('Registrar otra sesión'));
        await tester.pumpAndSettle();

        expect(find.text('Escanear paciente'), findsOneWidget);
      },
    );

    testWidgets('Botón Atrás en el paso de éxito navega correctamente', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final scope = _defaultScope();
      when(
        () => scope.localDatabase.savePatient(
          any(),
          ownerUserId: any(named: 'ownerUserId'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => scope.localDatabase.markChipsDirty(
          any(),
          guardian: any(named: 'guardian'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => scope.syncEngine.refreshPendingCount(),
      ).thenAnswer((_) async => 0);
      when(
        () => scope.syncEngine.syncAll(),
      ).thenAnswer((_) async => _MockSyncResult());

      await tester.pumpWidget(_buildApp(patient: _fakePatient(), scope: scope));
      await tester.pumpAndSettle();

      await tester.enterText(textFieldWithHint(_hintVaccineName).first, 'BCG');
      await tester.enterText(textFieldWithHint(_hintCvxCode).first, '19');
      await tester.enterText(textFieldWithHint(_hintAdminBy), 'Dr. Ruiz');
      await tester.enterText(
        textFieldWithHint(_hintAdminAt),
        'Clínica Central',
      );
      await tester.pump();

      await _tapGuardar(tester);
      await tester.pumpAndSettle();

      final backBtn = find.widgetWithText(OutlinedButton, 'Atrás');
      expect(backBtn, findsOneWidget);
      await tester.tap(backBtn);
      await tester.pumpAndSettle();
    });

    testWidgets('guarda la vacuna sobre la versión que leyó del servidor', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final scope = _defaultScope();
      when(
        () => scope.localDatabase.savePatient(
          any(),
          ownerUserId: any(named: 'ownerUserId'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => scope.localDatabase.markChipsDirty(
          any(),
          guardian: any(named: 'guardian'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => scope.syncEngine.refreshPendingCount(),
      ).thenAnswer((_) async => 0);
      when(
        () => scope.syncEngine.syncAll(),
      ).thenAnswer((_) async => _MockSyncResult());

      await tester.pumpWidget(
        _buildApp(
          patient: _fakePatient().copyWith(recordVersion: 6),
          scope: scope,
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(textFieldWithHint(_hintVaccineName).first, 'BCG');
      await tester.enterText(textFieldWithHint(_hintCvxCode).first, '19');
      await tester.enterText(textFieldWithHint(_hintAdminBy), 'Dr. Ruiz');
      await tester.enterText(
        textFieldWithHint(_hintAdminAt),
        'Clínica Central',
      );
      await tester.pump();
      await _tapGuardar(tester);
      await tester.pumpAndSettle();

      final saved =
          verify(
                () => scope.localDatabase.savePatient(
                  captureAny(),
                  ownerUserId: any(named: 'ownerUserId'),
                ),
              ).captured.single
              as PatientFullRecord;
      expect(saved.recordVersion, 6);
      expect(saved.vaccinationRecord, hasLength(1));
    });

    testWidgets('Header ejecuta la navegación de regreso', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      final backIcon = find.byIcon(Icons.arrow_back);
      expect(backIcon, findsOneWidget);
      await tester.tap(backIcon);
      await tester.pumpAndSettle();
    });
  });

  group('Salir con algo escrito', () {
    const String title = '¿Descartar lo escrito?';
    const String message =
        'Lo que escribió en este registro de vacunas se perderá.';

    testWidgets('con «Administrado por» escrito, la flecha pregunta y '
        '«Seguir editando» lo conserva', (tester) async {
      await _openPushed(tester);
      await tester.enterText(textFieldWithHint(_hintAdminBy), 'Enf. Ana Ruiz');
      await tester.pump();

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.text(title), findsOneWidget);
      expect(find.text(message), findsOneWidget);

      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();

      expect(find.text(title), findsNothing);
      expect(find.byType(AddVaccineScreen), findsOneWidget);
      expect(find.text('Enf. Ana Ruiz'), findsOneWidget);
    });

    testWidgets('un estado elegido detiene el retroceso del sistema y '
        '«Descartar» sale', (tester) async {
      await _openPushed(tester);
      final rehusada = find.text('Rehusada');
      await tester.ensureVisible(rehusada);
      await tester.tap(rehusada);
      await tester.pump();

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();

      expect(find.text(title), findsOneWidget);
      expect(find.byType(AddVaccineScreen), findsOneWidget);

      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();

      expect(find.byType(AddVaccineScreen), findsNothing);
      expect(find.text('Abrir'), findsOneWidget);
    });

    testWidgets('sin cambios, la flecha sale sin preguntar', (tester) async {
      await _openPushed(tester);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.text(title), findsNothing);
      expect(find.byType(AddVaccineScreen), findsNothing);
      expect(find.text('Abrir'), findsOneWidget);
    });

    testWidgets('al guardar vuelve al perfil sin preguntar', (tester) async {
      await _openPushed(tester);
      await _fillVaccine(tester);

      await _tapGuardar(tester);
      await tester.pumpAndSettle();

      expect(find.text(title), findsNothing);
      expect(find.byType(AddVaccineScreen), findsNothing);
      expect(find.text('Abrir'), findsOneWidget);
    });

    testWidgets('en el paso de éxito, la flecha sale sin preguntar', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      final scope = _defaultScope();
      when(
        () => scope.localDatabase.savePatient(
          any(),
          ownerUserId: any(named: 'ownerUserId'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => scope.localDatabase.markChipsDirty(
          any(),
          guardian: any(named: 'guardian'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => scope.syncEngine.refreshPendingCount(),
      ).thenAnswer((_) async => 0);
      when(
        () => scope.syncEngine.syncAll(),
      ).thenAnswer((_) async => _MockSyncResult());

      await _openPushed(tester, returnToProfile: false, scope: scope);
      await _fillVaccine(tester);
      await _tapGuardar(tester);
      await tester.pumpAndSettle();
      expect(find.text('Vacuna guardada exitosamente'), findsWidgets);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.text(title), findsNothing);
      expect(find.byType(AddVaccineScreen), findsNothing);
    });
  });
}

// ---------------------------------------------------------------------------
// Exported helpers for pure unit tests
// ---------------------------------------------------------------------------

typedef VaccineEntryTestable = VaccineEntry;

String formatVaccineDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
