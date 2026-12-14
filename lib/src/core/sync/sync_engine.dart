// lib/src/core/sync/sync_engine.dart

import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../features/auth/data/auth_repository.dart';
import '../../features/nfc/data/patient_repository.dart';
import '../../features/nfc/domain/patient_record.dart';
import '../network/api_client.dart';
import '../network/api_error_codes.dart';
import '../network/reachability.dart';
import '../storage/local_database.dart';
import '../utils/app_logger.dart';

enum SyncOneResult { success, failure, busy, notFound }

enum _SyncOutcome { success, failure, networkFailure, abortBatch }

class SyncResult {
  const SyncResult({
    required this.allSuccessful,
    required this.remainingRetryable,
    required this.remainingBlocked,
  });

  final bool allSuccessful;
  final int remainingRetryable;
  final int remainingBlocked;

  bool get isFullyClean => remainingRetryable == 0 && remainingBlocked == 0;
  bool get hasBlockedOnly => remainingRetryable == 0 && remainingBlocked > 0;
}

/// What the server answered for a record it saved.
class RecordSyncResult {
  const RecordSyncResult({
    required this.patientId,
    required this.sent,
    this.recordVersion,
    this.conflicts = const <String>[],
    this.serverRecord,
  });

  final String patientId;

  /// The copy this device sent.
  final PatientFullRecord sent;

  /// The server's version of the record after this sync.
  final int? recordVersion;

  /// Parts the server kept as it had them (see SyncConflictCode).
  final List<String> conflicts;

  /// The merged record, when the server sends it back with [conflicts].
  final PatientFullRecord? serverRecord;

  bool get hasConflicts => conflicts.isNotEmpty;
}

/// Motor de sincronización en segundo plano que envía registros locales al backend.
class SyncEngine {
  SyncEngine({
    required PatientRepository patientRepository,
    AuthRepository? authRepository,
    LocalDatabase? localDatabase,
    Stream<List<ConnectivityResult>>? connectivityStream,
    Reachability? reachability,
    List<Duration>? retryBackoff,
  }) : _patientRepo = patientRepository,
       _authRepo = authRepository,
       _localDb = localDatabase ?? LocalDatabase.instance,
       _connectivityStream = connectivityStream,
       _reachability = reachability,
       _retryBackoff = retryBackoff ?? _defaultRetryBackoff;

  final PatientRepository _patientRepo;
  final AuthRepository? _authRepo;
  final LocalDatabase _localDb;
  final Stream<List<ConnectivityResult>>? _connectivityStream;
  final Reachability? _reachability;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _debounceTimer;
  Timer? _retryTimer;
  int _retryAttempt = 0;
  final List<Duration> _retryBackoff;

  static const List<Duration> _defaultRetryBackoff = <Duration>[
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
    Duration(minutes: 15),
    Duration(minutes: 30),
    Duration(hours: 1),
    Duration(hours: 6),
  ];

  /// Attempts after which a record that keeps failing for a reason of its own
  /// (a 500, an unexpected error) is blocked as 422 for review. A failure that
  /// says nothing about the record never blocks it: not reaching the server,
  /// online or offline, or a status in [transientStatusCodes].
  static const int maxSyncAttemptsBeforeBlocked = 8;

  static const int emergencyLogBatchSize = 50;

  /// Statuses that say the server cannot take the request now, not that the
  /// record is wrong. They are retried for good, whatever their `code`.
  static const Set<int> transientStatusCodes = <int>{408, 429, 502, 503, 504};

  Future<SyncResult>? _activeSyncAllFuture;
  Completer<void>? _syncOneCompletion;
  bool get _syncOneRunning => _syncOneCompletion != null;
  Duration? _pendingServerRetryAfter;

  final ValueNotifier<int> pendingCount = ValueNotifier<int>(0);
  final ValueNotifier<int> blockedCount = ValueNotifier<int>(0);
  final ValueNotifier<int> totalCount = ValueNotifier<int>(0);
  final ValueNotifier<bool> isOnline = ValueNotifier<bool>(true);

  String? get _currentUserId => _authRepo?.currentUser?.id;

  /// On a temporary password the server refuses every route but the password
  /// change (403 password_change_required), and a 403 would block the queued
  /// records for good. Nothing is sent until the user chooses their own
  /// password; the new session starts the engine again.
  bool get _mustChangePassword =>
      _authRepo?.currentUser?.mustChangePassword == true;

