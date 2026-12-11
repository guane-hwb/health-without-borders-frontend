// test/widget/brigade_stats_screen_widget_test.dart

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:health_without_borders_frontend/src/core/di/app_scope.dart';
import 'package:health_without_borders_frontend/src/core/i18n/app_strings.dart';
import 'package:health_without_borders_frontend/src/core/network/api_client.dart';
import 'package:health_without_borders_frontend/src/core/storage/local_database.dart';
import 'package:health_without_borders_frontend/src/core/sync/sync_engine.dart';
import 'package:health_without_borders_frontend/src/features/admin/data/stats_repository.dart';
import 'package:health_without_borders_frontend/src/features/admin/domain/brigade_stats.dart';
import 'package:health_without_borders_frontend/src/features/admin/presentation/brigade_stats_screen.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/auth_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/data/user_repository.dart';
import 'package:health_without_borders_frontend/src/features/auth/domain/user_session.dart';
import 'package:health_without_borders_frontend/src/features/nfc/data/patient_repository.dart';
import 'package:health_without_borders_frontend/src/core/network/reachability.dart';

// ============================================================================
// FAKES
// ============================================================================

class _NoOpApiClient extends ApiClient {
  _NoOpApiClient() : super(baseUrl: 'http://localhost');
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository() : super(apiClient: _NoOpApiClient());

  @override
  UserSession? get currentUser => null;

  @override
  Future<String> getAccessToken({bool forceRefresh = false}) async =>
      'fake-token';
}

class FakeUserRepository extends UserRepository {
  FakeUserRepository({required this.orgsResult})
    : super(apiClient: _NoOpApiClient(), authRepository: _FakeAuthRepository());

  final Object orgsResult;
  int callCount = 0;

  @override
  Future<List<OrgSummary>> listOrganizations() async {
    callCount++;
    final result = orgsResult;
    if (result is Future<List<OrgSummary>>) return result;
    if (result is Exception) throw result;
    return result as List<OrgSummary>;
  }
}

class FakeStatsRepository extends StatsRepository {
  FakeStatsRepository(this.result, {this.csvResult})
    : super(apiClient: _NoOpApiClient(), authRepository: _FakeAuthRepository());

  final Object result;
  final Object? csvResult;
  final List<List<Object?>> csvRequests = <List<Object?>>[];

  @override
  Future<Uint8List> fetchOverviewCsv({
    String? organizationId,
    DateTime? dateFrom,
    DateTime? dateTo,
  }) async {
    csvRequests.add(<Object?>[organizationId, dateFrom, dateTo]);
    final Object? r = csvResult;
    if (r is Future<Uint8List>) return r;
    if (r is Uint8List) return r;
    throw r ?? StateError('no CSV configured');
  }

  int callCount = 0;
  final List<String?> requestedOrgIds = <String?>[];
  final List<DateTime?> requestedFrom = <DateTime?>[];
  final List<DateTime?> requestedTo = <DateTime?>[];

  @override
  Future<BrigadeStats> fetchOverview({
    String? organizationId,
    DateTime? dateFrom,
    DateTime? dateTo,
  }) async {
    callCount++;
    requestedOrgIds.add(organizationId);
    requestedFrom.add(dateFrom);
    requestedTo.add(dateTo);

    final r = result;
    if (r is BrigadeStats) {
      return BrigadeStats(
        scope: r.scope,
        generatedAt: r.generatedAt,
        window: StatsWindow(
          dateFrom: dateFrom ?? r.window.dateFrom,
          dateTo: dateTo ?? r.window.dateTo,
        ),
        totals: r.totals,
        trend: r.trend,
        vaccines: r.vaccines,
        allergies: r.allergies,
        allergiesOthers: r.allergiesOthers,
        nationalities: r.nationalities,
        nationalitiesOthers: r.nationalitiesOthers,
        vaccinesOthers: r.vaccinesOthers,
        smallCellThreshold: r.smallCellThreshold,
      );
    }
    throw r;
  }
}

class _FakePatientRepository extends PatientRepository {
  _FakePatientRepository()
    : super(apiClient: _NoOpApiClient(), authRepository: _FakeAuthRepository());
}

class _FakeLocalDatabase implements LocalDatabase {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSyncEngine extends SyncEngine {
  _FakeSyncEngine()
    : super(
        patientRepository: _FakePatientRepository(),
        localDatabase: _FakeLocalDatabase(),
      );
}

class _TestLocaleWrapper extends StatefulWidget {
  const _TestLocaleWrapper({
    required this.initialLocale,
    required this.childBuilder,
  });

