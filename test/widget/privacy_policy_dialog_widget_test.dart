// test/widget/privacy_policy_dialog_widget_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/features/legal/privacy_policy.dart';

Widget _wrap(String locale) {
  return AppLocale(
    locale: locale,
    setLocale: (_) {},
    child: MaterialApp(
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: TextButton(
            onPressed: () => showPrivacyPolicyDialog(context),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

Future<void> _open(WidgetTester tester, String locale) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_wrap(locale));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the Privacy Policy v1.0 in Spanish', (tester) async {
    await _open(tester, 'es');

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Política de privacidad'), findsOneWidget);
    expect(
      find.text(
        'Política de Privacidad — Política de Tratamiento de Datos Personales',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        '1. Responsable del Tratamiento, Oficial de Protección de Datos y Encargado',
      ),
      findsOneWidget,
    );
    expect(find.text('Historia clínica electrónica'), findsOneWidget);
    expect(find.textContaining('v1.1'), findsNothing);
  });

  testWidgets('shows it in English, and closes with OK', (tester) async {
    await _open(tester, 'en');

    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(
      find.text('1. Data Controller, Data Protection Officer, and Processor'),
      findsOneWidget,
    );
    expect(find.text('Electronic medical history'), findsOneWidget);

    await tester.tap(find.text(AppStrings.forTesting('en').ok));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });
}