  Future<void> refreshPendingCount() async {
    try {
      final retryable = await _localDb.getRetryablePendingCount(
        ownerUserId: _currentUserId,
      );
      final blocked = await _localDb.getBlockedCount(
        ownerUserId: _currentUserId,
      );
      final quarantinedEntries = await _localDb.getWebQuarantinedEntries();

      pendingCount.value = retryable;
      blockedCount.value = blocked + quarantinedEntries.length;
      totalCount.value = retryable + blocked + quarantinedEntries.length;
    } catch (e, stack) {
      AppLogger.e(
        'Error al refrescar conteo de pendientes',
        error: e,
        stackTrace: stack,
      );
    }
  }

  void Function(int unsyncedCount)? onSyncStatusChanged;
  void Function(String patientId, bool success, String? error)? onRecordSynced;

  final StreamController<RecordSyncResult> _savedRecords =
      StreamController<RecordSyncResult>.broadcast();

  /// Every record the server saves, with the version it now has. A screen
  /// holding that record adopts the version, so its next edit is not taken
  /// for an old copy.
  Stream<RecordSyncResult> get savedRecords => _savedRecords.stream;

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  void start() {
    _connectivitySub?.cancel();
    final Stream<List<ConnectivityResult>> stream =
        _connectivityStream ?? Connectivity().onConnectivityChanged;
    _connectivitySub = stream.listen((List<ConnectivityResult> results) {
      final hasConnection = results.any((r) => r != ConnectivityResult.none);

      isOnline.value = hasConnection;

      if (hasConnection) {
        _retryAttempt = 0;
        _debounceTimer?.cancel();
        _debounceTimer = Timer(const Duration(seconds: 3), () {
          AppLogger.d(
            'Conexión estable detectada. Iniciando sincronización en segundo plano...',
          );
          syncAll();
        });
      }
    });

    syncAll();
  }

  void stop() {
    _debounceTimer?.cancel();
    _retryTimer?.cancel();
    _retryTimer = null;
    _connectivitySub?.cancel();
    _connectivitySub = null;
  }

  void dispose() {
    stop();
    _savedRecords.close();
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;

    if (_currentUserId == null) {
      _retryAttempt = 0;
      _pendingServerRetryAfter = null;
      return;
    }

    if (pendingCount.value <= 0) {
      _retryAttempt = 0;
      _pendingServerRetryAfter = null;
      return;
    }

    final Duration backoff =
        _retryBackoff[_retryAttempt.clamp(0, _retryBackoff.length - 1)];

    final Duration? serverHint = _pendingServerRetryAfter;
    _pendingServerRetryAfter = null;
    final Duration delay = (serverHint != null && serverHint > backoff)
        ? serverHint
        : backoff;

    _retryAttempt++;
    AppLogger.d(
      serverHint != null && serverHint > backoff
          ? 'Reintento de sincronización programado en $delay (Retry-After del servidor).'
          : 'Reintento de sincronización programado en $delay.',
    );
    _retryTimer = Timer(delay, syncAll);
  }

  // ── Sync logic ────────────────────────────────────────────────────────────

  Future<SyncResult> syncAll() {
    if (_activeSyncAllFuture != null) {
      AppLogger.d(
        'syncAll en ejecución: uniendo llamada al ciclo en curso (single-flight).',
      );
      return _activeSyncAllFuture!;
    }

    final completer = Completer<SyncResult>();
    _activeSyncAllFuture = completer.future;

    final Completer<void>? syncOneInFlight = _syncOneCompletion;
    final Future<SyncResult> Function() startCycle = _executeSyncAll;

    if (syncOneInFlight != null) {
      AppLogger.d('syncAll en espera: syncOne en ejecución.');
      syncOneInFlight.future
          .catchError((_) {})
          .then((_) => startCycle())
          .then(completer.complete)
          .catchError((Object e, StackTrace st) {
            completer.completeError(e, st);
          })
          .whenComplete(() {
            _activeSyncAllFuture = null;
          });
      return _activeSyncAllFuture!;
    }

    startCycle()
        .then((result) {
          completer.complete(result);
        })
        .catchError((Object e, StackTrace st) {
          completer.completeError(e, st);
        })
        .whenComplete(() {
          _activeSyncAllFuture = null;
        });

    return _activeSyncAllFuture!;
  }

