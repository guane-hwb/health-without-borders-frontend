// lib/src/features/admin/data/stats_repository.dart

import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../core/network/api_client.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/brigade_stats.dart';

/// The statistics endpoint could not be reached.
///
/// Distinct from [ApiException], which means the server answered and said no.
/// This one means nobody answered: no network, DNS failure, or a timeout.
///
/// Raised here rather than letting `SocketException` escape, because the
/// presentation layer must not import `dart:io` — this app also builds for web,
/// where that library does not exist.
class StatsUnavailableException implements Exception {
  StatsUnavailableException(this.cause);

  final Object cause;

  @override
  String toString() => 'StatsUnavailableException($cause)';
}

/// Reads the aggregated statistics endpoint.
///
/// Scope is decided by the backend from the caller's role: a superadmin may
/// pass [organizationId] to narrow to one organization, or omit it for the
/// system-wide aggregate. An org_admin is always pinned to their own
/// organization and any [organizationId] is ignored. Clinical roles receive a
/// 403, so this repository is unreachable from a doctor or nurse session.
///
/// This endpoint is online-only. Unlike patient records, statistics are not
/// part of the offline-first path: callers must handle
/// [StatsUnavailableException] by telling the user, never by falling back to
/// stale or invented figures.
class StatsRepository {
  StatsRepository({
    required ApiClient apiClient,
    required AuthRepository authRepository,
  }) : _apiClient = apiClient,
       _authRepository = authRepository;

  final ApiClient _apiClient;
  final AuthRepository _authRepository;

  Future<Map<String, String>> _authHeaders() async {
    final String token = await _authRepository.getAccessToken();
    return <String, String>{'Authorization': 'Bearer $token'};
  }

  /// `yyyy-MM-dd`, which is what the backend's `date` query params expect.
  /// Written out rather than pulled from `intl`, which this project does not
  /// depend on.
  static String formatDate(DateTime d) {
    final String month = d.month.toString().padLeft(2, '0');
    final String day = d.day.toString().padLeft(2, '0');
    return '${d.year.toString().padLeft(4, '0')}-$month-$day';
  }

  // ── GET /api/v1/stats/overview ──────────────────────────────────────────
  //
  // [dateFrom] and [dateTo] are inclusive. Supplying [dateFrom] switches the
  // backend's trend from "month-to-date vs. last month" to "this window vs.
  // the preceding window of equal length".
  // Passed directly from [BrigadeStatsScreen] via [StatsDateRange].

  static Map<String, String> _query(
    String? organizationId,
    DateTime? dateFrom,
    DateTime? dateTo,
  ) => <String, String>{
    if (organizationId != null && organizationId.isNotEmpty)
      'organization_id': organizationId,
    if (dateFrom != null) 'date_from': formatDate(dateFrom),
    if (dateTo != null) 'date_to': formatDate(dateTo),
  };

  Future<BrigadeStats> fetchOverview({
    String? organizationId,
    DateTime? dateFrom,
    DateTime? dateTo,
  }) async {
    final Map<String, String> query = _query(organizationId, dateFrom, dateTo);

    try {
      final Map<String, dynamic> data = await _apiClient.getJson(
        path: '/api/v1/stats/overview',
        headers: await _authHeaders(),
        queryParams: query.isEmpty ? null : query,
      );
      return BrigadeStats.fromJson(data);
    } on http.ClientException catch (e) {
      throw StatsUnavailableException(e);
    } on TimeoutException catch (e) {
      throw StatsUnavailableException(e);
    }
  }

  // ── GET /api/v1/stats/overview.csv ──────────────────────────────────────
  //
  // The same figures, filters and suppression as [fetchOverview], as a CSV
  // file (UTF-8 with a byte order mark). Offered on the web only.

  Future<Uint8List> fetchOverviewCsv({
    String? organizationId,
    DateTime? dateFrom,
    DateTime? dateTo,
  }) async {
    final Map<String, String> query = _query(organizationId, dateFrom, dateTo);

    try {
      return await _apiClient.getBytes(
        path: '/api/v1/stats/overview.csv',
        headers: await _authHeaders(),
        queryParams: query.isEmpty ? null : query,
      );
    } on http.ClientException catch (e) {
      throw StatsUnavailableException(e);
    } on TimeoutException catch (e) {
      throw StatsUnavailableException(e);
    }
  }

  /// The file name the backend also gives, built here because a web client
  /// cannot read `Content-Disposition` across origins.
  static String csvFileName({
    DateTime? dateFrom,
    DateTime? dateTo,
    required DateTime today,
  }) {
    final String from = dateFrom == null ? 'inicio' : formatDate(dateFrom);
    final String to = formatDate(dateTo ?? today);
    return 'hwb-estadisticas_${from}_$to.csv';
  }
}