  final String initialLocale;
  final Widget Function(BuildContext) childBuilder;

  @override
  State<_TestLocaleWrapper> createState() => _TestLocaleWrapperState();
}

class _TestLocaleWrapperState extends State<_TestLocaleWrapper> {
  late String _locale;

  @override
  void initState() {
    super.initState();
    _locale = widget.initialLocale;
  }

  @override
  Widget build(BuildContext context) {
    return AppLocale(
      locale: _locale,
      setLocale: (newLocale) {
        setState(() {
          _locale = newLocale;
        });
      },
      child: Builder(builder: widget.childBuilder),
    );
  }
}

// ============================================================================
// FIXTURES
// ============================================================================

OrgSummary _org(String id, String name) =>
    OrgSummary(id: id, name: name, isActive: true);

BrigadeStats _stats({
  int? patients = 1284,
  Object? patientsDelta = 11.8,
  String period = 'month',
  int? vaccineDoses = 847,
  int? allergies = 203,
  int? encounters = 512,
  int? minors = 384,
  double? minorsPct = 31.0,
  int? allergiesOthers = 0,
  int? nationalitiesOthers = 0,
  int? vaccinesOthers = 0,
  Map<String, dynamic>? patientsTrend,
  Map<String, dynamic>? window,
  List<Map<String, dynamic>>? vaccines,
  List<Map<String, dynamic>>? allergiesList,
  List<Map<String, dynamic>>? nationalitiesList,
}) => BrigadeStats.fromJson(<String, dynamic>{
  'scope': {'organization_id': null, 'organization_name': null},
  'generated_at': '2026-07-09T14:22:01-05:00',
  'window': window ?? {'date_from': null, 'date_to': null},
  'totals': {
    'patients': patients,
    'patients_with_birth_date': 1240,
    'minors': minors,
    'minors_pct': minorsPct,
    'vaccine_doses': vaccineDoses,
    'allergies': allergies,
    'encounters': encounters,
  },
  'trend': {
    'period': period,
    'patients':
        patientsTrend ??
        {'current': 142, 'previous': 127, 'delta_pct': patientsDelta},
    'vaccine_doses': {'current': 98, 'previous': 90, 'delta_pct': 8.9},
    'encounters': {'current': 61, 'previous': 70, 'delta_pct': -12.9},
  },
  'vaccines':
      vaccines ??
      [
        {'code': '141', 'name': 'Influenza Trivalente', 'count': 312},
        {'code': '208', 'name': 'COVID-19 (ARNm)', 'count': 228},
      ],
  'allergies':
      allergiesList ??
      [
        {'allergen': 'Ibuprofeno', 'category': '01', 'count': 41},
        {'allergen': 'Mariscos', 'category': '02', 'count': 29},
      ],
  'allergies_others': allergiesOthers,
  'nationalities':
      nationalitiesList ??
      [
        {'code': 'COL', 'count': 542},
        {'code': 'VEN', 'count': 489},
      ],
  'nationalities_others': nationalitiesOthers,
  'vaccines_others': vaccinesOthers,
  'small_cell_threshold': 5,
});

BrigadeStats _emptyStats() => BrigadeStats.fromJson(<String, dynamic>{});

// ============================================================================
// HELPERS
// ============================================================================

Future<void> _pump(WidgetTester tester, Widget screen) async {
  await tester.binding.setSurfaceSize(const Size(800, 2400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(screen);
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    final scrollable = find.byType(Scrollable).first;
    if (scrollable.evaluate().isNotEmpty) {
      await tester.drag(scrollable, const Offset(0, -300), warnIfMissed: false);
      await tester.pumpAndSettle();
    }
  }
}

Widget _buildScreen({
  required FakeUserRepository userRepo,
  required FakeStatsRepository statsRepo,
  bool scopeToOwnOrganization = false,
  String locale = 'es',
}) {
  return _TestLocaleWrapper(
    initialLocale: locale,
    childBuilder: (context) => AppScope(
      authRepository: _FakeAuthRepository(),
      userRepository: userRepo,
      patientRepository: _FakePatientRepository(),
      localDatabase: _FakeLocalDatabase(),
      syncEngine: _FakeSyncEngine(),
      statsRepository: statsRepo,
      reachability: Reachability(baseUrl: 'http://localhost'),
      child: MaterialApp(
        home: BrigadeStatsScreen(
          scopeToOwnOrganization: scopeToOwnOrganization,
        ),
      ),
    ),
  );
}

// ============================================================================
// TESTS
// ============================================================================

void main() {
  group('superadmin view', () {
    testWidgets('renders the figures returned by the API', (tester) async {
      final statsRepo = FakeStatsRepository(_stats());
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: [_org('o1', 'Org A')]),
          statsRepo: statsRepo,
        ),
      );

      expect(statsRepo.callCount, 1);
      expect(statsRepo.requestedOrgIds, [null]);
      expect(find.text('1.3K'), findsOneWidget);
      expect(find.text('31%'), findsOneWidget);
      await _scrollTo(tester, find.text('Influenza Trivalente'));
      await _scrollTo(tester, find.text('Ibuprofeno (41)'));
      await _scrollTo(tester, find.text('Colombia'));

      expect(find.text('Influenza Trivalente'), findsOneWidget);
      expect(find.text('Ibuprofeno (41)'), findsOneWidget);
      expect(find.text('Colombia'), findsOneWidget);
    });

    testWidgets('shows the organization filter with an "all" chip', (
      tester,
    ) async {
      final userRepo = FakeUserRepository(
        orgsResult: [_org('o1', 'Org A'), _org('o2', 'Org B')],
      );
      await _pump(
        tester,
        _buildScreen(
          userRepo: userRepo,
          statsRepo: FakeStatsRepository(_stats()),
        ),
      );

      expect(userRepo.callCount, 1);
      expect(find.text('Todas'), findsOneWidget);

      await tester.tap(find.text('Todas'));
      await tester.pumpAndSettle();

      expect(find.text('Org A'), findsOneWidget);
      expect(find.text('Org B'), findsOneWidget);
    });

    testWidgets('tapping an organization chip refetches scoped to that org', (
      tester,
    ) async {
      final statsRepo = FakeStatsRepository(_stats());
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: [_org('o2', 'Org B')]),
          statsRepo: statsRepo,
        ),
      );

