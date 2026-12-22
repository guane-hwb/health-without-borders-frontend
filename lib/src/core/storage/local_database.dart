// lib/src/core/storage/local_database.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File;
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart' as crypto;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb, visibleForTesting;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart'
    show getApplicationSupportDirectory;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../../features/nfc/domain/patient_record.dart';
import '../../features/nfc/domain/pending_merge.dart';
import '../nfc/nfc_session_types.dart' show normalizeNfcUid;
import '../nfc/nfc_write_metric.dart';
import '../nfc/retired_device_hash.dart';
import '../utils/app_logger.dart';
import '../utils/clinical_time.dart';
import 'web_storage.dart' as web_storage;

const Set<int> kPermanentSyncErrorCodes = <int>{400, 403, 404, 409, 413, 422};

final String _permanentCodesSql = kPermanentSyncErrorCodes.join(', ');

class LocalKeyUnavailableException implements Exception {
  LocalKeyUnavailableException(this.keyName, this.cause);

  final String keyName;
  final Object cause;

  @override
  String toString() =>
      'LocalKeyUnavailableException: No se pudo leer la clave de cifrado "$keyName" tras varios reintentos. '
      'No se sobrescribirá la clave existente para evitar pérdida de datos. Causa: $cause';
}

/// The patient has changes of another user waiting on this device. Saving over
/// them would lose them.
class PendingOfAnotherUserException implements Exception {
  PendingOfAnotherUserException(this.patientId);

  final String patientId;

  @override
  String toString() =>
      'PendingOfAnotherUserException: el paciente "$patientId" tiene cambios '
      'sin enviar de otro usuario en este dispositivo.';
}

class WebStoreCorruptionException implements Exception {
  WebStoreCorruptionException(this.key, this.quarantineKey);

  final String key;
  final String quarantineKey;

  @override
  String toString() =>
      'WebStoreCorruptionException: no se pudo decodificar "$key"; '
      'el contenido original se conservó en "$quarantineKey".';
}

class AuditDecryptionException implements Exception {
  AuditDecryptionException(this.logId);
  final int logId;

  @override
  String toString() =>
      'AuditDecryptionException: no se pudo descifrar el registro de auditoría $logId por clave destruida o corrupta.';
}

class LocalDatabase {
  LocalDatabase._({FlutterSecureStorage? secureStorage})
    : _secureStorage = secureStorage ?? _defaultSecureStorage,
      _legacySecureStorage = _defaultLegacySecureStorage,
      _platformOverride = null,
      _legacyDatabasesDirectory = getDatabasesPath,
      _protectedDirectory = _defaultProtectedDirectory,
      _excludeFromBackup = _defaultExcludeFromBackup,
      _forceWeb = null,
      _webGet = web_storage.getWebStorageItem,
      _webSet = web_storage.setWebStorageItem,
      _webRemove = web_storage.removeWebStorageItem,
      _webClearAll = web_storage.clearAllWebStorage,
      _webList = web_storage.listWebStorageEntries,
      _webDeleteByPrefix = web_storage.deleteWebStorageByPrefix;

  static LocalDatabase instance = LocalDatabase._();

  @visibleForTesting
  static void setInstanceForTesting(LocalDatabase db) {
    instance = db;
  }

  @visibleForTesting
  LocalDatabase.forTesting({
    FlutterSecureStorage? secureStorage,
    bool? forceWeb,
    Future<String?> Function(String key)? webGet,
    Future<void> Function(String key, String value)? webSet,
    Future<void> Function(String key)? webRemove,
    Future<void> Function()? webClearAll,
    Future<List<MapEntry<String, String>>> Function(String prefix)? webList,
    Future<void> Function(String prefix)? webDeleteByPrefix,
    FlutterSecureStorage? legacySecureStorage,
    TargetPlatform? platformOverride,
    Future<String> Function()? legacyDatabasesDirectory,
    Future<String> Function()? protectedDirectory,
    Future<void> Function(String path)? excludeFromBackup,
  }) : _secureStorage = secureStorage ?? _defaultSecureStorage,
       _legacySecureStorage =
           legacySecureStorage ?? _defaultLegacySecureStorage,
       _platformOverride = platformOverride,
       _legacyDatabasesDirectory = legacyDatabasesDirectory ?? getDatabasesPath,
       _protectedDirectory = protectedDirectory ?? _defaultProtectedDirectory,
       _excludeFromBackup = excludeFromBackup ?? _defaultExcludeFromBackup,
       _forceWeb = forceWeb,
       _webGet = webGet ?? web_storage.getWebStorageItem,
       _webSet = webSet ?? web_storage.setWebStorageItem,
       _webRemove = webRemove ?? web_storage.removeWebStorageItem,
       _webClearAll = webClearAll ?? web_storage.clearAllWebStorage,
       _webList = webList ?? web_storage.listWebStorageEntries,
       _webDeleteByPrefix =
           webDeleteByPrefix ?? web_storage.deleteWebStorageByPrefix;

  final bool? _forceWeb;
  final FlutterSecureStorage _legacySecureStorage;
  final TargetPlatform? _platformOverride;
  final Future<String> Function() _legacyDatabasesDirectory;
  final Future<String> Function() _protectedDirectory;
  final Future<void> Function(String path) _excludeFromBackup;
  final Future<String?> Function(String key) _webGet;
  final Future<void> Function(String key, String value) _webSet;
  final Future<void> Function(String key) _webRemove;
  final Future<void> Function()? _webClearAll;
  final Future<List<MapEntry<String, String>>> Function(String prefix) _webList;
  final Future<void> Function(String prefix) _webDeleteByPrefix;

  static final Symbol _webLockZoneKey = const Symbol('LocalDatabase._webLock');
  Future<void> _webIoLock = Future<void>.value();

  Future<T> _withWebLock<T>(Future<T> Function() action) async {
    if (Zone.current[_webLockZoneKey] == this) {
      return await action();
    }
    final completer = Completer<void>();
    final previous = _webIoLock;
    _webIoLock = completer.future;
    try {
      await previous.catchError((_) {});
      return await runZoned(action, zoneValues: {_webLockZoneKey: this});
    } finally {
      completer.complete();
    }
  }

  static const String _keychainService = 'hwb_local_db';

  static const FlutterSecureStorage _defaultSecureStorage =
      FlutterSecureStorage(
        iOptions: IOSOptions(
          accountName: _keychainService,
          accessibility: KeychainAccessibility.first_unlock_this_device,
        ),
        mOptions: MacOsOptions(
          accountName: _keychainService,
          accessibility: KeychainAccessibility.first_unlock_this_device,
        ),
        // Android: its own namespace (data file, KeyStore alias and wrapped
        // key), apart from the session store. A deleteAll() on the session
        // store, or the plugin wiping it after an error, cannot reach the
        // keys of the local database (security review N14).
        //
        // resetOnError: false, because with the plugin default a failed read
        // deletes the key and answers "nothing stored": the next step would
        // generate a new key and leave every local record unreadable. A failed
        // read must end in LocalKeyUnavailableException instead.
        aOptions: AndroidOptions(
          storageNamespace: _keychainService,
          resetOnError: false,
        ),
        webOptions: WebOptions(useSessionStorage: true),
      );

  // Where the keys lived before: the plugin's default store (on Android, the
  // one the session also uses). Read once to migrate, never written.
  static const FlutterSecureStorage _defaultLegacySecureStorage =
      FlutterSecureStorage(
        aOptions: AndroidOptions(resetOnError: false),
        webOptions: WebOptions(useSessionStorage: false),
      );

  @visibleForTesting
  static FlutterSecureStorage get defaultSecureStorageForTesting =>
      _defaultSecureStorage;

  static const MethodChannel _backupChannel = MethodChannel(
    'hwb/backup_exclusion',
  );

  static Future<String> _defaultProtectedDirectory() async =>
      (await getApplicationSupportDirectory()).path;

  static Future<void> _defaultExcludeFromBackup(String path) => _backupChannel
      .invokeMethod<void>('excludeFromBackup', <String, String>{'path': path});

  static const String _protectedDbDirName = 'hwb_db';
  static const List<String> _dbSidecarSuffixes = <String>[
    '-wal',
    '-shm',
    '-journal',
  ];

  static const String _dbName = 'hwb_patients.db';
  static const int _dbVersion = 15;
  static const String _table = 'local_patients';
  static const String _chipStatusTable = 'nfc_chip_status';
  static const String _emergencyLogTable = 'emergency_access_log';
  static const String _keyVersionTable = 'nfc_key_version_observations';
  static const String _writeMetricTable = 'nfc_write_metrics';

  /// Most write metrics kept waiting for a sync. A device that never syncs
  /// keeps the most recent ones; the oldest are dropped first.
  static const int maxPendingNfcWriteMetrics = 2000;
  static const String _syncNoticeTable = 'sync_notices';
  static const String _retiredDeviceTable = 'retired_devices';
  static const String _retiredCursorTable = 'retired_devices_cursor';
  static const String _dbKeyStorageName = 'hwb_sqlite_aes_key';
  static const String _auditKeyStorageName = 'hwb_sqlite_audit_aes_key';

  static const String _webStoreKey = 'hwb_web_patients_store';
  static const String _webLogKey = 'hwb_web_emergency_log';
  static const String _webChipKey = 'hwb_web_chip_status';

  static const String _webPatientPrefix = 'hwb_web_patient::';
  static const String _webChipPrefix = 'hwb_web_chip::';
  static const String _webKeyVersionPrefix = 'hwb_web_keyver::';
  static const String _webLogPrefix = 'hwb_web_emlog::';
  static const String _webNoticePrefix = 'hwb_web_notice::';
  static const String _webRetiredPrefix = 'hwb_web_retired::';
  static const String _webRetiredCursorKey = 'hwb_web_retired_cursor';

  final FlutterSecureStorage _secureStorage;
  Database? _db;
  Uint8List? _dbEncryptionKey;
  Uint8List? _auditEncryptionKey;
  Future<Uint8List>? _keyInitFuture;
  Future<Uint8List>? _auditKeyInitFuture;

  static Future<void> init() async {}

  bool get _isWeb => _forceWeb ?? kIsWeb;

  bool get _isApple {
    if (_isWeb) return false;
    final TargetPlatform platform = _platformOverride ?? defaultTargetPlatform;
    return platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
  }

  bool get _isAndroid =>
      !_isWeb &&
      (_platformOverride ?? defaultTargetPlatform) == TargetPlatform.android;

  /// Platforms whose keys moved out of the plugin's default store: iOS/macOS
  /// to a device-only keychain item, Android to its own namespace.
  bool get _keysHaveLegacyStore => _isApple || _isAndroid;

  bool _webMigrationChecked = false;

  Completer<void>? _webMigrationCompleter;

