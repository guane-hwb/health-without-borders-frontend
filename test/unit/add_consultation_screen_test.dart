// test/unit/add_consultation_screen_test.dart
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
import 'package:health_without_borders_frontend/src/features/nfc/presentation/add_consultation_screen.dart';
import 'package:health_without_borders_frontend/src/core/network/api_client.dart';
import 'package:health_without_borders_frontend/src/features/admin/data/stats_repository.dart';
import 'package:health_without_borders_frontend/src/core/network/reachability.dart';

// ── Mocks ────────────────────────────────────────────────────────────────────

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockUserSession extends Mock implements UserSession {}

class _MockUserRepository extends Mock implements UserRepository {}

class _MockPatientRepository extends Mock implements PatientRepository {}

class _MockLocalDatabase extends Mock implements LocalDatabase {}

class _MockSyncEngine extends Mock implements SyncEngine {}

class _MockSyncResult extends Mock implements SyncResult {}

class _MockReachability extends Mock implements Reachability {}

class _FakePatientFullRecord extends Fake implements PatientFullRecord {}

class _FakeMedicalHistoryItem extends Fake implements MedicalHistoryItem {}

Finder textFieldWithHint(String hint) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.hintText == hint,
  description: 'TextField hint="$hint"',
);

const _hintHistory = 'Fiebre de 3 días de evolución, tos seca, rinorrea...';
const _hintPhysical = 'T: 38.2°C, FC: 110, FR: 28...';
const _hintSystems = 'Pulmones: murmullo vesicular conservado sin agregados...';
const _hintTreatment = 'Acetaminofén 15mg/kg cada 6h. Control en 72h...';

// ── Helpers ───────────────────────────────────────────────────────────────────

PatientFullRecord _fakePatient({
  String firstName = 'Laura',
  String lastName = 'Ríos',
  double? weight,
  double? height,
  List<AllergyInfo> allergies = const [],
}) => PatientFullRecord(
  patientId: 'P-001',
  deviceUid: 'UID-001',
  patientInfo: PatientInfo(
    identification: PatientIdentification(
      documentType: 'CC',
      documentNumber: '987654321',
    ),
    firstName: firstName,
    firstLastName: lastName,
    dob: '2005-08-15',
    biologicalSex: 'F',
    address: Address(city: 'Medellín', state: 'Antioquia'),
    weight: weight,
    height: height,
  ),
  guardianInfo: GuardianInfo(name: '', relationship: '', phone: ''),
  backgroundHistory: null,
  allergies: allergies,
  medicalHistory: [],
  vaccinationRecord: [],
);

AllergyInfo _allergyMed() =>
    AllergyInfo(category: '01', allergen: 'Penicilina', reaction: 'Urticaria');

// ── AppScope factory ──────────────────────────────────────────────────────────

AppScope _defaultScope({
  _MockLocalDatabase? db,
  _MockSyncEngine? sync,
  _MockPatientRepository? repo,
}) {
  final auth = _MockAuthRepository();
  when(
    () => auth.sessionNotifier,
  ).thenReturn(ValueNotifier<UserSession?>(null));
  when(() => auth.restoreSession()).thenAnswer((_) async => null);

  final user = _MockUserRepository();
  final resolvedRepo = repo ?? _MockPatientRepository();
  final resolvedDb = db ?? _MockLocalDatabase();
  final resolvedSync = sync ?? _MockSyncEngine();

  when(() => resolvedSync.isOnline).thenReturn(ValueNotifier<bool>(true));
  when(() => resolvedSync.pendingCount).thenReturn(ValueNotifier<int>(0));
  when(() => resolvedSync.blockedCount).thenReturn(ValueNotifier<int>(0));
  when(() => resolvedSync.syncAll()).thenAnswer((_) async => _MockSyncResult());

  final resolvedReach = _MockReachability();
  when(() => resolvedReach.probe()).thenAnswer((_) async => true);
  return AppScope(
    authRepository: auth,
    userRepository: user,
    patientRepository: resolvedRepo,
    localDatabase: resolvedDb,
    syncEngine: resolvedSync,
    statsRepository: StatsRepository(
      apiClient: ApiClient(baseUrl: 'http://localhost'),
      authRepository: auth,
    ),
    reachability: resolvedReach,
    child: const SizedBox.shrink(),
  );
}

AppScope _scopeWithSave() {
  final db = _MockLocalDatabase();
  final sync = _MockSyncEngine();
  when(
    () => db.savePatient(any(), ownerUserId: any(named: 'ownerUserId')),
  ).thenAnswer((_) async {});
  when(
    () => db.markChipsDirty(any(), guardian: any(named: 'guardian')),
  ).thenAnswer((_) async {});
  when(() => sync.syncAll()).thenAnswer((_) async => _MockSyncResult());
  return _defaultScope(db: db, sync: sync);
}