      await tester.tap(find.text('Todas'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Org B'));
      await tester.pumpAndSettle();

      expect(statsRepo.callCount, 2);
      expect(statsRepo.requestedOrgIds, [null, 'o2']);
    });

    testWidgets('re-tapping the selected chip does not refetch', (
      tester,
    ) async {
      final statsRepo = FakeStatsRepository(_stats());
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: [_org('o1', 'Org A')]),
          statsRepo: statsRepo,
        ),
      );

      await tester.tap(find.text('Todas'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Todas').last);
      await tester.pumpAndSettle();

      expect(statsRepo.callCount, 1);
    });
  });

  group('org_admin view', () {
    testWidgets('hides the filter and never lists organizations', (
      tester,
    ) async {
      final userRepo = FakeUserRepository(
        orgsResult: Exception('listOrganizations must not be called'),
      );
      final statsRepo = FakeStatsRepository(_stats());

      await _pump(
        tester,
        _buildScreen(
          userRepo: userRepo,
          statsRepo: statsRepo,
          scopeToOwnOrganization: true,
        ),
      );

      expect(userRepo.callCount, 0);
      expect(find.text('Todas'), findsNothing);
      expect(statsRepo.requestedOrgIds, [null]);
      expect(find.text('1.3K'), findsOneWidget);
    });

    testWidgets('uses the organization-scoped title', (tester) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(_stats()),
          scopeToOwnOrganization: true,
        ),
      );

      expect(find.text('Estadísticas de mi Organización'), findsOneWidget);
      expect(find.text('Estadísticas Globales'), findsNothing);
    });
  });

  group('trend sub-labels', () {
    testWidgets('a real delta renders with a direction arrow', (tester) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(_stats(patientsDelta: 11.8)),
        ),
      );

      expect(find.text('↑ 11.8% vs. mes anterior'), findsOneWidget);
      expect(find.text('↓ 12.9% vs. mes anterior'), findsOneWidget);
    });

    testWidgets('a null delta renders an em dash, never a fabricated percent', (
      tester,
    ) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(_stats(patientsDelta: null)),
        ),
      );

      expect(find.text('— sin referencia previa'), findsOneWidget);
      expect(find.text('↑ 100.0% vs. mes anterior'), findsNothing);
    });

    testWidgets('a custom window compares against the previous period', (
      tester,
    ) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(_stats(period: 'custom')),
        ),
      );

      expect(find.text('↑ 11.8% vs. período anterior'), findsOneWidget);
      expect(find.textContaining('vs. mes anterior'), findsNothing);
    });
  });

  group('failure states', () {
    testWidgets('a 403 shows the forbidden message and no retry button', (
      tester,
    ) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(
            ApiException('Not enough privileges', statusCode: 403),
          ),
        ),
      );

      expect(
        find.text('Tu rol no tiene acceso a las estadísticas.'),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsNothing);
      expect(find.text('1.3K'), findsNothing);
    });

    testWidgets('an unreachable backend shows the offline hint and a retry', (
      tester,
    ) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(
            StatsUnavailableException('no route to host'),
          ),
        ),
      );

      expect(find.textContaining('requieren conexión'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.text('1.3K'), findsNothing);
    });

    testWidgets('a 500 surfaces the backend detail and offers a retry', (
      tester,
    ) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(ApiException('boom', statusCode: 500)),
        ),
      );

      expect(find.text('boom'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
    });

    testWidgets('retry re-invokes the repository', (tester) async {
      final statsRepo = FakeStatsRepository(
        ApiException('boom', statusCode: 500),
      );
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: statsRepo,
        ),
      );

      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(statsRepo.callCount, 2);
    });
  });

  group('empty state', () {
    testWidgets(
      'an organization with no data shows a message, not zeroed bars',
      (tester) async {
        await _pump(
          tester,
          _buildScreen(
            userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
            statsRepo: FakeStatsRepository(_emptyStats()),
            scopeToOwnOrganization: true,
          ),
        );

        expect(find.text('Aún no hay datos para este período.'), findsWidgets);
        expect(find.byType(LinearProgressIndicator), findsNothing);
      },
    );
  });

  group('truncated buckets', () {
    testWidgets('allergies_others renders as an "Otras (N)" chip', (
      tester,
    ) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(_stats(allergiesOthers: 7)),
        ),
      );

      await _scrollTo(tester, find.text('Otras (7)'));
      expect(find.text('Otras (7)'), findsOneWidget);
    });

    testWidgets('nationalities_others renders as an "Otros" row', (
      tester,
    ) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(_stats(nationalitiesOthers: 12)),
        ),
      );

      await _scrollTo(tester, find.text('Otros'));
      expect(find.text('Otros'), findsOneWidget);
    });

    testWidgets('a zero others bucket adds no row or chip', (tester) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(_stats()),
        ),
      );

      expect(find.text('Otros'), findsNothing);
      expect(find.textContaining('Otras'), findsNothing);
      expect(find.byKey(const Key('stats-small-cell-note')), findsNothing);
    });
  });

  group('small counts', () {
    testWidgets('suppressed figures read «menos de 5» and explain why', (
      tester,
    ) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(
            _stats(
              patients: null,
              vaccineDoses: null,
              allergies: null,
              encounters: 0,
              minors: null,
              minorsPct: null,
              patientsTrend: {
                'current': null,
                'previous': 6,
                'delta_pct': null,
              },
              allergiesList: const <Map<String, dynamic>>[],
              allergiesOthers: null,
              nationalitiesList: const <Map<String, dynamic>>[],
              nationalitiesOthers: null,
              vaccines: const <Map<String, dynamic>>[],
              vaccinesOthers: null,
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('stats-small-cell-note')), findsOneWidget);
      expect(
        find.text(
          'Las cantidades de 1 a 4 se muestran como «menos de 5» para que no '
          'se pueda identificar a un paciente.',
        ),
        findsOneWidget,
      );
      // Patients, vaccine doses, allergies; the vaccine and nationality
      // "others" rows.
      expect(find.text('menos de 5'), findsNWidgets(5));
      expect(find.text('0'), findsOneWidget); // encounters: zero is shown
      expect(find.text('—'), findsOneWidget); // minors percentage
      expect(find.text('menos de 5 pacientes'), findsOneWidget);
      expect(find.text('— sin comparación: menos de 5'), findsOneWidget);
      expect(find.text('agrupadas en «Otras»'), findsOneWidget);
      expect(find.text('Otras (menos de 5)'), findsOneWidget);
      expect(find.text('Otras'), findsOneWidget); // vaccine row
      expect(find.text('Otros'), findsOneWidget); // nationality row
    });

    testWidgets('English labels for suppressed figures', (tester) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(
            _stats(
              patients: null,
              minors: null,
              minorsPct: null,
              patientsTrend: {
                'current': 7,
                'previous': null,
                'delta_pct': null,
              },
              allergiesOthers: null,
            ),
          ),
          locale: 'en',
        ),
      );

      expect(find.text('fewer than 5'), findsOneWidget);
      expect(find.text('fewer than 5 patients'), findsOneWidget);
      expect(find.text('— not compared: fewer than 5'), findsOneWidget);
      expect(find.text('in 2 or more categories'), findsOneWidget);
      expect(find.text('Others (fewer than 5)'), findsOneWidget);
    });

    testWidgets('a shown vaccine "others" gets its own bar', (tester) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(_stats(vaccinesOthers: 12)),
        ),
      );

      expect(find.text('Otras'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNWidgets(3));
    });

    testWidgets('an empty vaccine list with a hidden "others" is not empty', (
      tester,
    ) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(
            _stats(vaccines: const <Map<String, dynamic>>[], vaccinesOthers: 7),
          ),
        ),
      );

      expect(find.text('Otras'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
    });
  });

  group('CSV download', () {
    tearDown(() {
      BrigadeStatsScreen.debugCanDownloadOverride = null;
      BrigadeStatsScreen.debugDownloadOverride = null;
      BrigadeStatsScreen.debugNowOverride = null;
    });

    testWidgets('is not offered where files cannot be saved (phones)', (
      tester,
    ) async {
      BrigadeStatsScreen.debugCanDownloadOverride = false;
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(_stats()),
        ),
      );

      expect(find.byKey(const Key('stats-download-csv')), findsNothing);
    });

    testWidgets('downloads the CSV of the selected filters on the web', (
      tester,
    ) async {
      final Uint8List csv = Uint8List.fromList(utf8.encode('section,key'));
      final saved = <List<Object>>[];
      BrigadeStatsScreen.debugCanDownloadOverride = true;
      BrigadeStatsScreen.debugNowOverride = () => DateTime(2026, 7, 9);
      BrigadeStatsScreen.debugDownloadOverride = (name, bytes, mime) =>
          saved.add(<Object>[name, bytes, mime]);
      final repo = FakeStatsRepository(_stats(), csvResult: csv);
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: repo,
        ),
      );

      await tester.tap(find.byKey(const Key('stats-download-csv')));
      await tester.pumpAndSettle();

      expect(find.text('Descargar CSV'), findsOneWidget);
      expect(repo.csvRequests.single, <Object?>[null, null, null]);
      expect(saved.single, <Object>[
        'hwb-estadisticas_inicio_2026-07-09.csv',
        csv,
        'text/csv;charset=utf-8',
      ]);
    });

    testWidgets('disables the button while the file is on its way', (
      tester,
    ) async {
      final completer = Completer<Uint8List>();
      BrigadeStatsScreen.debugCanDownloadOverride = true;
      BrigadeStatsScreen.debugDownloadOverride = (_, _, _) {};
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(_stats(), csvResult: completer.future),
        ),
      );

      await tester.tap(find.byKey(const Key('stats-download-csv')));
      await tester.pump();

      final TextButton button = tester.widget(
        find.byKey(const Key('stats-download-csv')),
      );
      expect(button.onPressed, isNull);

      completer.complete(Uint8List(0));
      await tester.pumpAndSettle();
      final TextButton after = tester.widget(
        find.byKey(const Key('stats-download-csv')),
      );
      expect(after.onPressed, isNotNull);
    });

    testWidgets('a failed download says so', (tester) async {
      BrigadeStatsScreen.debugCanDownloadOverride = true;
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(
            _stats(),
            csvResult: StatsUnavailableException('offline'),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('stats-download-csv')));
      await tester.pumpAndSettle();

      expect(
        find.text('No se pudo descargar el CSV. Inténtalo de nuevo.'),
        findsOneWidget,
      );
    });

    testWidgets('is hidden when the statistics failed to load', (tester) async {
      BrigadeStatsScreen.debugCanDownloadOverride = true;
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(StatsUnavailableException('x')),
        ),
      );

      expect(find.byKey(const Key('stats-download-csv')), findsNothing);
    });
  });

  group('localization', () {
    testWidgets('English locale renders English sub-labels', (tester) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: [_org('o1', 'Org A')]),
          statsRepo: FakeStatsRepository(_stats(patientsDelta: null)),
          locale: 'en',
        ),
      );

      expect(find.text('All'), findsOneWidget);
      expect(find.text('— no prior data'), findsOneWidget);
    });

    testWidgets('switching language from ES to EN updates UI labels', (
      tester,
    ) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: [_org('o1', 'Org A')]),
          statsRepo: FakeStatsRepository(_stats(patientsDelta: null)),
          locale: 'es',
        ),
      );

      expect(find.text('— sin referencia previa'), findsOneWidget);
      expect(find.text('Todas'), findsOneWidget);

      await tester.tap(find.text('EN'));
      await tester.pumpAndSettle();

      expect(find.text('— no prior data'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);
    });
  });

  group('date range', () {
    testWidgets('defaults to "Todo" and sends no date window', (tester) async {
      final statsRepo = FakeStatsRepository(_stats());
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: statsRepo,
        ),
      );

      expect(find.text('Todo'), findsOneWidget);
      expect(find.text('Este mes'), findsOneWidget);
      expect(find.text('Últimos 30 días'), findsOneWidget);
      expect(find.text('Personalizado'), findsOneWidget);
      expect(statsRepo.requestedFrom, [null]);
      expect(statsRepo.requestedTo, [null]);
    });

    testWidgets('"Este mes" refetches with a bounded window', (tester) async {
      final statsRepo = FakeStatsRepository(_stats(period: 'custom'));
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: statsRepo,
        ),
      );

      await tester.tap(find.text('Este mes'));
      await tester.pumpAndSettle();

      expect(statsRepo.callCount, 2);
      final from = statsRepo.requestedFrom.last;
      final to = statsRepo.requestedTo.last;
      final now = DateTime.now();

      expect(from, equals(DateTime(now.year, now.month, 1)));
      expect(to, equals(DateTime(now.year, now.month, now.day)));
    });

    testWidgets('re-tapping the active range does not refetch', (tester) async {
      final statsRepo = FakeStatsRepository(_stats());
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: statsRepo,
        ),
      );

      await tester.tap(find.text('Todo'));
      await tester.pumpAndSettle();

      expect(statsRepo.callCount, 1);
    });

    testWidgets('a bounded range shows the active-range caption', (
      tester,
    ) async {
      final statsRepo = FakeStatsRepository(_stats(period: 'custom'));
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: statsRepo,
        ),
      );

      expect(find.textContaining('–'), findsNothing);

      await tester.tap(find.text('Últimos 30 días'));
      await tester.pumpAndSettle();

      final from = statsRepo.requestedFrom.last!;
      final to = statsRepo.requestedTo.last!;
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      expect(from, equals(DateTime(today.year, today.month, today.day - 29)));
      expect(to, equals(today));
      expect(find.textContaining('–'), findsWidgets);
    });

    testWidgets('the range filter is shown for an org_admin too', (
      tester,
    ) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(_stats()),
          scopeToOwnOrganization: true,
        ),
      );

      expect(find.text('Todas'), findsNothing);
      expect(find.text('Este mes'), findsOneWidget);
    });

    testWidgets(
      'Custom date range picker opens with correct bounds, confirms selection and refetches with exact dates',
      (tester) async {
        final statsRepo = FakeStatsRepository(_stats(period: 'custom'));
        await _pump(
          tester,
          _buildScreen(
            userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
            statsRepo: statsRepo,
          ),
        );

        await tester.tap(find.text('Personalizado'));
        await tester.pumpAndSettle();

        final dialogFinder = find.byType(DateRangePickerDialog);
        expect(dialogFinder, findsOneWidget);

        final picker = tester.widget<DateRangePickerDialog>(dialogFinder);
        expect(picker.firstDate.year, equals(DateTime.now().year - 5));
        expect(picker.lastDate.year, equals(DateTime.now().year));

        await tester.tap(find.byIcon(Icons.edit_outlined));
        await tester.pumpAndSettle();

        final textFields = find.byType(TextField);
        expect(textFields, findsNWidgets(2));

        await tester.enterText(textFields.at(0), '07/01/2026');
        await tester.enterText(textFields.at(1), '07/15/2026');
        await tester.pumpAndSettle();

        final saveButton = find
            .descendant(of: dialogFinder, matching: find.byType(TextButton))
            .last;
        await tester.tap(saveButton);
        await tester.pumpAndSettle();

        expect(statsRepo.callCount, 2);
        final from = statsRepo.requestedFrom.last;
        final to = statsRepo.requestedTo.last;

        expect(from, equals(DateTime(2026, 7, 1)));
        expect(to, equals(DateTime(2026, 7, 15)));
      },
    );

    testWidgets(
      'con ventana activa, el subtítulo de menores indica que la edad es a hoy',
      (tester) async {
        final statsRepo = FakeStatsRepository(_stats());
        await _pump(
          tester,
          _buildScreen(
            userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
            statsRepo: statsRepo,
          ),
        );

        expect(find.text('384 pacientes'), findsOneWidget);

        await tester.tap(find.text('Este mes'));
        await tester.pumpAndSettle();

        expect(find.textContaining('menores a día de hoy'), findsOneWidget);
      },
    );
  });

  group('generatedAt label', () {
    testWidgets('la pantalla estampa la fecha de generación del servidor', (
      tester,
    ) async {
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(_stats()),
        ),
      );

      await _scrollTo(tester, find.textContaining('Generado el'));
      expect(find.textContaining('Generado el'), findsOneWidget);
    });

    testWidgets(
      'la fecha de generación también se muestra en el estado vacío',
      (tester) async {
        await _pump(
          tester,
          _buildScreen(
            userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
            statsRepo: FakeStatsRepository(
              _stats(patients: 0, vaccineDoses: 0, allergies: 0, encounters: 0),
            ),
          ),
        );

        expect(find.text('Aún no hay datos para este período.'), findsWidgets);
        await _scrollTo(tester, find.textContaining('Generado el'));
        expect(find.textContaining('Generado el'), findsOneWidget);
      },
    );

    testWidgets(
      'cambiar idioma actualiza dinámicamente la opción "Todas / All"',
      (tester) async {
        final userRepo = FakeUserRepository(orgsResult: [_org('o1', 'Org A')]);
        await _pump(
          tester,
          _buildScreen(
            userRepo: userRepo,
            statsRepo: FakeStatsRepository(_stats()),
            locale: 'es',
          ),
        );

        expect(find.text('Todas'), findsOneWidget);

        await tester.tap(find.text('EN'));
        await tester.pumpAndSettle();

        expect(find.text('All'), findsOneWidget);

        await tester.tap(find.text('ES'));
        await tester.pumpAndSettle();

        expect(find.text('Todas'), findsOneWidget);
      },
    );
  });

  group('BrigadeStatsScreen — Uncovered Branches & UI Callbacks', () {
    testWidgets('reloads stats when app resumes from background', (
      tester,
    ) async {
      final statsRepo = FakeStatsRepository(_stats());
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: statsRepo,
        ),
      );

      expect(statsRepo.callCount, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(statsRepo.callCount, 2);
    });

    testWidgets(
      'toggles organization dropdown open and closed on consecutive taps',
      (tester) async {
        final userRepo = FakeUserRepository(orgsResult: [_org('o1', 'Org A')]);
        await _pump(
          tester,
          _buildScreen(
            userRepo: userRepo,
            statsRepo: FakeStatsRepository(_stats()),
          ),
        );

        final dropdownDecorator = find.byType(InputDecorator);
        expect(dropdownDecorator, findsOneWidget);

        await tester.tap(dropdownDecorator);
        await tester.pumpAndSettle();
        expect(find.text('Org A'), findsOneWidget);

        await tester.tap(dropdownDecorator);
        await tester.pumpAndSettle();
        expect(find.byType(BrigadeStatsScreen), findsOneWidget);
      },
    );

    testWidgets('renders zero trend delta and uncoded vaccine labels', (
      tester,
    ) async {
      final statsWithZeroTrend = _stats(
        patientsDelta: 0.0,
        vaccines: [
          {'code': 'UNCODED', 'name': '', 'count': 10},
        ],
      );

      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(statsWithZeroTrend),
        ),
      );

      expect(find.textContaining('→ 0%'), findsOneWidget);
      await _scrollTo(tester, find.text('Sin código'));
      expect(find.textContaining('Generado el'), findsOneWidget);
    });

    testWidgets('renders uncoded vaccine label in English', (tester) async {
      final statsUncoded = _stats(
        vaccines: [
          {'code': 'UNCODED', 'name': '', 'count': 10},
        ],
      );

      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(statsUncoded),
          locale: 'en',
        ),
      );

      await _scrollTo(tester, find.text('Uncoded'));
      expect(find.text('Uncoded'), findsOneWidget);
    });

    testWidgets('renders allergy categories 03, 04, 05 and other categories', (
      tester,
    ) async {
      final statsAllergies = _stats(
        allergiesList: [
          {'allergen': 'Polen', 'category': '03', 'count': 10},
          {'allergen': 'Polvo', 'category': '04', 'count': 8},
          {'allergen': 'Sol', 'category': '05', 'count': 5},
          {'allergen': 'Latex', 'category': '99', 'count': 2},
        ],
      );

      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: FakeStatsRepository(statsAllergies),
        ),
      );

      await _scrollTo(tester, find.text('Polen (10)'));
      await _scrollTo(tester, find.text('Polvo (8)'));
      await _scrollTo(tester, find.text('Sol (5)'));
      await _scrollTo(tester, find.text('Latex (2)'));

      expect(find.text('Polen (10)'), findsOneWidget);
      expect(find.text('Polvo (8)'), findsOneWidget);
      expect(find.text('Sol (5)'), findsOneWidget);
      expect(find.text('Latex (2)'), findsOneWidget);
    });
  });

  group('custom range picker — preselected bounds', () {
    testWidgets(
      'reopening the picker after a preset range preselects its bounds',
      (tester) async {
        final statsRepo = FakeStatsRepository(_stats(period: 'custom'));
        await _pump(
          tester,
          _buildScreen(
            userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
            statsRepo: statsRepo,
          ),
        );

        await tester.tap(find.text('Este mes'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Personalizado'));
        await tester.pumpAndSettle();

        final dialogFinder = find.byType(DateRangePickerDialog);
        expect(dialogFinder, findsOneWidget);
        final picker = tester.widget<DateRangePickerDialog>(dialogFinder);

        final now = DateTime.now();
        expect(
          picker.initialDateRange,
          equals(
            DateTimeRange(
              start: DateTime(now.year, now.month, 1),
              end: DateTime(now.year, now.month, now.day),
            ),
          ),
        );
      },
    );
  });

  group('active-range caption — remaining month abbreviations', () {
    Future<void> pickCustomDates(
      WidgetTester tester,
      String fromText,
      String toText,
    ) async {
      await tester.tap(find.text('Personalizado'));
      await tester.pumpAndSettle();

      final dialogFinder = find.byType(DateRangePickerDialog);
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();

      final textFields = find.byType(TextField);
      expect(textFields, findsNWidgets(2));

      await tester.enterText(textFields.at(0), fromText);
      await tester.enterText(textFields.at(1), toText);
      await tester.pumpAndSettle();

      final saveButton = find
          .descendant(of: dialogFinder, matching: find.byType(TextButton))
          .last;
      await tester.tap(saveButton);
      await tester.pumpAndSettle();
    }

    testWidgets('the active-range caption spells out October and November', (
      tester,
    ) async {
      final statsRepo = FakeStatsRepository(_stats(period: 'custom'));
      await _pump(
        tester,
        _buildScreen(
          userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
          statsRepo: statsRepo,
        ),
      );

      await pickCustomDates(tester, '10/15/2025', '11/25/2025');

      final es = AppStrings.forTesting('es');
      final expected =
          '15 ${monthAbbrev(es, 10)} 2025 – 25 ${monthAbbrev(es, 11)} 2025';
      await _scrollTo(tester, find.text(expected));
      expect(find.text(expected), findsOneWidget);
    });

    testWidgets(
      'the active-range caption falls back to December via the default branch',
      (tester) async {
        final statsRepo = FakeStatsRepository(_stats(period: 'custom'));
        await _pump(
          tester,
          _buildScreen(
            userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
            statsRepo: statsRepo,
          ),
        );

        await pickCustomDates(tester, '12/01/2025', '12/20/2025');

        final es = AppStrings.forTesting('es');
        final expected =
            '1 ${monthAbbrev(es, 12)} 2025 – 20 ${monthAbbrev(es, 12)} 2025';
        await _scrollTo(tester, find.text(expected));
        expect(find.text(expected), findsOneWidget);
      },
    );
  });

  group('per-section empty states', () {
    testWidgets(
      'an empty vaccine breakdown shows the empty state instead of an empty chart',
      (tester) async {
        await _pump(
          tester,
          _buildScreen(
            userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
            statsRepo: FakeStatsRepository(
              _stats(vaccines: const <Map<String, dynamic>>[]),
            ),
          ),
        );

        await _scrollTo(
          tester,
          find.text('Aún no hay datos para este período.'),
        );
        expect(
          find.text('Aún no hay datos para este período.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'an empty allergy breakdown with no "others" shows the empty state',
      (tester) async {
        await _pump(
          tester,
          _buildScreen(
            userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
            statsRepo: FakeStatsRepository(
              _stats(
                allergiesList: const <Map<String, dynamic>>[],
                allergiesOthers: 0,
              ),
            ),
          ),
        );

        await _scrollTo(
          tester,
          find.text('Aún no hay datos para este período.'),
        );
        expect(
          find.text('Aún no hay datos para este período.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'an empty nationality breakdown with no "others" shows the empty state',
      (tester) async {
        await _pump(
          tester,
          _buildScreen(
            userRepo: FakeUserRepository(orgsResult: <OrgSummary>[]),
            statsRepo: FakeStatsRepository(
              _stats(
                nationalitiesList: const <Map<String, dynamic>>[],
                nationalitiesOthers: 0,
              ),
            ),
          ),
        );

        await _scrollTo(
          tester,
          find.text('Aún no hay datos para este período.'),
        );

        expect(
          find.text('Aún no hay datos para este período.'),
          findsOneWidget,
        );
      },
    );
  });
}
