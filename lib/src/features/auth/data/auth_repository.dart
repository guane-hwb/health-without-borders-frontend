// lib/src/features/auth/data/auth_repository.dart

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart' show Hmac, Pbkdf2, SecretKey;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_error_codes.dart';
import '../../../core/nfc/nfc_keyring.dart';
import '../../../core/storage/local_database.dart';
import '../../../core/utils/app_logger.dart';
import '../domain/user_session.dart';

class AuthRepository implements TokenProvider {
  AuthRepository({
    required ApiClient apiClient,
    FlutterSecureStorage? secureStorage,
    LocalDatabase? localDatabase,
    bool? forceWeb,
  }) : _apiClient = apiClient,
       _forceWeb = forceWeb,
       _secureStorage =
           secureStorage ??
           const FlutterSecureStorage(
             iOptions: IOSOptions(
               accessibility: KeychainAccessibility.first_unlock_this_device,
             ),
             mOptions: MacOsOptions(
               accessibility: KeychainAccessibility.first_unlock_this_device,
             ),
             aOptions: AndroidOptions(),
             webOptions: WebOptions(useSessionStorage: true),
           ),
       _localDb = localDatabase ?? LocalDatabase.instance;

  @visibleForTesting
  static const String tokenKey = _tokenKey;
  @visibleForTesting
  static const String refreshKey = _refreshKey;
  @visibleForTesting
  static const String nfcKeyKey = _nfcKeyKey;
  @visibleForTesting
  static const String nfcKeyringKey = _nfcKeyringKey;
  @visibleForTesting
  static const String clockMarkKey = _clockMarkKey;
  @visibleForTesting
  static const String sessionKey = _sessionKey;
  @visibleForTesting
  static const String lastUserIdKey = _lastUserIdKey;
  @visibleForTesting
  static const String lockHashKey = _lockHashKey;
  static const String _lockHashKey = 'hwb_local_lock_hash';
  static const String lockFailedAttemptsKey = _lockFailedAttemptsKey;
  static const String _lockFailedAttemptsKey = 'hwb_lock_failed_attempts';

  static const String _pendingRevocationsKey = 'hwb_pending_logout_tokens';

  static const String _tokenKey = 'hwb_access_token';
  static const String _refreshKey = 'hwb_refresh_token';
  static const String _nfcKeyKey = 'hwb_nfc_key';
  static const String _nfcKeyringKey = 'hwb_nfc_keyring';
  static const String _sessionKey = 'hwb_user_session';
  static const String _lastUserIdKey = 'hwb_last_user_id';
  static const String _clockMarkKey = 'hwb_clock_mark';

  /// What [clearSession] deletes on a phone: the session, not the device.
  static const List<String> _sessionKeys = <String>[
    _tokenKey,
    _refreshKey,
    _nfcKeyKey,
    _nfcKeyringKey,
    _clockMarkKey,
    _sessionKey,
    _lockHashKey,
    _lockFailedAttemptsKey,
  ];

  static const Duration clockRollbackTolerance = Duration(hours: 24);

  final ApiClient _apiClient;
  final FlutterSecureStorage _secureStorage;
  final LocalDatabase _localDb;
  final bool? _forceWeb;

  bool get _isWeb => _forceWeb ?? kIsWeb;

  String? _cachedToken;
  String? _cachedRefreshToken;
  NfcKeyring? _cachedKeyring;
  DateTime? _cachedClockMark;
  UserSession? _session;
  bool _isSessionRestoredFromStorage = false;

  final ValueNotifier<bool> _isLocalLocked = ValueNotifier<bool>(false);
  ValueListenable<bool> get isLocalLocked => _isLocalLocked;
  void setLocalLocked(bool locked) {
    _isLocalLocked.value = locked;
  }

  bool get isSessionRestoredFromStorage => _isSessionRestoredFromStorage;

