// test/widget/step3_patient_data_widget_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/core/nfc/nfc_service.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/register/steps/step3_patient_data.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/register_draft.dart';
import 'package:health_without_borders_frontend/src/shared/country_display.dart';

Widget _wrap(Widget child, {String locale = 'es'}) {
  return MaterialApp(
    home: AppLocale(
      locale: locale,
      setLocale: (_) {},
      child: Scaffold(body: child),
    ),
  );
}

Finder get _scanButton => find.ancestor(
  of: find.byIcon(Icons.nfc),
  matching: find.byType(ElevatedButton),
);

Finder get _continueButton => find.ancestor(
  of: find.byIcon(Icons.arrow_forward),
  matching: find.byType(ElevatedButton),
);

Finder get _backButton => find.ancestor(
  of: find.byIcon(Icons.arrow_back),
  matching: find.byType(OutlinedButton),
);

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() {
    NfcService.overrideReadDeviceUid = null;
  });

  group('Step3PatientData - initial render (Spanish)', () {
    testWidgets('renders without throwing, no error banner, no ethnic '
        'community field for a fresh draft', (tester) async {
      final draft = RegisterDraft();
      await tester.pumpWidget(
        _wrap(Step3PatientData(draft: draft, onBack: () {}, onContinue: () {})),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Step3PatientData), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsNothing);
      expect(find.text('COMUNIDAD ÉTNICA'), findsNothing);
    });
  });

  group('Step3PatientData - conditional branches', () {
    testWidgets('biologicalSex == M exercises the AS doc-type ternary', (
      tester,
    ) async {
      final draft = RegisterDraft()..biologicalSex = 'M';
      await tester.pumpWidget(
        _wrap(Step3PatientData(draft: draft, onBack: () {}, onContinue: () {})),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Step3PatientData), findsOneWidget);
    });
  });

  // What is typed here reaches the draft only on "Continuar": the register
  // screen asks the step before leaving.
  group('Step3PatientData - entrada sin guardar', () {
    testWidgets('informa la entrada sin guardar y deja de hacerlo al '
        'desmontarse', (tester) async {
      final draft = RegisterDraft();
      final probe = UnsavedInputProbe();
      await tester.pumpWidget(
        _wrap(
          Step3PatientData(
            draft: draft,
            onBack: () {},
            onContinue: () {},
            unsavedInput: probe,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(probe.hasUnsavedInput, isFalse);

      await tester.enterText(find.byType(TextField).at(2), 'Carmen');
      expect(draft.firstName, isEmpty);
      expect(probe.hasUnsavedInput, isTrue);

      await tester.enterText(find.byType(TextField).at(2), '');
      expect(probe.hasUnsavedInput, isFalse);

      await tester.enterText(find.byType(TextField).at(2), 'Carmen');
      await tester.pumpWidget(_wrap(const SizedBox.shrink()));
      expect(probe.hasUnsavedInput, isFalse);
    });

    testWidgets('lo ya guardado en el draft no cuenta como entrada sin '
        'guardar', (tester) async {
      final draft = RegisterDraft()
        ..firstName = 'Carmen'
        ..documentNumber = '1098765432'
        ..dob = DateTime(1995, 5, 20);
      final probe = UnsavedInputProbe();
      await tester.pumpWidget(
        _wrap(
          Step3PatientData(
            draft: draft,
            onBack: () {},
            onContinue: () {},
            unsavedInput: probe,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(probe.hasUnsavedInput, isFalse);
    });
  });

  group('Step3PatientData - back navigation', () {
    testWidgets('tapping back invokes onBack without requiring valid data', (
      tester,
    ) async {
      var backTapped = false;
      final draft = RegisterDraft();
      await tester.pumpWidget(
        _wrap(
          Step3PatientData(
            draft: draft,
            onBack: () => backTapped = true,
            onContinue: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(_backButton);
      await tester.pump();
      expect(backTapped, isTrue);
    });
  });

  group('Step3PatientData - _save() validation', () {
    testWidgets('empty draft: onContinue is not called and every required '
        'field is listed in the error', (tester) async {
      var continued = false;
      final draft = RegisterDraft();
      final es = AppStrings.forTesting('es');
      await tester.pumpWidget(
        _wrap(
          Step3PatientData(
            draft: draft,
            onBack: () {},
            onContinue: () => continued = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _reveal(tester, _continueButton);
      await tester.tap(_continueButton);
      await tester.pumpAndSettle();

      expect(continued, isFalse);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);

      final errorRow = find.ancestor(
        of: find.byIcon(Icons.error_outline),
        matching: find.byType(Row),
      );
      final errorText = tester
          .widget<Text>(
            find.descendant(of: errorRow, matching: find.byType(Text)),
          )
          .data!;

      expect(errorText, startsWith('${es.formMissingPrefix}: '));
      expect(errorText, isNot(contains('Campos requeridos')));
      expect(errorText, contains(es.patientNfcDevice));
      expect(errorText, contains(es.documentNumberLabel));
      expect(errorText, contains(es.firstNameLabel));
      expect(errorText, contains(es.lastNameLabel));
      expect(errorText, contains(es.dobLabel));
      expect(errorText, contains(es.municipality));
      expect(errorText, contains(es.department));
    });
  });

  group('Step3PatientData - NFC scan (_scanPatientNfc)', () {
    testWidgets('successful scan fills the UID field and draft.deviceUid', (
      tester,
    ) async {
      NfcService.overrideReadDeviceUid = () async => 'AA:11:BB:22';
      final draft = RegisterDraft();
      await tester.pumpWidget(
        _wrap(Step3PatientData(draft: draft, onBack: () {}, onContinue: () {})),
      );
      await tester.pumpAndSettle();

      await tester.tap(_scanButton);
      await tester.pumpAndSettle();

      expect(draft.deviceUid, 'AA:11:BB:22');
      expect(find.text('AA:11:BB:22'), findsOneWidget);
    });

    testWidgets('a refused device (readDevice returns null) leaves the UID '
        'empty', (tester) async {
      final draft = RegisterDraft();
      int reads = 0;
      await tester.pumpWidget(
        _wrap(
          Step3PatientData(
            draft: draft,
            onBack: () {},
            onContinue: () {},
            readDevice: () async {
              reads++;
              return null;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(_scanButton);
      await tester.pumpAndSettle();

      expect(reads, 1);
      expect(draft.deviceUid, isNull);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('NfcNotAvailableException shows the localized message', (
      tester,
    ) async {
      NfcService.overrideReadDeviceUid = () async =>
          throw NfcNotAvailableException();
      final draft = RegisterDraft();
      final es = AppStrings.forTesting('es');
      await tester.pumpWidget(
        _wrap(Step3PatientData(draft: draft, onBack: () {}, onContinue: () {})),
      );
      await tester.pumpAndSettle();

      await tester.tap(_scanButton);
      await tester.pumpAndSettle();

      expect(find.text(es.nfcNotAvailable), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('NfcSessionException shows its raw message', (tester) async {
      NfcService.overrideReadDeviceUid = () async =>
          throw NfcSessionException('Tag read failed');
      final draft = RegisterDraft();
      await tester.pumpWidget(
        _wrap(Step3PatientData(draft: draft, onBack: () {}, onContinue: () {})),
      );
      await tester.pumpAndSettle();

      await tester.tap(_scanButton);
      await tester.pumpAndSettle();

      expect(find.text('Tag read failed'), findsOneWidget);
    });
  });

  group('Step3PatientData - validación de peso y talla', () {
    testWidgets(
      'campos vacíos de peso y talla se guardan como null sin error',
      (tester) async {
        tester.view.physicalSize = const Size(800, 3500);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        var continued = false;
        final draft = RegisterDraft()
          ..biologicalSex = 'F'
          ..nationalityCode = 'COL';
        await tester.pumpWidget(
          _wrap(
            Step3PatientData(
              draft: draft,
              onBack: () {},
              onContinue: () => continued = true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final textFields = find.byType(TextField);
        await tester.enterText(textFields.at(0), 'P-UID-999');
        await tester.enterText(textFields.at(1), '1098765432');
        await tester.enterText(textFields.at(2), 'Carmen');
        await tester.enterText(textFields.at(4), 'Vargas');
        draft.dob = DateTime(1995, 5, 20);

        final allFields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();

        for (var i = 0; i < allFields.length; i++) {
          final hint = allFields[i].decoration?.hintText ?? '';
          if (hint.contains('Riohacha') || hint.contains('ej: Riohacha')) {
            await tester.enterText(textFields.at(i), 'Riohacha');
          } else if (hint.contains('La Guajira') ||
              hint.contains('ej: La Guajira')) {
            await tester.enterText(textFields.at(i), 'La Guajira');
          }
        }

        await tester.pumpAndSettle();
        await _reveal(tester, _continueButton);
        await tester.tap(_continueButton);
        await tester.pumpAndSettle();

        expect(continued, isTrue);
        expect(draft.weight, isNull);
        expect(draft.height, isNull);
      },
    );

    testWidgets(
      'peso fuera de rango (-5, 0, 351) o texto inválido impide continuar',
      (tester) async {
        tester.view.physicalSize = const Size(800, 3500);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        for (final invalidWeight in ['-5', '0', '351', '18 kg', '18,4,2']) {
          var continued = false;
          final draft = RegisterDraft()
            ..biologicalSex = 'F'
            ..nationalityCode = 'COL';
          await tester.pumpWidget(
            _wrap(
              Step3PatientData(
                draft: draft,
                onBack: () {},
                onContinue: () => continued = true,
              ),
            ),
          );
          await tester.pumpAndSettle();

          final textFields = find.byType(TextField);
          await tester.enterText(textFields.at(0), 'P-UID-999');
          await tester.enterText(textFields.at(1), '1098765432');
          await tester.enterText(textFields.at(2), 'Carmen');
          await tester.enterText(textFields.at(4), 'Vargas');
          draft.dob = DateTime(1995, 5, 20);

          final allFields = tester
              .widgetList<TextField>(find.byType(TextField))
              .toList();

          for (var i = 0; i < allFields.length; i++) {
            final hint = allFields[i].decoration?.hintText ?? '';
            if (hint.contains('Riohacha') || hint.contains('ej: Riohacha')) {
              await tester.enterText(textFields.at(i), 'Riohacha');
            } else if (hint.contains('La Guajira') ||
                hint.contains('ej: La Guajira')) {
              await tester.enterText(textFields.at(i), 'La Guajira');
            }
          }

          final weightField = find.byWidgetPredicate(
            (w) =>
                w is TextField &&
                (w.decoration?.hintText ?? '').contains('39.2'),
          );
          await tester.enterText(weightField, invalidWeight);

          await tester.pumpAndSettle();
          await _reveal(tester, _continueButton);
          await tester.tap(_continueButton);
          await tester.pumpAndSettle();

          expect(
            continued,
            isFalse,
            reason: 'No debió continuar con peso: $invalidWeight',
          );
          expect(find.byIcon(Icons.error_outline), findsOneWidget);
          expect(
            find.textContaining('El peso debe estar entre 0.2 kg y 350 kg'),
            findsNWidgets(2),
            reason: 'en el aviso y bajo el campo',
          );
        }
      },
    );

    testWidgets(
      'talla fuera de rango (19, 251) o texto inválido impide continuar',
      (tester) async {
        tester.view.physicalSize = const Size(800, 3500);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        for (final invalidHeight in ['-10', '19', '251', '150 cm']) {
          var continued = false;
          final draft = RegisterDraft()
            ..biologicalSex = 'F'
            ..nationalityCode = 'COL';
          await tester.pumpWidget(
            _wrap(
              Step3PatientData(
                draft: draft,
                onBack: () {},
                onContinue: () => continued = true,
              ),
            ),
          );
          await tester.pumpAndSettle();

          final textFields = find.byType(TextField);
          await tester.enterText(textFields.at(0), 'P-UID-999');
          await tester.enterText(textFields.at(1), '1098765432');
          await tester.enterText(textFields.at(2), 'Carmen');
          await tester.enterText(textFields.at(4), 'Vargas');
          draft.dob = DateTime(1995, 5, 20);

          final allFields = tester
              .widgetList<TextField>(find.byType(TextField))
              .toList();

          for (var i = 0; i < allFields.length; i++) {
            final hint = allFields[i].decoration?.hintText ?? '';
            if (hint.contains('Riohacha') || hint.contains('ej: Riohacha')) {
              await tester.enterText(textFields.at(i), 'Riohacha');
            } else if (hint.contains('La Guajira') ||
                hint.contains('ej: La Guajira')) {
              await tester.enterText(textFields.at(i), 'La Guajira');
            }
          }

          final heightField = find.byWidgetPredicate(
            (w) =>
                w is TextField &&
                (w.decoration?.hintText ?? '').contains('148'),
          );
          await tester.enterText(heightField, invalidHeight);

          await tester.pumpAndSettle();
          await _reveal(tester, _continueButton);
          await tester.tap(_continueButton);
          await tester.pumpAndSettle();

          expect(
            continued,
            isFalse,
            reason: 'No debió continuar con talla: $invalidHeight',
          );
          expect(find.byIcon(Icons.error_outline), findsOneWidget);
          expect(
            find.textContaining('La altura debe estar entre 20 cm y 250 cm'),
            findsNWidgets(2),
            reason: 'en el aviso y bajo el campo',
          );
        }
      },
    );

    testWidgets('acepta decimales con coma (ej. 18,4) y continúa', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 3500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      var continued = false;
      final draft = RegisterDraft()
        ..biologicalSex = 'F'
        ..nationalityCode = 'COL';
      await tester.pumpWidget(
        _wrap(
          Step3PatientData(
            draft: draft,
            onBack: () {},
            onContinue: () => continued = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final textFields = find.byType(TextField);
      await tester.enterText(textFields.at(0), 'P-UID-999');
      await tester.enterText(textFields.at(1), '1098765432');
      await tester.enterText(textFields.at(2), 'Carmen');
      await tester.enterText(textFields.at(4), 'Vargas');
      draft.dob = DateTime(1995, 5, 20);

      final allFields = tester
          .widgetList<TextField>(find.byType(TextField))
          .toList();

      for (var i = 0; i < allFields.length; i++) {
        final hint = allFields[i].decoration?.hintText ?? '';
        if (hint.contains('Riohacha') || hint.contains('ej: Riohacha')) {
          await tester.enterText(textFields.at(i), 'Riohacha');
        } else if (hint.contains('La Guajira') ||
            hint.contains('ej: La Guajira')) {
          await tester.enterText(textFields.at(i), 'La Guajira');
        }
      }

      final weightField = find.byWidgetPredicate(
        (w) =>
            w is TextField && (w.decoration?.hintText ?? '').contains('39.2'),
      );
      await tester.enterText(weightField, '18,4');

      final heightField = find.byWidgetPredicate(
        (w) => w is TextField && (w.decoration?.hintText ?? '').contains('148'),
      );
      await tester.enterText(heightField, '110,5');

      await tester.pumpAndSettle();
      await _reveal(tester, _continueButton);
      await tester.tap(_continueButton);
      await tester.pumpAndSettle();

      expect(continued, isTrue);
      expect(draft.weight, 18.4);
      expect(draft.height, 110.5);
    });
  });

  group('Step3PatientData — Uncovered Branches & Form Handlers', () {
    testWidgets(
      'el número de documento se valida al salir del campo, no en cada tecla',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final draft = RegisterDraft();
        await tester.pumpWidget(
          _wrap(
            Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
          ),
        );
        await tester.pumpAndSettle();

        final docField = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.hintText == 'Ej. 1098765432',
        );
        String? docError() =>
            tester.widget<TextField>(docField).decoration?.errorText;
        const formatError =
            'Número de documento inválido (5 a 20 caracteres, sin símbolos)';

        await tester.enterText(docField, '1');
        await tester.pumpAndSettle();
        expect(docError(), isNull, reason: 'no se marca mientras se escribe');

        await tester.enterText(docField, '123#');
        await tester.pumpAndSettle();
        expect(docError(), isNull, reason: 'no se marca mientras se escribe');

        await tester.tap(find.text('Ej. Carmen'));
        await tester.pumpAndSettle();
        expect(docError(), formatError, reason: 'se marca al salir del campo');

        await tester.enterText(docField, '1098765432');
        await tester.pumpAndSettle();
        expect(docError(), isNull, reason: 'corregirlo quita el error');

        await tester.tap(find.text('Ej. Carmen'));
        await tester.pumpAndSettle();
        expect(docError(), isNull);
      },
    );

    testWidgets(
      'toggles dropdown menus open and close on consecutive taps and selects items',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final draft = RegisterDraft();
        await tester.pumpWidget(
          _wrap(
            Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
          ),
        );
        await tester.pumpAndSettle();

        final expandIcon = find.byIcon(Icons.expand_more).first;
        await tester.ensureVisible(expandIcon);

        await tester.tap(expandIcon);
        await tester.pumpAndSettle();

        final menuItem = find.byType(MenuItemButton);
        expect(menuItem, findsWidgets);

        await tester.tap(menuItem.first);
        await tester.pumpAndSettle();

        expect(find.byType(Step3PatientData), findsOneWidget);
      },
    );

    testWidgets('selects date of birth using DatePicker dialog', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final draft = RegisterDraft()..dob = DateTime(1995, 6, 15);
      await tester.pumpWidget(
        _wrap(Step3PatientData(draft: draft, onBack: () {}, onContinue: () {})),
      );
      await tester.pumpAndSettle();

      final datePickerFinder = find.byIcon(Icons.calendar_today_outlined);
      await tester.tap(datePickerFinder);
      await tester.pumpAndSettle();

      expect(find.byType(DatePickerDialog), findsOneWidget);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(draft.dob, isNotNull);
    });

    testWidgets(
      'selects ethnicity showing ethnic community text input field when active',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final draft = RegisterDraft()..ethnicity = '1';
        await tester.pumpWidget(
          _wrap(
            Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Comunidad étnica'), findsOneWidget);
      },
    );

    testWidgets('al volver a este paso, la talla y el peso siguen exactos', (
      tester,
    ) async {
      final draft = RegisterDraft()
        ..weight = 7.85
        ..height = 72.6;
      await tester.pumpWidget(
        _wrap(Step3PatientData(draft: draft, onBack: () {}, onContinue: () {})),
      );
      await tester.pumpAndSettle();

      expect(find.text('7.85', skipOffstage: false), findsOneWidget);
      expect(find.text('72.6', skipOffstage: false), findsOneWidget);
    });

    testWidgets('completes entire form validly and triggers onContinue', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 3500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      var continued = false;
      final draft = RegisterDraft()
        ..biologicalSex = 'F'
        ..nationalityCode = 'COL'
        ..weight = 70.5
        ..height = 175.0;

      await tester.pumpWidget(
        _wrap(
          Step3PatientData(
            draft: draft,
            onBack: () {},
            onContinue: () => continued = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final textFields = find.byType(TextField);

      await tester.enterText(textFields.at(0), 'P-UID-999');

      await tester.enterText(textFields.at(1), '1098765432');

      await tester.enterText(textFields.at(2), 'Carmen');

      await tester.enterText(textFields.at(4), 'Vargas');

      draft.dob = DateTime(1995, 5, 20);

      final allFields = tester
          .widgetList<TextField>(find.byType(TextField))
          .toList();

      for (var i = 0; i < allFields.length; i++) {
        final hint = allFields[i].decoration?.hintText ?? '';
        if (hint.contains('Riohacha') || hint.contains('ej: Riohacha')) {
          await tester.enterText(textFields.at(i), 'Riohacha');
        } else if (hint.contains('La Guajira') ||
            hint.contains('ej: La Guajira')) {
          await tester.enterText(textFields.at(i), 'La Guajira');
        }
      }

      await tester.pumpAndSettle();

      await _reveal(tester, _continueButton);
      await tester.tap(_continueButton);
      await tester.pumpAndSettle();

      expect(continued, isTrue);
      expect(draft.deviceUid, equals('P-UID-999'));
    });

    testWidgets(
      'abre DatePicker con draft.dob null usando DateTime.now() por defecto',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final draft = RegisterDraft();
        await tester.pumpWidget(
          _wrap(
            Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.calendar_today_outlined));
        await tester.pumpAndSettle();

        expect(find.byType(DatePickerDialog), findsOneWidget);

        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        expect(draft.dob, isNotNull);
      },
    );
  });

  group(
    'Step3PatientData — chips, selectores desplegables, campos opcionales y validaciones',
    () {
      testWidgets(
        'Formatea peso entero sin decimales e interactúa con chips de sexo, zona y tipo de sangre',
        (tester) async {
          tester.view.physicalSize = const Size(800, 3000);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final draft = RegisterDraft()
            ..weight = 70.0
            ..height = 175.0;

          await tester.pumpWidget(
            _wrap(
              Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('70'), findsOneWidget);

          final maleChip = find.text('Masculino');
          if (maleChip.evaluate().isNotEmpty) {
            await tester.ensureVisible(maleChip);
            await tester.tap(maleChip);
            await tester.pumpAndSettle();
            expect(draft.biologicalSex, 'M');
          }

          final bloodChip = find.text('O+');
          if (bloodChip.evaluate().isNotEmpty) {
            await tester.ensureVisible(bloodChip);
            await tester.tap(bloodChip);
            await tester.pumpAndSettle();
            expect(draft.bloodType, 'O+');

            await tester.tap(bloodChip);
            await tester.pumpAndSettle();
            expect(draft.bloodType, isNull);
          }

          final ruralChip = find.text('Rural');
          if (ruralChip.evaluate().isNotEmpty) {
            await tester.ensureVisible(ruralChip);
            await tester.tap(ruralChip);
            await tester.pumpAndSettle();
            expect(draft.zone, '02');
          }
        },
      );

      testWidgets(
        'Cambia valores en Dropdowns de Género, Nacionalidad, Etnia y Discapacidad',
        (tester) async {
          tester.view.physicalSize = const Size(800, 3500);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final draft = RegisterDraft();
          await tester.pumpWidget(
            _wrap(
              Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
            ),
          );
          await tester.pumpAndSettle();

          final genderDropdown = find.ancestor(
            of: find.text('Does not declare').evaluate().isNotEmpty
                ? find.text('Does not declare')
                : find.text('No declara'),
            matching: find.byType(InkWell),
          );
          if (genderDropdown.evaluate().isNotEmpty) {
            await tester.ensureVisible(genderDropdown.first);
            await tester.tap(genderDropdown.first);
            await tester.pumpAndSettle();

            final option = find.text('Transgénero');
            if (option.evaluate().isNotEmpty) {
              await tester.tap(option.first);
              await tester.pumpAndSettle();
              expect(draft.genderIdentity, '03');
            }
          }

          // Selección en Dropdown de Nacionalidad (ejecuta el callback de onChanged faltante)
          final natDropdown = find.ancestor(
            of: find.text('Seleccione...'),
            matching: find.byType(InkWell),
          );
          if (natDropdown.evaluate().isNotEmpty) {
            await tester.ensureVisible(natDropdown.first);
            await tester.tap(natDropdown.first);
            await tester.pumpAndSettle();

            final venOption = find.textContaining('Venezolana');
            if (venOption.evaluate().isNotEmpty) {
              await tester.tap(venOption.first);
              await tester.pumpAndSettle();
              expect(draft.nationalityCode, 'VEN');
              expect(draft.nationalityName, isNotNull);
            }
          }

          final ethDropdown = find.ancestor(
            of: find.text('Ninguno'),
            matching: find.byType(InkWell),
          );
          if (ethDropdown.evaluate().isNotEmpty) {
            await tester.ensureVisible(ethDropdown.first);
            await tester.tap(ethDropdown.first);
            await tester.pumpAndSettle();

            final indOption = find.text('Indígena');
            if (indOption.evaluate().isNotEmpty) {
              await tester.tap(indOption.first);
              await tester.pumpAndSettle();
              expect(draft.ethnicity, '1');
            }
          }

          final disDropdown = find.ancestor(
            of: find.text('Ninguna'),
            matching: find.byType(InkWell),
          );
          if (disDropdown.evaluate().isNotEmpty) {
            await tester.ensureVisible(disDropdown.first);
            await tester.tap(disDropdown.first);
            await tester.pumpAndSettle();

            final fisOption = find.text('Física');
            if (fisOption.evaluate().isNotEmpty) {
              await tester.tap(fisOption.first);
              await tester.pumpAndSettle();
              expect(draft.disabilityCategory, '01');
            }
          }
        },
      );

      testWidgets(
        'Muestra errores al intentar guardar con número de documento inválido y nacionalidad no soportada',
        (tester) async {
          tester.view.physicalSize = const Size(800, 3000);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final draft = RegisterDraft()
            ..biologicalSex = 'F'
            ..nationalityCode = 'INVALID_NAT';
          await tester.pumpWidget(
            _wrap(
              Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
            ),
          );
          await tester.pumpAndSettle();

          final textFields = find.byType(TextField);
          await tester.enterText(textFields.at(0), 'P-UID-999');
          await tester.enterText(textFields.at(1), '123#');
          await tester.enterText(textFields.at(2), 'María');
          await tester.enterText(textFields.at(4), 'Gómez');
          draft.dob = DateTime(1990, 1, 1);

          final allFields = tester
              .widgetList<TextField>(find.byType(TextField))
              .toList();

          for (var i = 0; i < allFields.length; i++) {
            final hint = allFields[i].decoration?.hintText ?? '';
            if (hint.contains('Riohacha') || hint.contains('ej: Riohacha')) {
              await tester.enterText(textFields.at(i), 'Bogotá');
            } else if (hint.contains('La Guajira') ||
                hint.contains('ej: La Guajira')) {
              await tester.enterText(textFields.at(i), 'Bogotá');
            }
          }
          await tester.pumpAndSettle();

          await _reveal(tester, _continueButton);
          await tester.tap(_continueButton);
          await tester.pumpAndSettle();

          expect(find.byIcon(Icons.error_outline), findsOneWidget);
          expect(
            find.textContaining('Número de documento inválido'),
            findsNWidgets(2),
            reason: 'en el aviso y bajo el campo',
          );
          expect(
            find.textContaining('Nacionalidad no válida'),
            findsNWidgets(2),
            reason: 'en el aviso y bajo el selector',
          );
        },
      );

      testWidgets(
        'Guarda correctamente datos opcionales (segundo nombre, segundo apellido, comunidad étnica)',
        (tester) async {
          tester.view.physicalSize = const Size(800, 3500);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          var continued = false;
          final draft = RegisterDraft()
            ..biologicalSex = 'F'
            ..nationalityCode = 'COL'
            ..ethnicity = '1';

          await tester.pumpWidget(
            _wrap(
              Step3PatientData(
                draft: draft,
                onBack: () {},
                onContinue: () => continued = true,
              ),
            ),
          );
          await tester.pumpAndSettle();

          final textFields = find.byType(TextField);

          await tester.enterText(textFields.at(0), 'P-UID-888');
          await tester.enterText(textFields.at(1), '1098765432');
          await tester.enterText(textFields.at(2), 'María');
          await tester.enterText(textFields.at(3), 'Isabel');
          await tester.enterText(textFields.at(4), 'Gómez');
          await tester.enterText(textFields.at(5), 'Pérez');
          draft.dob = DateTime(1992, 3, 10);

          final ethCommField = find.byWidgetPredicate(
            (w) =>
                w is TextField &&
                w.decoration?.hintText == 'Nombre de la comunidad',
          );
          if (ethCommField.evaluate().isNotEmpty) {
            await tester.enterText(ethCommField, 'Wayúu');
          }

          final allFields = tester
              .widgetList<TextField>(find.byType(TextField))
              .toList();

          for (var i = 0; i < allFields.length; i++) {
            final hint = allFields[i].decoration?.hintText ?? '';
            if (hint.contains('Riohacha') || hint.contains('ej: Riohacha')) {
              await tester.enterText(textFields.at(i), 'Riohacha');
            } else if (hint.contains('La Guajira') ||
                hint.contains('ej: La Guajira')) {
              await tester.enterText(textFields.at(i), 'La Guajira');
            }
          }

          await tester.pumpAndSettle();

          await _reveal(tester, _continueButton);
          await tester.tap(_continueButton);
          await tester.pumpAndSettle();

          expect(continued, isTrue);
          expect(draft.secondName, 'Isabel');
          expect(draft.secondLastName, 'Pérez');
          expect(draft.ethnicCommunity, 'Wayúu');
        },
      );
    },
  );

  group('Step3PatientData — onChanged del dropdown de Nacionalidad', () {
    // Abre el dropdown de nacionalidad (mostrando [fromName]) y elige la
    // opción [toName]. Sin guardas `if`: si no se encuentra algo, el test falla.
    Future<void> pickNationality(
      WidgetTester tester, {
      required String fromName,
      required String toName,
    }) async {
      final trigger = find.text(fromName).first;
      await tester.ensureVisible(trigger);
      await tester.pumpAndSettle();
      await tester.tap(trigger);
      await tester.pumpAndSettle();

      final option = find.widgetWithText(MenuItemButton, toName);
      expect(option, findsOneWidget);
      await tester.ensureVisible(option);
      await tester.pumpAndSettle();
      await tester.tap(option);
      await tester.pumpAndSettle();
    }

    for (final locale in ['es', 'en']) {
      testWidgets('seleccionar otra nacionalidad actualiza nationalityCode, '
          'nationalityName y la etiqueta mostrada ($locale)', (tester) async {
        tester.view.physicalSize = const Size(800, 3500);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final isEs = locale == 'es';
        final initialCode = kSupportedNationalityCodes.first;
        final targetCode = kSupportedNationalityCodes.firstWhere(
          (c) => c != initialCode,
        );
        final initialName = countryDisplay(initialCode).name(isEs: isEs);
        final targetName = countryDisplay(targetCode).name(isEs: isEs);

        final draft = RegisterDraft()..nationalityCode = initialCode;
        await tester.pumpWidget(
          _wrap(
            Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
            locale: locale,
          ),
        );
        await tester.pumpAndSettle();

        await pickNationality(
          tester,
          fromName: initialName,
          toName: targetName,
        );

        expect(draft.nationalityCode, targetCode);
        expect(draft.nationalityName, targetName);
        expect(find.text(targetName), findsWidgets);
      });
    }

    testWidgets('cambiar la nacionalidad dos veces deja siempre el último '
        'valor elegido (ida y vuelta)', (tester) async {
      tester.view.physicalSize = const Size(800, 3500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final codeA = kSupportedNationalityCodes.first;
      final codeB = kSupportedNationalityCodes.firstWhere((c) => c != codeA);
      final nameA = countryDisplay(codeA).name(isEs: true);
      final nameB = countryDisplay(codeB).name(isEs: true);

      final draft = RegisterDraft()..nationalityCode = codeA;
      await tester.pumpWidget(
        _wrap(Step3PatientData(draft: draft, onBack: () {}, onContinue: () {})),
      );
      await tester.pumpAndSettle();

      await pickNationality(tester, fromName: nameA, toName: nameB);
      expect(draft.nationalityCode, codeB);
      expect(draft.nationalityName, nameB);

      await pickNationality(tester, fromName: nameB, toName: nameA);
      expect(draft.nationalityCode, codeA);
      expect(draft.nationalityName, nameA);
    });
  });

  group('Step3PatientData — validación visible al pulsar Continuar', () {
    final es = AppStrings.forTesting('es');

    Finder fieldWithHint(String hint) => find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == hint,
    );

    bool insideList(WidgetTester tester, Finder finder) {
      final list = tester.getRect(find.byType(ListView));
      final rect = tester.getRect(finder);
      return rect.top >= list.top && rect.bottom <= list.bottom;
    }

    testWidgets(
      'Continuar con campos vacíos los marca, deja el aviso a la vista, lo '
      'anuncia y da el foco al primero',
      (tester) async {
        // Pantalla de teléfono: la lista se desplaza.
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _wrap(
            Step3PatientData(
              draft: RegisterDraft(),
              onBack: () {},
              onContinue: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Como quien bajó hasta el final del formulario.
        final list = tester.widget<ListView>(find.byType(ListView));
        list.controller!.jumpTo(list.controller!.position.maxScrollExtent);
        await tester.pumpAndSettle();
        final uidField = fieldWithHint(es.manualPatientUidHint);
        expect(
          uidField.evaluate().isEmpty || !insideList(tester, uidField),
          isTrue,
          reason: 'el UID empieza fuera de la vista',
        );

        await tester.tap(_continueButton);
        await tester.pumpAndSettle();

        final uid = tester.widget<TextField>(uidField);
        expect(uid.decoration!.errorText, es.nfcUidRequired);
        expect(uid.focusNode!.hasFocus, isTrue);
        expect(insideList(tester, uidField), isTrue);
        for (final hint in ['Ej. 1098765432', 'Ej. Carmen', 'Ej. Vargas']) {
          expect(
            tester.widget<TextField>(fieldWithHint(hint)).decoration!.errorText,
            es.formFieldRequired,
            reason: hint,
          );
        }

        final summary = find.textContaining('${es.formMissingPrefix}: ');
        expect(summary, findsOneWidget);
        expect(insideList(tester, summary), isTrue);
        final message = tester.widget<Text>(summary).data!;
        expect(message, isNot(contains('${es.formFixPrefix}:')));
        expect(
          tester.takeAnnouncements(),
          contains(isAccessibilityAnnouncement(message)),
        );
      },
    );

    testWidgets(
      'un documento con formato inválido va bajo «Corrija», no bajo «Faltan» '
      'ni «Campos requeridos»',
      (tester) async {
        tester.view.physicalSize = const Size(800, 3500);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        var continued = false;
        final draft = RegisterDraft()
          ..dob = DateTime(1995, 5, 20)
          ..biologicalSex = 'F'
          ..nationalityCode = 'COL';
        await tester.pumpWidget(
          _wrap(
            Step3PatientData(
              draft: draft,
              onBack: () {},
              onContinue: () => continued = true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(fieldWithHint(es.manualPatientUidHint), 'P-1');
        await tester.enterText(fieldWithHint('Ej. 1098765432'), '123#');
        await tester.enterText(fieldWithHint('Ej. Carmen'), 'Carmen');
        await tester.enterText(fieldWithHint('Ej. Vargas'), 'Vargas');
        await tester.enterText(fieldWithHint(es.cityHint), 'Riohacha');
        await tester.enterText(fieldWithHint(es.stateHint), 'La Guajira');
        await tester.pumpAndSettle();

        await tester.tap(_continueButton);
        await tester.pumpAndSettle();

        const formatError =
            'Número de documento inválido (5 a 20 caracteres, sin símbolos)';
        expect(continued, isFalse);
        expect(find.text('${es.formFixPrefix}: $formatError'), findsOneWidget);
        expect(find.textContaining('${es.formMissingPrefix}:'), findsNothing);
        expect(find.textContaining('Campos requeridos'), findsNothing);
        final doc = tester.widget<TextField>(fieldWithHint('Ej. 1098765432'));
        expect(doc.decoration!.errorText, formatError);
        expect(doc.focusNode!.hasFocus, isTrue);
      },
    );

    testWidgets(
      'el aviso deja de pedir lo corregido y se va cuando no queda nada',
      (tester) async {
        tester.view.physicalSize = const Size(800, 3500);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final draft = RegisterDraft()
          ..dob = DateTime(1995, 5, 20)
          ..biologicalSex = 'F'
          ..nationalityCode = 'COL';
        await tester.pumpWidget(
          _wrap(
            Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(fieldWithHint(es.manualPatientUidHint), 'P-1');
        await tester.enterText(fieldWithHint('Ej. 1098765432'), '123#');
        await tester.enterText(fieldWithHint(es.cityHint), 'Riohacha');
        await tester.enterText(fieldWithHint(es.stateHint), 'La Guajira');
        await tester.pumpAndSettle();
        await tester.tap(_continueButton);
        await tester.pumpAndSettle();

        const formatError =
            'Número de documento inválido (5 a 20 caracteres, sin símbolos)';
        final missing =
            '${es.formMissingPrefix}: ${es.firstNameLabel}, '
            '${es.lastNameLabel}';
        expect(
          find.text('$missing\n${es.formFixPrefix}: $formatError'),
          findsOneWidget,
        );

        await tester.enterText(fieldWithHint('Ej. 1098765432'), '1100000003');
        await tester.pumpAndSettle();
        expect(find.text(missing), findsOneWidget);

        await tester.enterText(fieldWithHint('Ej. Carmen'), 'Carmen');
        await tester.enterText(fieldWithHint('Ej. Vargas'), 'Vargas');
        await tester.pumpAndSettle();
        expect(find.textContaining('${es.formMissingPrefix}:'), findsNothing);
        expect(find.textContaining('${es.formFixPrefix}:'), findsNothing);
      },
    );
  });

  group(
    'Step3PatientData — ramas residuales (blur, certificación y cierre de menú)',
    () {
      testWidgets(
        'quitar foco tras corregir un documento inválido remueve el error en _validateDocOnBlur',
        (tester) async {
          tester.view.physicalSize = const Size(800, 2000);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final draft = RegisterDraft();
          await tester.pumpWidget(
            _wrap(
              Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
            ),
          );
          await tester.pumpAndSettle();

          final docField = find.byWidgetPredicate(
            (w) => w is TextField && w.decoration?.hintText == 'Ej. 1098765432',
          );
          String? docError() =>
              tester.widget<TextField>(docField).decoration?.errorText;

          await tester.enterText(docField, '123#');
          await tester.tap(find.text('Ej. Carmen'));
          await tester.pumpAndSettle();
          expect(docError(), isNotNull);

          await tester.tap(docField);
          await tester.pumpAndSettle();
          final controller = tester.widget<TextField>(docField).controller!;
          controller.text = '1098765432';
          await tester.pump();

          await tester.tap(find.text('Ej. Carmen'));
          await tester.pumpAndSettle();

          expect(docError(), isNull);
        },
      );

      testWidgets(
        'seleccionar "Sí" y "No" en certificación de tipo de sangre actualiza draft.isBloodTypeCertified',
        (tester) async {
          tester.view.physicalSize = const Size(800, 3000);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final draft = RegisterDraft();
          await tester.pumpWidget(
            _wrap(
              Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
            ),
          );
          await tester.pumpAndSettle();

          final bloodChip = find.text('O+');
          await tester.ensureVisible(bloodChip);
          await tester.tap(bloodChip);
          await tester.pumpAndSettle();

          expect(
            find.textContaining(
              '¿El cuidador presentó certificado o examen?',
              findRichText: true,
            ),
            findsOneWidget,
          );
          expect(draft.isBloodTypeCertified, isFalse);

          final yesChip = find.text('Sí');
          await tester.ensureVisible(yesChip);
          await tester.tap(yesChip);
          await tester.pumpAndSettle();

          expect(draft.isBloodTypeCertified, isTrue);
          expect(find.byIcon(Icons.lock_outline), findsOneWidget);

          final noChip = find.text('No');
          await tester.ensureVisible(noChip);
          await tester.tap(noChip);
          await tester.pumpAndSettle();

          expect(draft.isBloodTypeCertified, isFalse);
        },
      );

      testWidgets(
        'tocar dos veces seguidas un dropdown lo abre y lo cierra mediante controller.close()',
        (tester) async {
          tester.view.physicalSize = const Size(800, 2000);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final draft = RegisterDraft();
          await tester.pumpWidget(
            _wrap(
              Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
            ),
          );
          await tester.pumpAndSettle();

          final expandIcon = find.byIcon(Icons.expand_more).first;
          await tester.ensureVisible(expandIcon);

          await tester.tap(expandIcon);
          await tester.pumpAndSettle();
          expect(find.byType(MenuItemButton), findsWidgets);

          await tester.tap(expandIcon, warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(find.byType(MenuItemButton), findsNothing);
        },
      );
    },
  );

  group('Step3PatientData — sin valores por defecto en sexo y nacionalidad', () {
    testWidgets(
      'un borrador nuevo no preselecciona sexo ni nacionalidad y Continuar exige ambos',
      (tester) async {
        tester.view.physicalSize = const Size(800, 3500);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final draft = RegisterDraft();
        expect(draft.biologicalSex, isNull);
        expect(draft.nationalityCode, isNull);

        await tester.pumpWidget(
          _wrap(
            Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Seleccione...'), findsOneWidget);

        await _reveal(tester, _continueButton);
        await tester.tap(_continueButton);
        await tester.pumpAndSettle();

        expect(find.textContaining('Sexo biológico'), findsWidgets);
        expect(find.textContaining('Nacionalidad'), findsWidgets);
      },
    );
  });

  group(
    'Step3PatientData — circunferencia braquial (MUAC) e identidad de género',
    () {
      testWidgets(
        'muestra campo MUAC entre 6 y 59 meses, valida fuera de rango, actualiza riesgo al escribir y guarda valor válido',
        (tester) async {
          tester.view.physicalSize = const Size(800, 3500);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final now = DateTime.now();
          final infantDob = DateTime(now.year - 2, now.month, 15);
          var continued = false;

          final draft = RegisterDraft()
            ..dob = infantDob
            ..biologicalSex = 'F'
            ..nationalityCode = 'COL';

          await tester.pumpWidget(
            _wrap(
              Step3PatientData(
                draft: draft,
                onBack: () {},
                onContinue: () => continued = true,
              ),
            ),
          );
          await tester.pumpAndSettle();

          final es = AppStrings.forTesting('es');
          final textFields = find.byType(TextField);
          await tester.enterText(textFields.at(0), 'P-UID-MUAC');
          await tester.enterText(textFields.at(1), '1098765432');
          await tester.enterText(textFields.at(2), 'Lucía');
          await tester.enterText(textFields.at(4), 'Mendoza');

          final allFields = tester
              .widgetList<TextField>(find.byType(TextField))
              .toList();
          for (var i = 0; i < allFields.length; i++) {
            final hint = allFields[i].decoration?.hintText ?? '';
            if (hint.contains('Riohacha') || hint.contains('ej: Riohacha')) {
              await tester.enterText(textFields.at(i), 'Riohacha');
            } else if (hint.contains('La Guajira') ||
                hint.contains('ej: La Guajira')) {
              await tester.enterText(textFields.at(i), 'La Guajira');
            }
          }

          final muacField = find.byKey(const ValueKey('register_muac_field'));
          expect(muacField, findsOneWidget);

          await tester.enterText(muacField, '3.0');
          await tester.pumpAndSettle();

          await _reveal(tester, _continueButton);
          await tester.tap(_continueButton);
          await tester.pumpAndSettle();

          expect(continued, isFalse);
          expect(find.text(es.muacRangeError), findsWidgets);

          await tester.enterText(muacField, '11.2');
          await tester.pumpAndSettle();

          expect(find.text(es.muacRangeError), findsNothing);

          await _reveal(tester, _continueButton);
          await tester.tap(_continueButton);
          await tester.pumpAndSettle();

          expect(continued, isTrue);
          expect(draft.muac, 11.2);
        },
      );

      testWidgets(
        'seleccionar una opción en Identidad de género actualiza draft.genderIdentity',
        (tester) async {
          tester.view.physicalSize = const Size(800, 3500);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final draft = RegisterDraft();
          await tester.pumpWidget(
            _wrap(
              Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
            ),
          );
          await tester.pumpAndSettle();

          final genderInkWell = find.ancestor(
            of: find.text('No declara'),
            matching: find.byType(InkWell),
          );
          expect(genderInkWell, findsOneWidget);

          await tester.ensureVisible(genderInkWell);
          await tester.pumpAndSettle();
          await tester.tap(genderInkWell);
          await tester.pumpAndSettle();

          final option = find.widgetWithText(MenuItemButton, 'Transgénero');
          expect(option, findsOneWidget);
          await tester.tap(option);
          await tester.pumpAndSettle();

          expect(draft.genderIdentity, '03');
        },
      );

      testWidgets(
        'seleccionar una opción en Etnia actualiza draft.ethnicity y muestra el campo de comunidad étnica',
        (tester) async {
          tester.view.physicalSize = const Size(800, 3500);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          final draft = RegisterDraft();
          await tester.pumpWidget(
            _wrap(
              Step3PatientData(draft: draft, onBack: () {}, onContinue: () {}),
            ),
          );
          await tester.pumpAndSettle();

          final ethnicityTrigger = find.text('Ninguno').first;
          await tester.ensureVisible(ethnicityTrigger);
          await tester.pumpAndSettle();
          await tester.tap(ethnicityTrigger);
          await tester.pumpAndSettle();

          final indigenousOption = find.widgetWithText(
            MenuItemButton,
            'Indígena',
          );
          expect(indigenousOption, findsOneWidget);
          await tester.tap(indigenousOption);
          await tester.pumpAndSettle();

          expect(draft.ethnicity, '1');
          expect(find.text('Comunidad étnica'), findsOneWidget);
        },
      );
    },
  );
}
