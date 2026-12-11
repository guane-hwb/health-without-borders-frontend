// lib/src/core/network/api_client.dart

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_error_codes.dart';
import 'app_version.dart';

class ApiException implements Exception {
  ApiException(
    this.message, {
    this.statusCode,
    this.detail,
    this.retryAfter,
    this.code,
  });

  final String message;
  final int? statusCode;
  final Object? detail;
  final Duration? retryAfter;

  /// The backend's machine-readable error code (see [ApiErrorCode]), when the
  /// response carried one. Decide on this, never on [message].
  final String? code;

  @override
  String toString() =>
      'ApiException(statusCode: $statusCode, message: $message, retryAfter:$retryAfter'
      '${code == null ? '' : ', code: $code'})';
}

abstract class TokenProvider {
  Future<String?> refreshAccessToken();
}

class ApiClient {
  ApiClient({
    required this.baseUrl,
    http.Client? client,
    @visibleForTesting bool? debugReleaseModeOverride,
    @visibleForTesting String? appVersionOverride,
  }) : _client = client ?? http.Client(),
       _appVersion = appVersionOverride ?? appVersionHeaderValue() {
    final bool isReleaseMode = debugReleaseModeOverride ?? kReleaseMode;
    if (isReleaseMode && baseUrl.startsWith('http://')) {
      throw ArgumentError(
        'In release mode, baseUrl must use HTTPS to prevent cleartext traffic.',
      );
    }
  }

  final String baseUrl;
  final http.Client _client;

  /// Sent as `X-App-Version` on every request; null when the build has none.
  final String? _appVersion;

  static const List<String> _publicRoutes = <String>[
    '/api/v1/login/access-token',
    '/api/v1/login/refresh',
    '/api/v1/logout',
  ];

  TokenProvider? _tokenProvider;

  set tokenProvider(TokenProvider? provider) => _tokenProvider = provider;

  void Function(String code)? _onAccountInactive;

  /// Called when an authenticated request is refused because the account or
  /// its organization was deactivated. Login and refresh report it through
  /// their own errors instead, so a failed sign-in never tears down a session.
  set onAccountInactive(void Function(String code)? callback) =>
      _onAccountInactive = callback;

  bool _isPublicRoute(String path) => _publicRoutes.contains(path);

  Future<http.Response> _send(
    String method,
    Uri uri, {
    Map<String, String>? headers,
    String? body,
  }) async {
    final http.Request request = http.Request(method, uri)
      ..followRedirects = false
      ..headers.addAll(headers ?? const <String, String>{});
    final String? appVersion = _appVersion;
    if (appVersion != null) request.headers[appVersionHeaderName] = appVersion;
    if (body != null) request.body = body;
    final http.StreamedResponse streamed = await _client.send(request);
    return http.Response.fromStream(streamed);
  }