  Future<SyncResult> _executeSyncAll() async {
    if (_currentUserId == null) {
      AppLogger.d('syncAll omitido: no hay sesión activa.');
      return const SyncResult(
        allSuccessful: false,
        remainingRetryable: 0,
        remainingBlocked: 0,
      );
    }

    if (_mustChangePassword) {
      AppLogger.d('syncAll omitido: falta cambiar la contraseña temporal.');
      return const SyncResult(
        allSuccessful: false,
        remainingRetryable: 0,
        remainingBlocked: 0,
      );
    }

    await refreshPendingCount();
    await _syncEmergencyLogs();
    await _syncNfcKeyVersions();
    await _syncNfcWriteMetrics();

    bool cycleBatchSuccessful = true;

    try {
      if (_reachability != null && !await _reachability.probe()) {
        AppLogger.d('Backend inalcanzable. Se omite el lote.');
        final retryable = await _localDb.getRetryablePendingCount(
          ownerUserId: _currentUserId,
        );
        final blocked = await _localDb.getBlockedCount(
          ownerUserId: _currentUserId,
        );
        return SyncResult(
          allSuccessful: false,
          remainingRetryable: retryable,
          remainingBlocked: blocked,
        );
      }

      await _syncRetiredDevices();

      final List<LocalPatientEntry> allUnsynced = await _localDb
          .getUnsyncedRecords(ownerUserId: _currentUserId);

      final pending = allUnsynced.where((entry) {
        final code = entry.syncErrorCode;
        return code == null || !kPermanentSyncErrorCodes.contains(code);
      }).toList();

      AppLogger.d('Iniciando syncAll: ${pending.length} registros pendientes.');

      const int maxConsecutiveNetworkFailures = 3;
      int consecutiveNetworkFailures = 0;

      for (final entry in pending) {
        final outcome = await _syncOne(entry);
        if (outcome == _SyncOutcome.abortBatch) {
          cycleBatchSuccessful = false;
          AppLogger.e('Lote abortado por sesión caducada.');
          break;
        }
        if (outcome == _SyncOutcome.networkFailure) {
          cycleBatchSuccessful = false;
          consecutiveNetworkFailures++;
          if (consecutiveNetworkFailures >= maxConsecutiveNetworkFailures) {
            AppLogger.e(
              'Red/Servidor inalcanzable: abandonando el lote tras $consecutiveNetworkFailures fallos de red/5xx consecutivos.',
            );
            break;
          }
          continue;
        }
        consecutiveNetworkFailures = 0;
        if (outcome != _SyncOutcome.success) {
          cycleBatchSuccessful = false;
        }
      }

      final remainingRetryable = await _localDb.getRetryablePendingCount(
        ownerUserId: _currentUserId,
      );
      final remainingBlocked = await _localDb.getBlockedCount(
        ownerUserId: _currentUserId,
      );

      onSyncStatusChanged?.call(remainingRetryable + remainingBlocked);

      final bool overallSuccess = cycleBatchSuccessful && remainingBlocked == 0;

      return SyncResult(
        allSuccessful: overallSuccess,
        remainingRetryable: remainingRetryable,
        remainingBlocked: remainingBlocked,
      );
    } catch (e, stack) {
      AppLogger.e('Error crítico durante syncAll', error: e, stackTrace: stack);
      final retryable = await _localDb.getRetryablePendingCount(
        ownerUserId: _currentUserId,
      );
      final blocked = await _localDb.getBlockedCount(
        ownerUserId: _currentUserId,
      );
      return SyncResult(
        allSuccessful: false,
        remainingRetryable: retryable,
        remainingBlocked: blocked,
      );
    } finally {
      await refreshPendingCount();
      _scheduleRetry();
    }
  }

