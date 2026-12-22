// test/widget/register_keyboard_test.dart
//
// The registration must be possible without touching the screen: the controls
// take the focus, answer to Space and Enter, and say what they are.

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/register_draft.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/sheets/edit_guardian_sheet.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/register/steps/step2_guardian.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/register/steps/step3_patient_data.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: AppLocale(
    locale: 'es',
    setLocale: (_) {},
    child: Scaffold(body: child),
  ),
);

/// Every text inside the focused control, or its label for a text field.
String _focusedText() {
  final BuildContext? context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return '';
  final List<String> found = <String>[];
  void visit(Element e) {
    final Widget w = e.widget;
    if (w is Text && w.data != null) found.add(w.data!);
    e.visitChildren(visit);
  }

  (context as Element).visitChildren(visit);
  return found.join(' ');
}

/// Presses Tab until the focused control holds [text]. Returns the texts of
/// the controls it went through.
Future<List<String>> _tabTo(WidgetTester tester, String text) async {
  final List<String> path = <String>[];
  for (int i = 0; i < 80; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    path.add(_focusedText());
    if (path.last.contains(text)) return path;
  }
  fail('Tab never reached "$text". Path: $path');
}

void main() {
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('recorre el paso 1 con Tab: fecha con Intro, sexo y zona con '
      'Espacio, y los botones al final', (tester) async {
    phone(tester);
    final RegisterDraft draft = RegisterDraft();
    await tester.pumpWidget(
      _wrap(Step3PatientData(draft: draft, onBack: () {}, onContinue: () {})),
    );
    await tester.pumpAndSettle();
    final AppStrings s = AppStrings.forTesting('es');

    final List<String> path = await _tabTo(tester, 'YYYY-MM-DD');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsNothing);

    path.addAll(await _tabTo(tester, s.sexFemale));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(draft.biologicalSex, 'F');

    path.addAll(await _tabTo(tester, s.zoneRural));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(draft.zone, '02');

    // Not one of the buttons below between two fields.
    expect(path.where((String t) => t.contains(s.continueBtn)), isEmpty);
    await _tabTo(tester, s.continueBtn);
  });

  testWidgets('recorre el paso 2 con Tab y elige el parentesco', (
    tester,
  ) async {
    phone(tester);
    final RegisterDraft draft = RegisterDraft();
    await tester.pumpWidget(
      _wrap(
        Step2Guardian(
          draft: draft,
          requiredForMinor: true,
          onBack: () {},
          onContinue: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final AppStrings s = AppStrings.forTesting('es');

    final List<String> path = await _tabTo(tester, s.relGrandparents);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(draft.guardianRelationship, '04');
    expect(path.where((String t) => t.contains(s.continueBtn)), isEmpty);
    await _tabTo(tester, s.continueBtn);
  });

  testWidgets('las opciones y la fecha dicen qué son y cuál está elegida', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(1000, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final AppStrings s = AppStrings.forTesting('es');
    await tester.pumpWidget(
      _wrap(
        Step3PatientData(
          draft: RegisterDraft()
            ..biologicalSex = 'F'
            ..dob = DateTime(2020, 3, 10),
          onBack: () {},
          onContinue: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(find.text(s.sexFemale).first),
      isSemantics(
        label: s.sexFemale,
        isButton: true,
        isSelected: true,
        isInMutuallyExclusiveGroup: true,
        isFocusable: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.text(s.sexIndeterminate).first),
      isSemantics(isButton: true, isSelected: false),
    );
    expect(
      find.semantics.byPredicate(
        (SemanticsNode n) =>
            n.label == s.dobLabel &&
            n.value == '2020-03-10' &&
            n.flagsCollection.isButton,
      ),
      findsOne,
    );
    handle.dispose();
  });

  testWidgets('el parentesco se elige con el teclado también al editar un '
      'cuidador', (tester) async {
    // Wider than a phone: the test font is wider than the real one.
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    GuardianInfo? saved;
    await tester.pumpWidget(
      _wrap(
        EditGuardianSheet(
          guardian: GuardianInfo(
            name: 'Persona Prueba',
            relationship: '01',
            phone: '3000000000',
            docType: 'CC',
            docNumber: '12345678',
          ),
          guardianIndex: 1,
          onConfirm: (GuardianInfo g) => saved = g,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final AppStrings s = AppStrings.forTesting('es');
    await _tabTo(tester, s.relUncles);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await _tabTo(tester, s.confirmChanges);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(saved?.relationship, '03');
  });
}
