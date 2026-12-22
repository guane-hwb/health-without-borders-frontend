// test/widget/edit_vital_signs_precision_test.dart
//
// Confirmar la hoja no cambia lo que no se tocó
// (fe-dic26-mediciones-redondeadas).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/sheets/edit_vital_signs_sheet.dart';

typedef _Saved = ({
  double? weight,
  double? height,
  double? muac,
  String? blood,
});

void main() {
  final s = AppStrings.forTesting('es');
  _Saved? saved;

  Future<void> pump(
    WidgetTester tester, {
    double weight = 7.85,
    double height = 72.6,
    double muac = 12.45,
  }) async {
    saved = null;
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppLocale(
        locale: 'es',
        setLocale: (_) {},
        child: MaterialApp(
          home: Scaffold(
            body: EditVitalSignsSheet(
              weight: weight,
              height: height,
              muac: muac,
              muacApplies: true,
              bloodType: null,
              isBloodTypeCertified: false,
              onConfirm:
                  ({
                    double? weight,
                    double? height,
                    double? muac,
                    String? bloodType,
                    bool isBloodTypeCertified = false,
                  }) => saved = (
                    weight: weight,
                    height: height,
                    muac: muac,
                    blood: bloodType,
                  ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> confirm(WidgetTester tester) async {
    final Finder button = find.widgetWithText(ElevatedButton, s.confirmChanges);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
  }

  testWidgets('añadir el tipo de sangre no cambia 7.85 kg, 72.6 cm ni 12.45', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('O+'));
    await tester.pump();
    await confirm(tester);
    expect(saved, (weight: 7.85, height: 72.6, muac: 12.45, blood: 'O+'));
  });

  testWidgets('cambiar una medida no altera las otras', (tester) async {
    await pump(tester);
    await tester.enterText(find.widgetWithText(TextField, '12.45'), '13,1');
    await confirm(tester);
    expect(saved, (weight: 7.85, height: 72.6, muac: 13.1, blood: null));
  });

  testWidgets('un valor antiguo fuera de rango no impide editar lo demás', (
    tester,
  ) async {
    await pump(tester, height: 12);
    await tester.enterText(find.widgetWithText(TextField, '7.85'), '8');
    await confirm(tester);
    expect(saved, (weight: 8.0, height: 12.0, muac: 12.45, blood: null));
  });
}