  Future<_SyncOutcome> _syncOne(LocalPatientEntry entry) async {
    final PatientFullRecord? record = entry.toPatientRecord();
    if (record == null) {
      AppLogger.e('Omitiendo registro corrupto con ID: ${entry.patientId}');
      await _localDb.markSyncError(
        entry.patientId,
        'Registro local ilegible (fallo de descifrado)',
        statusCode: 422,
        revision: entry.revision,
      );
      return _SyncOutcome.failure;
    }

    try {
      final PatientSyncResponse response =
          (entry.retiredDeviceReason != null &&
              entry.retiredDeviceReason!.isNotEmpty)
          ? await _patientRepo.syncPatient(
              record,
              retiredDeviceReason: entry.retiredDeviceReason,
            )
          : await _patientRepo.syncPatient(record);

      final bool fhirOk =
          response.fhirStatus == null ||
          response.fhirStatus!.isEmpty ||
          response.fhirStatus == 'success';

      final bool saved = response.status == 'success';
      if (saved && fhirOk) {
        AppLogger.d('Registro sincronizado exitosamente: ${entry.patientId}');
        if (response.conflicts.isNotEmpty) {
          AppLogger.d(
            'Sync de ${entry.patientId} aceptado con conflictos: '
            '${response.conflicts.join(', ')}',
          );
        }

        await _localDb.markSynced(
          entry.patientId,
          createdAt: entry.createdAt,
          recordJson: entry.recordJson,
          revision: entry.revision,
        );
        await _announceSaved(entry, record, response, stillPending: false);
        onRecordSynced?.call(entry.patientId, true, null);
        return _SyncOutcome.success;
      } else if (saved && !fhirOk) {
        // El servidor ya guardó el registro; solo falta entregar el RDA al
        // FHIR Store. Nunca se bloquea como 422.
        await _announceSaved(entry, record, response, stillPending: true);
        AppLogger.d(
          'Registro ${entry.patientId} guardado en el servidor; envío FHIR pendiente (${response.fhirStatus}).',
        );
        await _localDb.markSyncError(
          entry.patientId,
          'fhir_pending',
          statusCode: 202,
          revision: entry.revision,
        );
        onRecordSynced?.call(entry.patientId, false, response.message);
        return _SyncOutcome.failure;
      } else {
        final String errorMsg = 'Sync returned status: ${response.status}';
        AppLogger.e(
          'Fallo en sincronización para ${entry.patientId}: $errorMsg',
        );
        final int nextAttempts = entry.attempts + 1;
        final int? effectiveStatusCode =
            nextAttempts >= maxSyncAttemptsBeforeBlocked ? 422 : null;

        await _localDb.markSyncError(
          entry.patientId,
          errorMsg,
          statusCode: effectiveStatusCode,
          revision: entry.revision,
        );
        onRecordSynced?.call(entry.patientId, false, response.message);
        return _SyncOutcome.failure;
      }
    } on ApiException catch (e) {
      AppLogger.e(
        'ApiException (${e.statusCode}) sincronizando ${entry.patientId}: ${e.message}',
      );

      if (e.statusCode == 401) {
        onRecordSynced?.call(entry.patientId, false, 'Sesión expirada');
        return _SyncOutcome.abortBatch;
      }

      // Neither is about the record: stop the batch, keep every row as it is.
      if (ApiErrorCode.isAccountInactive(e.code) ||
          e.code == ApiErrorCode.passwordChangeRequired) {
        onRecordSynced?.call(entry.patientId, false, e.code);
        return _SyncOutcome.abortBatch;
      }

      final bool isTransientStatus = transientStatusCodes.contains(
        e.statusCode,
      );
      final bool isTransientServerError =
          isTransientStatus && (e.code == null || e.code!.isEmpty);

      final int nextAttempts = entry.attempts + 1;
      int? effectiveStatusCode = e.statusCode;

      // A transient status is retried for good, a 503 sync_in_progress too:
      // only a failure of the record's own is blocked after enough attempts.
      if (!kPermanentSyncErrorCodes.contains(e.statusCode) &&
          !isTransientStatus &&
          nextAttempts >= maxSyncAttemptsBeforeBlocked) {
        effectiveStatusCode = 422;
      }

      final String safeMsg = (ApiErrorCode.describe(e.code, isEs: true) != null)
          ? e.code!
          : (e.statusCode == 409 && e.message.isNotEmpty)
          ? e.message
          : (effectiveStatusCode == 422)
          ? 'Error de validación (422): Campos incompatibles con el backend o reintentos excedidos'
          : e.message;

      await _localDb.markSyncError(
        entry.patientId,
        safeMsg,
        statusCode: effectiveStatusCode,
        revision: entry.revision,
      );

      onRecordSynced?.call(entry.patientId, false, safeMsg);

      if (isTransientServerError && e.retryAfter != null) {
        final Duration hint = e.retryAfter!;
        if (_pendingServerRetryAfter == null ||
            hint > _pendingServerRetryAfter!) {
          _pendingServerRetryAfter = hint;
        }
      }
      return isTransientServerError
          ? _SyncOutcome.networkFailure
          : _SyncOutcome.failure;
    } catch (e, stack) {
      AppLogger.e(
        'Error no controlado sincronizando ${entry.patientId}',
        error: e,
        stackTrace: stack,
      );

      final bool isSocketException = e is SocketException;
      final bool isTimeout = e is TimeoutException;

      // Not reaching the server says nothing about the record, so it never
      // blocks it, online or offline. Only while online is it reported as a
      // network failure, which schedules a retry; offline, the connectivity
      // listener resumes the queue when the connection comes back.
      final bool isTransportError =
          isSocketException || isTimeout || e is http.ClientException;
      final bool isNetworkError = isTransportError && isOnline.value;

      final int nextAttempts = entry.attempts + 1;
      final int? effectiveStatusCode =
          (!isTransportError && nextAttempts >= maxSyncAttemptsBeforeBlocked)
          ? 422
          : null;

      final String safeMsg = isSocketException
          ? 'Error de conexión de red (Socket)'
          : isTimeout
          ? 'Tiempo de espera agotado (Timeout)'
          : 'Error en proceso de sincronización';

      await _localDb.markSyncError(
        entry.patientId,
        safeMsg,
        statusCode: effectiveStatusCode,
        revision: entry.revision,
      );
      onRecordSynced?.call(entry.patientId, false, safeMsg);

      return isNetworkError
          ? _SyncOutcome.networkFailure
          : _SyncOutcome.failure;
    }
  }