  final ValueNotifier<UserSession?> _sessionNotifier =
      ValueNotifier<UserSession?>(null);
  ValueNotifier<UserSession?> get sessionNotifier => _sessionNotifier;

  Future<String?>? _refreshInFlight;

  final ValueNotifier<bool> _sessionExpired = ValueNotifier<bool>(false);
  ValueListenable<bool> get sessionExpired => _sessionExpired;

  final ValueNotifier<int> _webPendingOnInvalidation = ValueNotifier<int>(0);
  ValueListenable<int> get webPendingOnInvalidation =>
      _webPendingOnInvalidation;

  final ValueNotifier<bool> _sessionWindowClosed = ValueNotifier<bool>(false);

  ValueListenable<bool> get sessionWindowClosed => _sessionWindowClosed;

  final ValueNotifier<String?> _accountInactiveCode = ValueNotifier<String?>(
    null,
  );

  ValueListenable<String?> get accountInactiveCode => _accountInactiveCode;

  UserSession? get currentUser => _session;

  VoidCallback? onSessionInvalidated;

  Future<void> handleAccountInactive(String code) async {
    _accountInactiveCode.value = code;
    if (_session == null && !hasToken) return;
    await _invalidateSession();
  }

  void _updateSession(UserSession? session) {
    _session = session;
    _sessionNotifier.value = session;
  }

  void clearWebPendingInvalidationNotice() {
    _webPendingOnInvalidation.value = 0;
  }

  // ── Login ─────────────────────────────────────────────────────────────────

  Future<UserSession> login({
    required String email,
    required String password,
    bool rememberSession = true,
  }) async {
    _sessionExpired.value = false;
    _sessionWindowClosed.value = false;
    _accountInactiveCode.value = null;
    _isSessionRestoredFromStorage = false;

    final Map<String, dynamic> tokenData = await _apiClient.postForm(
      path: '/api/v1/login/access-token',
      form: <String, String>{'username': email, 'password': password},
    );

    final String? accessToken = tokenData['access_token']?.toString();
    if (accessToken == null || accessToken.isEmpty) {
      throw ApiException('Login did not return an access token.');
    }

    UserSession fetchedSession;
    try {
      fetchedSession = await _fetchMe(accessToken);
    } catch (e) {
      await clearSession();
      rethrow;
    }
    if (tokenData['must_change_password'] == true) {
      fetchedSession = fetchedSession.copyWith(mustChangePassword: true);
    }

    String? lastUserId;
    try {
      lastUserId = await _secureStorage.read(key: _lastUserIdKey);
    } catch (_) {}

    if (lastUserId != null &&
        lastUserId.isNotEmpty &&
        lastUserId != fetchedSession.id) {
      final int pendingPatients = await _localDb.getUnsyncedCount();
      final int pendingEmergencyLogs = await _localDb
          .getUnsyncedEmergencyLogCount();
      if (pendingPatients == 0 && pendingEmergencyLogs == 0) {
        await _localDb.clearAll();
        await _localDb.destroyEncryptionKey();
      }
      // Otherwise the previous user's pending rows stay on the device,
      // encrypted and out of this user's queue (every query filters by
      // owner), until that person signs in here again and syncs them.
    }

    _cachedToken = accessToken;
    _isLocalLocked.value = false;

    await _saveLocalLockHash(fetchedSession.email, password);
    await resetLockFailures();

    if (rememberSession) {
      try {
        await _secureStorage.write(key: _tokenKey, value: accessToken);
      } catch (_) {}
    } else {
      try {
        await _secureStorage.delete(key: _tokenKey);
      } catch (_) {}
    }

    final String? refreshToken = tokenData['refresh_token']?.toString();
    if (refreshToken != null && refreshToken.isNotEmpty) {
      _cachedRefreshToken = refreshToken;
      await _anchorClockMark(refreshToken);
      if (rememberSession) {
        try {
          await _secureStorage.write(key: _refreshKey, value: refreshToken);
        } catch (_) {}
      } else {
        try {
          await _secureStorage.delete(key: _refreshKey);
        } catch (_) {}
      }
    }

    await _absorbKeyring(tokenData);

    _updateSession(fetchedSession);

    if (_session!.id.isNotEmpty) {
      if (rememberSession) {
        await _persistSession(_session!);
        try {
          await _secureStorage.write(key: _lastUserIdKey, value: _session!.id);
        } catch (_) {}
      } else {
        try {
          await _secureStorage.delete(key: _sessionKey);
        } catch (_) {}
      }
    }

    flushPendingRevocations().ignore();
    return _session!;
  }

