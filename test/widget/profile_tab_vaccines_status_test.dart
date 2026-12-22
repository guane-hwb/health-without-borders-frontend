// test/widget/profile_tab_vaccines_status_test.dart
//
// Una dosis que el menor no recibió no puede leerse como puesta
// (fe-dic26-vacuna-rehusada-parece-aplicada).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/design/tokens/app_colors.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/tabs/profile_tab_vaccines.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/widgets/profile_tabs_bar.dart';

VaccinationRecordItem _vaccine(String status, {int dose = 1}) =>
    VaccinationRecordItem(
      date: '2026-08-12',
      vaccineName: 'Triple Viral (SRP)',
      vaccineCode: '03',
      dose: dose,
      administratedBy: 'Ana Ruiz',
      administratedAt: 'Brigada Ficticia Uribia',
      status: status,
    );

PatientFullRecord _record(List<VaccinationRecordItem> vaccines) =>
    PatientFullRecord(
      patientId: 'p1',
      deviceUid: 'HWB-01:02:03:04',
      vaccinationRecord: vaccines,
      patientInfo: PatientInfo(
        identification: PatientIdentification(
          documentType: 'MS',
          documentNumber: '',
        ),
        firstLastName: '',
        firstName: '',
        dob: '',
        biologicalSex: 'I',
        address: Address(city: '', state: ''),
      ),
      guardianInfo: GuardianInfo(name: '', relationship: '', phone: ''),
      allergies: const [],
      backgroundHistory: null,
      medicalHistory: const [],
    );

Widget _app(Widget child, {String locale = 'es'}) => AppLocale(
  locale: locale,
  setLocale: (_) {},
  child: MaterialApp(home: Scaffold(body: child)),
);

Future<void> _pump(
  WidgetTester tester,
  List<VaccinationRecordItem> vaccines, {
  String locale = 'es',
}) => tester.pumpWidget(
  _app(
    ProfileTabVaccines(draft: _record(vaccines), canEdit: false, onAdd: () {}),
    locale: locale,
  ),
);

void main() {
  testWidgets('una vacuna rehusada no se presenta como aplicada', (
    tester,
  ) async {
    await _pump(tester, [_vaccine('refused')]);

    expect(find.text('Rehusada'), findsOneWidget);
    expect(find.text('Aplicada'), findsNothing);
    expect(find.text('ESQUEMA · 0 VACUNAS · NO APLICADAS: 1'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsNothing);
    expect(find.byIcon(Icons.vaccines), findsNothing);
    expect(
      tester.widget<Text>(find.text('Rehusada')).style?.color,
      AppColors.warningStrong,
    );
  });

  testWidgets('los tres estados se distinguen por texto y sólo cuenta la '
      'aplicada', (tester) async {
    await _pump(tester, [
      _vaccine('completed'),
      _vaccine('refused'),
      _vaccine('not_given'),
    ]);

    for (final String status in ['Aplicada', 'Rehusada', 'No administrada']) {
      expect(find.text(status), findsOneWidget);
    }
    expect(find.text('ESQUEMA · 1 VACUNA · NO APLICADAS: 2'), findsOneWidget);
  });

  testWidgets('en inglés también se lee el estado', (tester) async {
    await _pump(tester, [_vaccine('refused')], locale: 'en');
    expect(find.text('Refused'), findsOneWidget);
    expect(find.text('SCHEME · 0 VACCINES · NOT GIVEN: 1'), findsOneWidget);
  });

  testWidgets('un estado desconocido se muestra tal cual y no cuenta', (
    tester,
  ) async {
    await _pump(tester, [_vaccine('en-estudio')]);
    expect(find.text('en-estudio'), findsOneWidget);
    expect(find.textContaining('0 VACUNAS'), findsOneWidget);
  });

  testWidgets('el lector de pantalla oye el estado', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await _pump(tester, [_vaccine('not_given')]);
    expect(find.semantics.byLabel(RegExp('No administrada')), findsOne);
    handle.dispose();
  });

  testWidgets('el refuerzo se lee como refuerzo', (tester) async {
    await _pump(tester, [_vaccine('completed', dose: 5)]);
    expect(find.textContaining('Refuerzo · 12/08/2026'), findsOneWidget);
    expect(find.textContaining('Dosis 5'), findsNothing);
  });

  testWidgets('la pestaña cuenta sólo las aplicadas', (tester) async {
    final controller = TabController(length: 3, vsync: const TestVSync());
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        ProfileTabsBar(
          controller: controller,
          draft: _record([
            _vaccine('completed'),
            _vaccine('completed'),
            _vaccine('refused'),
          ]),
        ),
      ),
    );
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsNothing);
  });
}