  /// The server saved [sent]: whoever holds the record learns the version it
  /// now has. When the server kept part of its own copy, the chips hold what
  /// it did not take, so they need rewriting, and the user is told until they
  /// dismiss it.
  ///
  /// [stillPending]: the row stays queued (only FHIR failed). Its retry
  /// carries exactly what was saved, so it moves onto the new version instead
  /// of reading as an old copy. Not after a conflict: the server merged, and
  /// the row must not overwrite that merge.
  Future<void> _announceSaved(
    LocalPatientEntry entry,
    PatientFullRecord sent,
    PatientSyncResponse response, {
    required bool stillPending,
  }) async {
    final List<String> conflicts = response.conflicts;
    final int? version = response.recordVersion;
    try {
      if (stillPending && conflicts.isEmpty && version != null) {
        await _localDb.rebasePending(
          entry.patientId,
          revision: entry.revision,
          recordVersion: version,
        );
      }
      if (conflicts.isNotEmpty) {
        AppLogger.d(
          'Sync de ${entry.patientId} aceptado con conflictos: '
          '${conflicts.join(', ')}',
        );
        await _localDb.markChipsDirty(
          entry.patientId,
          patient: true,
          guardian: true,
        );
        await _localDb.addSyncNotice(
          patientId: entry.patientId,
          patientName: entry.patientName,
          codes: conflicts,
          ownerUserId: entry.ownerUserId ?? _currentUserId,
        );
      }
    } catch (e, stack) {
      AppLogger.e(
        'Error registrando el resultado del sync de ${entry.patientId}',
        error: e,
        stackTrace: stack,
      );
    }
    if (_savedRecords.isClosed) return;
    _savedRecords.add(
      RecordSyncResult(
        patientId: entry.patientId,
        sent: sent,
        recordVersion: version,
        conflicts: conflicts,
        serverRecord: response.record,
      ),
    );
  }

  // ── Manual controls ───────────────────────────────────────────────────────

  Future<SyncOneResult> syncOne(String patientId) async {
    if (_activeSyncAllFuture != null || _syncOneRunning) {
      return SyncOneResult.busy;
    }
    if (_mustChangePassword) return SyncOneResult.failure;
    final Completer<void> completion = Completer<void>();
    _syncOneCompletion = completion;

    _SyncOutcome? outcome;
    try {
      final entries = await _localDb.getUnsyncedRecords(
        ownerUserId: _currentUserId,
      );
      final match = entries.where((e) => e.patientId == patientId);
      if (match.isEmpty) return SyncOneResult.notFound;

      outcome = await _syncOne(match.first);
      if (outcome == _SyncOutcome.success) {
        return SyncOneResult.success;
      } else {
        return SyncOneResult.failure;
      }
    } finally {
      _syncOneCompletion = null;
      completion.complete();
      await refreshPendingCount();
      // A transient failure (5xx, 408, 429, network) is retried as in a
      // cycle, not before the server's Retry-After. A timer a cycle already
      // set is kept.
      if (outcome == _SyncOutcome.networkFailure &&
          _retryTimer?.isActive != true) {
        _scheduleRetry();
      }
    }
  }

