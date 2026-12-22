// lib/src/app.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/bootstrap/app_bootstrap.dart';
import 'core/config/app_env.dart';
import 'core/di/app_scope.dart';
import 'core/i18n/app_strings.dart';
import 'core/network/api_client.dart';
import 'core/network/reachability.dart';
import 'core/nfc/nfc_session_manager.dart';
import 'core/routes/app_routes.dart';
import 'core/storage/local_database.dart';
import 'core/sync/sync_engine.dart';
import 'design/theme/app_theme.dart';
import 'features/admin/data/stats_repository.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/data/user_repository.dart';
import 'features/auth/presentation/auth_gate.dart';
import 'features/auth/presentation/lock_gate.dart';
import 'features/auth/presentation/login_screen.dart';
import 'features/auth/presentation/session_window_banner.dart';
import 'features/nfc/data/patient_repository.dart';

class HealthWithoutBordersApp extends StatefulWidget {
  const HealthWithoutBordersApp({super.key});
  @override
  State<HealthWithoutBordersApp> createState() =>
      _HealthWithoutBordersAppState();
}

class _HealthWithoutBordersAppState extends State<HealthWithoutBordersApp>
    with WidgetsBindingObserver {
  final ApiClient _apiClient = ApiClient(baseUrl: AppEnv.apiBaseUrl);
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  String _locale = 'es';
  late final AppBootstrap _bootstrap;

  late final Reachability _reachability = Reachability(
    baseUrl: AppEnv.apiBaseUrl,
  );

  late final AuthRepository _authRepository = AuthRepository(
    apiClient: _apiClient,
  );
  late final UserRepository _userRepository = UserRepository(
    apiClient: _apiClient,
    authRepository: _authRepository,
  );
  late final PatientRepository _patientRepository = PatientRepository(
    apiClient: _apiClient,
    authRepository: _authRepository,
  );
  late final StatsRepository _statsRepository = StatsRepository(
    apiClient: _apiClient,
    authRepository: _authRepository,
  );
  late final LockController _lockController = LockController(
    authRepository: _authRepository,
  );
  late final LocalDatabase _localDatabase = LocalDatabase.instance;
  late final SyncEngine _syncEngine = SyncEngine(
    patientRepository: _patientRepository,
    authRepository: _authRepository,
    localDatabase: _localDatabase,
    reachability: _reachability,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _apiClient.tokenProvider = _authRepository;
    _apiClient.onAccountInactive = (String code) =>
        unawaited(_authRepository.handleAccountInactive(code));
    _authRepository.onSessionInvalidated = _syncEngine.stop;
    _authRepository.sessionExpired.addListener(_onSessionExpired);

    _bootstrap = AppBootstrap(
      session: _authRepository.sessionNotifier,
      startSync: _syncEngine.start,
      stopSync: _syncEngine.stop,
      restoreSession: _authRepository.restoreSession,
    )..attach();

    unawaited(NfcSessionManager.instance.attach());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authRepository.sessionExpired.removeListener(_onSessionExpired);
    _lockController.dispose();
    _bootstrap.dispose();
    _syncEngine.dispose();
    super.dispose();
  }

  /// This observer is registered in [initState], before the Navigator's, so
  /// returning true while locked keeps the system back from popping the
  /// screen under the lock.
  @override
  Future<bool> didPopRoute() async => _lockController.blocksSystemBack;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_syncEngine.syncAll());
    }
  }

  void _onSessionExpired() {
    if (!_authRepository.sessionExpired.value) return;
    // Raised while currentUser still names whose session it was.
    final String? expiredUserId = _authRepository.currentUser?.id;
    void openLogin() {
      final NavigatorState? navigator = _navigatorKey.currentState;
      if (navigator == null) return;
      unawaited(
        reauthenticateOverCurrentScreen(
          navigator,
          expiredUserId: expiredUserId,
        ),
      );
    }

    // Now if it can be: the lock, if there is one, goes with the session, and
    // one frame later is one frame with the patient's data in view.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      openLogin();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => openLogin());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppLocale(
      locale: _locale,
      setLocale: (String l) => setState(() => _locale = l),
      child: AppScope(
        authRepository: _authRepository,
        userRepository: _userRepository,
        patientRepository: _patientRepository,
        statsRepository: _statsRepository,
        localDatabase: _localDatabase,
        syncEngine: _syncEngine,
        reachability: _reachability,
        child: MaterialApp(
          title: 'Health Without Borders',
          navigatorKey: _navigatorKey,
          debugShowCheckedModeBanner: false,

          locale: Locale(_locale),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('es', 'CO'), Locale('en', 'US')],

          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeMode.light,
          onGenerateRoute: AppRoutes.onGenerateRoute,
          builder: (BuildContext context, Widget? child) => SessionWindowBanner(
            windowClosed: _authRepository.sessionWindowClosed,
            child: LockLayer(
              controller: _lockController,
              authRepository: _authRepository,
              navigatorKey: _navigatorKey,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
          home: AuthGate(authRepository: _authRepository),
        ),
      ),
    );
  }
}