  Future<http.Response> _dispatch(
    String path, {
    required Map<String, String> headers,
    required Future<http.Response> Function(Map<String, String> headers) send,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final http.Response response = await _dispatchWithRefresh(
      path,
      headers: headers,
      send: send,
      timeout: timeout,
    );
    _reportAccountInactive(path, response);
    return response;
  }

  void _reportAccountInactive(String path, http.Response response) {
    final void Function(String code)? callback = _onAccountInactive;
    if (callback == null || _isPublicRoute(path)) return;
    if (response.statusCode != 401 && response.statusCode != 403) return;
    final String? code = _errorCode(_tryDecode(response.body));
    if (ApiErrorCode.isAccountInactive(code)) callback(code!);
  }

  Future<http.Response> _dispatchWithRefresh(
    String path, {
    required Map<String, String> headers,
    required Future<http.Response> Function(Map<String, String> headers) send,
    required Duration timeout,
  }) async {
    final http.Response response = await send(headers).timeout(timeout);

    if (response.statusCode >= 300 && response.statusCode < 400) {
      throw ApiException(
        'Untrusted redirect (HTTP ${response.statusCode}). '
        'The current network is intercepting requests.',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode != 401 ||
        _tokenProvider == null ||
        _isPublicRoute(path)) {
      return response;
    }

    final String? newToken = await _tokenProvider!.refreshAccessToken();
    if (newToken == null || newToken.isEmpty) {
      return response;
    }

    final Map<String, String> retryHeaders = <String, String>{
      ...headers,
      'Authorization': 'Bearer $newToken',
    };
    return send(retryHeaders).timeout(timeout);
  }

  Future<Map<String, dynamic>> postForm({
    required String path,
    required Map<String, String> form,
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final Uri uri = Uri.parse('$baseUrl$path');
    final http.Response response = await _dispatch(
      path,
      headers: <String, String>{...?headers},
      timeout: timeout,
      send: (Map<String, String> h) => _send(
        'POST',
        uri,
        headers: <String, String>{
          'Content-Type': 'application/x-www-form-urlencoded',
          ...h,
        },
        body: Uri(queryParameters: form).query,
      ),
    );

    return _decodeMapOrThrow(response);
  }

  Future<Map<String, dynamic>> postJson({
    required String path,
    required Map<String, dynamic> body,
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final Uri uri = Uri.parse('$baseUrl$path');
    final http.Response response = await _dispatch(
      path,
      headers: <String, String>{...?headers},
      timeout: timeout,
      send: (Map<String, String> h) => _send(
        'POST',
        uri,
        headers: <String, String>{'Content-Type': 'application/json', ...h},
        body: jsonEncode(body),
      ),
    );

    return _decodeMapOrThrow(response);
  }

  Future<Map<String, dynamic>> getJson({
    required String path,
    Map<String, String>? headers,
    Map<String, String>? queryParams,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final Uri uri = Uri.parse(
      '$baseUrl$path',
    ).replace(queryParameters: queryParams);
    final http.Response response = await _dispatch(
      path,
      headers: <String, String>{...?headers},
      timeout: timeout,
      send: (Map<String, String> h) => _send('GET', uri, headers: h),
    );

    return _decodeMapOrThrow(response);
  }

  /// GET a file, such as `/api/v1/stats/overview.csv`, as raw bytes.
  ///
  /// An error status is decoded and thrown like the JSON calls do.
  Future<Uint8List> getBytes({
    required String path,
    Map<String, String>? headers,
    Map<String, String>? queryParams,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final Uri uri = Uri.parse(
      '$baseUrl$path',
    ).replace(queryParameters: queryParams);
    final http.Response response = await _dispatch(
      path,
      headers: <String, String>{...?headers},
      timeout: timeout,
      send: (Map<String, String> h) => _send('GET', uri, headers: h),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    Object? decoded;
    try {
      decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    } catch (_) {
      decoded = null;
    }
    _throwDecodedError(response, decoded);
  }

  Future<List<dynamic>> getJsonList({
    required String path,
    Map<String, String>? headers,
    Map<String, String>? queryParams,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final Uri uri = Uri.parse(
      '$baseUrl$path',
    ).replace(queryParameters: queryParams);
    final http.Response response = await _dispatch(
      path,
      headers: <String, String>{...?headers},
      timeout: timeout,
      send: (Map<String, String> h) => _send('GET', uri, headers: h),
    );

    return _decodeListOrThrow(response);
  }

  Future<Map<String, dynamic>> patchJson({
    required String path,
    required Map<String, dynamic> body,
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final Uri uri = Uri.parse('$baseUrl$path');
    final http.Response response = await _dispatch(
      path,
      headers: <String, String>{...?headers},
      timeout: timeout,
      send: (Map<String, String> h) => _send(
        'PATCH',
        uri,
        headers: <String, String>{'Content-Type': 'application/json', ...h},
        body: jsonEncode(body),
      ),
    );

    return _decodeMapOrThrow(response);
  }

  Future<void> delete({
    required String path,
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final Uri uri = Uri.parse('$baseUrl$path');
    final http.Response response = await _dispatch(
      path,
      headers: <String, String>{...?headers},
      timeout: timeout,
      send: (Map<String, String> h) => _send('DELETE', uri, headers: h),
    );

    final bool isSuccess =
        response.statusCode >= 200 && response.statusCode < 300;
    if (isSuccess) return;

    Object? decoded;
    try {
      decoded = response.body.isEmpty ? null : jsonDecode(response.body);
    } catch (_) {
      decoded = null;
    }
    _throwDecodedError(response, decoded);
  }

  Map<String, dynamic> _decodeMapOrThrow(http.Response response) {
    final bool isSuccess =
        response.statusCode >= 200 && response.statusCode < 300;

    Object? decoded;
    try {
      decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body);
    } catch (_) {
      decoded = null;
    }

    if (isSuccess) {
      if (decoded is Map<String, dynamic>) return decoded;
      throw ApiException(
        'Unexpected response payload format.',
        statusCode: response.statusCode,
      );
    }

    _throwDecodedError(response, decoded);
  }

  List<dynamic> _decodeListOrThrow(http.Response response) {
    final bool isSuccess =
        response.statusCode >= 200 && response.statusCode < 300;

    Object? decoded;
    try {
      decoded = response.body.isEmpty ? <dynamic>[] : jsonDecode(response.body);
    } catch (_) {
      decoded = null;
    }

    if (isSuccess) {
      if (decoded is List<dynamic>) return decoded;
      throw ApiException(
        'Expected a JSON array but got something else.',
        statusCode: response.statusCode,
      );
    }

    _throwDecodedError(response, decoded);
  }

  Never _throwDecodedError(http.Response response, Object? decoded) {
    final Object? detail = (decoded is Map<String, dynamic>)
        ? decoded['detail']
        : null;
    final String message = detail != null
        ? detail.toString()
        : _httpErrorFallback(response.statusCode);
    throw ApiException(
      message,
      statusCode: response.statusCode,
      detail: detail,
      retryAfter: _parseRetryAfter(response),
      code: _errorCode(decoded),
    );
  }

  static Object? _tryDecode(String body) {
    if (body.isEmpty) return null;
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  /// `code` sits next to `detail`; the 410 of a retired device predates
  /// that and carries it inside `detail`.
  static String? _errorCode(Object? decoded) {
    if (decoded is! Map<String, dynamic>) return null;
    final Object? code = decoded['code'];
    if (code is String && code.isNotEmpty) return code;
    final Object? detail = decoded['detail'];
    if (detail is Map && detail['code'] is String) {
      final String nested = detail['code'] as String;
      return nested.isEmpty ? null : nested;
    }
    return null;
  }

  Duration? _parseRetryAfter(http.Response response) {
    final String? raw = response.headers['retry-after'];
    if (raw == null) return null;
    final String value = raw.trim();
    if (value.isEmpty) return null;

    final int? seconds = int.tryParse(value);
    if (seconds != null) {
      return Duration(seconds: seconds < 0 ? 0 : seconds);
    }

    final DateTime? when = _parseHttpDate(value);
    if (when == null) return null;
    final Duration delta = when.toUtc().difference(DateTime.now().toUtc());
    return delta.isNegative ? Duration.zero : delta;
  }

  static const List<String> _httpDateMonths = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static final RegExp _httpDatePattern = RegExp(
    r'^[A-Za-z]{3}, (\d{2}) ([A-Za-z]{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) GMT$',
  );

  DateTime? _parseHttpDate(String value) {
    final RegExpMatch? match = _httpDatePattern.firstMatch(value);
    if (match == null) return null;
    final int month = _httpDateMonths.indexOf(match.group(2)!) + 1;
    if (month == 0) return null;
    try {
      return DateTime.utc(
        int.parse(match.group(3)!),
        month,
        int.parse(match.group(1)!),
        int.parse(match.group(4)!),
        int.parse(match.group(5)!),
        int.parse(match.group(6)!),
      );
    } catch (_) {
      return null;
    }
  }

  String _httpErrorFallback(int statusCode) {
    if (statusCode >= 500) {
      return 'Server error (HTTP $statusCode). Please try again later.';
    }
    if (statusCode == 401) return 'Session expired. Please sign in again.';
    if (statusCode == 403) return 'Access denied (HTTP 403).';
    if (statusCode == 404) return 'Not found (HTTP 404).';
    return 'Request failed (HTTP $statusCode).';
  }
}