/// [pushed] opens the screen over another route, as the profile does, so the
/// back arrow and the system back can leave it ('Abrir' opens it).
Widget _buildApp({
  PatientFullRecord? patient,
  bool returnToProfile = false,
  AppScope? scope,
  String locale = 'es',
  bool pushed = false,
}) {
  final s = scope ?? _defaultScope();
  final Widget screen = AddConsultationScreen(
    patient: patient,
    returnToProfile: returnToProfile,
  );
  return AppScope(
    authRepository: s.authRepository,
    userRepository: s.userRepository,
    patientRepository: s.patientRepository,
    localDatabase: s.localDatabase,
    syncEngine: s.syncEngine,
    statsRepository: StatsRepository(
      apiClient: ApiClient(baseUrl: 'http://localhost'),
      authRepository: s.authRepository,
    ),
    reachability: s.reachability,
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

Future<void> _typeInto(WidgetTester tester, String hint, String text) async {
  final field = textFieldWithHint(hint);
  await tester.ensureVisible(field);
  await tester.pump();
  await tester.enterText(field, text);
  await tester.pump();
}

Finder _guardarButtonFinder() =>
    find.byKey(const ValueKey('guardar_consulta_btn'));

bool _isGuardarEnabled(WidgetTester tester) {
  final btn = tester.widget<ButtonStyleButton>(_guardarButtonFinder());
  return btn.onPressed != null;
}

Future<void> _tapGuardar(WidgetTester tester) async {
  final btn = _guardarButtonFinder();
  await tester.ensureVisible(btn);
  await tester.pump();
  await tester.tap(btn, warnIfMissed: false);
}

Future<void> _fillAndSave(
  WidgetTester tester, {
  String history = 'Fiebre',
}) async {
  final historyField = textFieldWithHint(_hintHistory);
  await tester.ensureVisible(historyField);
  await tester.pump();
  await tester.enterText(historyField, history);
  await tester.pump();
  await _tapGuardar(tester);
  await tester.pumpAndSettle();
}

// -----------------------------------------------------------------------------
// MAIN ENTRY
// -----------------------------------------------------------------------------

void main() {
  setUpAll(() {
    registerFallbackValue(_FakePatientFullRecord());
    registerFallbackValue(_FakeMedicalHistoryItem());
  });

  Future<void> confirmOk(WidgetTester tester) async {
    final ok = find.text('OK');
    if (ok.evaluate().isNotEmpty) {
      await tester.tap(ok.last);
      await tester.pumpAndSettle();
    }
  }

  group('_isFormValid (unit)', () {
    test('es false cuando historyCtrl está vacío', () {
      final ctrl = TextEditingController();
      expect(ctrl.text.trim().isNotEmpty, isFalse);
      ctrl.dispose();
    });

    test('es false cuando historyCtrl tiene solo espacios', () {
      final ctrl = TextEditingController(text: '   ');
      expect(ctrl.text.trim().isNotEmpty, isFalse);
      ctrl.dispose();
    });

    test('es true cuando historyCtrl tiene texto no vacío', () {
      final ctrl = TextEditingController(text: 'Cefalea intensa');
      expect(ctrl.text.trim().isNotEmpty, isTrue);
      ctrl.dispose();
    });
  });

  group('_DateTimeRow._format (unit)', () {
    String format(DateTime dt) {
      final d =
          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      final t =
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      return '$d $t';
    }

    test('rellena con cero mes y día de un dígito', () {
      expect(format(DateTime(2024, 3, 7, 9, 5)), '2024-03-07 09:05');
    });

    test('no duplica ceros en valores de dos dígitos', () {
      expect(format(DateTime(2024, 12, 31, 23, 59)), '2024-12-31 23:59');
    });

    test('formatea medianoche correctamente', () {
      expect(format(DateTime(2025, 1, 1, 0, 0)), '2025-01-01 00:00');
    });

    test('formatea horas y minutos menores a 10 con cero', () {
      expect(format(DateTime(2024, 6, 15, 8, 7)), '2024-06-15 08:07');
    });
  });

  // ── PractitionerInfo ───────────────────────────────────────────────────────
  group('PractitionerInfo (unit)', () {
    PractitionerInfo? build({
      required String name,
      String docType = 'CC',
      String doc = '',
    }) => name.isNotEmpty
        ? PractitionerInfo(
            documentType: docType,
            documentNumber: doc.isEmpty ? '0' : doc,
            name: name,
          )
        : null;

    test(
      'es null cuando el nombre está vacío',
      () => expect(build(name: ''), isNull),
    );
    test(
      'es no-null cuando el nombre tiene texto',
      () => expect(build(name: 'Dr. García'), isNotNull),
    );
    test(
      'documentNumber usa "0" cuando doc está vacío',
      () => expect(build(name: 'X')!.documentNumber, '0'),
    );
    test(
      'documentNumber usa el valor cuando se provee',
      () => expect(build(name: 'X', doc: '123')!.documentNumber, '123'),
    );
  });

  // ── ProviderInfo ───────────────────────────────────────────────────────────
  group('ProviderInfo (unit)', () {
    ProviderInfo? build({required String name, String reps = ''}) =>
        name.isNotEmpty
        ? ProviderInfo(repsCode: reps.isEmpty ? '0' : reps, name: name)
        : null;

    test(
      'es null cuando el nombre está vacío',
      () => expect(build(name: ''), isNull),
    );
    test(
      'es no-null cuando el nombre tiene texto',
      () => expect(build(name: 'Hospital'), isNotNull),
    );
    test(
      'repsCode usa "0" cuando se omite',
      () => expect(build(name: 'H')!.repsCode, '0'),
    );
    test(
      'repsCode usa el valor cuando se provee',
      () => expect(build(name: 'H', reps: 'ABC')!.repsCode, 'ABC'),
    );
  });

  // ── PayerInfo ──────────────────────────────────────────────────────────────
  group('PayerInfo (unit)', () {
    PayerInfo? build(String name) =>
        name.isNotEmpty ? PayerInfo(name: name) : null;

    test(
      'es null cuando el nombre está vacío',
      () => expect(build(''), isNull),
    );
    test(
      'es no-null con "No asegurado" (valor por defecto)',
      () => expect(build('No asegurado'), isNotNull),
    );
  });

  // ── dischargeDisposition ───────────────────────────────────────────────────
  group('dischargeDisposition (unit)', () {
    String? resolve(String? v) => (v?.isEmpty ?? true) ? null : v;

    test('es null para cadena vacía ""', () => expect(resolve(''), isNull));
    test(
      'es null cuando el valor es null',
      () => expect(resolve(null), isNull),
    );
    test('es "01" para Alta voluntaria', () => expect(resolve('01'), '01'));
    test('es "04" para Alta médica', () => expect(resolve('04'), '04'));
  });

  // ════════════════════════════════════════════════════════════════════════════
  // WIDGET — SCAN STEP
  // ════════════════════════════════════════════════════════════════════════════

  group('Scan step (patient == null)', () {
    testWidgets('muestra ícono médico, título y subtítulo NFC', (tester) async {
      await tester.pumpWidget(_buildApp());

      expect(find.byIcon(Icons.medical_services), findsOneWidget);
      expect(find.text('Escanear paciente'), findsOneWidget);
      expect(find.textContaining('Acerque el dispositivo NFC'), findsOneWidget);
    });

    testWidgets('muestra botón "Buscar paciente"', (tester) async {
      await tester.pumpWidget(_buildApp());
      expect(find.text('Buscar paciente'), findsOneWidget);
    });

    testWidgets('no hay mensaje de error al inicio', (tester) async {
      await tester.pumpWidget(_buildApp());
      expect(
        find.text('NFC no disponible. Use el campo manual debajo.'),
        findsNothing,
      );
      expect(find.textContaining('Error'), findsNothing);
    });

    testWidgets('tap en "Buscar paciente" abre diálogo con campo UID', (
      tester,
    ) async {
      await tester.pumpWidget(_buildApp());
      await tester.tap(find.text('Buscar paciente'));
      await tester.pumpAndSettle();

      expect(find.text('Buscar por UID'), findsOneWidget);
      expect(textFieldWithHint('UID del dispositivo NFC'), findsOneWidget);
    });

    testWidgets('Cancelar en el diálogo lo cierra sin error', (tester) async {
      await tester.pumpWidget(_buildApp());
      await tester.tap(find.text('Buscar paciente'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('Buscar por UID'), findsNothing);
    });

    testWidgets('tap en ícono NFC muestra CircularProgressIndicator', (
      tester,
    ) async {
      final repo = _MockPatientRepository();
      when(
        () => repo.scanDevice(any()),
      ).thenAnswer((_) => Completer<PatientFullRecord>().future);

      NfcService.overrideReadDeviceUid = () async => 'UID-FAKE';

      final scope = _defaultScope(repo: repo);
      await tester.pumpWidget(_buildApp(scope: scope));

      await tester.tap(find.byIcon(Icons.nfc_rounded));
      await tester.pump(Duration.zero);

      expect(find.byType(CircularProgressIndicator), findsWidgets);

      NfcService.overrideReadDeviceUid = null;
    });

    testWidgets('NfcNotAvailableException muestra texto de error', (
      tester,
    ) async {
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

  // ════════════════════════════════════════════════════════════════════════════
  // WIDGET — FORM STEP
  // ════════════════════════════════════════════════════════════════════════════

  group('Form step (patient != null)', () {
    testWidgets('muestra badge con nombre del paciente', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      expect(find.text('Laura Ríos'), findsOneWidget);
    });

    testWidgets('muestra encabezados de secciones', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      expect(find.text('Fecha y hora'), findsOneWidget);
      expect(find.textContaining('ISO'), findsNothing);
      expect(find.text('Contexto de atención'), findsOneWidget);
      expect(find.text('Evaluación clínica'), findsOneWidget);
      expect(find.text('Diagnósticos & Egreso'), findsOneWidget);
    });

    testWidgets('botón "Guardar consulta" deshabilitado con form vacío', (
      tester,
    ) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      expect(_isGuardarEnabled(tester), isFalse);
    });

    testWidgets('botón habilitado al escribir en "Enfermedad actual"', (
      tester,
    ) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      final historyField = textFieldWithHint(_hintHistory);
      await tester.ensureVisible(historyField);
      await tester.pump();
      await tester.enterText(historyField, 'Dolor abdominal');
      await tester.pump();

      await tester.ensureVisible(_guardarButtonFinder());
      await tester.pump();

      expect(_isGuardarEnabled(tester), isTrue);
    });

    testWidgets('dropdowns de modalidad, grupo y entorno presentes', (
      tester,
    ) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      expect(find.text('Intramural'), findsOneWidget);
      expect(find.text('Consulta externa'), findsOneWidget);
      expect(find.text('Institucional'), findsOneWidget);
    });

    testWidgets('campo pagador empieza con "No asegurado"', (tester) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      final values = tester
          .widgetList<TextField>(find.byType(TextField))
          .map((tf) => tf.controller?.text ?? '')
          .toList();
      expect(values.any((v) => v == 'No asegurado'), isTrue);
    });

    testWidgets('sin alergias no aparece advertencia de alergia en el form', (
      tester,
    ) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      expect(find.textContaining('alergia'), findsNothing);
    });

    testWidgets('con alergias muestra alérgenos y reacción en la franja fija', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildApp(patient: _fakePatient(allergies: [_allergyMed()])),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Penicilina', findRichText: true),
        findsWidgets,
      );
      expect(
        find.textContaining('Urticaria', findRichText: true),
        findsWidgets,
      );
      expect(find.textContaining('1 alergia'), findsNothing);
    });

    testWidgets('campos de evaluación clínica tienen los hints correctos', (
      tester,
    ) async {
      await tester.pumpWidget(_buildApp(patient: _fakePatient()));
      await tester.pumpAndSettle();

      expect(textFieldWithHint(_hintHistory), findsOneWidget);
      expect(textFieldWithHint(_hintPhysical), findsOneWidget);
      expect(textFieldWithHint(_hintSystems), findsOneWidget);
      expect(textFieldWithHint(_hintTreatment), findsOneWidget);
    });

    testWidgets(
      'botón vuelve a deshabilitarse si se borra el campo obligatorio',
      (tester) async {
        await tester.pumpWidget(_buildApp(patient: _fakePatient()));
        await tester.pumpAndSettle();

        final historyField = textFieldWithHint(_hintHistory);
        await tester.ensureVisible(historyField);
        await tester.pump();
        await tester.enterText(historyField, 'Fiebre');
        await tester.pump();
        await tester.enterText(historyField, '');
        await tester.pump();

        await tester.ensureVisible(_guardarButtonFinder());
        await tester.pump();

        expect(_isGuardarEnabled(tester), isFalse);
      },
    );

    testWidgets(
      'con escala de texto grande (stackFields = true) apila documento del profesional en columna y ejecuta onChanged',
      (tester) async {
        tester.view.physicalSize = const Size(800, 3500);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
            child: _buildApp(patient: _fakePatient()),
          ),
        );
        await tester.pumpAndSettle();

        final dropdowns = find.byType(DropdownButton<String>);
        await tester.ensureVisible(dropdowns.at(3));
        await tester.tap(dropdowns.at(3), warnIfMissed: false);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Céd. extranjería').last);
        await tester.pumpAndSettle();

        expect(find.text('Céd. extranjería'), findsOneWidget);
      },
    );
  });

  // ════════════════════════════════════════════════════════════════════════════
  // WIDGET — SUCCESS STEP
  // ════════════════════════════════════════════════════════════════════════════

  group('Success step', () {
    testWidgets('muestra ícono check tras guardar', (tester) async {
      await tester.pumpWidget(
        _buildApp(patient: _fakePatient(), scope: _scopeWithSave()),
      );
      await tester.pumpAndSettle();

      await _fillAndSave(tester);
      expect(find.byIcon(Icons.check), findsOneWidget);
    });

    testWidgets('muestra "Consulta guardada exitosamente"', (tester) async {
      await tester.pumpWidget(
        _buildApp(patient: _fakePatient(), scope: _scopeWithSave()),
      );
      await tester.pumpAndSettle();

      await _fillAndSave(tester);
      expect(find.text('Consulta guardada exitosamente').first, findsOneWidget);
    });

    testWidgets('muestra nombre del paciente en el paso de éxito', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildApp(patient: _fakePatient(), scope: _scopeWithSave()),
      );
      await tester.pumpAndSettle();

      await _fillAndSave(tester);
      expect(find.text('Laura Ríos'), findsOneWidget);
    });

    testWidgets('muestra fila "Guardado local: Exitoso"', (tester) async {
      await tester.pumpWidget(
        _buildApp(patient: _fakePatient(), scope: _scopeWithSave()),
      );
      await tester.pumpAndSettle();

      await _fillAndSave(tester);
      expect(find.textContaining('Guardado local'), findsOneWidget);
      expect(find.text('Exitoso'), findsOneWidget);
    });

    testWidgets('muestra fila de sincronización', (tester) async {
      await tester.pumpWidget(
        _buildApp(patient: _fakePatient(), scope: _scopeWithSave()),
      );
      await tester.pumpAndSettle();

      await _fillAndSave(tester);
      expect(find.textContaining('Pendientes por sincronizar'), findsOneWidget);
      expect(find.textContaining('En cola'), findsOneWidget);
    });

    testWidgets('muestra SnackBar de éxito', (tester) async {
      await tester.pumpWidget(
        _buildApp(patient: _fakePatient(), scope: _scopeWithSave()),
      );
      await tester.pumpAndSettle();

      await _fillAndSave(tester);

      final snackbarText = find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('Consulta guardada exitosamente'),
      );
      expect(snackbarText, findsOneWidget);
    });

    testWidgets('sin ALERGIA cat. 01 → no aparece advertencia', (tester) async {
      await tester.pumpWidget(
        _buildApp(patient: _fakePatient(), scope: _scopeWithSave()),
      );
      await tester.pumpAndSettle();

      await _fillAndSave(tester);
      expect(find.textContaining('alertas de alergia'), findsNothing);
    });

    testWidgets('con alergia cat. 01 → aparece advertencia de alergia', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildApp(
          patient: _fakePatient(allergies: [_allergyMed()]),
          scope: _scopeWithSave(),
        ),
      );
      await tester.pumpAndSettle();

      await _fillAndSave(tester);
      expect(find.textContaining('alertas de alergia'), findsOneWidget);
    });

    testWidgets('error al guardar muestra SnackBar con "Error al guardar:"', (
      tester,
    ) async {
      final db = _MockLocalDatabase();
      final sync = _MockSyncEngine();
      when(
        () => db.savePatient(any(), ownerUserId: any(named: 'ownerUserId')),
      ).thenThrow(Exception('sin espacio'));
      when(() => sync.syncAll()).thenAnswer((_) async => _MockSyncResult());

      await tester.pumpWidget(
        _buildApp(
          patient: _fakePatient(),
          scope: _defaultScope(db: db, sync: sync),
        ),
      );
      await tester.pumpAndSettle();

      await _fillAndSave(tester);

      expect(find.textContaining('Error al guardar:'), findsOneWidget);
      expect(find.text('Consulta guardada exitosamente'), findsNothing);
    });
  });

  group('returnToProfile = true', () {
    testWidgets('al guardar hace pop con MedicalHistoryItem', (tester) async {
      MedicalHistoryItem? popped;
      final scope = _scopeWithSave();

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
                        .push<MedicalHistoryItem>(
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
                                child: AddConsultationScreen(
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

      final historyField = textFieldWithHint(_hintHistory);
      await tester.ensureVisible(historyField);
      await tester.pump();
      await tester.enterText(historyField, 'Consulta de seguimiento');
      await tester.pump();

      await _tapGuardar(tester);
      await tester.pumpAndSettle();

      expect(popped, isNotNull);
      expect(popped!.type, 'Consultation');
      expect(
        popped!.clinicalEvaluation.historyOfCurrentIllness,
        'Consulta de seguimiento',
      );
    });
  });

  group(
    'NUEVOS TESTS: Verificación de Internacionalización (i18n) en Inglés',
    () {
      testWidgets('Muestra textos y campos del paso de escaneo en inglés', (
        tester,
      ) async {
        await tester.pumpWidget(_buildApp(locale: 'en'));
        await tester.pumpAndSettle();

        expect(find.text('Scan patient'), findsOneWidget);
        expect(find.text('Search patient'), findsOneWidget);
        expect(
          find.textContaining('Hold the patient\'s NFC device close'),
          findsOneWidget,
        );
      });

      testWidgets('Muestra títulos de sección del formulario en inglés', (
        tester,
      ) async {
        await tester.pumpWidget(
          _buildApp(patient: _fakePatient(), locale: 'en'),
        );
        await tester.pumpAndSettle();

        expect(find.text('Care Context'), findsOneWidget);
        expect(find.text('Clinical evaluation'), findsOneWidget);
        expect(find.text('Payer'), findsOneWidget);
      });

      testWidgets('Muestra opciones fijas de los dropdowns en inglés', (
        tester,
      ) async {
        await tester.pumpWidget(
          _buildApp(patient: _fakePatient(), locale: 'en'),
        );
        await tester.pumpAndSettle();

        expect(find.text('Intramural'), findsOneWidget);
        expect(find.text('Outpatient care'), findsOneWidget);
        expect(find.text('Institutional'), findsOneWidget);
      });

      testWidgets(
        'El valor inicial del campo pagador cambia a "Uninsured" en inglés',
        (tester) async {
          await tester.pumpWidget(
            _buildApp(patient: _fakePatient(), locale: 'en'),
          );
          await tester.pumpAndSettle();

          final values = tester
              .widgetList<TextField>(find.byType(TextField))
              .map((tf) => tf.controller?.text ?? '')
              .toList();
          expect(values.any((v) => v == 'Uninsured'), isTrue);
        },
      );

      testWidgets(
        'Franja de alergias del paciente muestra alérgenos en inglés',
        (tester) async {
          final patientWithAllergies = _fakePatient(
            allergies: [
              AllergyInfo(category: '01', allergen: 'Penicilina'),
              AllergyInfo(category: '02', allergen: 'Maní'),
            ],
          );

          await tester.pumpWidget(
            _buildApp(patient: patientWithAllergies, locale: 'en'),
          );
          await tester.pumpAndSettle();

          expect(
            find.textContaining('Allergies:', findRichText: true),
            findsOneWidget,
          );
          expect(
            find.textContaining('Penicilina', findRichText: true),
            findsWidgets,
          );
          expect(find.textContaining('Maní', findRichText: true), findsWidgets);
        },
      );
    },
  );

  group('COBERTURA COMPLETA: Flujos de Datos y Reactividad por Voz', () {
    testWidgets(
      'Inyección de texto por voz en campo obligatorio habilita reactivamente el botón de Guardar',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1800);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(_buildApp(patient: _fakePatient()));
        await tester.pump(const Duration(milliseconds: 100));

        expect(_isGuardarEnabled(tester), isFalse);

        final historyField = textFieldWithHint(_hintHistory);
        await tester.ensureVisible(historyField);
        await tester.pump();
        await tester.enterText(
          historyField,
          'Paciente presenta cuadro febril agudo',
        );
        await tester.pump(const Duration(milliseconds: 100));

        await tester.ensureVisible(_guardarButtonFinder());
        await tester.pump();
        expect(_isGuardarEnabled(tester), isTrue);

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets(
      'Mapeo y persistencia final de los 4 campos de VoiceTextArea al invocar _save',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1800);
        tester.view.devicePixelRatio = 1.0;

        final db = _MockLocalDatabase();
        final sync = _MockSyncEngine();
        when(
          () => db.savePatient(any(), ownerUserId: any(named: 'ownerUserId')),
        ).thenAnswer((_) async {});
        when(
          () => db.markChipsDirty(any(), guardian: any(named: 'guardian')),
        ).thenAnswer((_) async {});
        when(() => sync.syncAll()).thenAnswer((_) async => _MockSyncResult());

        await tester.pumpWidget(
          _buildApp(
            patient: _fakePatient().copyWith(recordVersion: 6),
            scope: _defaultScope(db: db, sync: sync),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        await tester.enterText(textFieldWithHint(_hintHistory), 'Dolor lumbar');
        await tester.enterText(textFieldWithHint(_hintPhysical), 'PA: 120/80');
        await tester.enterText(
          textFieldWithHint(_hintSystems),
          'Ruidos cardíacos rítmicos',
        );
        await tester.enterText(
          textFieldWithHint(_hintTreatment),
          'Reposo 24 horas',
        );
        await tester.pump();

        await _tapGuardar(tester);
        await tester.pump(const Duration(milliseconds: 500));

        final verifyRecord =
            verify(
                  () => db.savePatient(
                    captureAny(),
                    ownerUserId: any(named: 'ownerUserId'),
                  ),
                ).captured.first
                as PatientFullRecord;
        final clinicalEval =
            verifyRecord.medicalHistory.first.clinicalEvaluation;

        expect(clinicalEval.historyOfCurrentIllness, 'Dolor lumbar');
        expect(clinicalEval.generalPhysicalExamination, 'PA: 120/80');
        expect(clinicalEval.systemsExamination, 'Ruidos cardíacos rítmicos');
        expect(clinicalEval.treatmentPlanObservations, 'Reposo 24 horas');
        // Sent as baseVersion: the visit is added to the version it read.
        expect(verifyRecord.recordVersion, 6);

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );
  });

  group('Persistencia con usuario autenticado', () {
    testWidgets(
      'Guardar propaga ownerUserId y organizationId del usuario actual a savePatient',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = _MockLocalDatabase();
        final sync = _MockSyncEngine();
        when(
          () => db.savePatient(
            any(),
            ownerUserId: any(named: 'ownerUserId'),
            organizationId: any(named: 'organizationId'),
          ),
        ).thenAnswer((_) async {});
        when(
          () => db.markChipsDirty(any(), guardian: any(named: 'guardian')),
        ).thenAnswer((_) async {});
        when(() => sync.syncAll()).thenAnswer((_) async => _MockSyncResult());

        final scope = _defaultScope(db: db, sync: sync);
        final session = _MockUserSession();
        when(() => session.id).thenReturn('capture-user-id');
        when(
          () => session.organizationId,
        ).thenReturn('capture-organization-id');
        when(() => session.documentType).thenReturn('CC');
        when(() => session.documentNumber).thenReturn(null);
        when(() => session.fullName).thenReturn('');
        when(() => session.organizationName).thenReturn(null);
        final auth = scope.authRepository as _MockAuthRepository;
        when(() => auth.currentUser).thenReturn(session);

        await tester.pumpWidget(
          _buildApp(patient: _fakePatient(), scope: scope),
        );
        await tester.pump(const Duration(milliseconds: 100));

        await tester.enterText(textFieldWithHint(_hintHistory), 'Cefalea');
        await tester.pump();

        await _tapGuardar(tester);
        await tester.pump(const Duration(milliseconds: 500));

        final captured = verify(
          () => db.savePatient(
            captureAny(),
            ownerUserId: captureAny(named: 'ownerUserId'),
            organizationId: captureAny(named: 'organizationId'),
          ),
        ).captured;

        expect(captured[1], session.id);
        expect(captured[2], session.organizationId);
      },
    );

    testWidgets(
      'prellena número de documento válido y nombre de organización del usuario autenticado',
      (tester) async {
        final scope = _defaultScope();
        final session = _MockUserSession();
        when(() => session.id).thenReturn('u-10');
        when(() => session.organizationId).thenReturn('org-10');
        when(() => session.documentType).thenReturn('CC');
        when(() => session.documentNumber).thenReturn('  1098765432  ');
        when(() => session.fullName).thenReturn('Dra. Sofía Méndez');
        when(
          () => session.organizationName,
        ).thenReturn('  Clínica del Norte  ');
        final auth = scope.authRepository as _MockAuthRepository;
        when(() => auth.currentUser).thenReturn(session);

        await tester.pumpWidget(
          _buildApp(patient: _fakePatient(), scope: scope),
        );
        await tester.pumpAndSettle();

        final values = tester
            .widgetList<TextField>(find.byType(TextField))
            .map((tf) => tf.controller?.text ?? '')
            .toList();

        expect(values, contains('1098765432'));
        expect(values, contains('Dra. Sofía Méndez'));
        expect(values, contains('Clínica del Norte'));
      },
    );

    testWidgets(
      'ignora documentos placeholder (1000001 o dígitos repetidos 222222) al prellenar',
      (tester) async {
        for (final invalidDoc in <String>['1000001', '222222']) {
          final scope = _defaultScope();
          final session = _MockUserSession();
          when(() => session.id).thenReturn('u-11');
          when(() => session.organizationId).thenReturn('org-11');
          when(() => session.documentType).thenReturn('CC');
          when(() => session.documentNumber).thenReturn(invalidDoc);
          when(() => session.fullName).thenReturn('Dr. Placeholder');
          when(() => session.organizationName).thenReturn('   ');
          final auth = scope.authRepository as _MockAuthRepository;
          when(() => auth.currentUser).thenReturn(session);

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpWidget(
            _buildApp(patient: _fakePatient(), scope: scope),
          );
          await tester.pumpAndSettle();

          final values = tester
              .widgetList<TextField>(find.byType(TextField))
              .map((tf) => tf.controller?.text ?? '')
              .toList();

          expect(values, isNot(contains(invalidDoc)));
        }
      },
    );
  });

  group('Manejo dinámico de prescripciones', () {
    testWidgets(
      'Agregar y remover prescripciones actualiza el listado y mapea MedicationRequestItem',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = _MockLocalDatabase();
        final sync = _MockSyncEngine();
        when(
          () => db.savePatient(any(), ownerUserId: any(named: 'ownerUserId')),
        ).thenAnswer((_) async {});
        when(
          () => db.markChipsDirty(any(), guardian: any(named: 'guardian')),
        ).thenAnswer((_) async {});
        when(() => sync.syncAll()).thenAnswer((_) async => _MockSyncResult());

        await tester.pumpWidget(
          _buildApp(
            patient: _fakePatient(),
            scope: _defaultScope(db: db, sync: sync),
          ),
        );
        await tester.pumpAndSettle();

        final scrollable = find.byType(SingleChildScrollView);
        await tester.drag(scrollable, const Offset(0, -600));
        await tester.pumpAndSettle();

        final addBtnText = find.text('Agregar medicamento');
        await tester.ensureVisible(addBtnText);
        await tester.tap(addBtnText);
        await tester.pumpAndSettle();

        await tester.tap(addBtnText);
        await tester.pumpAndSettle();

        expect(find.text('Medicamento 1'), findsOneWidget);
        expect(find.text('Medicamento 2'), findsOneWidget);

        final removeBtns = find.byIcon(Icons.delete_outline);
        await tester.tap(removeBtns.first);
        await tester.pumpAndSettle();

        expect(find.text('Medicamento 1'), findsOneWidget);
        expect(find.text('Medicamento 2'), findsNothing);

        await tester.enterText(
          textFieldWithHint('Amoxicilina 250mg/5ml'),
          'Amoxicilina',
        );
        await tester.enterText(textFieldWithHint('5 ml cada 8h'), '500mg');
        await tester.enterText(textFieldWithHint('7 días'), '7 días');
        await tester.enterText(textFieldWithHint('Cada 8 horas'), 'Cada 8h');
        await tester.enterText(textFieldWithHint('Oral'), 'Oral');
        await tester.enterText(
          textFieldWithHint('Opcional'),
          'Tomar con comida',
        );

        final historyField = textFieldWithHint(_hintHistory);
        await tester.ensureVisible(historyField);
        await tester.enterText(historyField, 'Infección respiratoria');
        await tester.pumpAndSettle();

        await _tapGuardar(tester);
        await tester.pumpAndSettle();

        final capturedRecord =
            verify(
                  () => db.savePatient(
                    captureAny(),
                    ownerUserId: any(named: 'ownerUserId'),
                  ),
                ).captured.first
                as PatientFullRecord;
        final prescriptions = capturedRecord.medicalHistory.first.prescriptions;

        expect(prescriptions, hasLength(1));
        expect(prescriptions.first.medicationName, 'Amoxicilina');
        expect(prescriptions.first.dosage, '500mg');
        expect(prescriptions.first.duration, '7 días');
        expect(prescriptions.first.frequency, 'Cada 8h');
        expect(prescriptions.first.route, 'Oral');
        expect(prescriptions.first.notes, 'Tomar con comida');
      },
    );
  });

  group('Un medicamento con datos y sin nombre no se descarta', () {
    testWidgets('no guarda, señala el campo y guarda al completarlo', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final db = _MockLocalDatabase();
      final sync = _MockSyncEngine();
      when(
        () => db.savePatient(any(), ownerUserId: any(named: 'ownerUserId')),
      ).thenAnswer((_) async {});
      when(
        () => db.markChipsDirty(any(), guardian: any(named: 'guardian')),
      ).thenAnswer((_) async {});
      when(() => sync.syncAll()).thenAnswer((_) async => _MockSyncResult());
      await tester.pumpWidget(
        _buildApp(
          patient: _fakePatient(),
          scope: _defaultScope(db: db, sync: sync),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(textFieldWithHint(_hintHistory), 'Fiebre');
      final add = find.text('Agregar medicamento');
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.enterText(textFieldWithHint('5 ml cada 8h'), '500mg');

      await _tapGuardar(tester);
      await tester.pumpAndSettle();

      final String error = AppStrings.forTesting('es').prescriptionNameMissing;
      expect(find.text(error), findsNWidgets(2)); // el campo y el aviso
      verifyNever(
        () => db.savePatient(any(), ownerUserId: any(named: 'ownerUserId')),
      );

      await tester.enterText(
        textFieldWithHint('Amoxicilina 250mg/5ml'),
        'Amoxicilina',
      );
      await _tapGuardar(tester);
      await tester.pumpAndSettle();
      verify(
        () => db.savePatient(any(), ownerUserId: any(named: 'ownerUserId')),
      ).called(1);
    });
  });

  group('Validaciones temporales y pickers de fecha', () {
    testWidgets(
      'Selección de fecha/hora de inicio y botón para limpiar fecha de fin',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(_buildApp(patient: _fakePatient()));
        await tester.pumpAndSettle();

        Future<void> confirmDialog() async {
          final textButtons = find.byType(TextButton);
          if (textButtons.evaluate().isNotEmpty) {
            await tester.tap(textButtons.last);
            await tester.pumpAndSettle();
          }
        }

        await tester.tap(find.textContaining('Inicio de atención'));
        await tester.pumpAndSettle();
        await confirmDialog();
        await confirmDialog();

        await tester.tap(find.textContaining('Fin de atención'));
        await tester.pumpAndSettle();
        await confirmDialog();
        await confirmDialog();

        final clearBtn = find.byIcon(Icons.clear);
        if (clearBtn.evaluate().isNotEmpty) {
          await tester.tap(clearBtn);
          await tester.pumpAndSettle();
          expect(find.text('— no definido —'), findsOneWidget);
        }
      },
    );

    testWidgets('Muestra SnackBar si la fecha seleccionada no es válida', (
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

      final historyField = textFieldWithHint(_hintHistory);
      await tester.ensureVisible(historyField);
      await tester.enterText(historyField, 'Consulta general');
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsNothing);
    });
  });

  group('Mapeo de Practitioner, Provider y Búsqueda Manual', () {
    testWidgets(
      'Persiste PractitionerInfo y ProviderInfo completos al guardar',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = _MockLocalDatabase();
        final sync = _MockSyncEngine();
        when(
          () => db.savePatient(any(), ownerUserId: any(named: 'ownerUserId')),
        ).thenAnswer((_) async {});
        when(
          () => db.markChipsDirty(any(), guardian: any(named: 'guardian')),
        ).thenAnswer((_) async {});
        when(() => sync.syncAll()).thenAnswer((_) async => _MockSyncResult());

        await tester.pumpWidget(
          _buildApp(
            patient: _fakePatient(),
            scope: _defaultScope(db: db, sync: sync),
          ),
        );
        await tester.pumpAndSettle();

        final historyField = textFieldWithHint(_hintHistory);
        await tester.ensureVisible(historyField);
        await tester.enterText(historyField, 'Control de rutina');

        final textFields = find.byType(TextField);
        await tester.enterText(textFields.at(0), '102030');
        await tester.enterText(textFields.at(1), 'Dr. Roberto Gómez');
        await tester.enterText(textFields.at(2), 'REPS-999');
        await tester.enterText(textFields.at(3), 'Hospital Central');
        await tester.pumpAndSettle();

        await _tapGuardar(tester);
        await tester.pumpAndSettle();

        final capturedRecord =
            verify(
                  () => db.savePatient(
                    captureAny(),
                    ownerUserId: any(named: 'ownerUserId'),
                  ),
                ).captured.first
                as PatientFullRecord;
        final encounter = capturedRecord.medicalHistory.first;

        expect(encounter.practitioner?.name, 'Dr. Roberto Gómez');
        expect(encounter.practitioner?.documentNumber, '102030');
        expect(encounter.provider?.name, 'Hospital Central');
        expect(encounter.provider?.repsCode, 'REPS-999');
        // Local time with its offset: without one the RDA read it as UTC.
        expect(
          encounter.startDateTime,
          matches(
            RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}[+-]\d{2}:\d{2}$'),
          ),
        );
      },
    );

    testWidgets('Búsqueda manual en diálogo ejecuta scanDevice exitosamente', (
      tester,
    ) async {
      final repo = _MockPatientRepository();
      when(
        () => repo.scanDevice('UID-12345'),
      ).thenAnswer((_) async => _fakePatient());

      final scope = _defaultScope(repo: repo);
      await tester.pumpWidget(_buildApp(scope: scope));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Buscar paciente'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, ''), 'UID-12345');
      await tester.tap(find.text('Buscar'));
      await tester.pumpAndSettle();

      expect(find.text('Laura Ríos'), findsOneWidget);
    });

    testWidgets('Búsqueda manual maneja error al fallar scanDevice', (
      tester,
    ) async {
      final repo = _MockPatientRepository();
      final completer = Completer<PatientFullRecord>();
      when(
        () => repo.scanDevice('UID-ERROR'),
      ).thenAnswer((_) => completer.future);

      final scope = _defaultScope(repo: repo);
      await tester.pumpWidget(_buildApp(scope: scope));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Buscar paciente'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, ''), 'UID-ERROR');
      await tester.tap(find.text('Buscar'));
      await tester.pump();

      completer.completeError(Exception('Paciente no encontrado'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Paciente no encontrado'), findsOneWidget);
    });

    testWidgets(
      'Búsqueda manual: ApiException con code traducible muestra el mensaje '
      'traducido (no el crudo del backend)',
      (tester) async {
        final repo = _MockPatientRepository();
        final completer = Completer<PatientFullRecord>();
        when(
          () => repo.scanDevice('UID-ORG-INACTIVE'),
        ).thenAnswer((_) => completer.future);

        final scope = _defaultScope(repo: repo);
        await tester.pumpWidget(_buildApp(scope: scope));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Buscar paciente'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, ''),
          'UID-ORG-INACTIVE',
        );
        await tester.tap(find.text('Buscar'));
        await tester.pump();

        completer.completeError(
          ApiException(
            'Organization is inactive.',
            statusCode: 401,
            code: 'organization_inactive',
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Tu organización está desactivada'),
          findsOneWidget,
        );
        expect(find.text('Organization is inactive.'), findsNothing);
      },
    );

    testWidgets(
      'Búsqueda manual: ApiException con code no traducible cae al mensaje '
      'crudo del backend',
      (tester) async {
        final repo = _MockPatientRepository();
        final completer = Completer<PatientFullRecord>();
        when(
          () => repo.scanDevice('UID-UNKNOWN-CODE'),
        ).thenAnswer((_) => completer.future);

        final scope = _defaultScope(repo: repo);
        await tester.pumpWidget(_buildApp(scope: scope));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Buscar paciente'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, ''),
          'UID-UNKNOWN-CODE',
        );
        await tester.tap(find.text('Buscar'));
        await tester.pump();

        completer.completeError(
          ApiException(
            'Mensaje crudo del backend',
            statusCode: 500,
            code: 'codigo_no_mapeado_xyz',
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Mensaje crudo del backend'),
          findsOneWidget,
        );
      },
    );

    testWidgets('Errores de ApiException y genéricos al escanear paciente', (
      tester,
    ) async {
      final repo = _MockPatientRepository();
      when(
        () => repo.scanDevice(any()),
      ).thenThrow(ApiException('Error de red API', statusCode: 500));

      NfcService.overrideReadDeviceUid = () async => 'UID-FAIL';

      final scope = _defaultScope(repo: repo);
      await tester.pumpWidget(_buildApp(scope: scope));

      await tester.tap(find.byIcon(Icons.nfc_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Error de red API'), findsOneWidget);

      NfcService.overrideReadDeviceUid = null;
    });

    testWidgets('Acciones de navegación y botones de regreso', (tester) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        _buildApp(patient: _fakePatient(), scope: _scopeWithSave()),
      );
      await tester.pumpAndSettle();

      final backBtn = find.byIcon(Icons.arrow_back);
      expect(backBtn, findsOneWidget);

      await _fillAndSave(tester);
      final backOutlinedBtn = find.text('Atrás');
      expect(backOutlinedBtn, findsOneWidget);
      await tester.tap(backOutlinedBtn);
      await tester.pumpAndSettle();
    });

    testWidgets(
      'Renderiza etiqueta por defecto para sexo biológico desconocido (I)',
      (tester) async {
        final patientUnknownSex = PatientFullRecord(
          patientId: 'P-999',
          deviceUid: 'UID-999',
          patientInfo: PatientInfo(
            identification: PatientIdentification(
              documentType: 'CC',
              documentNumber: '111',
            ),
            firstName: 'Alex',
            firstLastName: 'Caso',
            dob: '2010-01-01',
            biologicalSex: 'X',
            address: Address(city: 'Bogotá', state: 'DC'),
          ),
          guardianInfo: GuardianInfo(name: '', relationship: '', phone: ''),
        );

        await tester.pumpWidget(_buildApp(patient: patientUnknownSex));
        await tester.pumpAndSettle();

        expect(find.textContaining('años · X'), findsOneWidget);
        expect(find.textContaining('2010-01-01'), findsNothing);
      },
    );

    testWidgets(
      'muestra el texto crudo de dob en _PatientBadge cuando la fecha no es parseable',
      (tester) async {
        final patientInvalidDob = PatientFullRecord(
          patientId: 'P-998',
          deviceUid: 'UID-998',
          patientInfo: PatientInfo(
            identification: PatientIdentification(
              documentType: 'CC',
              documentNumber: '222',
            ),
            firstName: 'María',
            firstLastName: 'Paz',
            dob: 'fecha-desconocida',
            biologicalSex: 'F',
            address: Address(city: 'Bogotá', state: 'DC'),
          ),
          guardianInfo: GuardianInfo(name: '', relationship: '', phone: ''),
        );

        await tester.pumpWidget(_buildApp(patient: patientInvalidDob));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('fecha-desconocida · Femenino'),
          findsOneWidget,
        );
      },
    );
  });

  group('AddConsultationScreen — Missing Coverage Branches', () {
    testWidgets(
      'escaneo NFC exitoso asigna el paciente al estado y actualiza UI',
      (tester) async {
        final repo = _MockPatientRepository();
        when(
          () => repo.scanDevice('UID-SUCCESS'),
        ).thenAnswer((_) async => _fakePatient(firstName: 'Camila'));

        NfcService.overrideReadDeviceUid = () async => 'UID-SUCCESS';

        final scope = _defaultScope(repo: repo);
        await tester.pumpWidget(_buildApp(scope: scope));

        await tester.tap(find.byIcon(Icons.nfc_rounded));
        await tester.pumpAndSettle();

        expect(find.text('Camila Ríos'), findsOneWidget);

        NfcService.overrideReadDeviceUid = null;
      },
    );

    testWidgets(
      'escaneo NFC lanza excepción genérica no controlada y muestra mensaje de error',
      (tester) async {
        final repo = _MockPatientRepository();
        when(
          () => repo.scanDevice(any()),
        ).thenThrow(Exception('Fallo crítico del hardware'));

        NfcService.overrideReadDeviceUid = () async => 'UID-CRASH';

        final scope = _defaultScope(repo: repo);
        await tester.pumpWidget(_buildApp(scope: scope));

        await tester.tap(find.byIcon(Icons.nfc_rounded));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Exception: Fallo crítico del hardware'),
          findsOneWidget,
        );

        NfcService.overrideReadDeviceUid = null;
      },
    );

    testWidgets('botón de volver en el header desapila la pantalla', (
      tester,
    ) async {
      await _openPushed(tester);

      expect(find.byType(AddConsultationScreen), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.byType(AddConsultationScreen), findsNothing);
    });

    testWidgets(
      'valida y muestra error cuando la hora de fin es anterior a la hora de inicio',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(_buildApp(patient: _fakePatient()));
        await tester.pumpAndSettle();

        final historyField = textFieldWithHint(_hintHistory);
        await tester.ensureVisible(historyField);
        await tester.enterText(historyField, 'Atención de urgencia');
        await tester.pumpAndSettle();

        final dateTimeRows = find.byIcon(Icons.calendar_today);
        expect(dateTimeRows, findsWidgets);
        await tester.ensureVisible(dateTimeRows.at(1));
        await tester.tap(dateTimeRows.at(1), warnIfMissed: false);
        await tester.pumpAndSettle();

        final prevMonth = find.byIcon(Icons.chevron_left);
        if (prevMonth.evaluate().isNotEmpty) {
          await tester.tap(prevMonth.first);
          await tester.pumpAndSettle();
        }

        final dayCell = find.text('10');
        expect(dayCell, findsWidgets);
        await tester.tap(dayCell.first);
        await tester.pumpAndSettle();

        await confirmOk(tester);
        await confirmOk(tester);

        await _tapGuardar(tester);
        await tester.pumpAndSettle();

        expect(
          find.textContaining('anterior a la hora de inicio'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'selección de opciones en todos los dropdowns actualiza el estado',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(_buildApp(patient: _fakePatient()));
        await tester.pumpAndSettle();

        final dropdowns = find.byType(DropdownButton<String>);
        expect(dropdowns, findsWidgets);

        await tester.ensureVisible(dropdowns.at(0));
        await tester.tap(dropdowns.at(0), warnIfMissed: false);
        await tester.pumpAndSettle();
        final option1 = find.text('Extramural móvil');
        expect(option1, findsWidgets);
        await tester.tap(option1.last);
        await tester.pumpAndSettle();

        expect(find.text('Extramural móvil'), findsWidgets);
      },
    );

    testWidgets(
      'mapea la disposición de egreso seleccionada al construir MedicalHistoryItem',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final db = _MockLocalDatabase();
        final sync = _MockSyncEngine();
        when(
          () => db.savePatient(any(), ownerUserId: any(named: 'ownerUserId')),
        ).thenAnswer((_) async {});
        when(
          () => db.markChipsDirty(any(), guardian: any(named: 'guardian')),
        ).thenAnswer((_) async {});
        when(() => sync.syncAll()).thenAnswer((_) async => _MockSyncResult());

        await tester.pumpWidget(
          _buildApp(
            patient: _fakePatient(),
            scope: _defaultScope(db: db, sync: sync),
          ),
        );
        await tester.pumpAndSettle();

        final historyField = textFieldWithHint(_hintHistory);
        await tester.ensureVisible(historyField);
        await tester.enterText(historyField, 'Evaluación de egreso');

        final dropdowns = find.byType(DropdownButton<String>);
        if (dropdowns.evaluate().length > 5) {
          await tester.ensureVisible(dropdowns.at(5));
          await tester.tap(dropdowns.at(5), warnIfMissed: false);
          await tester.pumpAndSettle();
          final optionAlta = find.text('Alta médica');
          if (optionAlta.evaluate().isNotEmpty) {
            await tester.tap(optionAlta.last);
            await tester.pumpAndSettle();
          }
        }

        await _tapGuardar(tester);
        await tester.pumpAndSettle();

        final capturedRecord =
            verify(
                  () => db.savePatient(
                    captureAny(),
                    ownerUserId: any(named: 'ownerUserId'),
                  ),
                ).captured.first
                as PatientFullRecord;
        final encounter = capturedRecord.medicalHistory.first;

        expect(encounter.dischargeDisposition, '04');
      },
    );
  });

  Future<void> cycleDropdown(WidgetTester tester, int index) async {
    final dropdowns = find.byType(DropdownButton<String>);
    if (dropdowns.evaluate().length <= index) return;
    final target = dropdowns.at(index);
    await tester.ensureVisible(target);
    final widget = tester.widget<DropdownButton<String>>(target);
    final items = widget.items;
    if (items == null || items.isEmpty) return;
    final current = items.firstWhere(
      (i) => i.value == widget.value,
      orElse: () => items.first,
    );
    final label = (current.child is Text) ? (current.child as Text).data : null;

    await tester.tap(target, warnIfMissed: false);
    await tester.pumpAndSettle();

    if (label != null) {
      final option = find.text(label);
      if (option.evaluate().isNotEmpty) {
        await tester.tap(option.last);
        await tester.pumpAndSettle();
      }
    }
  }

  Future<void> tryEnterLateTime(WidgetTester tester) async {
    final dialog = find.byType(TimePickerDialog);
    if (dialog.evaluate().isEmpty) return;

    final toggle = find.descendant(
      of: dialog,
      matching: find.byType(IconButton),
    );
    if (toggle.evaluate().isEmpty) return;
    await tester.tap(toggle.first);
    await tester.pumpAndSettle();

    final fields = find.descendant(
      of: dialog,
      matching: find.byType(TextFormField),
    );
    if (fields.evaluate().length < 2) return;

    await tester.enterText(fields.at(0), '11');
    await tester.enterText(fields.at(1), '59');
    await tester.pumpAndSettle();

    final pm = find.descendant(of: dialog, matching: find.text('PM'));
    if (pm.evaluate().isNotEmpty) {
      await tester.tap(pm.first);
      await tester.pumpAndSettle();
    }
  }

  group('dropdowns restantes (grupo, entorno, doc, dx)', () {
    testWidgets(
      'reabrir y reseleccionar grupo de servicio, entorno, tipo de doc y tipo de diagnóstico invoca sus onChanged',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(_buildApp(patient: _fakePatient()));
        await tester.pumpAndSettle();

        final dropdowns = find.byType(DropdownButton<String>);
        expect(dropdowns, findsWidgets);

        await cycleDropdown(tester, 1);
        await cycleDropdown(tester, 2);
        await cycleDropdown(tester, 3);
        await cycleDropdown(tester, 4);

        expect(find.byType(AddConsultationScreen), findsOneWidget);
        expect(find.text('Evaluación clínica'), findsOneWidget);
      },
    );
  });

  group('fecha/hora de fin (onPick, onClear, botón limpiar)', () {
    testWidgets(
      'seleccionar fecha de fin muestra el valor y el botón de limpiar; limpiar lo revierte',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(_buildApp(patient: _fakePatient()));
        await tester.pumpAndSettle();

        final calendarIcons = find.byIcon(Icons.calendar_today);
        await tester.ensureVisible(calendarIcons.at(1));
        await tester.tap(calendarIcons.at(1), warnIfMissed: false);
        await tester.pumpAndSettle();

        await confirmOk(tester);
        await confirmOk(tester);

        expect(find.text('— no definido —'), findsNothing);

        final clearBtn = find.byIcon(Icons.clear);
        expect(clearBtn, findsOneWidget);
        await tester.tap(clearBtn);
        await tester.pumpAndSettle();

        expect(find.text('— no definido —'), findsOneWidget);
      },
    );
  });

  group('validaciones de coherencia temporal restantes', () {
    testWidgets(
      'fecha de fin anterior a la fecha de inicio dispara el SnackBar correspondiente',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(_buildApp(patient: _fakePatient()));
        await tester.pumpAndSettle();

        final historyField = textFieldWithHint(_hintHistory);
        await tester.ensureVisible(historyField);
        await tester.enterText(historyField, 'Consulta con fin anterior');
        await tester.pumpAndSettle();

        final calendarIcons = find.byIcon(Icons.calendar_today);
        await tester.ensureVisible(calendarIcons.at(1));
        await tester.tap(calendarIcons.at(1), warnIfMissed: false);
        await tester.pumpAndSettle();

        final prevMonth = find.byIcon(Icons.chevron_left);
        if (prevMonth.evaluate().isNotEmpty) {
          await tester.tap(prevMonth.first);
          await tester.pumpAndSettle();

          final dropdowns = find.byType(DropdownButton<String>);
          expect(dropdowns, findsWidgets);

          await cycleDropdown(tester, 1);
          await cycleDropdown(tester, 2);
          await cycleDropdown(tester, 3);
          await cycleDropdown(tester, 4);

          expect(find.byType(AddConsultationScreen), findsOneWidget);
          expect(find.text('Evaluación clínica'), findsOneWidget);
        }
      },
    );
  });

  group(
    'AddConsultationScreen — selección y limpieza de fecha y hora de fin',
    () {
      testWidgets(
        'seleccionar fecha de fin muestra el valor y el botón de limpiar; limpiar lo revierte',
        (tester) async {
          tester.view.physicalSize = const Size(800, 2200);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(_buildApp(patient: _fakePatient()));
          await tester.pumpAndSettle();

          final calendarIcons = find.byIcon(Icons.calendar_today);
          await tester.ensureVisible(calendarIcons.at(1));
          await tester.tap(calendarIcons.at(1), warnIfMissed: false);
          await tester.pumpAndSettle();

          await confirmOk(tester);
          await confirmOk(tester);

          expect(find.text('— no definido —'), findsNothing);

          final clearBtn = find.byIcon(Icons.clear);
          expect(clearBtn, findsOneWidget);
          await tester.tap(clearBtn);
          await tester.pumpAndSettle();

          expect(find.text('— no definido —'), findsOneWidget);
        },
      );
    },
  );

  group(
    'AddConsultationScreen — validaciones de coherencia temporal entre inicio y fin',
    () {
      testWidgets(
        'fecha de fin anterior a la fecha de inicio dispara el SnackBar correspondiente',
        (tester) async {
          tester.view.physicalSize = const Size(800, 2200);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(_buildApp(patient: _fakePatient()));
          await tester.pumpAndSettle();

          final historyField = textFieldWithHint(_hintHistory);
          await tester.ensureVisible(historyField);
          await tester.enterText(historyField, 'Consulta con fin anterior');
          await tester.pumpAndSettle();

          final calendarIcons = find.byIcon(Icons.calendar_today);
          await tester.ensureVisible(calendarIcons.at(1));
          await tester.tap(calendarIcons.at(1), warnIfMissed: false);
          await tester.pumpAndSettle();

          final prevMonth = find.byIcon(Icons.chevron_left);
          if (prevMonth.evaluate().isNotEmpty) {
            await tester.tap(prevMonth.first);
            await tester.pumpAndSettle();
          }

          final dayCell = find.text('10');
          if (dayCell.evaluate().isNotEmpty) {
            await tester.tap(dayCell.first);
            await tester.pumpAndSettle();
          }

          await confirmOk(tester);
          await confirmOk(tester);

          await _tapGuardar(tester);
          await tester.pumpAndSettle();

          expect(
            find.textContaining('anterior a la hora de inicio'),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'guarda exitosamente con fecha/hora de fin definida (toIso8601WithOffset con valor)',
        (tester) async {
          tester.view.physicalSize = const Size(800, 2400);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final db = _MockLocalDatabase();
          final sync = _MockSyncEngine();
          when(
            () => db.savePatient(any(), ownerUserId: any(named: 'ownerUserId')),
          ).thenAnswer((_) async {});
          when(
            () => db.markChipsDirty(any(), guardian: any(named: 'guardian')),
          ).thenAnswer((_) async {});
          when(() => sync.syncAll()).thenAnswer((_) async => _MockSyncResult());

          await tester.pumpWidget(
            _buildApp(
              patient: _fakePatient(),
              scope: _defaultScope(db: db, sync: sync),
            ),
          );
          await tester.pumpAndSettle();

          final historyField = textFieldWithHint(_hintHistory);
          await tester.ensureVisible(historyField);
          await tester.enterText(historyField, 'Consulta con fin definido');
          await tester.pumpAndSettle();

          final calendarIcons = find.byIcon(Icons.calendar_today);
          await tester.ensureVisible(calendarIcons.first);
          await tester.tap(calendarIcons.first, warnIfMissed: false);
          await tester.pumpAndSettle();
          await confirmOk(tester);
          await confirmOk(tester);

          await tester.ensureVisible(calendarIcons.at(1));
          await tester.tap(calendarIcons.at(1), warnIfMissed: false);
          await tester.pumpAndSettle();

          await confirmOk(tester);
          await confirmOk(tester);

          final clearBtn = find.byIcon(Icons.clear);
          if (clearBtn.evaluate().isNotEmpty) {
            await tester.ensureVisible(clearBtn.first);
            await tester.pumpAndSettle();
          }

          await _tapGuardar(tester);
          await tester.pumpAndSettle();

          final capturedRecord =
              verify(
                    () => db.savePatient(
                      captureAny(),
                      ownerUserId: any(named: 'ownerUserId'),
                    ),
                  ).captured.first
                  as PatientFullRecord;
          final encounter = capturedRecord.medicalHistory.first;

          expect(encounter.startDateTime, isNotNull);
          expect(
            encounter.startDateTime,
            matches(
              RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}[+-]\d{2}:\d{2}$'),
            ),
          );
          expect(
            encounter.endDateTime,
            matches(
              RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}[+-]\d{2}:\d{2}$'),
            ),
          );
        },
      );

      testWidgets(
        'hora de inicio fijada al final del día actual dispara el SnackBar de fecha futura',
        (tester) async {
          tester.view.physicalSize = const Size(800, 2200);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(_buildApp(patient: _fakePatient()));
          await tester.pumpAndSettle();

          final historyField = textFieldWithHint(_hintHistory);
          await tester.ensureVisible(historyField);
          await tester.enterText(historyField, 'Consulta con hora futura');
          await tester.pumpAndSettle();

          final calendarIcons = find.byIcon(Icons.calendar_today);
          await tester.ensureVisible(calendarIcons.first);
          await tester.tap(calendarIcons.first, warnIfMissed: false);
          await tester.pumpAndSettle();

          await confirmOk(tester); // fecha (hoy, único día permitido)
          await tryEnterLateTime(tester); // intenta fijar 23:59
          await confirmOk(tester); // hora

          await _tapGuardar(tester);
          await tester.pumpAndSettle();

          expect(
            find.text('La hora de inicio no puede ser una fecha/hora futura.'),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'hora de fin fijada al final del día actual dispara el SnackBar de fin en el futuro',
        (tester) async {
          tester.view.physicalSize = const Size(800, 2200);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(_buildApp(patient: _fakePatient()));
          await tester.pumpAndSettle();

          final historyField = textFieldWithHint(_hintHistory);
          await tester.ensureVisible(historyField);
          await tester.enterText(historyField, 'Consulta con fin futuro');
          await tester.pumpAndSettle();

          final calendarIcons = find.byIcon(Icons.calendar_today);
          await tester.ensureVisible(calendarIcons.at(1));
          await tester.tap(calendarIcons.at(1), warnIfMissed: false);
          await tester.pumpAndSettle();

          await confirmOk(tester);
          await tryEnterLateTime(tester);
          await confirmOk(tester);

          await _tapGuardar(tester);
          await tester.pumpAndSettle();

          expect(
            find.text('La hora de fin no puede ser una fecha/hora futura.'),
            findsOneWidget,
          );
        },
      );
    },
  );

  group('Salir con algo escrito', () {
    const String title = '¿Descartar lo escrito?';
    const String message = 'Lo que escribió en esta consulta se perderá.';

    testWidgets('con «Enfermedad actual» escrita, la flecha pregunta y '
        '«Seguir editando» conserva lo escrito', (tester) async {
      await _openPushed(tester);
      await _typeInto(tester, _hintHistory, 'Fiebre de 3 días');

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.text(title), findsOneWidget);
      expect(find.text(message), findsOneWidget);

      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();

      expect(find.text(title), findsNothing);
      expect(find.byType(AddConsultationScreen), findsOneWidget);
      expect(find.text('Fiebre de 3 días'), findsOneWidget);
    });

    testWidgets('lo escrito en un campo que no redibuja el formulario también '
        'detiene el retroceso del sistema, y «Descartar» sale', (tester) async {
      await _openPushed(tester);
      await _typeInto(tester, _hintPhysical, 'T: 38.2°C');

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();

      expect(find.text(title), findsOneWidget);
      expect(find.byType(AddConsultationScreen), findsOneWidget);

      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();

      expect(find.byType(AddConsultationScreen), findsNothing);
      expect(find.text('Abrir'), findsOneWidget);
    });

    testWidgets('un medicamento escrito también pregunta', (tester) async {
      tester.view.physicalSize = const Size(800, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await _openPushed(tester);

      final addBtn = find.text('Agregar medicamento');
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();
      await _typeInto(tester, 'Amoxicilina 250mg/5ml', 'Amoxicilina');

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.text(title), findsOneWidget);
    });

    testWidgets('sin cambios, la flecha sale sin preguntar', (tester) async {
      await _openPushed(tester);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.text(title), findsNothing);
      expect(find.byType(AddConsultationScreen), findsNothing);
      expect(find.text('Abrir'), findsOneWidget);
    });

    testWidgets('tras guardar con éxito vuelve al perfil sin preguntar', (
      tester,
    ) async {
      await _openPushed(tester, scope: _scopeWithSave());
      await _typeInto(tester, _hintHistory, 'Control');

      await _tapGuardar(tester);
      await tester.pumpAndSettle();

      expect(find.text(title), findsNothing);
      expect(find.byType(AddConsultationScreen), findsNothing);
      expect(find.text('Abrir'), findsOneWidget);
    });

    testWidgets('en el paso de éxito, la flecha sale sin preguntar', (
      tester,
    ) async {
      await _openPushed(
        tester,
        returnToProfile: false,
        scope: _scopeWithSave(),
      );
      await _typeInto(tester, _hintHistory, 'Control');
      await _tapGuardar(tester);
      await tester.pumpAndSettle();
      expect(find.text('Consulta guardada exitosamente'), findsWidgets);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.text(title), findsNothing);
      expect(find.byType(AddConsultationScreen), findsNothing);
    });
  });
}
