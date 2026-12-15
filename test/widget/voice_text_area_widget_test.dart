// test/widget/voice_text_area_widget_test.dart

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'package:health_without_borders_frontend/src/core/di/app_scope.dart';
import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/core/network/api_client.dart';
import 'package:health_without_borders_frontend/src/core/network/reachability.dart';
import 'package:health_without_borders_frontend/src/core/storage/local_database.dart';
import 'package:health_without_borders_frontend/src/core/sync/sync_engine.dart';
import 'package:health_without_borders_frontend/src/features/admin/data/stats_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/auth_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/user_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/domain/user_session.dart';
import 'package:health_without_borders_frontend/src/features/nfc/data/patient_repository.dart';
import 'package:health_without_borders_frontend/src/features/nfc/presentation/profile/shared/voice_text_area.dart';

// ─── Mocks ─────────────────────────────────────────────────────────────────

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockUserRepository extends Mock implements UserRepository {}

class _MockPatientRepository extends Mock implements PatientRepository {}

class _MockLocalDatabase extends Mock implements LocalDatabase {}

class _MockSyncEngine extends Mock implements SyncEngine {}

class _MockReachability extends Mock implements Reachability {}

class FakeSpeechRecognitionResult extends Fake
    implements SpeechRecognitionResult {
  FakeSpeechRecognitionResult(this._recognizedWords, this._finalResult);

  final String _recognizedWords;
  final bool _finalResult;

  @override
  String get recognizedWords => _recognizedWords;

  @override
  bool get finalResult => _finalResult;
}

class FakeSpeechToText implements stt.SpeechToText {
  FakeSpeechToText({
    this.initAvailable = true,
    this.shouldThrowOnInit = false,
    List<stt.LocaleName> mockLocales = const [],
  }) : localesToReturn = mockLocales;

  final bool initAvailable;
  final bool shouldThrowOnInit;
  List<stt.LocaleName> localesToReturn;
  String? lastListenLocaleId;

  stt.SpeechResultListener? onResultCallback;
  stt.SpeechErrorListener? onErrorCallback;
  stt.SpeechStatusListener? onStatusCallback;

  bool listenCalled = false;
  bool stopCalled = false;
  bool cancelCalled = false;

  @override
  Future<bool> initialize({
    stt.SpeechErrorListener? onError,
    stt.SpeechStatusListener? onStatus,
    Object? debugLogging,
    Duration? finalTimeout,
    dynamic options,
  }) async {
    if (shouldThrowOnInit) {
      throw Exception('Speech init error');
    }
    onErrorCallback = onError;
    onStatusCallback = onStatus;
    return initAvailable;
  }

  @override
  Future<void> listen({
    stt.SpeechResultListener? onResult,
    Duration? listenFor,
    Duration? pauseFor,
    String? localeId,
    dynamic onSoundLevelChange,
    stt.SpeechListenOptions? listenOptions,
    stt.ListenMode listenMode = stt.ListenMode.confirmation,
    dynamic sampleRate,
    dynamic cancelOnError,
    dynamic partialResults,
    dynamic onDevice,
  }) async {
    listenCalled = true;
    lastListenLocaleId = localeId;
    onResultCallback = onResult;
  }

  @override
  Future<void> stop() async {
    stopCalled = true;
  }

  @override
  Future<void> cancel() async {
    cancelCalled = true;
  }

  @override
  Future<List<stt.LocaleName>> locales() async => localesToReturn;

  void triggerError() {
    onErrorCallback?.call(SpeechRecognitionError('test_error', false));
  }

  void triggerStatus(String status) {
    onStatusCallback?.call(status);
  }

