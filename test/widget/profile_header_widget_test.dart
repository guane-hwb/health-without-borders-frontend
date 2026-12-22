// test/widget/profile_header_widget_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/features/nfc/domain/patient_record.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/widgets/profile_header.dart';

PatientFullRecord _samplePatient({
  String dob = '1995-04-10',
  String documentNumber = '10203040',
}) {
  return PatientFullRecord(
    patientId: 'p-header-1',
    deviceUid: 'NFC-H-1',
    patientInfo: PatientInfo(
      identification: PatientIdentification(
        documentType: 'CC',
        documentNumber: documentNumber,
      ),
      firstName: 'Camila',
      firstLastName: 'Mendoza',
      dob: dob,
      biologicalSex: 'F',
      address: Address(city: 'Bogotá', state: 'DC'),
    ),
    guardianInfo: GuardianInfo(name: '', relationship: '', phone: ''),
  );
}

Widget _wrap(Widget child, {String locale = 'es', VoidCallback? onToggle}) {
  return AppLocale(
    locale: locale,
    setLocale: (_) => onToggle?.call(),
    child: MaterialApp(
      home: Scaffold(backgroundColor: Colors.blue, body: child),
    ),
  );
}

void main() {
  group('ProfileHeader — modo normal y compacto', () {
    testWidgets(
      'modo normal muestra avatar, chips, cambios sin sincronizar y sincroniza',
      (tester) async {
        var backCalled = false;
        var syncCalled = false;
        var toggled = false;

        await tester.pumpWidget(
          _wrap(
            onToggle: () => toggled = true,
            ProfileHeader(
              patient: _samplePatient(),
              hasUnsyncedChanges: true,
              onBack: () => backCalled = true,
              isSyncing: false,
              onSync: () => syncCalled = true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Camila Mendoza'), findsOneWidget);
        expect(find.text('CM'), findsOneWidget);
        expect(find.text('Cambios sin sincronizar'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.arrow_back));
        expect(backCalled, isTrue);

        await tester.tap(find.byIcon(Icons.sync_rounded));
        expect(syncCalled, isTrue);

        await tester.tap(find.text('EN'));
        expect(toggled, isTrue);
      },
    );

    testWidgets(
      'modo normal con isSyncing = true muestra CircularProgressIndicator',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            locale: 'en',
            ProfileHeader(
              patient: _samplePatient(),
              hasUnsyncedChanges: false,
              onBack: () {},
              isSyncing: true,
              onSync: () {},
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text('Unsynced changes'), findsNothing);
      },
    );

    testWidgets(
      'modo compact = true renderiza fila compacta con botón sync y loader',
      (tester) async {
        var syncCalled = false;

        await tester.pumpWidget(
          _wrap(
            ProfileHeader(
              patient: _samplePatient(),
              hasUnsyncedChanges: false,
              onBack: () {},
              compact: true,
              isSyncing: false,
              onSync: () => syncCalled = true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Camila Mendoza'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.sync_rounded));
        expect(syncCalled, isTrue);

        // Re-render en estado isSyncing: true
        await tester.pumpWidget(
          _wrap(
            ProfileHeader(
              patient: _samplePatient(),
              hasUnsyncedChanges: false,
              onBack: () {},
              compact: true,
              isSyncing: true,
              onSync: () {},
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      },
    );
  });

  group('la edad de un niño pequeño va en meses', () {
    String isoMonthsAgo(int months) {
      final DateTime now = DateTime.now();
      final DateTime dob = DateTime(now.year, now.month - months, 1);
      return '${dob.year}-${dob.month.toString().padLeft(2, '0')}-01';
    }

    for (final int months in <int>[4, 23]) {
      testWidgets('$months meses, en las dos cabeceras', (tester) async {
        final patient = _samplePatient(dob: isoMonthsAgo(months));
        await tester.pumpWidget(
          _wrap(
            Column(
              children: [
                ProfileHeader(
                  patient: patient,
                  hasUnsyncedChanges: false,
                  onBack: () {},
                  isSyncing: false,
                  onSync: () {},
                ),
                ProfileHeaderDetails(
                  patient: patient,
                  hasUnsyncedChanges: false,
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('$months meses · Femenino'),
          findsNWidgets(2),
        );
        expect(find.textContaining('años'), findsNothing);
      });
    }
  });

  group('ProfileHeaderDetails', () {
    testWidgets(
      'renderiza avatar, edad, documento y aviso de cambios sin sincronizar',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            ProfileHeaderDetails(
              patient: _samplePatient(),
              hasUnsyncedChanges: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('CM'), findsOneWidget);
        expect(find.textContaining('años · Femenino'), findsOneWidget);
        expect(find.text('Cédula 10203040'), findsOneWidget);
        expect(find.text('Cambios sin sincronizar'), findsOneWidget);
      },
    );

    testWidgets('sin cambios pendientes oculta el indicador ámbar', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          ProfileHeaderDetails(
            patient: _samplePatient(),
            hasUnsyncedChanges: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cambios sin sincronizar'), findsNothing);
    });
  });
}