  /// Downloads the devices retired since the last list, so the reader can
  /// refuse them offline. Best effort: a failure keeps the previous list and
  /// the next cycle tries again from the same `since`.
  Future<void> _syncRetiredDevices() async {
    try {
      final String? since = await _localDb.retiredDevicesSyncedAt();
      final RetiredDeviceList list = await _patientRepo.fetchRetiredDevices(
        since: since,
      );
      await _localDb.addRetiredDeviceHashes(
        list.uidHashes,
        serverTime: list.serverTime,
      );
      AppLogger.d('Dispositivos retirados recibidos: ${list.uidHashes.length}');
    } catch (e, stack) {
      AppLogger.e(
        'Error descargando la lista de dispositivos retirados',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Reports the sizes of chip writes and deletes what the server accepted.
  /// A failure leaves them for the next cycle; nothing else depends on them.
  Future<void> _syncNfcWriteMetrics() async {
    try {
      final pending = await _localDb.pendingNfcWriteMetrics();
      if (pending.isEmpty) return;

      await _patientRepo.reportNfcWriteMetrics(pending);

      final ids = pending
          .map((Map<String, Object?> r) => (r['id'] as num?)?.toInt())
          .whereType<int>()
          .toList();
      await _localDb.deleteNfcWriteMetrics(ids);
      AppLogger.d('Métricas de escritura NFC reportadas: ${ids.length}');
    } catch (e, stack) {
      AppLogger.e(
        'Error reportando métricas de escritura NFC',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> _syncNfcKeyVersions() async {
    try {
      final pending = await _localDb.pendingNfcKeyVersions();
      if (pending.isEmpty) return;

      await _patientRepo.reportNfcKeyVersions(pending);

      final uids = pending
          .map((Map<String, Object?> r) => r['device_uid'] as String?)
          .whereType<String>()
          .toList();
      await _localDb.markNfcKeyVersionsSynced(uids);
      AppLogger.d('Versiones de llave NFC reportadas: ${uids.length}');
    } catch (e, stack) {
      AppLogger.e(
        'Error reportando versiones de llave NFC',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> _syncEmergencyLogs() async {
    final ownerUserId = _currentUserId;
    if (ownerUserId == null) return;
    try {
      final pending = await _localDb.pendingEmergencyAccessLogs(
        ownerUserId: ownerUserId,
      );
      if (pending.isEmpty) return;

      for (int i = 0; i < pending.length; i += emergencyLogBatchSize) {
        final int end = (i + emergencyLogBatchSize)
            .clamp(0, pending.length)
            .toInt();
        final List<Map<String, dynamic>> batch = pending.sublist(i, end);

        try {
          await _patientRepo.reportEmergencyAccess(batch);
          final ids = batch
              .map((r) => (r['id'] as num?)?.toInt())
              .whereType<int>()
              .toList();
          await _localDb.markEmergencyLogsSynced(ids);
          AppLogger.d('Logs de emergencia sincronizados: ${ids.length}');
        } on ApiException catch (e, stack) {
          if (e.statusCode == 422) {
            AppLogger.e(
              'Lote de logs de emergencia rechazado (422); aislando entradas inválidas.',
              error: e,
              stackTrace: stack,
            );
            await _syncEmergencyLogsIndividually(batch);
          } else {
            AppLogger.e(
              'Error sincronizando lote de logs de emergencia (${e.statusCode})',
              error: e,
              stackTrace: stack,
            );
            break;
          }
        }
      }
    } catch (e, stack) {
      AppLogger.e(
        'Error sincronizando logs de acceso de emergencia',
        error: e,
        stackTrace: stack,
      );
    }
  }

  Future<void> _syncEmergencyLogsIndividually(
    List<Map<String, Object?>> batch,
  ) async {
    for (final Map<String, Object?> entry in batch) {
      final int? id = (entry['id'] as num?)?.toInt();
      try {
        await _patientRepo.reportEmergencyAccess(<Map<String, Object?>>[entry]);
        if (id != null) {
          await _localDb.markEmergencyLogsSynced(<int>[id]);
        }
      } on ApiException catch (e, stack) {
        if (e.statusCode == 422) {
          AppLogger.e(
            'Entrada de log de emergencia inválida (422, id=$id); se aísla.',
            error: e,
            stackTrace: stack,
          );
          if (id != null) {
            await _localDb.markEmergencyLogsInvalid(<int>[id]);
          }
        } else {
          AppLogger.e(
            'Error reintentando entrada de log de emergencia (${e.statusCode})',
            error: e,
            stackTrace: stack,
          );
          break;
        }
      } catch (e, stack) {
        AppLogger.e(
          'Error de transporte aislando logs de emergencia',
          error: e,
          stackTrace: stack,
        );
        break;
      }
    }
  }
}