  void triggerResult(String recognizedWords, {bool isFinal = false}) {
    final result = FakeSpeechRecognitionResult(recognizedWords, isFinal);
    onResultCallback?.call(result);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AppScope _createMockScope({required Widget child}) {
  final auth = _MockAuthRepository();
  when(
    () => auth.sessionNotifier,
  ).thenReturn(ValueNotifier<UserSession?>(null));

  final user = _MockUserRepository();
  final patientRepo = _MockPatientRepository();
  final db = _MockLocalDatabase();
  final sync = _MockSyncEngine();
  final reach = _MockReachability();

  when(() => sync.isOnline).thenReturn(ValueNotifier<bool>(true));
  when(() => sync.pendingCount).thenReturn(ValueNotifier<int>(0));
  when(() => sync.blockedCount).thenReturn(ValueNotifier<int>(0));
  when(() => reach.probe()).thenAnswer((_) async => true);

  return AppScope(
    authRepository: auth,
    userRepository: user,
    patientRepository: patientRepo,
    localDatabase: db,
    syncEngine: sync,
    statsRepository: StatsRepository(
      apiClient: ApiClient(baseUrl: 'http://localhost'),
      authRepository: auth,
    ),
    reachability: reach,
    child: child,
  );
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

Widget _wrapWithApp(Widget child, {String locale = 'es'}) {
  return _createMockScope(
    child: _LocaleWrapper(
      locale: locale,
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
}

void mockOnDeviceSpeech(bool available) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(VoiceTextArea.speechCapabilityChannel, (
        MethodCall call,
      ) async {
        if (call.method == 'isOnDeviceRecognitionAvailable') {
          return available;
        }
        return null;
      });
}

void main() {
  late TextEditingController controller;

  setUp(() {
    controller = TextEditingController();
    mockOnDeviceSpeech(true);
    VoiceTextArea.resetNetworkConsentForTesting();
  });

  tearDown(() {
    controller.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(VoiceTextArea.speechCapabilityChannel, null);
  });

  group(
    'VoiceTextArea — dictado por voz, callbacks de SpeechToText y edición manual',
    () {
      testWidgets('1. Inicializacion exitosa y render basico', (tester) async {
        final fakeSpeech = FakeSpeechToText(initAvailable: true);

        await tester.pumpWidget(
          _wrapWithApp(
            VoiceTextArea(
              label: 'Observaciones',
              controller: controller,
              hint: 'Escriba aqui...',
              onChanged: (_) {},
              speech: fakeSpeech,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Observaciones'), findsOneWidget);
        expect(find.text('Escriba aqui...'), findsOneWidget);
        expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);
      });

      testWidgets(
        '2. Muestra SnackBar cuando el microfono NO esta disponible',
        (tester) async {
          final fakeSpeech = FakeSpeechToText(initAvailable: false);

          await tester.pumpWidget(
            _wrapWithApp(
              VoiceTextArea(
                label: 'Observaciones',
                controller: controller,
                hint: 'Escriba...',
                onChanged: (_) {},
                speech: fakeSpeech,
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byIcon(Icons.mic_none_rounded));
          await tester.pumpAndSettle();

          expect(find.byType(SnackBar), findsOneWidget);
          expect(
            find.text(AppStrings.forTesting('es').dictationUnavailableHint),
            findsOneWidget,
          );
        },
      );

      testWidgets('3. Muestra SnackBar en ingles cuando locale es en', (
        tester,
      ) async {
        final fakeSpeech = FakeSpeechToText(initAvailable: false);

        await tester.pumpWidget(
          _wrapWithApp(
            VoiceTextArea(
              label: 'Notes',
              controller: controller,
              hint: 'Type here...',
              onChanged: (_) {},
              speech: fakeSpeech,
            ),
            locale: 'en',
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.mic_none_rounded));
        await tester.pumpAndSettle();

        expect(
          find.text(AppStrings.forTesting('en').dictationUnavailableHint),
          findsOneWidget,
        );
      });

      testWidgets('4. Exception durante _initSpeech deshabilita speech', (
        tester,
      ) async {
        final fakeSpeech = FakeSpeechToText(shouldThrowOnInit: true);

        await tester.pumpWidget(
          _wrapWithApp(
            VoiceTextArea(
              label: 'Notas',
              controller: controller,
              hint: 'Hint',
              onChanged: (_) {},
              speech: fakeSpeech,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.mic_none_rounded));
        await tester.pumpAndSettle();

        expect(find.byType(SnackBar), findsOneWidget);
      });

      testWidgets(
        '5. Iniciar dictado por voz, mostrar banner "Escuchando...", formatear _baseText y detener manualmente',
        (tester) async {
          final fakeSpeech = FakeSpeechToText(initAvailable: true);
          controller.text = 'Texto previo';
          String changedText = '';

          await tester.pumpWidget(
            _wrapWithApp(
              VoiceTextArea(
                label: 'Notas',
                controller: controller,
                hint: 'Hint',
                onChanged: (val) => changedText = val,
                speech: fakeSpeech,
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byIcon(Icons.mic_none_rounded));
          await tester.pump();

          expect(fakeSpeech.listenCalled, isTrue);
          expect(
            find.text('Escuchando... toque el micrófono para detener'),
            findsOneWidget,
          );
          expect(find.byIcon(Icons.stop_rounded), findsOneWidget);

          fakeSpeech.triggerResult('nuevo dictado', isFinal: false);
          await tester.pump();

          expect(controller.text, equals('Texto previo nuevo dictado'));
          expect(changedText, equals('Texto previo nuevo dictado'));

          await tester.tap(find.byIcon(Icons.stop_rounded));
          await tester.pumpAndSettle();

          expect(fakeSpeech.stopCalled, isTrue);
          expect(
            find.text('Escuchando... toque el micrófono para detener'),
            findsNothing,
          );
        },
      );

      testWidgets(
        '6. Banner en ingles y cierre automatico al recibir finalResult',
        (tester) async {
          final fakeSpeech = FakeSpeechToText(initAvailable: true);
          controller.text = 'Hello ';

          await tester.pumpWidget(
            _wrapWithApp(
              VoiceTextArea(
                label: 'Notes',
                controller: controller,
                hint: 'Hint',
                onChanged: (_) {},
                speech: fakeSpeech,
              ),
              locale: 'en',
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byIcon(Icons.mic_none_rounded));
          await tester.pump();

          expect(
            find.text('Listening... tap microphone to stop'),
            findsOneWidget,
          );

          fakeSpeech.triggerResult('world', isFinal: true);
          await tester.pumpAndSettle();

          expect(controller.text, equals('Hello world'));
          expect(
            find.text('Listening... tap microphone to stop'),
            findsNothing,
          );
        },
      );

      testWidgets('7. Probar callback onError de SpeechToText', (tester) async {
        final fakeSpeech = FakeSpeechToText(initAvailable: true);

        await tester.pumpWidget(
          _wrapWithApp(
            VoiceTextArea(
              label: 'Notas',
              controller: controller,
              hint: 'Hint',
              onChanged: (_) {},
              speech: fakeSpeech,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.mic_none_rounded));
        await tester.pump();

        expect(
          find.text('Escuchando... toque el micrófono para detener'),
          findsOneWidget,
        );

        fakeSpeech.triggerError();
        await tester.pumpAndSettle();

        expect(
          find.text('Escuchando... toque el micrófono para detener'),
          findsNothing,
        );
      });

      testWidgets(
        '8. Probar callback onStatus de SpeechToText (done / notListening)',
        (tester) async {
          final fakeSpeech = FakeSpeechToText(initAvailable: true);

          await tester.pumpWidget(
            _wrapWithApp(
              VoiceTextArea(
                label: 'Notas',
                controller: controller,
                hint: 'Hint',
                onChanged: (_) {},
                speech: fakeSpeech,
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byIcon(Icons.mic_none_rounded));
          await tester.pump();

          expect(
            find.text('Escuchando... toque el micrófono para detener'),
            findsOneWidget,
          );

          fakeSpeech.triggerStatus(stt.SpeechToText.doneStatus);
          await tester.pumpAndSettle();

          expect(
            find.text('Escuchando... toque el micrófono para detener'),
            findsNothing,
          );

          await tester.tap(find.byIcon(Icons.mic_none_rounded));
          await tester.pump();

          expect(
            find.text('Escuchando... toque el micrófono para detener'),
            findsOneWidget,
          );

          fakeSpeech.triggerStatus(stt.SpeechToText.notListeningStatus);
          await tester.pumpAndSettle();

          expect(
            find.text('Escuchando... toque el micrófono para detener'),
            findsNothing,
          );
        },
      );

      testWidgets('9. Modificacion directa del TextField dispara onChanged', (
        tester,
      ) async {
        final fakeSpeech = FakeSpeechToText(initAvailable: true);
        String valueTyped = '';

        await tester.pumpWidget(
          _wrapWithApp(
            VoiceTextArea(
              label: 'Notas',
              controller: controller,
              hint: 'Hint',
              onChanged: (v) => valueTyped = v,
              speech: fakeSpeech,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'Texto escrito');
        await tester.pump();

        expect(valueTyped, equals('Texto escrito'));
      });

      testWidgets(
        '10. En macOS, _initSpeech deshabilita el micrófono sin llamar a '
        'initialize()',
        (tester) async {
          debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
          try {
            final fakeSpeech = FakeSpeechToText(initAvailable: true);

            await tester.pumpWidget(
              _wrapWithApp(
                VoiceTextArea(
                  label: 'Notas',
                  controller: controller,
                  hint: 'Hint',
                  onChanged: (_) {},
                  speech: fakeSpeech,
                ),
              ),
            );
            await tester.pumpAndSettle();

            await tester.tap(find.byIcon(Icons.mic_none_rounded));
            await tester.pumpAndSettle();

            expect(find.byType(SnackBar), findsOneWidget);
            expect(
              find.text(AppStrings.forTesting('es').dictationUnavailableHint),
              findsOneWidget,
            );
            expect(fakeSpeech.listenCalled, isFalse);
          } finally {
            debugDefaultTargetPlatformOverride = null;
          }
        },
      );

      testWidgets(
        '11. Sin reconocimiento local en Android, pide confirmación antes de iniciar la escucha',
        (tester) async {
          mockOnDeviceSpeech(false);
          final fakeSpeech = FakeSpeechToText(initAvailable: true);

          await tester.pumpWidget(
            _wrapWithApp(
              VoiceTextArea(
                label: 'Notas',
                controller: controller,
                hint: 'Hint',
                onChanged: (_) {},
                speech: fakeSpeech,
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byIcon(Icons.mic_none_rounded));
          await tester.pumpAndSettle();

          expect(find.byType(AlertDialog), findsOneWidget);
          expect(fakeSpeech.listenCalled, isFalse);

          await tester.tap(find.text('Cancelar'));
          await tester.pumpAndSettle();
          expect(fakeSpeech.listenCalled, isFalse);

          await tester.tap(find.byIcon(Icons.mic_none_rounded));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Continuar'));
          await tester.pump();

          expect(fakeSpeech.listenCalled, isTrue);
        },
      );

      testWidgets(
        '12. En web, el micrófono funciona tras aceptar el aviso de reconocimiento en red',
        (tester) async {
          final fakeSpeech = FakeSpeechToText(initAvailable: true);

          await tester.pumpWidget(
            _wrapWithApp(
              VoiceTextArea(
                label: 'Notas',
                controller: controller,
                hint: 'Hint',
                onChanged: (_) {},
                speech: fakeSpeech,
                isWebOverride: true,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);

          await tester.tap(find.byIcon(Icons.mic_none_rounded));
          await tester.pumpAndSettle();

          expect(find.byType(AlertDialog), findsOneWidget);
          await tester.tap(find.text('Continuar'));
          await tester.pump();

          expect(fakeSpeech.listenCalled, isTrue);
        },
      );

      testWidgets(
        '13. _pickLocale selecciona locale exacto, por prefijo o fallback cuando locales() devuelve lista',
        (tester) async {
          final fakeSpeechPrefix = FakeSpeechToText(
            initAvailable: true,
            mockLocales: [
              stt.LocaleName('fr_FR', 'Français'),
              stt.LocaleName('es', 'Español'),
            ],
          );

          await tester.pumpWidget(
            _wrapWithApp(
              VoiceTextArea(
                label: 'Notas',
                controller: controller,
                hint: 'Hint',
                onChanged: (_) {},
                speech: fakeSpeechPrefix,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);

          final fakeSpeechExact = FakeSpeechToText(
            initAvailable: true,
            mockLocales: [
              stt.LocaleName('es_CO', 'Español Colombia'),
              stt.LocaleName('en_US', 'English US'),
            ],
          );

          await tester.pumpWidget(
            _wrapWithApp(
              VoiceTextArea(
                label: 'Notas 2',
                controller: controller,
                hint: 'Hint',
                onChanged: (_) {},
                speech: fakeSpeechExact,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);
        },
      );

      testWidgets(
        '14. En Android sin conexión y con canal de capacidad fallando, oculta micrófono y muestra nota offline',
        (tester) async {
          debugDefaultTargetPlatformOverride = TargetPlatform.android;
          try {
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                .setMockMethodCallHandler(
                  VoiceTextArea.speechCapabilityChannel,
                  (MethodCall call) async =>
                      throw PlatformException(code: 'ERR'),
                );

            final fakeSpeech = FakeSpeechToText(initAvailable: true);
            final auth = _MockAuthRepository();
            when(
              () => auth.sessionNotifier,
            ).thenReturn(ValueNotifier<UserSession?>(null));
            final sync = _MockSyncEngine();
            final onlineNotifier = ValueNotifier<bool>(true);
            when(() => sync.isOnline).thenReturn(onlineNotifier);
            when(() => sync.pendingCount).thenReturn(ValueNotifier<int>(0));
            when(() => sync.blockedCount).thenReturn(ValueNotifier<int>(0));
            final reach = _MockReachability();
            when(() => reach.probe()).thenAnswer((_) async => true);

            await tester.pumpWidget(
              AppScope(
                authRepository: auth,
                userRepository: _MockUserRepository(),
                patientRepository: _MockPatientRepository(),
                localDatabase: _MockLocalDatabase(),
                syncEngine: sync,
                statsRepository: StatsRepository(
                  apiClient: ApiClient(baseUrl: 'http://localhost'),
                  authRepository: auth,
                ),
                reachability: reach,
                child: _LocaleWrapper(
                  locale: 'es',
                  child: MaterialApp(
                    home: Scaffold(
                      body: VoiceTextArea(
                        label: 'Notas Android',
                        controller: controller,
                        hint: 'Hint',
                        onChanged: (_) {},
                        speech: fakeSpeech,
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            await tester.tap(find.byIcon(Icons.mic_none_rounded));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Continuar'));
            await tester.pump();

            fakeSpeech.triggerError();
            await tester.pumpAndSettle();
            expect(
              find.text(AppStrings.forTesting('es').dictationUnavailableHint),
              findsOneWidget,
            );

            onlineNotifier.value = false;
            await tester.pumpAndSettle();

            expect(find.byIcon(Icons.mic_none_rounded), findsNothing);
            expect(
              find.text(
                AppStrings.forTesting('es').dictationOfflineLanguageHint,
              ),
              findsOneWidget,
            );
          } finally {
            debugDefaultTargetPlatformOverride = null;
          }
        },
      );

      testWidgets(
        'selecciona el locale exacto cuando locales() incluye es_CO',
        (tester) async {
          final auth = _MockAuthRepository();
          final sync = _MockSyncEngine();
          when(() => auth.currentUser).thenReturn(null);
          when(
            () => auth.sessionNotifier,
          ).thenReturn(ValueNotifier<UserSession?>(null));
          when(() => sync.isOnline).thenReturn(ValueNotifier<bool>(true));

          final localFakeSpeech = FakeSpeechToText(
            mockLocales: <stt.LocaleName>[
              stt.LocaleName('en_US', 'English (US)'),
              stt.LocaleName('es_CO', 'Español (Colombia)'),
            ],
          );

          final ctrl = TextEditingController();
          addTearDown(ctrl.dispose);

          await tester.pumpWidget(
            AppScope(
              authRepository: auth,
              userRepository: _MockUserRepository(),
              patientRepository: _MockPatientRepository(),
              localDatabase: _MockLocalDatabase(),
              syncEngine: sync,
              statsRepository: StatsRepository(
                apiClient: ApiClient(baseUrl: 'http://localhost'),
                authRepository: auth,
              ),
              reachability: _MockReachability(),
              child: AppLocale(
                locale: 'es',
                setLocale: (_) {},
                child: MaterialApp(
                  home: Scaffold(
                    body: VoiceTextArea(
                      label: 'Notas',
                      hint: 'Escriba aquí...',
                      controller: ctrl,
                      onChanged: (_) {},
                      speech: localFakeSpeech,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.byIcon(Icons.mic_none_rounded));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          final continueBtn = find.text('Continuar');
          if (continueBtn.evaluate().isNotEmpty) {
            await tester.tap(continueBtn);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 100));
          }

          expect(localFakeSpeech.lastListenLocaleId, equals('es_CO'));
        },
      );
    },
  );
}