  Future<void> _ensureWebMigrated() async {
    if (!_isWeb || _webMigrationChecked) return;
    final existing = _webMigrationCompleter;
    if (existing != null) return existing.future;
    final completer = Completer<void>();
    _webMigrationCompleter = completer;
    try {
      try {
        final raw = await _webGet(_webStoreKey);
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw) as Map<String, dynamic>;
          for (final entry in decoded.entries) {
            final row = Map<String, dynamic>.from(entry.value as Map);
            await _webSet('$_webPatientPrefix${entry.key}', jsonEncode(row));
          }
          await _webRemove(_webStoreKey);
        }
      } catch (e, stack) {
        AppLogger.e(
          'Error migrando cola web heredada de pacientes',
          error: e,
          stackTrace: stack,
        );
      }
      try {
        final raw = await _webGet(_webChipKey);
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw) as Map<String, dynamic>;
          for (final entry in decoded.entries) {
            final row = Map<String, dynamic>.from(entry.value as Map);
            await _webSet('$_webChipPrefix${entry.key}', jsonEncode(row));
          }
          await _webRemove(_webChipKey);
        }
      } catch (e, stack) {
        AppLogger.e(
          'Error migrando chip status web heredado',
          error: e,
          stackTrace: stack,
        );
      }
      try {
        final raw = await _webGet(_webLogKey);
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw) as List;
          for (final v in decoded) {
            final row = Map<String, Object?>.from(v as Map);
            final id = (row['id'] as num?)?.toInt() ?? _newWebLocalId();
            row['id'] = id;
            await _webSet('$_webLogPrefix$id', jsonEncode(row));
          }
          await _webRemove(_webLogKey);
        }
      } catch (e, stack) {
        AppLogger.e(
          'Error migrando log de emergencia web heredado',
          error: e,
          stackTrace: stack,
        );
      }
      try {
        await _migrateWebPlaintextPatients();
      } catch (e, stack) {
        AppLogger.e(
          'Error recifrando filas web heredadas en claro',
          error: e,
          stackTrace: stack,
        );
      }
    } finally {
      _webMigrationChecked = true;
      _webMigrationCompleter = null;
      completer.complete();
    }
  }

  Future<void> _migrateWebPlaintextPatients() async {
    final List<MapEntry<String, String>> entries = await _webList(
      _webPatientPrefix,
    );
    int migrated = 0;
    int failed = 0;
    for (final MapEntry<String, String> e in entries) {
      if (e.key.contains('::quarantine::')) continue;
      try {
        final Object? decoded = jsonDecode(e.value);
        if (decoded is! Map) continue;
        final Map<String, dynamic> row = Map<String, dynamic>.from(decoded);
        final Object? plain = row['record_json'];
        if (plain is! String ||
            !plain.startsWith('{') ||
            !plain.endsWith('}')) {
          continue;
        }
        row['record_json'] = await _encryptPayload(plain);
        final String? current = await _webGet(e.key);
        if (current != e.value) continue;
        await _webSet(e.key, jsonEncode(row));
        migrated++;
      } catch (err, stack) {
        failed++;
        AppLogger.e(
          'No se pudo recifrar una fila web heredada (${e.key})',
          error: err,
          stackTrace: stack,
        );
      }
    }
    if (migrated > 0 || failed > 0) {
      AppLogger.d(
        'Migración web de filas en claro: $migrated recifradas, $failed con error.',
      );
    }
  }

  int _newWebLocalId() => Random.secure().nextInt(1 << 31) + 1;

  final List<String> _webQuarantinedKeys = <String>[];

  @visibleForTesting
  List<String> get webQuarantinedKeysForTesting =>
      List.unmodifiable(_webQuarantinedKeys);

  @visibleForTesting
  Future<void> closeForTesting() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
      _db = null;
      _dbInitFuture = null;
    }
  }

  Future<Map<String, dynamic>?> _webReadJsonRecord(String key) async {
    await _ensureWebMigrated();
    final raw = await _webGet(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (e, stack) {
      final quarantineKey =
          '$key::quarantine::${DateTime.now().toIso8601String()}';
      AppLogger.e(
        'Dato ilegible en "$key"; se preserva sin modificar en '
        '"$quarantineKey" y se aborta cualquier escritura sobre "$key".',
        error: e,
        stackTrace: stack,
      );
      try {
        await _webSet(quarantineKey, raw);
        _webQuarantinedKeys.add(quarantineKey);
      } catch (quarantineError, quarantineStack) {
        AppLogger.e(
          'No se pudo poner en cuarentena "$key"',
          error: quarantineError,
          stackTrace: quarantineStack,
        );
      }
      throw WebStoreCorruptionException(key, quarantineKey);
    }
  }

  Future<List<MapEntry<String, String>>> getWebQuarantinedEntries() async {
    if (!_isWeb) return const <MapEntry<String, String>>[];
    final results = <MapEntry<String, String>>[];
    for (final prefix in <String>[
      _webPatientPrefix,
      _webChipPrefix,
      _webLogPrefix,
    ]) {
      final entries = await _webList(prefix);
      results.addAll(entries.where((e) => e.key.contains('::quarantine::')));
    }
    return results;
  }

  Future<Map<String, dynamic>?> _webGetPatient(String patientId) =>
      _webReadJsonRecord('$_webPatientPrefix$patientId');

  Future<void> _webPutPatient(
    String patientId,
    Map<String, dynamic> row,
  ) async {
    await _ensureWebMigrated();
    try {
      await _webSet('$_webPatientPrefix$patientId', jsonEncode(row));
    } catch (e, stack) {
      AppLogger.e(
        'Error guardando paciente en IndexedDB web',
        error: e,
        stackTrace: stack,
      );
      rethrow;
    }
  }

  Future<void> _webDeletePatient(String patientId) async {
    await _ensureWebMigrated();
    await _webRemove('$_webPatientPrefix$patientId');
  }

  Future<List<Map<String, dynamic>>> _webAllPatients() async {
    await _ensureWebMigrated();
    final entries = await _webList(_webPatientPrefix);
    final rows = <Map<String, dynamic>>[];
    for (final e in entries) {
      if (e.key.contains('::quarantine::')) continue;
      try {
        rows.add(Map<String, dynamic>.from(jsonDecode(e.value) as Map));
      } catch (err, stack) {
        final quarantineKey =
            '${e.key}::quarantine::${DateTime.now().toIso8601String()}';
        AppLogger.e(
          'Registro de paciente ilegible en "${e.key}"; se preserva en '
          '"$quarantineKey" y se excluye de la lista hasta su recuperación.',
          error: err,
          stackTrace: stack,
        );
        try {
          await _webSet(quarantineKey, e.value);
          _webQuarantinedKeys.add(quarantineKey);
        } catch (_) {}
      }
    }
    return rows;
  }

  Future<Map<String, dynamic>?> _webGetChipRow(String patientId) =>
      _webReadJsonRecord('$_webChipPrefix$patientId');

  Future<void> _webPutChipRow(
    String patientId,
    Map<String, dynamic> row,
  ) async {
    await _ensureWebMigrated();
    try {
      await _webSet('$_webChipPrefix$patientId', jsonEncode(row));
    } catch (e, stack) {
      AppLogger.e(
        'Error guardando chip status en IndexedDB web',
        error: e,
        stackTrace: stack,
      );
      rethrow;
    }
  }

  Future<void> _webDeleteChipRow(String patientId) async {
    await _ensureWebMigrated();
    await _webRemove('$_webChipPrefix$patientId');
  }

  Future<void> _webPutKeyVersionRow(
    String deviceUid,
    Map<String, Object?> row,
  ) async {
    await _ensureWebMigrated();
    try {
      await _webSet('$_webKeyVersionPrefix$deviceUid', jsonEncode(row));
    } catch (e, stack) {
      AppLogger.e(
        'Error guardando versión de llave NFC en IndexedDB web',
        error: e,
        stackTrace: stack,
      );
      rethrow;
    }
  }

  Future<List<Map<String, Object?>>> _webAllKeyVersionRows() async {
    await _ensureWebMigrated();
    final entries = await _webList(_webKeyVersionPrefix);
    final rows = <Map<String, Object?>>[];
    for (final e in entries) {
      if (e.key.contains('::quarantine::')) continue;
      try {
        rows.add(Map<String, Object?>.from(jsonDecode(e.value) as Map));
      } catch (_) {}
    }
    return rows;
  }

  Future<Map<String, Object?>?> _webGetLogRow(int id) async {
    final decoded = await _webReadJsonRecord('$_webLogPrefix$id');
    return decoded == null ? null : Map<String, Object?>.from(decoded);
  }

  Future<void> _webPutLogRow(int id, Map<String, Object?> row) async {
    await _ensureWebMigrated();
    try {
      await _webSet('$_webLogPrefix$id', jsonEncode(row));
    } catch (e, stack) {
      AppLogger.e(
        'Error guardando log de emergencia en IndexedDB web',
        error: e,
        stackTrace: stack,
      );
      rethrow;
    }
  }

  Future<List<Map<String, Object?>>> _webAllLogRows() async {
    await _ensureWebMigrated();
    final entries = await _webList(_webLogPrefix);
    final rows = <Map<String, Object?>>[];
    for (final e in entries) {
      if (e.key.contains('::quarantine::')) continue;
      try {
        rows.add(Map<String, Object?>.from(jsonDecode(e.value) as Map));
      } catch (err, stack) {
        final quarantineKey =
            '${e.key}::quarantine::${DateTime.now().toIso8601String()}';
        AppLogger.e(
          'Registro de emergencia ilegible en "${e.key}"; se preserva en '
          '"$quarantineKey" y se excluye de la lista hasta su recuperación.',
          error: err,
          stackTrace: stack,
        );
        try {
          await _webSet(quarantineKey, e.value);
          _webQuarantinedKeys.add(quarantineKey);
        } catch (_) {}
      }
    }
    return rows;
  }

  // ── Encryption Helpers (PHI) ──────────────────────────────────────────────

  Future<Uint8List> _getOrCreateEncryptionKey() async {
    if (_dbEncryptionKey != null) return _dbEncryptionKey!;
    return _keyInitFuture ??= _initEncryptionKey();
  }

  Future<String?> _readKeyWithMigration(String name) async {
    final String? current = await _secureStorage.read(key: name);
    if (!_keysHaveLegacyStore) return current;

    if (current != null && current.isNotEmpty) {
      await _dropRedundantLegacyKey(name, current);
      return current;
    }

    final String? legacy = await _legacySecureStorage.read(key: name);
    if (legacy == null || legacy.isEmpty) return null;
    return _migrateLegacyKey(name, legacy);
  }

  Future<String> _migrateLegacyKey(String name, String legacyValue) async {
    try {
      await _secureStorage.write(key: name, value: legacyValue);
      final String? check = await _secureStorage.read(key: name);
      if (check != legacyValue) {
        throw StateError('La verificación de la llave migrada no coincide.');
      }
    } catch (e, stack) {
      AppLogger.e(
        'No se pudo migrar la llave "$name" al llavero solo-dispositivo; '
        'se sigue usando la heredada y se reintentará en el próximo arranque',
        error: e,
        stackTrace: stack,
      );
      try {
        await _secureStorage.delete(key: name);
      } catch (_) {}
      return legacyValue;
    }

    try {
      await _legacySecureStorage.delete(key: name);
    } catch (e) {
      AppLogger.e(
        'Llave "$name" migrada, pero no se pudo borrar la heredada: $e',
      );
    }
    return legacyValue;
  }

  Future<void> _dropRedundantLegacyKey(String name, String current) async {
    try {
      final String? legacy = await _legacySecureStorage.read(key: name);
      if (legacy == null || legacy.isEmpty) return;
      if (legacy == current) {
        await _legacySecureStorage.delete(key: name);
      } else {
        AppLogger.e(
          'La llave "$name" heredada difiere de la actual; se conserva la '
          'actual y se deja la heredada sin tocar.',
        );
      }
    } catch (e) {
      AppLogger.e('No se pudo limpiar la llave heredada "$name": $e');
    }
  }

  Future<Uint8List> _initEncryptionKey() async {
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final existingKeyBase64 = await _readKeyWithMigration(
          _dbKeyStorageName,
        );
        if (existingKeyBase64 != null && existingKeyBase64.isNotEmpty) {
          _dbEncryptionKey = base64Decode(existingKeyBase64);
          return _dbEncryptionKey!;
        }
        lastError = null;
        break;
      } catch (e) {
        lastError = e;
        AppLogger.e(
          'Error leyendo clave de cifrado local (intento $attempt): $e',
        );
        await Future<void>.delayed(Duration(milliseconds: 200 * (attempt + 1)));
      }
    }

    if (lastError != null) {
      _keyInitFuture = null;
      throw LocalKeyUnavailableException(_dbKeyStorageName, lastError);
    }

    final random = Random.secure();
    final newKeyBytes = Uint8List.fromList(
      List<int>.generate(32, (_) => random.nextInt(256)),
    );

    try {
      await _secureStorage.write(
        key: _dbKeyStorageName,
        value: base64Encode(newKeyBytes),
      );
    } catch (e, stack) {
      AppLogger.e(
        'No se pudo persistir la clave de cifrado local',
        error: e,
        stackTrace: stack,
      );
      _keyInitFuture = null;
      throw StateError(
        'Almacén seguro no disponible: no se puede cifrar la PHI local.',
      );
    }

    _dbEncryptionKey = newKeyBytes;
    return _dbEncryptionKey!;
  }

  Future<String> _encryptPayload(String plainJson) async {
    try {
      final keyBytes = await _getOrCreateEncryptionKey();
      final algorithm = crypto.AesGcm.with256bits();
      final secretKey = crypto.SecretKey(keyBytes);
      final nonce = algorithm.newNonce();

      final secretBox = await algorithm.encrypt(
        utf8.encode(plainJson),
        secretKey: secretKey,
        nonce: nonce,
      );

      final combined = Uint8List(
        secretBox.nonce.length +
            secretBox.cipherText.length +
            secretBox.mac.bytes.length,
      );
      combined.setAll(0, secretBox.nonce);
      combined.setAll(secretBox.nonce.length, secretBox.cipherText);
      combined.setAll(
        secretBox.nonce.length + secretBox.cipherText.length,
        secretBox.mac.bytes,
      );

      return base64Encode(combined);
    } catch (e, stack) {
      AppLogger.e('Error cifrando PHI local', error: e, stackTrace: stack);
      rethrow;
    }
  }

  Future<String> _decryptPayload(String cipherBase64) async {
    if (cipherBase64.startsWith('{') && cipherBase64.endsWith('}')) {
      AppLogger.d(
        'Registro local en formato heredado (sin cifrar): pendiente de migrar',
      );
      return cipherBase64;
    }

    final keyBytes = await _getOrCreateEncryptionKey();
    final combined = base64Decode(cipherBase64);

    if (combined.length < 12 + 16) {
      throw const FormatException(
        'Invalid or truncated local encryption payload.',
      );
    }

    final nonce = combined.sublist(0, 12);
    final macBytes = combined.sublist(combined.length - 16);
    final cipherText = combined.sublist(12, combined.length - 16);

    final algorithm = crypto.AesGcm.with256bits();
    final secretKey = crypto.SecretKey(keyBytes);
    final secretBox = crypto.SecretBox(
      cipherText,
      nonce: nonce,
      mac: crypto.Mac(macBytes),
    );

    final clearBytes = await algorithm.decrypt(secretBox, secretKey: secretKey);
    return utf8.decode(clearBytes);
  }

  // ── Encryption Helpers (Audit Logs) ──────────────────────────────────────

  Future<Uint8List> _getOrCreateAuditEncryptionKey() async {
    if (_auditEncryptionKey != null) return _auditEncryptionKey!;
    return _auditKeyInitFuture ??= _initAuditEncryptionKey();
  }

  Future<Uint8List> _initAuditEncryptionKey() async {
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final existingKeyBase64 = await _readKeyWithMigration(
          _auditKeyStorageName,
        );
        if (existingKeyBase64 != null && existingKeyBase64.isNotEmpty) {
          _auditEncryptionKey = base64Decode(existingKeyBase64);
          return _auditEncryptionKey!;
        }
        lastError = null;
        break;
      } catch (e) {
        lastError = e;
        AppLogger.e(
          'Error leyendo clave de cifrado de auditoría (intento $attempt): $e',
        );
        await Future<void>.delayed(Duration(milliseconds: 200 * (attempt + 1)));
      }
    }

    if (lastError != null) {
      _auditKeyInitFuture = null;
      throw LocalKeyUnavailableException(_auditKeyStorageName, lastError);
    }

    final random = Random.secure();
    final newKeyBytes = Uint8List.fromList(
      List<int>.generate(32, (_) => random.nextInt(256)),
    );

    try {
      await _secureStorage.write(
        key: _auditKeyStorageName,
        value: base64Encode(newKeyBytes),
      );
    } catch (e, stack) {
      AppLogger.e(
        'No se pudo persistir la clave de cifrado de auditoría',
        error: e,
        stackTrace: stack,
      );
      _auditKeyInitFuture = null;
      throw StateError('Almacén seguro no disponible para auditoría.');
    }

    _auditEncryptionKey = newKeyBytes;
    return _auditEncryptionKey!;
  }

  Future<String> _encryptAuditPayload(String plainText) async {
    try {
      final keyBytes = await _getOrCreateAuditEncryptionKey();
      final algorithm = crypto.AesGcm.with256bits();
      final secretKey = crypto.SecretKey(keyBytes);
      final nonce = algorithm.newNonce();

      final secretBox = await algorithm.encrypt(
        utf8.encode(plainText),
        secretKey: secretKey,
        nonce: nonce,
      );

      final combined = Uint8List(
        secretBox.nonce.length +
            secretBox.cipherText.length +
            secretBox.mac.bytes.length,
      );
      combined.setAll(0, secretBox.nonce);
      combined.setAll(secretBox.nonce.length, secretBox.cipherText);
      combined.setAll(
        secretBox.nonce.length + secretBox.cipherText.length,
        secretBox.mac.bytes,
      );

      return base64Encode(combined);
    } catch (e, stack) {
      AppLogger.e(
        'Error cifrando log de auditoría',
        error: e,
        stackTrace: stack,
      );
      rethrow;
    }
  }

  static final RegExp _unpaddedBase64 = RegExp(r'^[A-Za-z0-9+/]{40,}$');

  static bool _looksLikeAuditCiphertext(String value) =>
      value.startsWith('ey') ||
      value.contains('=') ||
      (value.length % 4 == 0 && _unpaddedBase64.hasMatch(value));

  Future<String> _decryptAuditPayload(String cipherBase64) async {
    if (!_looksLikeAuditCiphertext(cipherBase64)) {
      return cipherBase64;
    }

    try {
      final keyBytes = await _getOrCreateAuditEncryptionKey();
      final combined = base64Decode(cipherBase64);

      if (combined.length < 12 + 16) {
        return '[CORRUPTED_KEY_MISSING]';
      }

      final nonce = combined.sublist(0, 12);
      final macBytes = combined.sublist(combined.length - 16);
      final cipherText = combined.sublist(12, combined.length - 16);

      final algorithm = crypto.AesGcm.with256bits();
      final secretKey = crypto.SecretKey(keyBytes);
      final secretBox = crypto.SecretBox(
        cipherText,
        nonce: nonce,
        mac: crypto.Mac(macBytes),
      );

      final clearBytes = await algorithm.decrypt(
        secretBox,
        secretKey: secretKey,
      );
      return utf8.decode(clearBytes);
    } catch (e) {
      AppLogger.e('Error descifrando log de auditoría: $e');
      return '[CORRUPTED_KEY_MISSING]';
    }
  }

  static String _maskName(String fullName) {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length <= 1) return parts.isEmpty ? '' : parts.first;
    return '${parts.first} ${parts[1][0]}.';
  }

  Future<void> destroyEncryptionKey() async {
    _dbEncryptionKey = null;
    _keyInitFuture = null;
    try {
      await _secureStorage.delete(key: _dbKeyStorageName);
    } catch (e) {
      AppLogger.e('Error borrando la clave de cifrado local: $e');
    }
    if (_keysHaveLegacyStore) {
      try {
        await _legacySecureStorage.delete(key: _dbKeyStorageName);
      } catch (e) {
        AppLogger.e('Error borrando la clave heredada de cifrado local: $e');
      }
    }
    if (_isWeb) {
      for (final String name in <String>[
        _dbKeyStorageName,
        _auditKeyStorageName,
      ]) {
        try {
          await _legacySecureStorage.delete(key: name);
        } catch (e) {
          AppLogger.e('Error borrando la clave web heredada $name: $e');
        }
      }
      try {
        await _withWebLock(() => _webClearAll!());
      } catch (e) {
        AppLogger.e('Error limpiando IndexedDB web tras borrar la clave: $e');
      }
    }
  }

  // ── Database Initialization ───────────────────────────────────────────────

  Future<Database?> get _database async {
    if (_isWeb) return null;
    if (_db != null && _db!.isOpen) return _db;
    final Future<Database> pending = _dbInitFuture ??= _initDb();
    try {
      _db = await pending;
    } catch (_) {
      _dbInitFuture = null;
      rethrow;
    }
    return _db;
  }

  Future<Database>? _dbInitFuture;

  Future<String> _resolveDbPath() async {
    final String legacyPath = join(await _legacyDatabasesDirectory(), _dbName);
    if (!_isApple) return legacyPath;

    final String protectedDir = join(
      await _protectedDirectory(),
      _protectedDbDirName,
    );
    try {
      await Directory(protectedDir).create(recursive: true);
    } catch (e) {
      AppLogger.e('No se pudo crear la carpeta protegida de la base local: $e');
      return legacyPath;
    }
    try {
      await _excludeFromBackup(protectedDir);
    } catch (e) {
      AppLogger.e(
        'No se pudo excluir la base local de las copias de seguridad: $e',
      );
    }

    final String newPath = join(protectedDir, _dbName);
    final bool ready = await _moveLegacyDatabase(legacyPath, newPath);
    return ready ? newPath : legacyPath;
  }

  Future<bool> _moveLegacyDatabase(String from, String to) async {
    final File source = File(from);
    if (await File(to).exists()) return true;
    if (!await source.exists()) return true;

    final File staging = File('$to.migrating');
    try {
      for (final String suffix in <String>['', ..._dbSidecarSuffixes]) {
        final File stale = File('$to$suffix');
        if (await stale.exists()) await stale.delete();
      }
      if (await staging.exists()) await staging.delete();

      for (final String suffix in _dbSidecarSuffixes) {
        final File aux = File('$from$suffix');
        if (await aux.exists()) await aux.copy('$to$suffix');
      }
      await source.copy(staging.path);
      if (await staging.length() != await source.length()) {
        throw StateError('La copia de la base local no coincide en tamaño.');
      }
      await staging.rename(to);
    } catch (e, stack) {
      AppLogger.e(
        'No se pudo trasladar la base local a Application Support',
        error: e,
        stackTrace: stack,
      );
      return false;
    }

    for (final String suffix in <String>[..._dbSidecarSuffixes, '']) {
      try {
        final File old = File('$from$suffix');
        if (await old.exists()) await old.delete();
      } catch (e) {
        AppLogger.e('No se pudo borrar el archivo heredado $from$suffix: $e');
      }
    }
    return true;
  }

  Future<Database> _initDb() async {
    if (!_isWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux)) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final String dbPath = await _resolveDbPath();
    final Database opened = await openDatabase(
      dbPath,
      version: _dbVersion,
      onDowngrade: (Database db, int oldVersion, int newVersion) async {
        AppLogger.e(
          'Downgrade de esquema detectado ($oldVersion → $newVersion). '
          'Se conservan los datos locales.',
        );
      },
      onCreate: (Database db, int version) async {
        await db.execute('''
          CREATE TABLE $_table (
            patient_id    TEXT PRIMARY KEY,
            device_uid    TEXT NOT NULL,
            patient_name  TEXT NOT NULL,
            record_json   TEXT NOT NULL,
            is_synced     INTEGER NOT NULL DEFAULT 0,
            sync_error    TEXT,
            sync_error_code INTEGER,
            created_at    TEXT NOT NULL,
            attempts      INTEGER NOT NULL DEFAULT 0,
            synced_at     TEXT,
            revision      INTEGER NOT NULL DEFAULT 0,
            owner_user_id TEXT,
            organization_id TEXT,
            pending_retired_reason TEXT
          )
        ''');
        await db.execute('CREATE INDEX idx_synced ON $_table (is_synced)');
        await db.execute('CREATE INDEX idx_owner ON $_table (owner_user_id)');
        await _createChipStatusTable(db);
        await _createEmergencyLogTable(db);
        await _createKeyVersionTable(db);
        await _createSyncNoticeTable(db);
        await _createRetiredDeviceTables(db);
        await _createWriteMetricTable(db);
      },
      onUpgrade: (Database db, int oldVersion, int newVersion) async {
        if (oldVersion < 2) {
          await _createChipStatusTable(db);
        }
        if (oldVersion < 4) {
          await _createEmergencyLogTable(db);
        }
        if (oldVersion < 3) {
          await _addColumnIfMissing(db, _table, 'sync_error_code', 'INTEGER');
        }
        if (oldVersion < 5) {
          await _addColumnIfMissing(
            db,
            _table,
            'revision',
            'INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 6) {
          await _addColumnIfMissing(db, _table, 'owner_user_id', 'TEXT');
          await _addColumnIfMissing(db, _table, 'organization_id', 'TEXT');
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_owner ON $_table (owner_user_id)',
          );
        }
        if (oldVersion < 7) {
          await _addColumnIfMissing(
            db,
            _table,
            'pending_retired_reason',
            'TEXT',
          );
        }
        if (oldVersion < 8) {
          await _addColumnIfMissing(
            db,
            _emergencyLogTable,
            'client_event_id',
            'TEXT',
          );
        }
        if (oldVersion < 9) {
          await _addColumnIfMissing(db, _table, 'owner_user_id', 'TEXT');
          await _addColumnIfMissing(db, _table, 'organization_id', 'TEXT');
          await _addColumnIfMissing(
            db,
            _emergencyLogTable,
            'owner_user_id',
            'TEXT',
          );
          await _addColumnIfMissing(
            db,
            _emergencyLogTable,
            'organization_id',
            'TEXT',
          );
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_emlog_owner ON '
            '$_emergencyLogTable (owner_user_id)',
          );
        }
        if (oldVersion < 10) {
          await _createKeyVersionTable(db);
        }
        if (oldVersion < 11) {
          await _createSyncNoticeTable(db);
        }
        if (oldVersion < 12) {
          await _createRetiredDeviceTables(db);
        }
        if (oldVersion < 13) {
          await _addColumnIfMissing(
            db,
            _table,
            'attempts',
            'INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 14) {
          await _createWriteMetricTable(db);
        }

        if (oldVersion < 15) {
          final info = await db.rawQuery('PRAGMA table_info($_table)');
          final bool hasSyncError = info.any((r) => r['name'] == 'sync_error');
          if (hasSyncError) {
            await db.update(_table, <String, Object?>{
              'sync_error': 'fhir_pending',
              'sync_error_code': 202,
            }, where: "sync_error LIKE 'Envío FHIR fallido:%'");
          }
        }
      },
    );
    await _migratePlaintextRows(opened);
    return opened;
  }

  Future<void> _migratePlaintextRows(Database db) async {
    try {
      final List<Map<String, Object?>> rows = await db.query(
        _table,
        columns: <String>['patient_id', 'record_json'],
        where: "record_json LIKE '{%'",
      );
      if (rows.isEmpty) return;

      int migrated = 0;
      int failed = 0;
      for (final Map<String, Object?> row in rows) {
        final String? patientId = row['patient_id'] as String?;
        final String? plain = row['record_json'] as String?;
        if (patientId == null || plain == null || !plain.endsWith('}')) {
          continue;
        }
        try {
          final String encrypted = await _encryptPayload(plain);
          final int updated = await db.update(
            _table,
            <String, Object?>{'record_json': encrypted},
            where: 'patient_id = ? AND record_json = ?',
            whereArgs: <Object>[patientId, plain],
          );
          if (updated > 0) migrated++;
        } catch (e, stack) {
          failed++;
          AppLogger.e(
            'No se pudo recifrar una fila heredada ($patientId)',
            error: e,
            stackTrace: stack,
          );
        }
      }
      AppLogger.d(
        'Migración de filas heredadas en claro: $migrated recifradas, '
        '$failed con error.',
      );
    } catch (e, stack) {
      AppLogger.e(
        'Error migrando filas heredadas en claro',
        error: e,
        stackTrace: stack,
      );
    }
  }

  static Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    final info = await db.rawQuery('PRAGMA table_info($table)');
    final bool exists = info.any((row) => row['name'] == column);
    if (exists) return;
    await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
  }

  static Future<void> _createChipStatusTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_chipStatusTable (
        patient_id          TEXT PRIMARY KEY,
        patient_chip_dirty  INTEGER NOT NULL DEFAULT 0,
        guardian_chip_dirty INTEGER NOT NULL DEFAULT 0,
        updated_at          TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _createKeyVersionTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_keyVersionTable (
        device_uid  TEXT PRIMARY KEY,
        device_role TEXT NOT NULL,
        key_version INTEGER NOT NULL,
        had_header  INTEGER NOT NULL DEFAULT 0,
        observed_at TEXT NOT NULL,
        is_synced   INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_keyver_synced '
      'ON $_keyVersionTable (is_synced)',
    );
  }

  /// Sizes and counts of chip writes, waiting to be reported (see
  /// [NfcWriteMetric]). No UID, no patient, no record: a row cannot be traced
  /// back to a person. Rows are deleted once the server accepts them.
  static Future<void> _createWriteMetricTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_writeMetricTable (
        id                  INTEGER PRIMARY KEY AUTOINCREMENT,
        device_role         TEXT NOT NULL,
        payload_format      INTEGER NOT NULL,
        key_version         INTEGER NOT NULL,
        payload_bytes       INTEGER NOT NULL,
        message_bytes       INTEGER NOT NULL,
        chip_capacity       INTEGER NOT NULL,
        consultations_kept  INTEGER,
        consultations_total INTEGER,
        vaccines_kept       INTEGER,
        vaccines_total      INTEGER,
        written_at          TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _createSyncNoticeTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_syncNoticeTable (
        patient_id    TEXT PRIMARY KEY,
        patient_name  TEXT NOT NULL,
        codes         TEXT NOT NULL,
        owner_user_id TEXT,
        created_at    TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _createRetiredDeviceTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_retiredDeviceTable (
        uid_hash TEXT PRIMARY KEY
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_retiredCursorTable (
        id          INTEGER PRIMARY KEY CHECK (id = 1),
        server_time TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _createEmergencyLogTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_emergencyLogTable (
        id            INTEGER PRIMARY KEY AUTOINCREMENT,
        client_event_id TEXT,
        patient_uid   TEXT NOT NULL,
        patient_name  TEXT,
        user_id       TEXT,
        reason        TEXT NOT NULL,
        occurred_at   TEXT NOT NULL,
        is_synced     INTEGER NOT NULL DEFAULT 0,
        owner_user_id TEXT,
        organization_id TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_emlog_owner ON '
      '$_emergencyLogTable (owner_user_id)',
    );
  }

  Future<void> recordNfcKeyVersion({
    required String deviceUid,
    required String deviceRole,
    required int keyVersion,
    bool hadHeader = false,
  }) async {
    if (deviceUid.isEmpty) return;

    final row = <String, Object?>{
      'device_uid': deviceUid,
      'device_role': deviceRole,
      'key_version': keyVersion,
      'had_header': hadHeader ? 1 : 0,
      'observed_at': DateTime.now().toUtc().toIso8601String(),
      'is_synced': 0,
    };

    try {
      final db = await _database;
      if (db == null) {
        await _withWebLock(() => _webPutKeyVersionRow(deviceUid, row));
        return;
      }
      await db.insert(
        _keyVersionTable,
        row,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e, stack) {
      AppLogger.e(
        'No se pudo registrar la versión de llave NFC observada',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<List<Map<String, Object?>>> pendingNfcKeyVersions() async {
    try {
      final db = await _database;
      if (db == null) {
        return (await _webAllKeyVersionRows())
            .where(
              (Map<String, Object?> r) =>
                  (r['is_synced'] as num?)?.toInt() == 0,
            )
            .toList();
      }
      return await db.query(_keyVersionTable, where: 'is_synced = 0');
    } catch (e, stack) {
      AppLogger.e(
        'No se pudieron leer las versiones de llave NFC pendientes',
        error: e,
        stackTrace: stack,
      );
      return <Map<String, Object?>>[];
    }
  }

  Future<void> markNfcKeyVersionsSynced(List<String> deviceUids) async {
    if (deviceUids.isEmpty) return;
    try {
      final db = await _database;
      if (db == null) {
        await _withWebLock(() async {
          for (final String uid in deviceUids) {
            final rows = await _webAllKeyVersionRows();
            for (final r in rows) {
              if (r['device_uid'] == uid) {
                await _webPutKeyVersionRow(uid, <String, Object?>{
                  ...r,
                  'is_synced': 1,
                });
              }
            }
          }
        });
        return;
      }
      await db.update(
        _keyVersionTable,
        <String, Object?>{'is_synced': 1},
        where:
            'device_uid IN (${List<String>.filled(deviceUids.length, '?').join(',')})',
        whereArgs: deviceUids,
      );
    } catch (e, stack) {
      AppLogger.e(
        'No se pudieron marcar como sincronizadas las versiones de llave NFC',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Stores the sizes of a chip write until the next sync reports them.
  ///
  /// The web build writes no chips, so it stores nothing. Never throws: a lost
  /// metric delays a decision, it must not fail the write that produced it.
  Future<void> recordNfcWriteMetric(NfcWriteMetric metric) async {
    try {
      final db = await _database;
      if (db == null) return;
      await db.insert(_writeMetricTable, metric.toRow());
      // Bound the table for a device that never syncs: keep the newest rows.
      await db.rawDelete(
        'DELETE FROM $_writeMetricTable WHERE id NOT IN '
        '(SELECT id FROM $_writeMetricTable ORDER BY id DESC LIMIT ?)',
        <Object?>[maxPendingNfcWriteMetrics],
      );
    } catch (e, stack) {
      AppLogger.e(
        'No se pudo registrar la métrica de escritura NFC',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Write metrics not yet reported, oldest first.
  Future<List<Map<String, Object?>>> pendingNfcWriteMetrics() async {
    try {
      final db = await _database;
      if (db == null) return <Map<String, Object?>>[];
      return await db.query(_writeMetricTable, orderBy: 'id ASC');
    } catch (e, stack) {
      AppLogger.e(
        'No se pudieron leer las métricas de escritura NFC pendientes',
        error: e,
        stackTrace: stack,
      );
      return <Map<String, Object?>>[];
    }
  }

  /// Deletes the write metrics the server accepted. Nothing of them is needed
  /// on the device afterwards.
  Future<void> deleteNfcWriteMetrics(List<int> ids) async {
    if (ids.isEmpty) return;
    try {
      final db = await _database;
      if (db == null) return;
      await db.delete(
        _writeMetricTable,
        where: 'id IN (${List<String>.filled(ids.length, '?').join(',')})',
        whereArgs: ids,
      );
    } catch (e, stack) {
      AppLogger.e(
        'No se pudieron borrar las métricas de escritura NFC reportadas',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> logEmergencyAccess({
    required String patientUid,
    String? patientName,
    String? userId,
    String reason = 'guardian_absent_offline',
    String? ownerUserId,
    String? organizationId,
  }) async {
    final row = <String, Object?>{
      'client_event_id': const Uuid().v4(),
      'patient_uid': patientUid,
      'patient_name': patientName == null
          ? null
          : await _encryptAuditPayload(patientName),
      'user_id': userId == null ? null : await _encryptAuditPayload(userId),
      'reason': reason,
      'occurred_at': toIso8601WithOffset(DateTime.now()),
      'is_synced': 0,
      'owner_user_id': ownerUserId,
      'organization_id': organizationId,
    };
    try {
      final db = await _database;
      if (db == null) {
        await _withWebLock(() async {
          final id = _newWebLocalId();
          await _webPutLogRow(id, <String, Object?>{...row, 'id': id});
        });
        return;
      }
      await db.insert(_emergencyLogTable, row);
    } catch (e, stack) {
      AppLogger.e(
        'Error guardando registro de emergencia local',
        error: e,
        stackTrace: stack,
      );
      rethrow;
    }
  }

  Future<List<Map<String, Object?>>> pendingEmergencyAccessLogs({
    String? ownerUserId,
  }) async {
    final db = await _database;
    final rows = db == null
        ? (await _webAllLogRows())
              .where(
                (Map<String, Object?> r) =>
                    (r['is_synced'] as num?)?.toInt() == 0 &&
                    (ownerUserId == null ||
                        r['owner_user_id'] == null ||
                        r['owner_user_id'] == ownerUserId),
              )
              .toList()
        : await db.query(
            _emergencyLogTable,
            where: ownerUserId != null
                ? 'is_synced = 0 AND (owner_user_id = ? OR owner_user_id IS NULL)'
                : 'is_synced = 0',
            whereArgs: ownerUserId != null ? [ownerUserId] : null,
          );

    final out = <Map<String, Object?>>[];
    for (final r in rows) {
      final mutable = Map<String, Object?>.from(r);
      final int? id = (mutable['id'] as num?)?.toInt();
      final uId = mutable['user_id'] as String?;
      if (uId != null && uId.isNotEmpty) {
        final decryptedUserId = await _decryptAuditPayload(uId);
        if (decryptedUserId == '[CORRUPTED_KEY_MISSING]') {
          continue;
        }
        mutable['user_id'] = decryptedUserId;
      }
      if (ownerUserId != null && mutable['owner_user_id'] == null) {
        final actor = mutable['user_id'] as String?;
        if (actor != null && actor.isNotEmpty && actor != ownerUserId) {
          continue;
        }
        await _adoptEmergencyLog(id, ownerUserId);
        mutable['owner_user_id'] = ownerUserId;
      }
      final existingCid = mutable['client_event_id'] as String?;
      if (existingCid == null || existingCid.isEmpty) {
        final cid = const Uuid().v4();
        mutable['client_event_id'] = cid;
        await _persistEmergencyClientEventId(id, cid);
      }
      final name = mutable['patient_name'] as String?;
      if (name != null && name.isNotEmpty) {
        final decryptedName = await _decryptAuditPayload(name);
        if (decryptedName == '[CORRUPTED_KEY_MISSING]') {
          continue;
        }
        mutable['patient_name'] = decryptedName;
      }
      out.add(mutable);
    }
    return out;
  }

  Future<void> _adoptEmergencyLog(int? id, String ownerUserId) async {
    if (id == null) return;
    if (_isWeb) {
      await _withWebLock(() async {
        final row = await _webGetLogRow(id);
        if (row == null || row['owner_user_id'] != null) return;
        row['owner_user_id'] = ownerUserId;
        await _webPutLogRow(id, row);
      });
      return;
    }
    final db = await _database;
    await db?.update(
      _emergencyLogTable,
      <String, Object?>{'owner_user_id': ownerUserId},
      where: 'id = ? AND owner_user_id IS NULL',
      whereArgs: [id],
    );
  }

  Future<void> _persistEmergencyClientEventId(int? id, String cid) async {
    if (id == null) return;
    if (_isWeb) {
      await _withWebLock(() async {
        final row = await _webGetLogRow(id);
        if (row == null) return;
        row['client_event_id'] = cid;
        await _webPutLogRow(id, row);
      });
      return;
    }
    final db = await _database;
    await db?.update(
      _emergencyLogTable,
      <String, Object?>{'client_event_id': cid},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> markEmergencyLogsSynced(List<int> ids) async {
    if (ids.isEmpty) return;
    if (_isWeb) {
      await _withWebLock(() async {
        for (final id in ids) {
          final row = await _webGetLogRow(id);
          if (row == null) continue;
          row['is_synced'] = 1;
          await _webPutLogRow(id, row);
        }
      });
      return;
    }
    final db = await _database;
    final placeholders = List<String>.filled(ids.length, '?').join(',');
    await db!.update(
      _emergencyLogTable,
      <String, Object?>{'is_synced': 1},
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }

  Future<void> markEmergencyLogsInvalid(List<int> ids) async {
    if (ids.isEmpty) return;
    if (_isWeb) {
      await _withWebLock(() async {
        for (final id in ids) {
          final row = await _webGetLogRow(id);
          if (row == null) continue;
          row['is_synced'] = -1;
          await _webPutLogRow(id, row);
        }
      });
      return;
    }
    final db = await _database;
    final placeholders = List<String>.filled(ids.length, '?').join(',');
    await db!.update(
      _emergencyLogTable,
      <String, Object?>{'is_synced': -1},
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }

  // ── Save ──────────────────────────────────────────────────────────────────
  final Map<String, Future<void>> _patientSaveQueues = <String, Future<void>>{};

  Future<void> savePatient(
    PatientFullRecord record, {
    required String? ownerUserId,
    String? organizationId,
    String? retiredDeviceReason,
    bool isSynced = false,
  }) {
    final String patientId = record.patientId;

    final Future<void> previous =
        _patientSaveQueues[patientId] ?? Future<void>.value();
    final Completer<void> ticket = Completer<void>();
    _patientSaveQueues[patientId] = ticket.future;

    return _runQueuedSave(
      previous: previous,
      ticket: ticket,
      patientId: patientId,
      record: record,
      ownerUserId: ownerUserId,
      organizationId: organizationId,
      retiredDeviceReason: retiredDeviceReason,
      isSynced: isSynced,
    );
  }

  Future<void> _runQueuedSave({
    required Future<void> previous,
    required Completer<void> ticket,
    required String patientId,
    required PatientFullRecord record,
    String? ownerUserId,
    String? organizationId,
    String? retiredDeviceReason,
    bool isSynced = false,
  }) async {
    await previous.catchError((_) {});
    try {
      await _savePatientNow(
        record,
        ownerUserId: ownerUserId,
        organizationId: organizationId,
        retiredDeviceReason: retiredDeviceReason,
        isSynced: isSynced,
      );
    } finally {
      ticket.complete();
      if (identical(_patientSaveQueues[patientId], ticket.future)) {
        await _patientSaveQueues.remove(patientId);
      }
    }
  }

  Future<void> _savePatientNow(
    PatientFullRecord record, {
    String? ownerUserId,
    String? organizationId,
    String? retiredDeviceReason,
    bool isSynced = false,
  }) async {
    String encryptedJson = await _encryptPayload(jsonEncode(record.toJson()));

    String createdAt = DateTime.now().toIso8601String();
    int revision = 0;

    final maskedNameStr = _maskName(record.patientInfo.fullName);

    if (_isWeb) {
      await _withWebLock(() async {
        final previous = await _webGetPatient(record.patientId);
        final String? effectiveOwner =
            ownerUserId ?? previous?['owner_user_id'] as String?;
        if (effectiveOwner == null || effectiveOwner.trim().isEmpty) {
          AppLogger.e(
            'savePatient(${record.patientId}) bloqueado: ownerUserId está vacío o es nulo',
          );
          throw ArgumentError(
            'No se puede guardar un paciente sin un ownerUserId válido.',
          );
        }
        if (previous != null) {
          encryptedJson =
              await _joinedWithPending(record, previous, effectiveOwner) ??
              encryptedJson;
          createdAt = previous['created_at'] as String;
          revision = ((previous['revision'] as int?) ?? 0) + 1;
        }
        final row = <String, dynamic>{
          'patient_id': record.patientId,
          'device_uid': record.deviceUid,
          'patient_name': maskedNameStr,
          'record_json': encryptedJson,
          'is_synced': isSynced ? 1 : 0,
          'sync_error': null,
          'sync_error_code': null,
          'attempts': 0,
          'created_at': createdAt,
          'synced_at': isSynced ? DateTime.now().toIso8601String() : null,
          'revision': revision,
          'owner_user_id': effectiveOwner,
          'organization_id': organizationId ?? previous?['organization_id'],
          'pending_retired_reason':
              retiredDeviceReason ?? previous?['pending_retired_reason'],
        };
        await _webPutPatient(record.patientId, row);
      });
      return;
    }

    final db = await _database;

    await db!.transaction((txn) async {
      final existing = await txn.query(
        _table,
        columns: [
          'created_at',
          'revision',
          'owner_user_id',
          'organization_id',
          'pending_retired_reason',
          'is_synced',
          'record_json',
        ],
        where: 'patient_id = ?',
        whereArgs: [record.patientId],
        limit: 1,
      );

      String? prevOwner = ownerUserId;
      String? prevOrg = organizationId;
      String? reason = retiredDeviceReason;

      if (existing.isNotEmpty) {
        final prevCreatedAt = existing.first['created_at'] as String?;
        if (prevCreatedAt != null) createdAt = prevCreatedAt;
        revision = ((existing.first['revision'] as int?) ?? 0) + 1;
        prevOwner ??= existing.first['owner_user_id'] as String?;
        prevOrg ??= existing.first['organization_id'] as String?;
        reason ??= existing.first['pending_retired_reason'] as String?;
      }

      if (prevOwner == null || prevOwner.trim().isEmpty) {
        AppLogger.e(
          'savePatient(${record.patientId}) bloqueado: ownerUserId está vacío o es nulo',
        );
        throw ArgumentError(
          'No se puede guardar un paciente sin un ownerUserId válido.',
        );
      }

      if (existing.isNotEmpty) {
        encryptedJson =
            await _joinedWithPending(record, existing.first, prevOwner) ??
            encryptedJson;
      }

      final row = <String, dynamic>{
        'patient_id': record.patientId,
        'device_uid': record.deviceUid,
        'patient_name': maskedNameStr,
        'record_json': encryptedJson,
        'is_synced': isSynced ? 1 : 0,
        'sync_error': null,
        'sync_error_code': null,
        'created_at': createdAt,
        'synced_at': isSynced ? DateTime.now().toIso8601String() : null,
        'revision': revision,
        'owner_user_id': prevOwner,
        'organization_id': prevOrg,
        'pending_retired_reason': reason,
      };

      await txn.insert(
        _table,
        row,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  /// The encrypted record to store in place of the pending row [previous]:
  /// [record] with the visits, vaccines and signed consent only the row holds.
  /// Null when there is nothing to add.
  ///
  /// Throws [PendingOfAnotherUserException] when the row waits for someone
  /// else.
  Future<String?> _joinedWithPending(
    PatientFullRecord record,
    Map<String, Object?> previous,
    String ownerUserId,
  ) async {
    if (previous['is_synced'] == 1) return null;
    final String previousOwner =
        (previous['owner_user_id'] as String?)?.trim() ?? '';
    if (previousOwner.isNotEmpty && previousOwner != ownerUserId) {
      throw PendingOfAnotherUserException(record.patientId);
    }
    final PatientFullRecord pending;
    try {
      pending = PatientFullRecord.fromJson(
        jsonDecode(await _decryptPayload(previous['record_json'] as String))
            as Map<String, dynamic>,
      );
    } catch (e, stack) {
      // Unreadable, so there is nothing to keep: the new record is saved.
      AppLogger.e(
        'Fila pendiente ilegible para ${record.patientId}',
        error: e,
        stackTrace: stack,
      );
      return null;
    }
    final PatientFullRecord joined = withPendingData(record, pending);
    if (identical(joined, record)) return null;
    return _encryptPayload(jsonEncode(joined.toJson()));
  }

  // ── Query ─────────────────────────────────────────────────────────────────

  /// The row waiting to be sent for a patient, whoever saved it (see
  /// [LocalPatientEntry.isOfAnotherUser]).
  ///
  /// By [patientId] when there is one. By [deviceUid] only without it, as when
  /// the record comes from a patient device: a device can pass on to another
  /// patient, so it never overrides the id.
  Future<LocalPatientEntry?> pendingFor({
    String? patientId,
    String? deviceUid,
  }) async {
    final String id = (patientId ?? '').trim();
    final String uid = normalizeNfcUid(deviceUid ?? '');
    if (id.isEmpty && uid.isEmpty) return null;
    bool matches(Map<String, Object?> r) => id.isNotEmpty
        ? r['patient_id'] == id
        : normalizeNfcUid(r['device_uid'] as String? ?? '') == uid;

    Map<String, Object?>? row;
    if (_isWeb) {
      row = (await _webAllPatients())
          .where((r) => r['is_synced'] == 0 && matches(r))
          .firstOrNull;
    } else {
      final db = await _database;
      final keys = await db!.query(
        _table,
        columns: <String>['patient_id', 'device_uid'],
        where: 'is_synced = 0',
        orderBy: 'created_at DESC',
      );
      final Object? found = keys.where(matches).firstOrNull?['patient_id'];
      if (found == null) return null;
      row = (await db.query(
        _table,
        where: 'patient_id = ? AND is_synced = 0',
        whereArgs: <Object>[found],
        limit: 1,
      )).firstOrNull;
    }
    if (row == null) return null;
    String json;
    try {
      json = await _decryptPayload(row['record_json'] as String);
    } catch (e, stack) {
      AppLogger.e(
        'Fallo al descifrar la fila de ${row['patient_id']}',
        error: e,
        stackTrace: stack,
      );
      json = '';
    }
    return LocalPatientEntry.fromRow(<String, dynamic>{
      ...row,
      'record_json': json,
    });
  }

  Future<List<LocalPatientEntry>> getUnsyncedRecords({
    String? ownerUserId,
  }) async {
    if (_isWeb) {
      final entries = <LocalPatientEntry>[];
      final store = await _webAllPatients();
      for (final r in store.where(
        (r) =>
            (r['is_synced'] as int) == 0 &&
            (ownerUserId == null ||
                r['owner_user_id'] == null ||
                r['owner_user_id'] == ownerUserId),
      )) {
        try {
          final decryptedJson = await _decryptPayload(
            r['record_json'] as String,
          );
          final row = Map<String, dynamic>.from(r);
          row['record_json'] = decryptedJson;
          entries.add(LocalPatientEntry.fromRow(row));
        } catch (e, stack) {
          AppLogger.e(
            'Fallo al descifrar fila web para ${r['patient_id']}',
            error: e,
            stackTrace: stack,
          );
        }
      }
      return entries..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }

    final db = await _database;
    final String whereClause = ownerUserId != null
        ? 'is_synced = 0 AND (owner_user_id = ? OR owner_user_id IS NULL)'
        : 'is_synced = 0';
    final List<Object> whereArgs = ownerUserId != null ? [ownerUserId] : [];

    final rows = await db!.query(
      _table,
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'created_at ASC',
    );

    final entries = <LocalPatientEntry>[];
    for (final row in rows) {
      try {
        final mutableRow = Map<String, dynamic>.from(row);
        mutableRow['record_json'] = await _decryptPayload(
          row['record_json'] as String,
        );
        entries.add(LocalPatientEntry.fromRow(mutableRow));
      } catch (e, stack) {
        AppLogger.e(
          'Fallo al descifrar fila SQLite para ${row['patient_id']}',
          error: e,
          stackTrace: stack,
        );
      }
    }
    return entries;
  }

  Future<List<LocalPatientEntry>> getAllRecords({String? ownerUserId}) async {
    if (_isWeb) {
      final entries = <LocalPatientEntry>[];
      final store = await _webAllPatients();
      for (final r in store.where(
        (r) =>
            ownerUserId == null ||
            r['owner_user_id'] == null ||
            r['owner_user_id'] == ownerUserId,
      )) {
        try {
          final decryptedJson = await _decryptPayload(
            r['record_json'] as String,
          );
          final row = Map<String, dynamic>.from(r);
          row['record_json'] = decryptedJson;
          entries.add(LocalPatientEntry.fromRow(row));
        } catch (e, stack) {
          AppLogger.e(
            'Fallo al descifrar fila web para ${r['patient_id']}',
            error: e,
            stackTrace: stack,
          );
        }
      }
      return entries..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }

    final db = await _database;
    final String? whereClause = ownerUserId != null
        ? 'owner_user_id = ? OR owner_user_id IS NULL'
        : null;
    final List<Object>? whereArgs = ownerUserId != null ? [ownerUserId] : null;

    final rows = await db!.query(
      _table,
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'created_at DESC',
    );

    final entries = <LocalPatientEntry>[];
    for (final row in rows) {
      try {
        final mutableRow = Map<String, dynamic>.from(row);
        mutableRow['record_json'] = await _decryptPayload(
          row['record_json'] as String,
        );
        entries.add(LocalPatientEntry.fromRow(mutableRow));
      } catch (e, stack) {
        AppLogger.e(
          'Fallo al descifrar fila SQLite para ${row['patient_id']}',
          error: e,
          stackTrace: stack,
        );
      }
    }
    return entries;
  }

  Future<int> getUnsyncedCount({String? ownerUserId}) async {
    if (_isWeb) {
      final records = await getUnsyncedRecords(ownerUserId: ownerUserId);
      return records.length;
    }
    final db = await _database;
    final String sql = ownerUserId != null
        ? 'SELECT COUNT(*) as cnt FROM $_table WHERE is_synced = 0 AND (owner_user_id = ? OR owner_user_id IS NULL)'
        : 'SELECT COUNT(*) as cnt FROM $_table WHERE is_synced = 0';
    final List<Object> args = ownerUserId != null ? [ownerUserId] : [];

    final result = await db!.rawQuery(sql, args);
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<int> getUnsyncedEmergencyLogCount({String? ownerUserId}) async {
    if (_isWeb) {
      final logs = await _webAllLogRows();
      return logs
          .where(
            (r) =>
                ((r['is_synced'] as num?)?.toInt() ?? 0) == 0 &&
                (ownerUserId == null ||
                    r['owner_user_id'] == null ||
                    r['owner_user_id'] == ownerUserId),
          )
          .length;
    }
    final db = await _database;
    final result = await db!.rawQuery(
      ownerUserId != null
          ? 'SELECT COUNT(*) as cnt FROM $_emergencyLogTable '
                'WHERE is_synced = 0 AND (owner_user_id = ? OR owner_user_id IS NULL)'
          : 'SELECT COUNT(*) as cnt FROM $_emergencyLogTable WHERE is_synced = 0',
      ownerUserId != null ? [ownerUserId] : [],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<int> getRetryablePendingCount({String? ownerUserId}) async {
    if (_isWeb) {
      final store = await _webAllPatients();
      return store.where((r) {
        if ((r['is_synced'] as int) != 0) return false;
        if (ownerUserId != null &&
            r['owner_user_id'] != null &&
            r['owner_user_id'] != ownerUserId) {
          return false;
        }
        final code = r['sync_error_code'] as int?;
        return code == null || !kPermanentSyncErrorCodes.contains(code);
      }).length;
    }
    final db = await _database;
    final String sql = ownerUserId != null
        ? 'SELECT COUNT(*) as cnt FROM $_table WHERE is_synced = 0 '
              'AND (owner_user_id = ? OR owner_user_id IS NULL) '
              'AND (sync_error_code IS NULL OR sync_error_code NOT IN ($_permanentCodesSql))'
        : 'SELECT COUNT(*) as cnt FROM $_table WHERE is_synced = 0 '
              'AND (sync_error_code IS NULL OR sync_error_code NOT IN ($_permanentCodesSql))';
    final List<Object> args = ownerUserId != null ? [ownerUserId] : [];

    final result = await db!.rawQuery(sql, args);
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<int> getBlockedCount({String? ownerUserId}) async {
    if (_isWeb) {
      final store = await _webAllPatients();
      return store.where((r) {
        if ((r['is_synced'] as int) != 0) return false;
        if (ownerUserId != null &&
            r['owner_user_id'] != null &&
            r['owner_user_id'] != ownerUserId) {
          return false;
        }
        final code = r['sync_error_code'] as int?;
        return code != null && kPermanentSyncErrorCodes.contains(code);
      }).length;
    }
    final db = await _database;
    final String sql = ownerUserId != null
        ? 'SELECT COUNT(*) as cnt FROM $_table WHERE is_synced = 0 '
              'AND (owner_user_id = ? OR owner_user_id IS NULL) '
              'AND sync_error_code IN ($_permanentCodesSql)'
        : 'SELECT COUNT(*) as cnt FROM $_table WHERE is_synced = 0 '
              'AND sync_error_code IN ($_permanentCodesSql)';
    final List<Object> args = ownerUserId != null ? [ownerUserId] : [];

    final result = await db!.rawQuery(sql, args);
    return Sqflite.firstIntValue(result) ?? 0;
  }

  // ── Sync lifecycle ────────────────────────────────────────────────────────

  Future<void> markSynced(
    String patientId, {
    String? createdAt,
    String? recordJson,
    int? revision,
  }) async {
    if (_isWeb) {
      await _withWebLock(() async {
        final current = await _webGetPatient(patientId);
        if (current == null) return;
        if (revision != null &&
            ((current['revision'] as int?) ?? 0) != revision) {
          return;
        }
        await _webDeletePatient(patientId);
      });
      return;
    }
    final db = await _database;

    if (revision != null) {
      await db!.delete(
        _table,
        where: 'patient_id = ? AND revision = ?',
        whereArgs: <Object>[patientId, revision],
      );
    } else if (createdAt != null) {
      await db!.delete(
        _table,
        where: 'patient_id = ? AND created_at = ?',
        whereArgs: <Object>[patientId, createdAt],
      );
    } else {
      await db!.delete(
        _table,
        where: 'patient_id = ?',
        whereArgs: <String>[patientId],
      );
    }
  }

  Future<void> markSyncError(
    String patientId,
    String error, {
    int? statusCode,
    int? revision,
  }) async {
    if (_isWeb) {
      await _withWebLock(() async {
        final current = await _webGetPatient(patientId);
        if (current == null) return;
        if (revision != null &&
            ((current['revision'] as int?) ?? 0) != revision) {
          return;
        }
        final currentAttempts = (current['attempts'] as int?) ?? 0;
        final updated = <String, dynamic>{
          ...current,
          'sync_error': error,
          'sync_error_code': statusCode,
          'attempts': currentAttempts + 1,
        };
        await _webPutPatient(patientId, updated);
      });
      return;
    }
    final db = await _database;
    if (revision != null) {
      await db!.rawUpdate(
        'UPDATE $_table SET sync_error = ?, sync_error_code = ?, attempts = attempts + 1 '
        'WHERE patient_id = ? AND revision = ?',
        <Object?>[error, statusCode, patientId, revision],
      );
    } else {
      await db!.rawUpdate(
        'UPDATE $_table SET sync_error = ?, sync_error_code = ?, attempts = attempts + 1 '
        'WHERE patient_id = ?',
        <Object?>[error, statusCode, patientId],
      );
    }
  }

  /// Moves a pending row the server already saved onto the version it was
  /// saved as, so its retry is not taken for an old copy.
  ///
  /// Only while the row still holds [revision], that is, exactly what was
  /// sent: a later edit keeps its own base.
  Future<void> rebasePending(
    String patientId, {
    required int revision,
    required int recordVersion,
  }) async {
    Future<String> withVersion(String cipher) async {
      final Map<String, dynamic> record =
          jsonDecode(await _decryptPayload(cipher)) as Map<String, dynamic>;
      record['baseVersion'] = recordVersion;
      return _encryptPayload(jsonEncode(record));
    }

    if (_isWeb) {
      await _withWebLock(() async {
        final current = await _webGetPatient(patientId);
        if (current == null ||
            ((current['revision'] as int?) ?? 0) != revision) {
          return;
        }
        await _webPutPatient(patientId, <String, dynamic>{
          ...current,
          'record_json': await withVersion(current['record_json'] as String),
        });
      });
      return;
    }
    final db = await _database;
    final rows = await db!.query(
      _table,
      columns: <String>['record_json'],
      where: 'patient_id = ? AND revision = ?',
      whereArgs: <Object>[patientId, revision],
      limit: 1,
    );
    if (rows.isEmpty) return;
    await db.update(
      _table,
      <String, Object?>{
        'record_json': await withVersion(rows.first['record_json'] as String),
      },
      where: 'patient_id = ? AND revision = ?',
      whereArgs: <Object>[patientId, revision],
    );
  }

  Future<void> deleteRecord(String patientId) async {
    if (_isWeb) {
      await _withWebLock(() async {
        await _webDeletePatient(patientId);
      });
      return;
    }
    final db = await _database;
    await db!.delete(
      _table,
      where: 'patient_id = ?',
      whereArgs: <String>[patientId],
    );
  }

  // ── NFC chip status (backup staleness) ────────────────────────────────────

  Future<NfcChipStatus?> getChipStatus(String patientId) async {
    if (patientId.isEmpty) return null;
    if (_isWeb) {
      final r = await _webGetChipRow(patientId);
      return r == null ? null : NfcChipStatus.fromRow(r);
    }
    final db = await _database;
    final rows = await db!.query(
      _chipStatusTable,
      where: 'patient_id = ?',
      whereArgs: <String>[patientId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return NfcChipStatus.fromRow(rows.first);
  }

  Future<void> markChipsDirty(
    String patientId, {
    bool patient = false,
    bool guardian = false,
  }) async {
    if (patientId.isEmpty || (!patient && !guardian)) return;
    final current =
        (await getChipStatus(patientId)) ?? NfcChipStatus.clean(patientId);
    await _upsertChipStatus(
      current.markDirty(patient: patient, guardian: guardian),
    );
  }

  Future<void> clearChipsDirty(
    String patientId, {
    bool patient = false,
    bool guardian = false,
  }) async {
    if (patientId.isEmpty) return;
    final current = await getChipStatus(patientId);
    if (current == null) return;
    final updated = current.clearDirty(patient: patient, guardian: guardian);
    if (!updated.anyDirty) {
      await _deleteChipStatus(patientId);
    } else {
      await _upsertChipStatus(updated);
    }
  }

  Future<void> _upsertChipStatus(NfcChipStatus status) async {
    final row = status.toRow()
      ..['updated_at'] = DateTime.now().toIso8601String();
    if (_isWeb) {
      await _withWebLock(() async {
        await _webPutChipRow(status.patientId, row);
      });
      return;
    }
    final db = await _database;
    await db!.insert(
      _chipStatusTable,
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> _deleteChipStatus(String patientId) async {
    if (_isWeb) {
      await _withWebLock(() async {
        await _webDeleteChipRow(patientId);
      });
      return;
    }
    final db = await _database;
    await db!.delete(
      _chipStatusTable,
      where: 'patient_id = ?',
      whereArgs: <String>[patientId],
    );
  }

  // ── Sync notices ──────────────────────────────────────────────────────────

  /// Keeps what the server did not apply on a sync it accepted, until the
  /// user dismisses it. One notice per patient: a later sync adds its codes.
  ///
  /// The sync itself already succeeded, so a failure here is only logged.
  Future<void> addSyncNotice({
    required String patientId,
    required String patientName,
    required List<String> codes,
    String? ownerUserId,
  }) async {
    if (patientId.isEmpty || codes.isEmpty) return;

    Map<String, Object?> row(Map<String, Object?>? previous) =>
        <String, Object?>{
          'patient_id': patientId,
          'patient_name': _maskName(patientName),
          'codes': jsonEncode(
            <String>{
              ...SyncNotice.decodeCodes(previous?['codes']),
              ...codes,
            }.toList(),
          ),
          'owner_user_id': ownerUserId ?? previous?['owner_user_id'],
          'created_at': DateTime.now().toUtc().toIso8601String(),
        };

    try {
      final db = await _database;
      if (db == null) {
        await _withWebLock(() async {
          final String key = '$_webNoticePrefix$patientId';
          final Map<String, dynamic>? previous = await _webReadJsonRecord(key);
          await _webSet(key, jsonEncode(row(previous)));
        });
        return;
      }
      await db.transaction((txn) async {
        final previous = await txn.query(
          _syncNoticeTable,
          where: 'patient_id = ?',
          whereArgs: <String>[patientId],
          limit: 1,
        );
        await txn.insert(
          _syncNoticeTable,
          row(previous.isEmpty ? null : previous.first),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      });
    } catch (e, stack) {
      AppLogger.e(
        'No se pudo guardar el aviso de sincronización',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Notices not dismissed yet, newest first.
  Future<List<SyncNotice>> getSyncNotices({String? ownerUserId}) async {
    try {
      final db = await _database;
      final List<Map<String, Object?>> rows;
      if (db == null) {
        await _ensureWebMigrated();
        rows = <Map<String, Object?>>[];
        for (final e in await _webList(_webNoticePrefix)) {
          if (e.key.contains('::quarantine::')) continue;
          try {
            rows.add(Map<String, Object?>.from(jsonDecode(e.value) as Map));
          } catch (_) {}
        }
      } else {
        rows = await db.query(_syncNoticeTable);
      }
      return rows
          .where(
            (Map<String, Object?> r) =>
                ownerUserId == null ||
                r['owner_user_id'] == null ||
                r['owner_user_id'] == ownerUserId,
          )
          .map(SyncNotice.fromRow)
          .toList()
        ..sort(
          (SyncNotice a, SyncNotice b) => b.createdAt.compareTo(a.createdAt),
        );
    } catch (e, stack) {
      AppLogger.e(
        'No se pudieron leer los avisos de sincronización',
        error: e,
        stackTrace: stack,
      );
      return const <SyncNotice>[];
    }
  }

  Future<void> dismissSyncNotice(String patientId) async {
    try {
      final db = await _database;
      if (db == null) {
        await _withWebLock(() => _webRemove('$_webNoticePrefix$patientId'));
        return;
      }
      await db.delete(
        _syncNoticeTable,
        where: 'patient_id = ?',
        whereArgs: <String>[patientId],
      );
    } catch (e, stack) {
      AppLogger.e(
        'No se pudo descartar el aviso de sincronización',
        error: e,
        stackTrace: stack,
      );
    }
  }

  // ── Retired devices ───────────────────────────────────────────────────────
  //
  // Hashes of the patient and guardian devices the server retired (see
  // retiredDeviceHash), so a retired device is refused offline too. They
  // belong to no user: clearAll() keeps them.

  /// Stores [hashes] from the server and, with them, the [serverTime] to send
  /// back as `since` next time. Invalid entries are skipped.
  Future<void> addRetiredDeviceHashes(
    Iterable<String> hashes, {
    String? serverTime,
  }) async {
    final List<String> valid = hashes.where(isRetiredDeviceHash).toList();
    final db = await _database;
    if (db == null) {
      await _withWebLock(() async {
        await _ensureWebMigrated();
        for (final String hash in valid) {
          await _webSet('$_webRetiredPrefix$hash', '1');
        }
        if (serverTime != null && serverTime.isNotEmpty) {
          await _webSet(_webRetiredCursorKey, serverTime);
        }
      });
      return;
    }
    await db.transaction((txn) async {
      final Batch batch = txn.batch();
      for (final String hash in valid) {
        batch.insert(_retiredDeviceTable, <String, Object?>{
          'uid_hash': hash,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      if (serverTime != null && serverTime.isNotEmpty) {
        batch.insert(_retiredCursorTable, <String, Object?>{
          'id': 1,
          'server_time': serverTime,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  /// Records devices this phone knows were retired (a 410 from the server, a
  /// reassignment made here) before the next sync brings them.
  Future<void> markDevicesRetired(Iterable<String> uids) async {
    try {
      await addRetiredDeviceHashes(
        uids.map(retiredDeviceHash).whereType<String>(),
      );
    } catch (e, stack) {
      AppLogger.e(
        'No se pudo guardar el dispositivo retirado',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Whether [uid] is a retired device. On a storage error the answer is
  /// false: care is not blocked by a local failure.
  Future<bool> isDeviceRetired(String uid) async {
    final String? hash = retiredDeviceHash(uid);
    if (hash == null) return false;
    try {
      final db = await _database;
      if (db == null) {
        await _ensureWebMigrated();
        return await _webGet('$_webRetiredPrefix$hash') != null;
      }
      final rows = await db.query(
        _retiredDeviceTable,
        where: 'uid_hash = ?',
        whereArgs: <String>[hash],
        limit: 1,
      );
      return rows.isNotEmpty;
    } catch (e, stack) {
      AppLogger.e(
        'No se pudo consultar la lista de dispositivos retirados',
        error: e,
        stackTrace: stack,
      );
      return false;
    }
  }

  /// `server_time` of the last list downloaded; null if it never was.
  Future<String?> retiredDevicesSyncedAt() async {
    try {
      final db = await _database;
      if (db == null) {
        await _ensureWebMigrated();
        return await _webGet(_webRetiredCursorKey);
      }
      final rows = await db.query(_retiredCursorTable, limit: 1);
      return rows.isEmpty ? null : rows.first['server_time'] as String?;
    } catch (e, stack) {
      AppLogger.e(
        'No se pudo leer la fecha de la lista de dispositivos retirados',
        error: e,
        stackTrace: stack,
      );
      return null;
    }
  }

  Future<void> clearAll({String? ownerUserId}) async {
    if (_isWeb) {
      await _withWebLock(() async {
        if (ownerUserId == null) {
          await _webDeleteByPrefix(_webPatientPrefix);
          await _webDeleteByPrefix(_webChipPrefix);
          await _webDeleteByPrefix(_webNoticePrefix);
          await _webRemove(_webStoreKey);
          await _webRemove(_webChipKey);
        } else {
          final allPatients = await _webAllPatients();
          for (final row in allPatients) {
            final bool isSynced = (row['is_synced'] as num?)?.toInt() == 1;
            final bool isOwner = row['owner_user_id'] == ownerUserId;
            if (!isSynced && !isOwner) continue;
            final pid = row['patient_id'] as String?;
            if (pid != null && pid.isNotEmpty) {
              await _webDeletePatient(pid);
            }
          }
          for (final e in await _webList(_webNoticePrefix)) {
            if (e.key.contains('::quarantine::')) continue;
            try {
              final row = jsonDecode(e.value) as Map<String, dynamic>;
              if (row['owner_user_id'] == ownerUserId) {
                await _webRemove(e.key);
              }
            } catch (_) {}
          }
        }

        final allKeyVersions = await _webAllKeyVersionRows();
        for (final row in allKeyVersions) {
          final isSynced =
              row['is_synced'] == 1 ||
              row['is_synced'] == '1' ||
              (row['is_synced'] as num?)?.toInt() == 1;
          if (!isSynced) continue;
          final uid = row['device_uid'] as String?;
          if (uid != null && uid.isNotEmpty) {
            await _webRemove('$_webKeyVersionPrefix$uid');
          }
        }

        final allLogs = await _webAllLogRows();
        for (final row in allLogs) {
          final isSynced =
              row['is_synced'] == 1 ||
              row['is_synced'] == '1' ||
              (row['is_synced'] as num?)?.toInt() == 1;
          if (!isSynced) continue;
          if (ownerUserId != null && row['owner_user_id'] != ownerUserId) {
            continue;
          }
          final id = (row['id'] as num?)?.toInt();
          if (id != null) {
            await _webRemove('$_webLogPrefix$id');
          }
        }
      });
      return;
    }

    final db = await _database;
    if (ownerUserId != null) {
      await db!.delete(
        _table,
        where: 'is_synced = 1 OR owner_user_id = ?',
        whereArgs: <Object>[ownerUserId],
      );
      await db.delete(
        _syncNoticeTable,
        where: 'owner_user_id = ?',
        whereArgs: <Object>[ownerUserId],
      );
      await db.delete(
        _emergencyLogTable,
        where: 'is_synced = 1 AND owner_user_id = ?',
        whereArgs: <Object>[ownerUserId],
      );
      await db.delete(_keyVersionTable, where: 'is_synced = 1');
      return;
    }

    await db!.delete(_table);
    await db.delete(_chipStatusTable);
    await db.delete(_syncNoticeTable);
    await db.delete(_emergencyLogTable, where: 'is_synced = 1');
    await db.delete(_keyVersionTable, where: 'is_synced = 1');
  }
}

/// What the server kept as it had it on a sync it accepted, waiting for the
/// user to read it (see [LocalDatabase.addSyncNotice]).
class SyncNotice {
  const SyncNotice({
    required this.patientId,
    required this.patientName,
    required this.codes,
    required this.createdAt,
  });

  factory SyncNotice.fromRow(Map<String, Object?> row) => SyncNotice(
    patientId: row['patient_id'] as String,
    patientName: (row['patient_name'] as String?) ?? '',
    codes: decodeCodes(row['codes']),
    createdAt: (row['created_at'] as String?) ?? '',
  );

  static List<String> decodeCodes(Object? raw) {
    if (raw is! String || raw.isEmpty) return const <String>[];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((dynamic c) => c.toString())
          .toList();
    } catch (_) {
      return const <String>[];
    }
  }

  final String patientId;

  /// Masked as in the sync queue: first name and an initial.
  final String patientName;

  /// The `conflicts` codes, see SyncConflictCode.
  final List<String> codes;
  final String createdAt;
}

// ── Data classes ──────────────────────────────────────────────────────────

class LocalPatientEntry {
  LocalPatientEntry({
    required this.patientId,
    required this.deviceUid,
    required this.patientName,
    required this.recordJson,
    required this.isSynced,
    this.syncError,
    this.syncErrorCode,
    this.attempts = 0,
    required this.createdAt,
    this.syncedAt,
    this.revision = 0,
    this.ownerUserId,
    this.organizationId,
    this.retiredDeviceReason,
  });

  factory LocalPatientEntry.fromRow(Map<String, dynamic> row) {
    return LocalPatientEntry(
      patientId: row['patient_id'] as String,
      deviceUid: row['device_uid'] as String,
      patientName: row['patient_name'] as String,
      recordJson: row['record_json'] as String,
      isSynced: (row['is_synced'] as int) == 1,
      syncError: row['sync_error'] as String?,
      syncErrorCode: row['sync_error_code'] as int?,
      attempts: (row['attempts'] as int?) ?? 0,
      createdAt: row['created_at'] as String,
      syncedAt: row['synced_at'] as String?,
      revision: (row['revision'] as int?) ?? 0,
      ownerUserId: row['owner_user_id'] as String?,
      organizationId: row['organization_id'] as String?,
      retiredDeviceReason: row['pending_retired_reason'] as String?,
    );
  }

  final String patientId;
  final String deviceUid;
  final String patientName;
  final String recordJson;
  final bool isSynced;
  final String? syncError;
  final int? syncErrorCode;
  final int attempts;
  final String createdAt;
  final String? syncedAt;
  final int revision;
  final String? ownerUserId;
  final String? organizationId;
  final String? retiredDeviceReason;

  /// Whether it waits for a user other than [userId]. A row without an owner
  /// belongs to whoever syncs first.
  bool isOfAnotherUser(String userId) {
    final String owner = ownerUserId?.trim() ?? '';
    return owner.isNotEmpty && owner != userId;
  }

  /// Whether the server refused it, so it stays until the user resolves it.
  bool get isRejected => kPermanentSyncErrorCodes.contains(syncErrorCode);

  /// Whether the server has it and only its delivery to FHIR is missing.
  bool get isSavedOnServer => syncErrorCode == 202;

  PatientFullRecord? toPatientRecord() {
    if (recordJson.isEmpty || recordJson == '{}') return null;
    try {
      return PatientFullRecord.fromJson(
        jsonDecode(recordJson) as Map<String, dynamic>,
      );
    } catch (e) {
      AppLogger.e('Error al deserializar recordJson local para $patientId: $e');
      return null;
    }
  }

  String get maskedName {
    final parts = patientName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length <= 1) return patientName;
    return '${parts.first} ${parts[1][0]}.';
  }
}

class NfcChipStatus {
  const NfcChipStatus({
    required this.patientId,
    required this.patientChipDirty,
    required this.guardianChipDirty,
  });

  factory NfcChipStatus.clean(String patientId) => NfcChipStatus(
    patientId: patientId,
    patientChipDirty: false,
    guardianChipDirty: false,
  );

  factory NfcChipStatus.fromRow(Map<String, dynamic> row) => NfcChipStatus(
    patientId: row['patient_id'] as String,
    patientChipDirty: (row['patient_chip_dirty'] as int? ?? 0) == 1,
    guardianChipDirty: (row['guardian_chip_dirty'] as int? ?? 0) == 1,
  );

  final String patientId;
  final bool patientChipDirty;
  final bool guardianChipDirty;

  bool get anyDirty => patientChipDirty || guardianChipDirty;

  NfcChipStatus markDirty({bool patient = false, bool guardian = false}) =>
      NfcChipStatus(
        patientId: patientId,
        patientChipDirty: patientChipDirty || patient,
        guardianChipDirty: guardianChipDirty || guardian,
      );

  NfcChipStatus clearDirty({bool patient = false, bool guardian = false}) =>
      NfcChipStatus(
        patientId: patientId,
        patientChipDirty: patientChipDirty && !patient,
        guardianChipDirty: guardianChipDirty && !guardian,
      );

  Map<String, dynamic> toRow() => <String, dynamic>{
    'patient_id': patientId,
    'patient_chip_dirty': patientChipDirty ? 1 : 0,
    'guardian_chip_dirty': guardianChipDirty ? 1 : 0,
  };
}