  static const int _pbkdf2Iterations = 210000;

  Future<void> _saveLocalLockHash(String email, String rawPassword) async {
    try {
      final random = Random.secure();
      final saltBytes = Uint8List.fromList(
        List<int>.generate(16, (_) => random.nextInt(256)),
      );
      final pbkdf2 = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: _pbkdf2Iterations,
        bits: 256,
      );
      final secretKey = SecretKey(utf8.encode(rawPassword));
      final newKey = await pbkdf2.deriveKey(
        secretKey: secretKey,
        nonce: saltBytes,
      );
      final hashBytes = await newKey.extractBytes();

      final record = <String, dynamic>{
        'email': email.trim().toLowerCase(),
        'salt': base64Encode(saltBytes),
        'iterations': _pbkdf2Iterations,
        'hash': base64Encode(hashBytes),
      };

      await _secureStorage.write(key: _lockHashKey, value: jsonEncode(record));
    } catch (_) {}
  }

  Future<bool> verifyLocalLockPassword(String rawPassword) async {
    final session = _session;
    if (session == null || session.email.trim().isEmpty) return false;

    try {
      final raw = await _secureStorage.read(key: _lockHashKey);
      if (raw == null || raw.isEmpty) return false;

      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return false;

      final storedEmail = decoded['email'] as String?;
      final saltBase64 = decoded['salt'] as String?;
      final iterations =
          (decoded['iterations'] as num?)?.toInt() ?? _pbkdf2Iterations;
      final hashBase64 = decoded['hash'] as String?;

      if (storedEmail == null ||
          saltBase64 == null ||
          hashBase64 == null ||
          storedEmail != session.email.trim().toLowerCase()) {
        return false;
      }

      final salt = base64Decode(saltBase64);
      final expectedHash = base64Decode(hashBase64);

      final pbkdf2 = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: iterations,
        bits: 256,
      );
      final secretKey = SecretKey(utf8.encode(rawPassword));
      final derived = await pbkdf2.deriveKey(secretKey: secretKey, nonce: salt);
      final computedHash = await derived.extractBytes();

      if (computedHash.length != expectedHash.length) return false;
      var diff = 0;
      for (var i = 0; i < computedHash.length; i++) {
        diff |= computedHash[i] ^ expectedHash[i];
      }
      final isCorrect = diff == 0;
      if (isCorrect) {
        _isLocalLocked.value = false;
      }
      return isCorrect;
    } catch (_) {
      return false;
    }
  }

  Future<int> getLockFailures() async {
    try {
      final String? raw = await _secureStorage.read(
        key: _lockFailedAttemptsKey,
      );
      return int.tryParse(raw ?? '') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<int> incrementLockFailures() async {
    final int next = (await getLockFailures()) + 1;
    try {
      await _secureStorage.write(
        key: _lockFailedAttemptsKey,
        value: next.toString(),
      );
    } catch (_) {}
    return next;
  }

  Future<void> resetLockFailures() async {
    try {
      await _secureStorage.delete(key: _lockFailedAttemptsKey);
    } catch (_) {}
  }

  Future<List<LocalPatientEntry>> pendingForeignRecordsForReview() =>
      _localDb.getUnsyncedRecords(ownerUserId: _session?.id);

  Future<List<Map<String, Object?>>> pendingForeignEmergencyLogsForReview() =>
      _localDb.pendingEmergencyAccessLogs(ownerUserId: _session?.id);

  Future<void> discardForeignPendingData() async {
    await _localDb.clearAll();
    await _localDb.destroyEncryptionKey();
    try {
      await _secureStorage.delete(key: _lastUserIdKey);
    } catch (_) {}
  }

  // ── Session ───────────────────────────────────────────────────────────────

  Future<UserSession?> getCurrentUser() async {
    if (_session != null) return _session;
    try {
      final String? token = _cachedToken ?? await _readStoredToken();
      if (token == null || token.isEmpty) return null;
      _updateSession(await _fetchMe(token));
    } catch (_) {
      return null;
    }
    return _session;
  }

  Future<UserSession?> restoreSession() async {
    if (_session != null) return _session;

    final String? token = await _readStoredToken();
    if (token == null || token.isEmpty) {
      return null;
    }
    _cachedToken = token;

    await _refreshSessionWindowState();

    final UserSession? persisted = await _readPersistedSession();
    if (persisted != null) {
      _isSessionRestoredFromStorage = true;
      _isLocalLocked.value = true;
      _updateSession(persisted);

      if (_cachedKeyring == null) {
        await getNfcKeyring();
      }
      flushPendingRevocations().ignore();
      return _session;
    }

    try {
      final UserSession fetched = await _fetchMe(token);
      _updateSession(fetched);
      _isLocalLocked.value = true;
      if (fetched.id.isNotEmpty) await _persistSession(fetched);
      flushPendingRevocations().ignore();
    } catch (_) {}
    return _session;
  }

  Future<void> _refreshSessionWindowState() async {
    final bool open = await _isSessionWindowOpen();
    if (open) return;

    await _forgetNfcKeyring();
    _sessionWindowClosed.value = true;
  }

  Future<String> getAccessToken({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedToken?.isNotEmpty == true) return _cachedToken!;
    try {
      final stored = await _secureStorage.read(key: _tokenKey);
      if (stored?.isNotEmpty == true) {
        _cachedToken = stored;
        return stored!;
      }
    } catch (_) {}
    throw ApiException(
      'Session expired. Please log in again.',
      statusCode: 401,
    );
  }

  @override
  Future<String?> refreshAccessToken() {
    return _refreshInFlight ??= _performRefresh().whenComplete(() {
      _refreshInFlight = null;
    });
  }

  Future<String?> _performRefresh() async {
    final String? refreshToken = await _getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return null;

    final Map<String, String>? heldKeyringHeaders = await _heldKeyringHeaders();
    final Map<String, dynamic> data;
    try {
      data = await _apiClient.postJson(
        path: '/api/v1/login/refresh',
        body: <String, dynamic>{'refresh_token': refreshToken},
        headers: heldKeyringHeaders,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        final String? current = _cachedRefreshToken;
        if (current != null && current.isNotEmpty && current != refreshToken) {
          return _cachedToken;
        }
        if (ApiErrorCode.isAccountInactive(e.code)) {
          _accountInactiveCode.value = e.code;
        }
        await _invalidateSession();
        return null;
      }
      rethrow;
    }

    final String? newAccess = await _adoptTokenPair(data);
    if (newAccess == null) return null;

    final UserSession? session = _session;
    final bool mustChange = data['must_change_password'] == true;
    if (session != null &&
        data.containsKey('must_change_password') &&
        session.mustChangePassword != mustChange) {
      _updateSession(session.copyWith(mustChangePassword: mustChange));
      if (session.id.isNotEmpty) await _persistSession(_session!);
    }

    _sessionWindowClosed.value = false;

    return newAccess;
  }

  // ── Password ──────────────────────────────────────────────────────────────

  Future<UserSession> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final String token = await getAccessToken();
    final Map<String, dynamic> data = await _apiClient.postJson(
      path: '/api/v1/users/me/password',
      headers: <String, String>{'Authorization': 'Bearer $token'},
      body: <String, dynamic>{
        'current_password': currentPassword,
        'new_password': newPassword,
      },
    );
    if (await _adoptTokenPair(data) == null) {
      throw ApiException('The password change did not return a token.');
    }
    _sessionWindowClosed.value = false;

    final UserSession? session = _session;
    if (session != null) {
      _updateSession(
        session.copyWith(
          mustChangePassword: data['must_change_password'] == true,
        ),
      );
      if (session.id.isNotEmpty) await _persistSession(_session!);
      await _saveLocalLockHash(session.email, newPassword);
    }
    flushPendingRevocations().ignore();
    return _session!;
  }

  Future<NfcKeyring?> getNfcKeyring() async {
    if (!await _isSessionWindowOpen()) {
      await _forgetNfcKeyring();
      return null;
    }

    if (_isLocalLocked.value) {
      return null;
    }

    final NfcKeyring? held = await _heldKeyring();
    if (held != null && held.isNotEmpty) return held;

    if (_cachedToken != null && _cachedToken!.isNotEmpty) {
      try {
        await _fetchMe(_cachedToken!);
        if (_cachedKeyring?.isNotEmpty == true) return _cachedKeyring;
      } catch (_) {}
    }

    return null;
  }

  /// The ring this device holds, in memory or in the secure store. Callers that
  /// use the keys go through [getNfcKeyring], which enforces the session window.
  Future<NfcKeyring?> _heldKeyring() async {
    if (_cachedKeyring?.isNotEmpty == true) return _cachedKeyring;

    if (_isWeb) return _cachedKeyring;
    try {
      final String? raw = await _secureStorage.read(key: _nfcKeyringKey);
      if (raw != null && raw.isNotEmpty) {
        final Object? decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final NfcKeyring? restored = NfcKeyring.fromJson(decoded);
          if (restored != null && restored.isNotEmpty) {
            _cachedKeyring = restored;
            return restored;
          }
        }
      }
    } catch (_) {}

    try {
      final String? legacy = await _secureStorage.read(key: _nfcKeyKey);
      if (legacy != null && legacy.isNotEmpty) {
        final NfcKeyring restored = NfcKeyring.single(legacy);
        _cachedKeyring = restored;
        return restored;
      }
    } catch (_) {}

    return null;
  }

  /// Tells the backend which ring is held, so it does not send it again. Null
  /// without a ring, which gets one delivered. Never on the web: a browser
  /// receives no keys, and the backend's CORS does not allow this header.
  Future<Map<String, String>?> _heldKeyringHeaders() async {
    if (_isWeb) return null;
    final NfcKeyring? held = await _heldKeyring();
    if (held == null) return null;
    return <String, String>{nfcKeyringFingerprintHeader: held.fingerprint};
  }

  Future<bool> isNfcSessionExpired() async => !await _isSessionWindowOpen();

  Future<void> _forgetNfcKeyring() async {
    _cachedKeyring = null;
    if (kIsWeb) return;
    try {
      await _secureStorage.delete(key: _nfcKeyringKey);
    } catch (_) {}
    try {
      await _secureStorage.delete(key: _nfcKeyKey);
    } catch (_) {}
  }

  // ── Pending Revocations ───────────────────────────────────────────────────

  Future<List<String>> getPendingRevocations() async {
    try {
      final String? raw = await _secureStorage.read(
        key: _pendingRevocationsKey,
      );
      if (raw == null || raw.isEmpty) return <String>[];
      final Object? decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .map((dynamic e) => e.toString())
            .where((String s) => s.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return <String>[];
  }

  Future<void> _enqueuePendingRevocation(String refreshToken) async {
    if (refreshToken.isEmpty) return;
    try {
      final List<String> current = await getPendingRevocations();
      if (!current.contains(refreshToken)) {
        current.add(refreshToken);
        await _secureStorage.write(
          key: _pendingRevocationsKey,
          value: jsonEncode(current),
        );
      }
    } catch (e, stack) {
      AppLogger.e(
        'Error al guardar revocación pendiente de token',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> flushPendingRevocations() async {
    final List<String> pending = await getPendingRevocations();
    if (pending.isEmpty) return;

    final List<String> remaining = List<String>.from(pending);
    for (final String token in pending) {
      try {
        await _apiClient.postJson(
          path: '/api/v1/logout',
          body: <String, dynamic>{'refresh_token': token},
        );
        remaining.remove(token);
      } on ApiException catch (e) {
        if (e.statusCode == 401 || e.statusCode == 400 || e.statusCode == 422) {
          remaining.remove(token);
        } else {
          AppLogger.e(
            'Error al revocar token pendiente en el servidor',
            error: e,
          );
        }
      } catch (e) {
        AppLogger.e('Error al revocar token pendiente en el servidor: $e');
      }
    }

    try {
      if (remaining.isEmpty) {
        await _secureStorage.delete(key: _pendingRevocationsKey);
      } else {
        await _secureStorage.write(
          key: _pendingRevocationsKey,
          value: jsonEncode(remaining),
        );
      }
    } catch (_) {}
  }

  Future<void> logout({bool wipeLocalData = false}) async {
    String? refreshToken;
    bool logoutSuccess = false;

    try {
      String? token = _cachedToken ?? await _secureStorage.read(key: _tokenKey);
      refreshToken = await _getRefreshToken();

      if (token != null && token.isNotEmpty) {
        final DateTime? expiry = _jwtExpiry(token);
        final bool isExpired =
            expiry == null || !DateTime.now().toUtc().isBefore(expiry);

        if (isExpired) {
          try {
            final String? refreshedToken = await refreshAccessToken();
            if (refreshedToken != null && refreshedToken.isNotEmpty) {
              token = refreshedToken;
              refreshToken = await _getRefreshToken();
            }
          } catch (e, stack) {
            AppLogger.e(
              'No se pudo refrescar el token expirado antes de cerrar sesión',
              error: e,
              stackTrace: stack,
            );
          }
        }

        try {
          await _apiClient.postJson(
            path: '/api/v1/logout',
            headers: <String, String>{'Authorization': 'Bearer $token'},
            body: <String, dynamic>{
              if (refreshToken != null && refreshToken.isNotEmpty)
                'refresh_token': refreshToken,
            },
          );
          logoutSuccess = true;
        } catch (e, stack) {
          AppLogger.e(
            'Error al revocar la sesión en el servidor durante logout',
            error: e,
            stackTrace: stack,
          );
          if (refreshToken != null && refreshToken.isNotEmpty) {
            await _enqueuePendingRevocation(refreshToken);
          }
        }
      } else if (refreshToken != null && refreshToken.isNotEmpty) {
        try {
          await _apiClient.postJson(
            path: '/api/v1/logout',
            body: <String, dynamic>{'refresh_token': refreshToken},
          );
          logoutSuccess = true;
        } catch (e, stack) {
          AppLogger.e(
            'Error al enviar el refresh token a /logout',
            error: e,
            stackTrace: stack,
          );
          await _enqueuePendingRevocation(refreshToken);
        }
      }
    } catch (e, stack) {
      AppLogger.e(
        'Error inesperado durante el proceso de logout',
        error: e,
        stackTrace: stack,
      );
      if (refreshToken != null && refreshToken.isNotEmpty && !logoutSuccess) {
        await _enqueuePendingRevocation(refreshToken);
      }
    } finally {
      await clearSession();
      if (wipeLocalData || _isWeb) {
        await wipeLocalPhi(force: _isWeb);
      }
    }
  }

  Future<void> clearSession() async {
    try {
      onSessionInvalidated?.call();
    } catch (e, stack) {
      AppLogger.e(
        'Error deteniendo el motor de sync al invalidar la sesión',
        error: e,
        stackTrace: stack,
      );
    }

    _cachedToken = null;
    _cachedRefreshToken = null;
    _cachedKeyring = null;
    _cachedClockMark = null;
    _isSessionRestoredFromStorage = false;
    _isLocalLocked.value = false;
    _updateSession(null);

    if (_isWeb) {
      // The web keeps its keys in localStorage next to what they encrypt:
      // everything goes, and logout wipes the local PHI as well.
      try {
        await _secureStorage.deleteAll();
      } catch (_) {}
      return;
    }
    // LocalDatabase keeps its keys in its own namespace on Android (N14), but
    // a device updated from an older build still has them here until the
    // database first opens and moves them. deleteAll() would delete them, and
    // the pending records the device keeps on purpose would be unreadable.
    // Only the session's own keys go; hwb_last_user_id stays so the next
    // login knows whose rows those are.
    for (final String key in _sessionKeys) {
      try {
        await _secureStorage.delete(key: key);
      } catch (_) {}
    }
  }

  Future<bool> wipeLocalPhi({bool force = false}) async {
    try {
      if (!force) {
        final int pendingPatients = await _localDb.getUnsyncedCount(
          ownerUserId: _session?.id,
        );
        final int pendingEmergencyLogs = await _localDb
            .getUnsyncedEmergencyLogCount(ownerUserId: _session?.id);
        if (pendingPatients > 0 || pendingEmergencyLogs > 0) {
          return false;
        }
      }
      await _localDb.clearAll();
      final int remainingLogs = await _localDb.getUnsyncedEmergencyLogCount(
        ownerUserId: _session?.id,
      );
      if (remainingLogs == 0 || force) {
        await _localDb.destroyEncryptionKey();
      }
      return true;
    } catch (e, stack) {
      AppLogger.e('Error limpiando la base local', error: e, stackTrace: stack);
      return false;
    }
  }

  Future<void> _invalidateSession() async {
    _sessionExpired.value = true;
    int pendingWeb = 0;
    if (_isWeb) {
      try {
        pendingWeb =
            await _localDb.getUnsyncedCount() +
            await _localDb.getUnsyncedEmergencyLogCount();
      } catch (_) {}
    }
    await clearSession();
    if (_isWeb) {
      if (pendingWeb > 0) {
        _webPendingOnInvalidation.value = pendingWeb;
      } else {
        await wipeLocalPhi(force: true);
      }
    }
    _sessionWindowClosed.value = false;
  }

  bool get hasToken => _cachedToken?.isNotEmpty == true;

  // ── Private ───────────────────────────────────────────────────────────────

  Future<void> _absorbKeyring(Map<String, dynamic> data) async {
    final NfcKeyring? keyring = NfcKeyring.fromResponse(data);
    if (keyring == null || keyring.isEmpty) return;

    _cachedKeyring = keyring;
    if (kIsWeb) return;

    try {
      await _secureStorage.write(
        key: _nfcKeyringKey,
        value: jsonEncode(keyring.toJson()),
      );
    } catch (_) {}

    try {
      await _secureStorage.delete(key: _nfcKeyKey);
    } catch (_) {}
  }

  Future<String?> _adoptTokenPair(Map<String, dynamic> data) async {
    final String? access = data['access_token']?.toString();
    if (access == null || access.isEmpty) return null;

    _cachedToken = access;
    try {
      await _secureStorage.write(key: _tokenKey, value: access);
    } catch (_) {}

    final String? refresh = data['refresh_token']?.toString();
    if (refresh != null && refresh.isNotEmpty) {
      _cachedRefreshToken = refresh;
      await _anchorClockMark(refresh);
      try {
        await _secureStorage.write(key: _refreshKey, value: refresh);
      } catch (_) {}
    }

    await _absorbKeyring(data);
    return access;
  }

  Future<String?> _getRefreshToken() async {
    if (_cachedRefreshToken?.isNotEmpty == true) return _cachedRefreshToken;
    try {
      final stored = await _secureStorage.read(key: _refreshKey);
      if (stored?.isNotEmpty == true) {
        _cachedRefreshToken = stored;
        return stored;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _persistSession(UserSession session) async {
    try {
      await _secureStorage.write(
        key: _sessionKey,
        value: jsonEncode(session.toJson()),
      );
    } catch (_) {}
  }

  Future<UserSession?> _readPersistedSession() async {
    try {
      final String? raw = await _secureStorage.read(key: _sessionKey);
      if (raw == null || raw.isEmpty) return null;
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return UserSession.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _readStoredToken() async {
    if (_cachedToken?.isNotEmpty == true) return _cachedToken;
    try {
      return await _secureStorage.read(key: _tokenKey);
    } catch (_) {
      return null;
    }
  }

  Future<UserSession> _fetchMe(String token) async {
    final headers = <String, String>{
      'Authorization': 'Bearer $token',
      ...?await _heldKeyringHeaders(),
    };
    final data = await _apiClient.getJson(
      path: '/api/v1/users/me',
      headers: headers,
    );
    await _absorbKeyring(data);
    return UserSession.fromJson(data);
  }

  Map<String, dynamic>? _jwtPayload(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      final Object? decoded = jsonDecode(payload);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  DateTime? _jwtIssuedAt(String token) => _jwtInstant(token, 'iat');

  DateTime? _jwtExpiry(String token) => _jwtInstant(token, 'exp');

  DateTime? _jwtInstant(String token, String claim) {
    final Object? value = _jwtPayload(token)?[claim];
    final int? seconds = value is int
        ? value
        : int.tryParse(value?.toString() ?? '');
    if (seconds == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
  }

  Future<void> _anchorClockMark(String refreshToken) async {
    final DateTime? issuedAt = _jwtIssuedAt(refreshToken);
    if (issuedAt == null) return;

    _cachedClockMark = issuedAt;
    if (kIsWeb) return;
    try {
      await _secureStorage.write(
        key: _clockMarkKey,
        value: issuedAt.millisecondsSinceEpoch.toString(),
      );
    } catch (_) {}
  }

  Future<bool> _isSessionWindowOpen() async {
    final String? refreshToken = await _getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return false;

    final DateTime? expiry = _jwtExpiry(refreshToken);
    if (expiry == null) return false;

    final DateTime now = DateTime.now().toUtc();
    if (await _clockMovedBackwards(now)) return false;
    await _recordClockMark(now);

    return now.isBefore(expiry);
  }

  Future<bool> _clockMovedBackwards(DateTime now) async {
    final DateTime? mark = await _readClockMark();
    if (mark == null) return false;
    return now.isBefore(mark.subtract(clockRollbackTolerance));
  }

  Future<DateTime?> _readClockMark() async {
    if (_isWeb) return _cachedClockMark;
    if (_cachedClockMark != null) return _cachedClockMark;
    try {
      final String? raw = await _secureStorage.read(key: _clockMarkKey);
      if (raw == null || raw.isEmpty) return null;
      final int? millis = int.tryParse(raw);
      if (millis == null) return null;
      _cachedClockMark = DateTime.fromMillisecondsSinceEpoch(
        millis,
        isUtc: true,
      );
      return _cachedClockMark;
    } catch (_) {
      return null;
    }
  }

  Future<void> _recordClockMark(DateTime now) async {
    final DateTime? mark = _cachedClockMark;
    if (mark != null && !now.isAfter(mark)) return;

    _cachedClockMark = now;
    if (kIsWeb) return;
    try {
      await _secureStorage.write(
        key: _clockMarkKey,
        value: now.millisecondsSinceEpoch.toString(),
      );
    } catch (_) {}
  }
}
